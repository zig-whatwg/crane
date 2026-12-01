//! Keeping a [SameObject] child alive for as long as its owner.
//!
//! `xhr.upload`, `controller.signal` and `response.body` each hand out one
//! object for the owner's whole life, and script routinely stores state on it
//! and then drops it: `xhr.upload.onprogress = f` leaves nothing in JavaScript
//! holding the upload object. The generated getter caches the child as a bare
//! `*runtime.Instance`, which V8 cannot see - the child's wrapper is weak, so a
//! collection frees the Instance and the owner is left holding a pointer into
//! the slab. `xhr/send-timeout-events.htm` hit exactly that: a 1 MB string
//! forced a collection between setting `xhr.upload.onloadend` and `send()`,
//! and `send()` fired `upload.loadstart` into freed memory.
//!
//! Blink keeps such a child alive by TRACING it from its owner
//! (`XMLHttpRequest::Trace` visits `upload_`); WebKit does it in
//! `visitChildren`. Crane has no tracing, so the owner holds the child's
//! wrapper strongly instead (`engine.retainValue`): taken when the child is
//! first handed out, released in the owner's deinit. The owner's own wrapper
//! stays weak, so a dead owner still lets its child go.
//!
//! Use this only for a child that does not point back into its owner. A
//! `Headers` object's list lives INSIDE its Request or Response, so there the
//! dependency runs the other way - see `impls/Headers.zig`.
//!
//! A shared helper: impls of many types keep their children with it, and
//! Document's state type (dom.document_state) holds its links, so it lives
//! here, not in src/webidl/impls/ (AGENTS.md, the impls boundary rule 3).

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");

/// A keep of one Instance's JavaScript wrapper for PENDING ACTIVITY only: an
/// object that must outlive whatever script holds of it while work it started
/// is under way (an XHR's fetch, a FileReader's read, a body being read, a
/// fetch() call's signal). Ended when the work ends - and the work ends when
/// its document does ("abort a document", dom.document_fetches; the unloading
/// document cleanup steps), or never, when no step of a destroyed document
/// settles it. A child an owner keeps for the owner's life is `Traced` or
/// `KeptChild`, never a Pin.
///
/// The keep is the engine's counted pending-activity keep
/// (engine.keepPlatformObjectAlive), not a handle of its own: while the realm
/// is attached it keeps the wrapper as a strong handle did, and once the realm
/// is detached - its navigable destroyed, its document replaced - the wrapper
/// cache keeps it from the realm's own global object (WrapperCache.detach),
/// an edge, never a root. It was a strong engine handle (engine.retainValue),
/// which no detach step weakened: a body read a destroyed document never
/// finishes kept its Response, and through it its whole realm, for the
/// Browser's life - a closed popup's Window, realm and record with it (lane
/// hleakoac1: html/cross-origin-opener-policy/iframe-popup-*, the dispatcher
/// executor's fetch + text() caught mid-body by the close). Blink reaches
/// the same: pending activity keeps no wrapper once its execution context is
/// destroyed (BodyStreamBuffer::ContextDestroyed clears its keep_alive_,
/// third_party/blink/renderer/core/fetch/body_stream_buffer.cc, chromium/src
/// 1fc0d8a84960; BSD-3 - reproduced, not copied).
pub const Pin = struct {
    held: ?Held = null,

    const Held = struct {
        instance: *runtime.Instance,
        /// The slot's stamp when the keep was taken: a release after the
        /// instance's realm ended - and freed it, its slot maybe reissued -
        /// ends no other object's keep.
        generation: u64,
    };

    /// Keep `instance`'s wrapper, making it - in the instance's relevant
    /// realm - if JavaScript has not seen `instance` yet: a keep is a
    /// wrapper's, and an object kept but never wrapped would never be
    /// collected. A later wrap of the same Instance (the binding layer,
    /// converting this getter's return value) is a cache hit and returns this
    /// same object.
    ///
    /// Idempotent. Holds nothing when the realm has no engine to wrap in -
    /// which is also a world with no garbage collector to guard against.
    ///
    /// Fails, holding nothing, when the wrapper or the keep could not be
    /// recorded (engine.keepPlatformObjectAliveChecked; lane traceerr1): the
    /// caller fails the step that needed the object kept. Both were dropped,
    /// and an object script then dropped was collected under the work it had
    /// started.
    pub fn hold(self: *Pin, instance: *runtime.Instance) engine.Error!void {
        if (self.held != null) return;
        if (!engine.hasWrapper(instance)) {
            // A realm with no engine wraps nothing and collects nothing: no
            // keep to take (retainValue would refuse it).
            if (!instance.ctx.hasEngine()) return;
            // Held for the keep's taking only: the keep is the wrapper's from
            // then on. A wrap that fails for want of memory is the hold's
            // failure; one refused for any other reason (a realm being torn
            // down wraps nothing more) holds nothing, as before.
            const wrapper = engine.retainValue(instance.ctx, .{ .instance = instance }) catch |err| {
                if (err == error.OutOfMemory) return err;
                return;
            };
            defer wrapper.release();
            try engine.keepPlatformObjectAliveChecked(instance);
        } else try engine.keepPlatformObjectAliveChecked(instance);
        self.held = .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }

    pub fn isHeld(self: *const Pin) bool {
        return self.held != null;
    }

    /// End the keep. Its lifetime is the wrapper cache's again.
    ///
    /// A keep has no end left to give when its wrapper is gone: the realm was
    /// detached, nothing reached it, and the collector took the wrapper with
    /// the realm (pending activity a destroyed document never finished - a
    /// FileReader whose refused task ends its read only after that
    /// collection) - or the realm ended and freed the instance. Releasing
    /// then would end another owner's keep, or none.
    pub fn release(self: *Pin) void {
        const held = self.held orelse return;
        self.held = null;
        if (runtime.SlabAllocator.generationOf(held.instance) != held.generation) return;
        if (!engine.hasWrapper(held.instance)) return;
        engine.releasePlatformObject(held.instance);
    }
};

/// A child its owner keeps for exactly as long as the owner's wrapper lives:
/// an edge the collector traces (engine.traceChild), never a root - what a
/// `Pin` was for every child that is not pending activity. An event's
/// attributes (a StorageEvent's storageArea, a NavigateEvent's destination
/// and signal), an object's [SameObject] children: Blink traces each from
/// its owner's `Trace`.
///
/// A Pin held the child whatever became of the owner, and the child's
/// wrapper - through its map - its realm: a frame whose own global held an
/// event that pinned the frame's Storage could never be collected, the
/// root keeping the global that kept the event. An edge lets the owner, the
/// child and the realm go together once script holds none of them.
///
/// The edge keeps the child while the owner's WRAPPER lives, and the owner
/// is freed when that wrapper is collected (the wrapper cache) - so an owner
/// never reads its child once its wrapper is gone, and its teardown must not
/// touch the child: the collector may have freed the child first. An owner
/// script has not seen yet holds the child strongly until it is wrapped
/// (engine.traceChild); `release` in its teardown lets that hold go when it
/// is freed unwrapped (a Zig-made event that never reached script).
pub const Traced = struct {
    /// The owner's member that holds the child (its IDL attribute's name).
    slot: engine.TracedSlot,
    /// Whether an edge is drawn (or waits for the owner's wrapper).
    drawn: bool = false,

    /// `owner` keeps `child`, replacing the child this slot kept. Fails when
    /// the edge could not be drawn (engine.traceChildChecked; lane
    /// traceerr1), and then nothing changed: the slot keeps the child it
    /// kept, `child` is not kept, and the owner must not keep a pointer to
    /// it - it frees a child it made (runtime.gc.releaseOwned) and fails its
    /// step. Marking the edge drawn regardless let a first read whose wrap
    /// ran out of memory hand the child out on the next read with no edge,
    /// for the next collection to free under its owner.
    pub fn hold(self: *Traced, owner: *runtime.Instance, child: *runtime.Instance) engine.Error!void {
        try engine.traceChildChecked(owner, child, self.slot);
        self.drawn = true;
    }

    /// `owner` keeps no child here any more - its member was cleared, or
    /// `owner` is being torn down. Safe in teardown, the collector's too
    /// (engine.forgetTracedChild): for an owner the collector frees, only the
    /// hold an unwrapped owner had is let go.
    pub fn release(self: *Traced, owner: *runtime.Instance) void {
        if (!self.drawn) return;
        engine.forgetTracedChild(owner, self.slot);
        self.drawn = false;
    }
};

/// A link to an Instance that may be freed without telling the holder.
///
/// The slab recycles addresses, so a pointer alone cannot say whether it still
/// names the object it was taken on. The slot's generation can: it is stamped
/// on every alloc and reads `dead_generation` after a free.
pub const Link = struct {
    instance: *runtime.Instance,
    generation: u64,

    pub fn to(instance: *runtime.Instance) Link {
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }

    /// Is `instance` still the object this link was taken on?
    pub fn isLive(self: Link) bool {
        return runtime.SlabAllocator.generationOf(self.instance) == self.generation;
    }
};

/// An object an owner makes once, keeps in its own state and hands out as the
/// same object for its whole life: a document's getSelection() Selection,
/// document.all, document.fonts and document.styleSheets (Document.zig), and
/// an element's shadow root (Element.zig).
///
/// Kept as a bare pointer, such a child dangles as soon as script drops it.
/// Its wrapper is weak, so a collection frees the instance
/// (wrapper_cache.weakCallback -> gc.onObjectFreed) while the owner still
/// points at it, and the next read wraps whatever took the slot:
/// Range-mutations.js runs `getSelection().removeAllRanges()` in every "with
/// selected" subtest and got "removeAllRanges is not a function", or
/// undefined, from wherever the collector happened to run; a host whose
/// shadow root's wrapper was collected answered `host.shadowRoot` from a freed
/// slot (scoped-registry-effective-global-registry.html, a safety panic in
/// ShadowRoot.get_mode). The owner's teardown then deinit'd that slot,
/// whoever owned it by then.
///
/// Blink traces each of them from the owner (TreeScope::Trace visits
/// selection_ and style_sheet_list_; ElementRareData traces the shadow root),
/// and so does Crane now: from the first hand-out, the owner's wrapper keeps
/// the child's (engine.traceChild) - an edge, not the strong root a `Pin`
/// was, so a removed frame's document no longer keeps its children, and they
/// it, alive whatever becomes of the frame. The edge lives as long as the
/// owner's wrapper, which for each owner here lives as long as the owner: a
/// document's is kept by its window's global object (Window.setDocument) or
/// by script; an element's by its tree or by script.
///
/// A child that points back at its owner (a shadow root's host) is safe here
/// only because `release`'s `sever` step makes it stop: for a shadow root,
/// dom.shadow_hosts tells it its host is gone.
pub const KeptChild = struct {
    /// The child as it was when its owner made it.
    link: ?Link = null,
    /// Whether the owner's edge to it is drawn.
    traced: bool = false,

    /// `child` was just made: the owner keeps it here, and only here.
    pub fn made(self: *KeptChild, child: *runtime.Instance) void {
        self.* = .{ .link = Link.to(child) };
    }

    /// The child the owner made, or null before it made one (and after
    /// `release`). The owner's only pointer to it - a second `?*Instance`
    /// beside the KeptChild held the same pointer again (lane perf2 batch 8).
    pub fn get(self: *const KeptChild) ?*runtime.Instance {
        const link = self.link orelse return null;
        return link.instance;
    }

    /// `child` is going to script: `owner` keeps it, in its member `slot`,
    /// for as long as `owner`'s wrapper lives. Once per child made - once per
    /// SUCCESSFUL hand-out: when the edge could not be drawn
    /// (engine.traceChildChecked; lane traceerr1) nothing changed, the
    /// caller does not hand the child out (its getter throws), and the next
    /// hand-out tries again. Marking it traced regardless let the next read
    /// hand the child out with no edge.
    pub fn handOut(self: *KeptChild, owner: *runtime.Instance, child: *runtime.Instance, slot: engine.TracedSlot) engine.Error!void {
        if (self.traced) return;
        try engine.traceChildChecked(owner, child, slot);
        self.traced = true;
    }

    /// The owner is going. `child`, if it is still the object the owner made,
    /// is severed from it (`sever`: its interface's deinit, which releases its
    /// state, so script that still holds it gets InvalidStateError, not an
    /// owner that is gone - or, for a shadow root, a step that only makes it
    /// forget its host). The edge needs nothing: it goes with the owner's
    /// wrapper - and this may run while the collector does, when no engine
    /// call may (engine.forgetTracedChild). The wrapper cache frees the child
    /// once its own wrapper is collected.
    pub fn release(self: *KeptChild, child: *runtime.Instance, sever: *const fn (*runtime.Instance) void) void {
        if (self.link) |link| if (link.isLive()) sever(child);
        self.* = .{};
    }

    /// The owner is going, and `child` - if it is still the object the
    /// owner made - goes WHOLE with it (runtime.gc.releaseOwned): its
    /// destructor now, so script that still holds it gets InvalidStateError,
    /// and its storage back from whoever can reach it last - now (or after
    /// the realm teardown under way) when no wrapper can, else its wrapper's
    /// end. For a child whose sever is its own destructor; a shadow root,
    /// which outlives its host as a DocumentFragment, keeps `release`.
    ///
    /// The owners here severed with the interface's deinit alone - a
    /// destructor, not a free (abortsig1's class) - which a wrapped child
    /// survived only because its wrapper's end ran its deinit AGAIN and then
    /// freed it. A child no wrapper reached - made where the owner's realm
    /// has no engine, so the hand-out's edge wrapped nothing - kept its slab
    /// slot and state block until its Browser ended (lane pageretention1).
    pub fn releaseOwned(self: *KeptChild, child: *runtime.Instance) void {
        if (self.link) |link| if (link.isLive()) runtime.gc.releaseOwned(child);
        self.* = .{};
    }
};
