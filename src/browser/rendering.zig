//! A window event loop's rendering opportunities and HTML "update the
//! rendering" (HTML 8.1.7.3): the frame clock, the documents' maps of
//! animation frame callbacks (HTML 8.12), and the steps in the spec's order.
//!
//! Crane draws nothing - layout and pixels are the host's - but HTML's event
//! loop still has rendering opportunities, and a long list of web-observable
//! steps hangs off them: requestAnimationFrame first of all, which WPT uses as
//! its "wait one frame" idiom.
//!
//! ## The frame clock
//!
//! A navigable's rendering opportunities follow its display's refresh rate
//! ("accounting for hardware refresh rate constraints"). Crane emulates a
//! display for the host that has none: the refresh moments are a grid,
//! `origin + k * interval`, with the origin at the loop's creation and the
//! interval the testing platform's 60 Hz. Rendering is ON DEMAND, as every
//! engine renders (WebKit `Document::scheduleRenderingUpdate` ->
//! RenderingUpdateScheduler; Blink `ScheduleAnimation` -> BeginMainFrame only
//! when needed and visible; Gecko's refresh driver stopping its timer when no
//! phase is needed): a document that has animation frame callbacks, or that
//! asked for a frame (`dom.update_the_rendering.requestFrame`), arms ONE timer
//! for the next grid moment after the last rendering opportunity. When it
//! fires, the loop's "last render opportunity time" is the latest grid moment
//! - a vsync - and the rendering task runs. Nothing asked: no timer, so an idle
//! page costs nothing and keeps no work pending.
//!
//! The frame's instant is shared by every document and converted for each
//! with the relative high resolution time of its own global (Blink's
//! BeginFrameArgs.frame_time, Gecko's vsync timestamp, WebKit's frozen now -
//! one instant per frame in all three).
//!
//! ## The rendering task
//!
//! HTML queues "update the rendering" as a task on the rendering task source
//! (whatwg/html#10007): the clock's timer is the in-parallel wait for a
//! rendering opportunity, and when it fires it queues that task
//! (`queueRenderingTask`), which the loop places at the refresh moment and
//! orders as Chromium orders BeginMainFrame (event_loop.zig
//! `queueRenderingTask`, `renderingRaised`; lane loop1, golden rule 2). One
//! rendering task per clock at a time - HTML lets an implementation queue it
//! "only ... when it is not already queued" - and no timer while it waits.
//!
//! ## Per tab
//!
//! A navigable's rendering opportunities follow ITS display: each tab has a
//! frame clock of its own (`Frames`, the tab scope's `frames` slot - the
//! instances design 4.3, "the frame clock (one frame timer; rendering
//! opportunity)"), whose refresh interval is its display's
//! (platform.displayRefreshInterval(browser, the tab's id)), whose timer is
//! armed on the Browser's one event loop, and whose rendering task visits
//! that tab's documents (HTML permits any order between unrelated top-level
//! documents). The grid's origin is the loop's: every tab on one display
//! shares its vsync, as Chrome's per-display BeginFrameSource. One tab's end
//! takes only its own frames - the loop's single clock let a host-opened
//! tab's end release every tab's animation frame callbacks (lane tab1).
//!
//! ## Ownership
//!
//! The state is the tab's, never a thread's: the tab scope ends it with the
//! tab, and the loop - which keeps a list of its tabs' clocks
//! (`EventLoop.frame_clocks`) for its idle deadline - tells each at its own
//! end (`loopEnded`), while the agent lives. Each entry OWNS its callback
//! until it runs, is cancelled, its document goes, or the page ends
//! (`endPage`, before the realm ends). The documents a frame visits and the
//! documents that asked for one are BORROWED identities, checked by slab
//! generation before every use.
const std = @import("std");
const invariant = @import("invariant");
const log = std.log.scoped(.rendering);
const engine = @import("engine");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const platform = @import("platform");
const dom_mod = @import("dom");
const html_mod = @import("html");
const Context = @import("Context.zig");
const EventLoop = @import("event_loop.zig").EventLoop;

const instance_lifecycle = runtime.instance_lifecycle;
const TimerId = runtime.TimerId;
const update_the_rendering = dom_mod.update_the_rendering;
const Allocator = std.mem.Allocator;

/// An entry of a document's map of animation frame callbacks.
pub const AnimationFrameEntry = struct {
    handle: u32,
    /// OWNED: the engine handed it over with requestAnimationFrame. Released
    /// once the callback has run, once it has been cancelled, or at teardown.
    callback: runtime.JSValue,
    /// The realm of the requestAnimationFrame that registered the callback:
    /// each Window has its own map of animation frame callbacks, so the
    /// callback runs, and reports what it throws, in the window it came from.
    /// Not owned: the context manager keeps a realm until teardown, and a
    /// destroyed window's entries go with it (`windowDestroyed`).
    realm: runtime.Context,
    /// Window reuse must not move the old Document's callback map to its
    /// successor. Borrowed identity, checked by slab generation before use.
    target_document: ?*runtime.Instance = null,
    target_document_generation: u64 = 0,
    cancelled: bool = false,
    /// Removed from the callback map immediately before invocation. The local
    /// batch continues to own its callback until the invocation returns.
    consumed: bool = false,

    fn deinit(self: *AnimationFrameEntry) void {
        releaseValue(self.takeCallback());
    }

    fn takeCallback(self: *AnimationFrameEntry) runtime.JSValue {
        const callback = self.callback;
        self.callback = .undefined;
        self.consumed = true;
        return callback;
    }
};

/// A rendering turn captures documents, including ones with no callback yet.
/// These identities are borrowed; before each turn, resolve the navigable id
/// again and check both slab generations without dereferencing an old realm.
pub const FrameDocument = struct {
    navigable_id: u64,
    window: *runtime.Instance,
    window_generation: u64,
    document: *runtime.Instance,
    document_generation: u64,
    realm: runtime.Context,

    fn current(self: FrameDocument) bool {
        if (runtime.SlabAllocator.generationOf(self.window) != self.window_generation or
            runtime.SlabAllocator.generationOf(self.document) != self.document_generation) return false;
        if (instance_lifecycle.isCleanupStarted(self.window) or
            instance_lifecycle.isCleanupStarted(self.document)) return false;
        const navigables = dom_mod.browser_state.navigablesOf(self.realm) orelse return false;
        const navigable = navigables.byId(self.navigable_id) orelse return false;
        if (navigable.is_closed or navigable.orphaned) return false;
        if (navigable.active_window != @as(?*anyopaque, @ptrCast(self.window)) or
            navigable.active_document != @as(?*anyopaque, @ptrCast(self.document))) return false;
        return self.window.ctx == self.realm and self.realm.hasEngine();
    }
};

/// A document that asked for a rendering opportunity. `fresh` until a frame
/// visited it; after that it stays only while its owners still have work
/// for a frame (`ownersPending`).
const FrameRequest = struct {
    document: FrameDocument,
    fresh: bool = true,
    /// `Frames.frame_number` when it was last asked: a frame answers only the
    /// requests made before it began, so one made during a frame - after its
    /// document's step may have run - gets the next frame.
    asked_in: u64 = 0,
    /// Asked only for "dispatch pending Event Timing entries"
    /// (`requestEventTimingDispatch`, [ruling bindfix2-7]): until a request
    /// with other work for a frame joins it, the opportunity it gets runs
    /// that one step (`dispatchEventTimingOnly`) and is no rendering update
    /// coming (`wantsRenderingUpdate`).
    event_timing_only: bool = false,
};

/// One document's animation frame callback identifier.
const Identifier = struct {
    document: *runtime.Instance,
    generation: u64,
    last: u32 = 0,
};

/// A tab's frame clock and its documents' rendering state (the tab scope's
/// `frames` slot; `framesOf`).
pub const Frames = struct {
    allocator: Allocator,
    /// The refresh interval (ns) of the display the loop's navigables are on.
    interval_ns: i64 = update_the_rendering.default_refresh_interval_ns,
    /// The refresh grid's origin: the loop's creation (monotonic ns).
    origin_ns: i64,
    /// HTML 8.1.7.1: the window event loop's "last render opportunity time"
    /// (monotonic ns); 0 before the first.
    last_render_opportunity_ns: i64 = 0,
    /// The single timer driving the next rendering opportunity, if armed,
    /// and the refresh moment it was armed for.
    timer_id: ?TimerId = null,
    timer_due_ns: i64 = 0,
    /// How many rendering opportunities have begun.
    frame_number: u64 = 0,
    /// The last update the rendering's start on the loop's clock, and its
    /// cost when that cost paces the next opportunity (`pacesNext`: it
    /// overran its frame while the top-level document loads), else 0
    /// (GitHub #427, `schedule`).
    last_update_start_ns: i64 = 0,
    paced_cost_ns: i64 = 0,
    /// The queued rendering task, until it runs or is dropped: it names
    /// these frames through this record, which the frames' end detaches.
    rendering_task: ?*RenderingTask = null,
    /// Every document's map of animation frame callbacks, interleaved in
    /// registration order. An entry stays here until its document's turn
    /// snapshots its handles (HTML "run the animation frame callbacks" 1-2).
    pending: std.ArrayListUnmanaged(AnimationFrameEntry) = .empty,
    /// The documents that asked for a rendering opportunity
    /// (`requestFrame`). Borrowed identities: their navigables own them.
    requests: std.ArrayListUnmanaged(FrameRequest) = .empty,
    /// The batch currently being run, borrowed from `updateTheRendering`'s
    /// stack for the duration of the loop. cancelAnimationFrame has to be able
    /// to reach it: per HTML's "run the animation frame callbacks", cancelling
    /// from INSIDE a callback must still suppress a later callback in the SAME
    /// frame, and those entries are no longer in `pending`.
    running: []AnimationFrameEntry = &.{},
    /// Borrowed stack identity for the entire rendering turn, including gaps
    /// between document batches. Replaced state never inherits the identity.
    dispatch_token: ?*const u8 = null,
    /// Each target object's "animation frame callback identifier" (HTML
    /// 8.12): a Window's target is its associated Document, whose first
    /// requestAnimationFrame returns 1 (no-interference-timers.html). Keyed
    /// by borrowed document identity and slab generation; a document that
    /// is gone leaves at the next retirement. Handles are their own space,
    /// not the timer id space: cancelAnimationFrame(someTimeoutId) does
    /// nothing.
    identifiers: std.ArrayListUnmanaged(Identifier) = .empty,
    /// The identifier of a Window that has no document to key it by (a
    /// realm that ended, a navigable between documents).
    unkeyed_identifier: u32 = 0,
    /// The tab's animations (Web Animations): the global animation list,
    /// each document's default timeline, animation time and pending
    /// animation event queue. Step 11 runs them.
    animations: dom_mod.animations.Registry,
    /// The loop's clock - its Browser's (EventLoop.browser_clock) - which the
    /// refresh grid and the frame timer are read against: a virtual clock
    /// gives frames in virtual time. BORROWED, as the loop's.
    clock: platform.BrowserClock = .real,
    /// The Browser loop the frame timer is armed on - every tab's is the
    /// Browser's one loop. BORROWED; null once the loop ended
    /// (`loopEnded`), and for a test's clock with none.
    event_loop: ?*EventLoop = null,
    /// The tab whose clock this is: its documents are the ones a frame
    /// visits, its id names its display. BORROWED (the tab owns the clock);
    /// null for a test's clock, which visits every document of the loop.
    tab: ?*runtime.TabScope = null,

    pub fn init(allocator: Allocator, origin_ns: i64) Frames {
        return .{ .allocator = allocator, .origin_ns = origin_ns, .animations = dom_mod.animations.Registry.init(allocator) };
    }

    /// A loop's frames on `clock`, the grid's origin its now.
    pub fn initWithClock(allocator: Allocator, clock: platform.BrowserClock) Frames {
        var frames = init(allocator, @intCast(clock.monotonicNow().ns));
        frames.clock = clock;
        return frames;
    }

    /// The tab `tab`'s clock on `loop`, the loop's grid and clock: handed
    /// to the tab (its `frames` slot), which ends it with the tab, and
    /// listed on the loop, which tells it at its end. Null out of memory, or
    /// for a tab that closed.
    pub fn create(loop: *EventLoop, tab: *runtime.TabScope) ?*Frames {
        if (tab.closed) return null;
        loop.frame_clocks.ensureUnusedCapacity(loop.allocator, 1) catch return null;
        const frames = tab.allocator.create(Frames) catch return null;
        frames.* = init(tab.allocator, loop.frame_origin_ns);
        frames.clock = loop.browser_clock;
        frames.event_loop = loop;
        frames.tab = tab;
        if (!tab.put(.frames, Frames, frames)) return null;
        loop.frame_clocks.appendAssumeCapacity(frames);
        return frames;
    }

    /// The loop's clock now (ns).
    fn nowNs(self: *const Frames) i64 {
        return @intCast(self.clock.monotonicNow().ns);
    }

    /// The clock's end - its tab's close (the tab scope ends its slot), or a
    /// test's: its frame timer is cancelled and it leaves the loop's list,
    /// while the loop runs; what the page's end left - nothing, normally - is
    /// released, the animations' queued events with it while the loop (and
    /// so the agent) lives. A clock whose loop ended was emptied then
    /// (`loopEnded`): it touches nothing of the engine.
    pub fn deinit(self: *Frames) void {
        if (self.event_loop) |owner| {
            if (self.timer_id) |id| if (owner.timerInterface()) |timers| {
                _ = timers.clearTimeout(id);
            };
            for (owner.frame_clocks.items, 0..) |clock, i| {
                if (clock != self) continue;
                _ = owner.frame_clocks.swapRemove(i);
                break;
            }
            self.event_loop = null;
            self.animations.endPage();
        }
        self.timer_id = null;
        self.detachRenderingTask();
        for (self.running) |*entry| entry.cancelled = true;
        for (self.pending.items) |*entry| entry.deinit();
        self.pending.deinit(self.allocator);
        self.requests.deinit(self.allocator);
        self.identifiers.deinit(self.allocator);
        self.animations.deinit();
    }

    /// The loop ends (EventLoop.deinit, before its agent; its timers ended
    /// with its timer manager): what the page's end left - nothing,
    /// normally - is released now, while the engine lives, and the clock no
    /// longer names the loop. Its tab ends it later (`deinit`).
    pub fn loopEnded(self: *Frames) void {
        self.event_loop = null;
        self.timer_id = null;
        self.detachRenderingTask();
        for (self.running) |*entry| entry.cancelled = true;
        for (self.pending.items) |*entry| entry.deinit();
        self.pending.clearAndFree(self.allocator);
        self.requests.clearAndFree(self.allocator);
        self.identifiers.clearAndFree(self.allocator);
        self.animations.deinit();
        self.animations = dom_mod.animations.Registry.init(self.allocator);
    }

    /// The queued rendering task no longer names these frames: when the loop
    /// runs or drops it, it frees only itself.
    fn detachRenderingTask(self: *Frames) void {
        const task = self.rendering_task orelse return;
        task.frames = null;
        self.rendering_task = null;
    }

    /// The first refresh moment at or after `at_ns`.
    pub fn nextRefreshAtOrAfter(self: *const Frames, at_ns: i64) i64 {
        return update_the_rendering.nextRefreshAtOrAfter(self.origin_ns, self.interval_ns, at_ns);
    }

    /// The latest refresh moment at or before `at_ns`.
    pub fn latestRefreshAtOrBefore(self: *const Frames, at_ns: i64) i64 {
        return update_the_rendering.latestRefreshAtOrBefore(self.origin_ns, self.interval_ns, at_ns);
    }
};

/// computeDeadline's "nextRenderDeadline" (HTML 8.1.7.3 step 5.2.4): the
/// refresh moment the clock is armed for, when a frame is wanted - exact,
/// where the frame timer's own deadline is rounded up to the millisecond.
/// An opportunity armed only for Event Timing's dispatch is none: no
/// rendering update is coming for it ([ruling bindfix2-7]; the loop's
/// timers still wake it, `frameTimerFired`).
pub fn nextRenderDeadline(frames: *const Frames) ?i64 {
    if (frames.timer_id == null) return null;
    if (!wantsRenderingUpdate(frames)) return null;
    return frames.timer_due_ns;
}

/// Whether the next opportunity is a rendering update: a document has
/// animation frame callbacks, or asked for a frame for more than Event
/// Timing's dispatch (`FrameRequest.event_timing_only`).
fn wantsRenderingUpdate(frames: *const Frames) bool {
    if (frames.pending.items.len != 0) return true;
    for (frames.requests.items) |request| {
        if (!request.event_timing_only) return true;
    }
    return false;
}

/// The loop's next rendering opportunity: the earliest its tabs' clocks are
/// armed for (`nextRenderDeadline`), if any is.
pub fn nextRenderDeadlineOf(loop: *const EventLoop) ?i64 {
    var earliest: ?i64 = null;
    for (loop.frame_clocks.items) |frames| {
        const due = nextRenderDeadline(frames) orelse continue;
        earliest = if (earliest) |e| @min(e, due) else due;
    }
    return earliest;
}

/// The loop ends (EventLoop.deinit, after its timer manager, before its
/// agent): each tab's clock is told (`Frames.loopEnded`), and the list goes.
pub fn loopEnded(loop: *EventLoop) void {
    for (loop.frame_clocks.items) |frames| frames.loopEnded();
    loop.frame_clocks.deinit(loop.allocator);
    loop.frame_clocks = .empty;
}

/// The frame clock of `realm`'s tab (the tab scope's `frames` slot), made
/// on first use, on the realm's Browser loop. Null for a realm of no tab -
/// a worker's, one whose Window ended - or on no Browser loop.
fn framesOf(realm: runtime.Context) ?*Frames {
    const tab = runtime.TabScope.ofRealm(realm) orelse return null;
    if (tab.get(.frames, Frames)) |frames| return frames;
    const loop = EventLoop.of(realm) orelse return null;
    return Frames.create(loop, tab);
}

/// `realm`'s tab's frame clock if it has one; never makes one.
fn existingFramesOf(realm: runtime.Context) ?*Frames {
    const tab = runtime.TabScope.ofRealm(realm) orelse return null;
    return tab.get(.frames, Frames);
}

const Disposition = enum { ready, deferred, terminal };

// ============================================================================
// requestAnimationFrame / cancelAnimationFrame (HTML 8.12)
// ============================================================================

/// requestAnimationFrame(callback) - HTML "animation frames", step 2 onwards,
/// after the engine's conversion (`runtime.WindowOperations`). `callback` is
/// handed over.
pub fn requestAnimationFrame(realm: runtime.Context, callback: runtime.JSValue) u32 {
    const frames = framesOf(realm) orelse {
        releaseValue(callback);
        return 0;
    };
    return requestAnimationFrameIn(frames, realm, callback);
}

fn requestAnimationFrameIn(frames: *Frames, realm: runtime.Context, callback: runtime.JSValue) u32 {
    // 2. "Let target be this's target object": the Window's associated
    // Document (a cached page's Window has no navigable: untargeted, its map
    // waits for its document's restore).
    const target = targetDocument(realm);
    // 3. "Increment target's animation frame callback identifier by one,
    // and let handle be the result."
    const handle = nextIdentifier(frames, target);
    if (realmIsTerminal(realm)) {
        // A saved removed Window remains callable, but retaining an engine
        // callback here would root a realm no rendering turn can visit.
        releaseValue(callback);
        return handle;
    }
    frames.pending.append(frames.allocator, .{
        .handle = handle,
        .callback = callback,
        .realm = realm,
        .target_document = target,
        .target_document_generation = if (target) |document| runtime.SlabAllocator.generationOf(document) else 0,
    }) catch {
        releaseValue(callback);
        return 0;
    };
    schedule(frames);
    return handle;
}

/// The active document of `realm`'s Window's navigable: its target object.
/// Null for a realm that ended, or a Window no navigable shows.
fn targetDocument(realm: runtime.Context) ?*runtime.Instance {
    if (!realm.hasEngine()) return null;
    const window = Context.realmWindow(realm) orelse return null;
    const navigable = Context.realmNavigable(realm, window) orelse return null;
    const active = navigable.active_document orelse return null;
    return @ptrCast(@alignCast(active));
}

/// `target`'s animation frame callback identifier, incremented (HTML 8.12
/// requestAnimationFrame step 3).
fn nextIdentifier(frames: *Frames, target: ?*runtime.Instance) u32 {
    const document = target orelse {
        frames.unkeyed_identifier +%= 1;
        return frames.unkeyed_identifier;
    };
    const generation = runtime.SlabAllocator.generationOf(document);
    for (frames.identifiers.items) |*identifier| {
        if (identifier.document == document and identifier.generation == generation) {
            identifier.last +%= 1;
            return identifier.last;
        }
    }
    frames.identifiers.append(frames.allocator, .{ .document = document, .generation = generation, .last = 1 }) catch {
        frames.unkeyed_identifier +%= 1;
        return frames.unkeyed_identifier;
    };
    return 1;
}

/// cancelAnimationFrame(handle). An unknown handle must do nothing.
pub fn cancelAnimationFrame(realm: runtime.Context, handle: u32) void {
    const frames = framesOf(realm) orelse return;
    cancelAnimationFrameIn(frames, realm, handle);
}

fn cancelAnimationFrameIn(frames: *Frames, realm: runtime.Context, handle: u32) void {
    // Mark rather than remove: the batch may already be running, and removing
    // from under the loop in updateTheRendering would shift its indices.
    // The frame in progress first: a callback cancelling a sibling registered
    // for the same frame is the case `pending` alone cannot answer.
    //
    // A handle names a callback in THIS target's map only (each document
    // numbers its own from 1), so another window's callback with that
    // handle - or the previous document's of a reused Window - is not
    // cancelled. The map is the document's whatever world asked: an
    // isolated world's realm (engine section 4.2a) is its main realm's
    // Window, and cancelAnimationFrame from any world cancels the document's
    // callback of that id - Blink's FrameRequestCallbackCollection is the
    // document's ScriptedAnimationController's, one per document for every
    // world (third_party/blink/renderer/core/dom/
    // frame_request_callback_collection.cc, BSD-3 - reproduced, not copied).
    const target = targetDocument(realm);
    for (frames.running) |*entry| {
        if (!entry.consumed and entry.handle == handle and sameWindow(entry.realm, realm) and entry.target_document == target) {
            entry.cancelled = true;
            return;
        }
    }
    for (frames.pending.items) |*entry| {
        if (entry.handle == handle and sameWindow(entry.realm, realm) and entry.target_document == target) {
            entry.cancelled = true;
            return;
        }
    }
}

/// Whether two realms are one Window's: the same realm - the fast path, and
/// the only answer with no isolated world - or a Window's main realm and one
/// of its world realms, or two of its world realms (engine.mainRealmOf, which
/// asks nothing for a Browser that made no world).
fn sameWindow(a: runtime.Context, b: runtime.Context) bool {
    if (a == b) return true;
    return engine.mainRealmOf(a) == engine.mainRealmOf(b);
}

// ============================================================================
// Demand
// ============================================================================

/// dom.update_the_rendering's loop half, installed at process start
/// (Context.installHooks).
pub const loop_hooks: update_the_rendering.Loop = .{
    .request_frame = requestFrame,
    .request_event_timing_dispatch = requestEventTimingDispatch,
    .animation_registry = animationRegistryOf,
    .latest_refresh = latestRefreshOf,
    .rendering_expected = renderingExpectedOf,
    .clock = clockOf,
};

/// The clock of `realm`'s event loop - its Browser's, which the window
/// realm's HR-Time and the frame clock read (update_the_rendering's
/// Loop.clock): Long Animation Frames times its moments on it (GH #573).
fn clockOf(realm: runtime.Context) ?platform.BrowserClock {
    const loop = EventLoop.of(realm) orelse return null;
    return loop.browser_clock;
}

/// Whether `document`'s event loop has a frame armed or its rendering task
/// queued (update_the_rendering's Loop.rendering_expected): what the window
/// event loop's own task end tells Long Animation Frames (event_loop.zig
/// runTask, frameArmed). An opportunity armed only for Event Timing is not
/// counted (`nextRenderDeadline`), and queues no rendering task
/// (`frameTimerFired`).
fn renderingExpectedOf(document: *runtime.Instance) bool {
    const loop = EventLoop.of(document.ctx) orelse return false;
    return loop.renderingArmed();
}

/// The animations of `realm`'s event loop (update_the_rendering's Loop).
fn animationRegistryOf(realm: runtime.Context) ?*dom_mod.animations.Registry {
    const frames = framesOf(realm) orelse return null;
    return &frames.animations;
}

/// The latest refresh moment at or before now on `realm`'s loop's grid.
fn latestRefreshOf(realm: runtime.Context) ?i64 {
    const frames = framesOf(realm) orelse return null;
    return frames.latestRefreshAtOrBefore(frames.nowNs());
}

/// `document` has work for its event loop's next rendering opportunity.
/// The Document owns that work; this records only a borrowed identity, and
/// only for the active document of a live navigable.
pub fn requestFrame(document: *runtime.Instance) void {
    askForFrame(document, false);
}

/// `document`'s Window has Event Timing entries to dispatch
/// (update_the_rendering.requestEventTimingDispatch, [ruling bindfix2-7]):
/// a request that, while nothing else asks for a frame, gets an opportunity
/// running only that step (`dispatchEventTimingOnly`). A request the
/// document already has keeps its kind: a whole update dispatches the
/// entries too (its step after mark paint timing).
pub fn requestEventTimingDispatch(document: *runtime.Instance) void {
    askForFrame(document, true);
}

fn askForFrame(document: *runtime.Instance, event_timing_only: bool) void {
    // A document being torn down, or whose realm ended, has no next frame.
    if (instance_lifecycle.isCleanupStarted(document)) return;
    const realm = document.ctx;
    if (!realm.hasEngine()) return;
    const frames = framesOf(realm) orelse return;
    const window = Context.realmWindow(realm) orelse return;
    const navigable = Context.realmNavigable(realm, window) orelse return;
    if (navigable.active_document != @as(?*anyopaque, @ptrCast(document))) return;
    retireRequests(frames);
    for (frames.requests.items) |*request| {
        if (request.document.document == document) {
            request.fresh = true;
            request.asked_in = frames.frame_number;
            // Work for a whole update makes the request one.
            if (!event_timing_only) request.event_timing_only = false;
            schedule(frames);
            return;
        }
    }
    frames.requests.append(frames.allocator, .{ .asked_in = frames.frame_number, .event_timing_only = event_timing_only, .document = .{
        .navigable_id = navigable.id,
        .window = window,
        .window_generation = runtime.SlabAllocator.generationOf(window),
        .document = document,
        .document_generation = runtime.SlabAllocator.generationOf(document),
        .realm = realm,
    } }) catch return;
    schedule(frames);
}

/// Whether `document`'s owners still have work for a frame although nothing
/// asked again: autofocus candidates waiting (for a stylesheet, say), CSS
/// resources to select.
fn ownersPending(document: *runtime.Instance) bool {
    return dom_mod.document_autofocus.hasCandidates(document) or
        dom_mod.style.engine.resource_loading.hasPending(document);
}

fn retireRequests(frames: *Frames) void {
    var index: usize = 0;
    while (index < frames.requests.items.len) {
        if (!requestStands(frames.requests.items[index])) {
            _ = frames.requests.orderedRemove(index);
        } else index += 1;
    }
}

/// Whether `request` still asks for a frame: its document is current, and
/// it is fresh or its owners have work left (`ownersPending`). A spent
/// Event Timing request has nothing an owner keeps waiting: its entries
/// were dispatched (`dispatchEventTimingOnly`).
fn requestStands(request: FrameRequest) bool {
    if (!request.document.current()) return false;
    return request.fresh or (!request.event_timing_only and ownersPending(request.document.document));
}

/// Terminal owners cannot be invoked by any future rendering opportunity.
/// A live hidden/inactive/blocked document keeps its owners until a later turn.
/// A document that is gone takes its identifier with it.
fn retireAnimationFrameCallbacks(frames: *Frames) void {
    var at: usize = 0;
    while (at < frames.identifiers.items.len) {
        const identifier = frames.identifiers.items[at];
        if (runtime.SlabAllocator.generationOf(identifier.document) != identifier.generation) {
            _ = frames.identifiers.swapRemove(at);
        } else at += 1;
    }
    var index: usize = 0;
    while (index < frames.pending.items.len) {
        const entry = frames.pending.items[index];
        if (entry.cancelled or realmIsTerminal(entry.realm) or targetReplaced(entry)) {
            var removed = frames.pending.orderedRemove(index);
            removed.deinit();
        } else index += 1;
    }
}

/// Arm the clock for the next rendering opportunity, if anything may use
/// one (`waitsToArm`). Documents that cannot have one - kept by the
/// back/forward cache, or hidden - wait without a timer: their restore, or
/// their becoming visible, asks again. Out of memory the clock stays
/// unarmed and waits to arm: the loop counts that as pending work and the
/// next turn tries again (`clockWaitsToArm`, `deliverPassedOpportunities`).
fn schedule(frames: *Frames) void {
    retireRequests(frames);
    if (!waitsToArm(frames)) return;
    const loop = frames.event_loop orelse return;
    const timers = loop.timerInterface() orelse return;
    refreshIntervalFromPlatform(frames);
    const now = frames.nowNs();
    // The next refresh moment after the last rendering opportunity: at most
    // one opportunity per refresh - and, after an update that overran its
    // frame while the page loads, no sooner than 3 times its cost after its
    // start (`pacedFrom`).
    const due = frames.nextRefreshAtOrAfter(pacedFrom(@max(now, frames.last_render_opportunity_ns + 1), frames.last_update_start_ns, frames.paced_cost_ns));
    const wait_ns = due - now;
    const wait_ms: u64 = if (wait_ns <= 0) 0 else @intCast(std.math.divCeil(i64, wait_ns, std.time.ns_per_ms) catch |err| invariant.unexpected(err, @src()));
    const id = timers.setTimeout(wait_ms, frameTimerFired, frames);
    // 0 is the failure sentinel (out of memory): the clock waits to arm,
    // and the loop's next turn tries again (GitHub #574).
    if (id == 0) return;
    frames.timer_id = id;
    frames.timer_due_ns = due;
}

// ============================================================================
// A clock that could not arm (GitHub #574, [ruling clk574-1])
// ============================================================================
//
// Arming the clock allocates: the frame timer (`schedule`, and
// `frameTimerFired`'s re-arm of a timer that ran early), then the rendering
// task the fired timer queues (`queueRenderingTask`, and the loop's queue
// that takes it). Out of memory any of them fails, and the clock is left
// with work and nothing coming for it. Nothing else would ask again: an
// animation frame callback already in the map, or an observation waiting
// for a rendering update, waited for some unrelated request, the loop
// reported no pending work and went idle, and a page whose only work was a
// requestAnimationFrame loop stopped for good, even once memory was back.
//
// None of the three engines has this path, because none survives out of
// memory: each makes a frame request a flag on a long-lived source and
// aborts the process when an allocation fails. Blink sets
// needs_begin_main_frame_ (cc/scheduler/scheduler_state_machine.cc,
// SchedulerStateMachine::SetNeedsBeginMainFrame) and observes a
// BeginFrameSource whose viz DelayBasedTimeSource re-arms a member timer
// with a closure bound once, in its constructor
// (components/viz/common/frame_sinks/delay_based_time_source.cc,
// PostNextTickTask; Chromium 461c62b66d). Gecko's RefreshDriverTimer::
// AddRefreshDriver appends the driver (an infallible array) and starts the
// timer, which nsRefreshDriver::Tick keeps while it has reasons to tick
// (layout/base/nsRefreshDriver.cpp; firefox 2df59a304f13). WebKit's
// DisplayRefreshMonitor::requestRefreshCallback can fail (its display link
// does not start), and RenderingUpdateScheduler::scheduleRenderingUpdate then
// falls back to a timer of its own: the scheduler owns the retry
// (Source/WebCore/page/RenderingUpdateScheduler.cpp; WebKit 5b16a19d6f72).
//
// Crane fails an allocation and goes on, so arming that "cannot fail" would
// have to be built: an entry reserved in the shared timer manager, a slot
// in the loop's task queue no other task may take, and the same for the
// early timer's re-arm. Instead the loop owns the retry, as WebKit's
// scheduler does, with Gecko's rule that a clock with work keeps a tick
// coming: a clock that waits to arm (`waitsToArm` - the very condition
// `schedule` arms on, so the two cannot drift) is pending work
// (`clockWaitsToArm`, EventLoop.hasPendingWork), each turn arms it again
// (`deliverPassedOpportunities`), and a turn waits no longer than the
// clock's next refresh moment for it (`rearmWaitMs`): while memory stays
// out, one try per refresh interval - a vsync's cadence, never a spin. A
// hidden or back/forward-cached page's callbacks wait without a timer by
// design (`anyMayRender`): they are no pending work.

/// Whether `frames` has work for a frame that may render and nothing
/// coming for it: no timer, no rendering task queued (it asks again when it
/// has run), and no rendering turn in progress (a document turn may add
/// callbacks to a later document this frame, but nested loop pumping must
/// never start another rendering turn; the turn's end asks again). What
/// `schedule` arms on - and, unarmed, what waits to arm.
fn waitsToArm(frames: *const Frames) bool {
    if (frames.timer_id != null) return false;
    if (frames.rendering_task != null) return false;
    if (frames.dispatch_token != null) return false;
    const loop = frames.event_loop orelse return false;
    if (loop.timer_manager == null) return false;
    if (frames.pending.items.len == 0 and !anyRequestStands(frames)) return false;
    return anyMayRender(frames);
}

fn anyRequestStands(frames: *const Frames) bool {
    for (frames.requests.items) |request| {
        if (requestStands(request)) return true;
    }
    return false;
}

/// Whether one of `loop`'s frame clocks waits to arm (`waitsToArm`): it
/// failed to, out of memory, and the next turn tries again - pending work
/// (EventLoop.hasPendingWork), so the loop never idles while a callback
/// waits for a frame nothing would bring.
pub fn clockWaitsToArm(loop: *const EventLoop) bool {
    for (loop.frame_clocks.items) |frames| {
        if (waitsToArm(frames)) return true;
    }
    return false;
}

/// How long a turn that starts at `now_ns` may wait before it tries again
/// to arm a clock that waits to arm (`clockWaitsToArm`): until that clock's
/// next refresh moment, a millisecond at least - the moment its frame would
/// have come. Null when no clock waits.
pub fn rearmWaitMs(loop: *const EventLoop, now_ns: i64) ?u64 {
    var wait: ?u64 = null;
    for (loop.frame_clocks.items) |frames| {
        if (!waitsToArm(frames)) continue;
        const next = frames.nextRefreshAtOrAfter(now_ns + 1);
        const ms: u64 = @max(1, @as(u64, @intCast(std.math.divCeil(i64, next - now_ns, std.time.ns_per_ms) catch |err| invariant.unexpected(err, @src()))));
        wait = if (wait) |w| @min(w, ms) else ms;
    }
    return wait;
}

/// Whether a document with callbacks or a request may have a rendering
/// opportunity: not a page the back/forward cache keeps, and not hidden.
fn anyMayRender(frames: *const Frames) bool {
    for (frames.requests.items) |request| {
        if (!requestStands(request)) continue;
        if (realmMayRender(request.document.realm)) return true;
    }
    for (frames.pending.items) |entry| {
        if (realmMayRender(entry.realm)) return true;
    }
    return false;
}

fn realmMayRender(realm: runtime.Context) bool {
    if (!realm.hasEngine()) return false;
    const window = Context.realmWindow(realm) orelse return false;
    if (windowIsCached(realm, window)) return false;
    const navigable = Context.realmNavigable(realm, window) orelse return false;
    const document: *runtime.Instance = @ptrCast(@alignCast(navigable.active_document orelse return true));
    if (runtime.SlabAllocator.generationOf(document) == runtime.SlabAllocator.dead_generation) return false;
    return (interfaces.Document.get_visibilityState(document) catch return true) != ._hidden_;
}

// ============================================================================
// Pacing while the page loads (GitHub #427, [ruling walk2-3])
// ============================================================================
//
// HTML leaves a navigable's rendering opportunities to the user agent: they
// account for "hardware refresh rate constraints and user agent throttling
// for performance reasons", and a browser that "finds that a navigable is not
// able to sustain this rate ... might drop to a more sustainable 30 rendering
// opportunities per second" (8.1.7.3, "rendering opportunity"). While the
// top-level document loads, Gecko lowers its refresh driver's rate when other
// work waits: from the first contentful paint until readyState "complete",
// for at most page_load.deprioritization_period (5000 ms of the document's
// time), each tick waits a growing multiple of the vsync interval, at idle
// priority (layout/base/nsRefreshDriver.cpp, VsyncRefreshDriverTimer::
// NotifyVsyncOnMainThread with layout.lower_priority_refresh_driver_during_load,
// and nsPresContext::DidUseFrameRateMultiplier, 1 to 8; firefox 4a6d5e67e2d8,
// MPL: the idea only, no code). Chrome sends one BeginMainFrame per begin
// frame and one in flight (cc/scheduler/scheduler_state_machine.cc
// ShouldSendBeginMainFrame) and only raises a starved frame
// (main_thread_scheduler_impl.cc, kDefaultRenderingStarvationThreshold;
// Chromium 461c62b66d), and WebKit throttles for its throttling reasons only
// (Page::preferredRenderingUpdateFramesPerSecond: low power, thermal, outside
// the viewport, visually idle; WebKit 911184db4978): outside the load no
// browser paces by cost, and neither does Crane. Golden rule 2 mechanism by
// mechanism ([ruling walk2-3]): Firefox's shipping behaviour.
//
// Crane's form of it: an update the rendering that took at least one refresh
// interval, while the top-level document loads and is younger than 5000 ms,
// puts the next opportunity no sooner than 3 times its cost after its start,
// so its share of the loop stays at a third while updates overrun; an update
// shorter than a frame changes nothing (a cheap page keeps the grid). Why
// it matters: on nytimes.com full-document style updates of 430-480 ms ran
// back to back before DOMContentLoaded, each finding the next refresh moment
// already due and a trigger in its window (lane walk2's M5 census,
// wpt-results/lanes/walk2/m5-before-4134da95e;
// docs/lessons/debugging-a-full-walk-disappears-only-when-every-trigger-in-its-window-is-gone.md).

/// The multiple of a long update's cost the next opportunity waits from its
/// start.
pub const load_pacing_factor: i64 = 3;

/// How long into its document's life a load paces its frames (Gecko's
/// page_load.deprioritization_period), in the document's time (ms).
pub const load_pacing_period_ms: f64 = 5000;

/// Whether an update the rendering that took `cost_ns` paces the next
/// opportunity: it overran its frame (`interval_ns`) while the top-level
/// document loads (`loading`) inside the pacing period
/// (`document_time_ms`, the document's time at its end).
pub fn pacesNext(cost_ns: i64, interval_ns: i64, loading: bool, document_time_ms: f64) bool {
    return loading and cost_ns >= interval_ns and document_time_ms < load_pacing_period_ms;
}

/// The earliest moment for the next opportunity: `earliest` (the refresh
/// grid's bound), or 3 times the last update's paced cost after its start
/// (`start_ns`, `paced_cost_ns`: 0 when it paces nothing).
pub fn pacedFrom(earliest: i64, start_ns: i64, paced_cost_ns: i64) i64 {
    if (paced_cost_ns <= 0) return earliest;
    return @max(earliest, start_ns + load_pacing_factor * paced_cost_ns);
}

/// An update the rendering that began at `start_ns` ended: its cost, when
/// it paces the next opportunity (`pacesNext`), for `schedule`. The
/// top-level document among `documents` decides whether the page loads.
fn recordUpdate(frames: *Frames, start_ns: i64, documents: []const FrameDocument) void {
    const end = frames.nowNs();
    const cost = end - start_ns;
    frames.last_update_start_ns = start_ns;
    frames.paced_cost_ns = 0;
    if (cost < frames.interval_ns) return;
    for (documents) |document| {
        if (!document.current()) continue;
        if (html_mod.focus.topLevelDocumentOf(document.document) != document.document) continue;
        const loading = (interfaces.Document.get_readyState(document.document) catch return) != ._complete_;
        if (pacesNext(cost, frames.interval_ns, loading, relativeHighResolutionTime(document.realm, end))) frames.paced_cost_ns = cost;
        return;
    }
}

/// The refresh interval of the display the tab is on: the platform's
/// (`displayRefreshInterval`, given the tab's id - recipes step 7's
/// document-to-TabId mapping, the realm's tab; 0, every tab, for a test's
/// clock).
fn refreshIntervalFromPlatform(frames: *Frames) void {
    const seed = if (frames.pending.items.len != 0)
        frames.pending.items[0].realm
    else if (frames.requests.items.len != 0)
        frames.requests.items[0].document.realm
    else
        return;
    const browser = html_mod.platform_state.of(seed) orelse return;
    const interval = platform.displayRefreshInterval(browser, if (frames.tab) |tab| tab.id else 0);
    if (interval == 0 or interval > std.math.maxInt(i32)) return;
    frames.interval_ns = @intCast(interval);
}

/// HTML 8.1.7.3, the window event loop's in-parallel steps, at the first
/// task boundary past a refresh moment: each of the loop's frame clocks
/// whose refresh moment has passed has its rendering opportunity now -
/// its last render opportunity time set and its rendering task queued
/// (`frameTimerFired`) - rather than when its timer runs. The steps run "in
/// parallel", at the opportunity, whatever the loop is running: Chromium
/// posts BeginMainFrame from the compositor thread when the vsync arrives,
/// and the main thread's selector orders it by that post among the page's
/// tasks (base/task/sequence_manager/task_queue_selector.cc
/// SelectWorkQueueToService); Gecko's vsync observer posts the refresh tick
/// at the vsync (layout/base/nsRefreshDriver.cpp, VsyncRefreshDriverTimer).
/// The timer counts whole milliseconds (`schedule`) and runs in a turn's
/// timer step, up to a millisecond and some turns after the moment, by
/// which time the tasks queued after the moment had run ahead of the
/// frame: the place the drain marked for it (EventLoop.render_mark) lasts
/// one turn. So the loop calls this right after its drain, where that mark
/// stands. An idle loop still wakes for the timer, the frame clock's only
/// wake-up (lane timeline1: web-animations/timing-model/timelines/
/// document-timelines.html read a srcdoc iframe's timeline as 0 in 28 of 100
/// runs - the iframe's load ran ahead of a frame stamped before the
/// iframe's time origin, and the test's requestAnimationFrame after that
/// load ran in it).
///
/// A clock that waits to arm - it could not, out of memory - arms here
/// first, once a turn (GitHub #574, `waitsToArm`).
pub fn deliverPassedOpportunities(loop: *EventLoop) void {
    var index: usize = 0;
    while (index < loop.frame_clocks.items.len) : (index += 1) {
        const frames = loop.frame_clocks.items[index];
        if (frames.timer_id == null and waitsToArm(frames)) schedule(frames);
        const id = frames.timer_id orelse continue;
        if (frames.nowNs() < frames.timer_due_ns) continue;
        if (loop.timerInterface()) |timers| _ = timers.clearTimeout(id);
        frameTimerFired(frames);
    }
}

/// The clock's timer: a rendering opportunity.
fn frameTimerFired(data: ?*anyopaque) void {
    const frames: *Frames = @ptrCast(@alignCast(data orelse return));
    frames.timer_id = null;
    const now = frames.nowNs();
    // Never before the refresh moment it was armed for (the timer counts
    // whole milliseconds): a frame's instant is never after its now.
    if (now < frames.timer_due_ns) {
        const loop = frames.event_loop orelse return;
        const timers = loop.timerInterface() orelse return;
        const id = timers.setTimeout(1, frameTimerFired, frames);
        if (id != 0) frames.timer_id = id;
        return;
    }
    // The in-parallel steps 1-2: the last render opportunity time is the
    // latest refresh moment - the one the timer was armed for, or a later
    // one when the loop was busy past it.
    frames.last_render_opportunity_ns = frames.latestRefreshAtOrBefore(now);
    // Only Event Timing asked ([ruling bindfix2-7]): its one step runs here,
    // in the frame clock's own task, as Chrome reports such entries from the
    // main-thread task its broken swap promise posts
    // (update_the_rendering.requestEventTimingDispatch). No rendering task
    // is queued, so no rendering update is ever coming for it.
    retireRequests(frames);
    if (!wantsRenderingUpdate(frames)) {
        dispatchEventTimingOnly(frames);
        return;
    }
    // Step 3: "queue a global task on the rendering task source".
    queueRenderingTask(frames, frames.timer_due_ns);
}

/// The opportunity of a tab whose documents asked only for Event Timing's
/// dispatch ([ruling bindfix2-7]): for each of the tab's documents, in
/// update the rendering's order and with its eligibility (steps 2-3),
/// "dispatch pending Event Timing entries" (Event Timing 3.2) - and no other
/// step: no animation frame callbacks, no style update, no Resize Observer,
/// no Long Animation Frames record (none of its frames ends here). It runs
/// no script: the entries' observers hear of them in a task of their own.
fn dispatchEventTimingOnly(frames: *Frames) void {
    // Inside a rendering turn (nested loop pumping): the turn's end asks
    // again (`schedule`), the requests still fresh.
    if (frames.dispatch_token != null) return;
    if (frames.requests.items.len == 0) return;
    var documents = collectDocuments(frames.allocator, frames.tab, frames.requests.items[0].document.realm) catch {
        schedule(frames);
        return;
    };
    defer documents.deinit(frames.allocator);
    // The requests are answered: what the dispatch leaves pending - a down
    // waiting for its up - asks again when its up queues it.
    for (frames.requests.items) |*request| {
        if (request.event_timing_only) request.fresh = false;
    }
    var token: u8 = 0;
    frames.dispatch_token = &token;
    defer if (dispatchState(frames, &token)) |current| {
        current.dispatch_token = null;
        schedule(current);
    };
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.event_timing.dispatchPendingEntries(document.document);
    }
}

/// HTML 8.1.7.3, the in-parallel steps, step 3: the rendering task, queued
/// on the Browser loop at the refresh moment `due_ns` (EventLoop
/// .queueRenderingTask places it). Its document is null - a tab's clock
/// visits all its documents, each of which `updateTheRendering` filters - so
/// it is always runnable.
fn queueRenderingTask(frames: *Frames, due_ns: i64) void {
    if (frames.rendering_task != null) return;
    const loop = frames.event_loop orelse return;
    // The loop's allocator, not the tab's: the task may outlive the tab
    // (its close detaches it), never the loop, whose end drops it.
    const task = loop.allocator.create(RenderingTask) catch {
        // No memory for the task: the frame is missed, and the clock waits
        // to arm - the loop's next turn arms it for the next refresh moment
        // (`waitsToArm`, GitHub #574). So does the loop's queue refusing it
        // (its drop clears `rendering_task`).
        return;
    };
    task.* = .{ .frames = frames, .allocator = loop.allocator };
    frames.rendering_task = task;
    loop.queueRenderingTask(.{ .callback = RenderingTask.run, .context = task, .drop = RenderingTask.drop, .source = .rendering }, due_ns);
}

/// A queued rendering task: the frames it updates, until their end detaches
/// it (`Frames.detachRenderingTask`).
const RenderingTask = struct {
    frames: ?*Frames,
    allocator: Allocator,

    fn run(context: ?*anyopaque) void {
        const self: *RenderingTask = @ptrCast(@alignCast(context.?));
        const frames = self.frames;
        if (frames) |f| f.rendering_task = null;
        self.allocator.destroy(self);
        if (frames) |f| updateTheRendering(f);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *RenderingTask = @ptrCast(@alignCast(context.?));
        if (self.frames) |f| f.rendering_task = null;
        self.allocator.destroy(self);
    }
};

// ============================================================================
// Update the rendering
// ============================================================================

/// The rendering task's steps (HTML "update the rendering"). Capture document
/// eligibility globally, then snapshot handles separately when each selected
/// document's tree-ordered turn begins (step 14).
fn updateTheRendering(frames: *Frames) void {
    if (frames.dispatch_token != null) return;
    // Terminal/cancelled owners need no allocation to leave the map, even
    // when reserving the next document snapshot would fail.
    retireAnimationFrameCallbacks(frames);
    retireRequests(frames);
    const seed = if (frames.pending.items.len != 0)
        frames.pending.items[0].realm
    else if (frames.requests.items.len != 0)
        frames.requests.items[0].document.realm
    else
        return;

    // Steps 2-3: every fully active, renderable document of the loop, in
    // order - including documents with no callback and no request: an
    // earlier parent turn can add their first callback.
    var documents = collectDocuments(frames.allocator, frames.tab, seed) catch {
        schedule(frames);
        return;
    };
    defer documents.deinit(frames.allocator);

    // The rendering task is a global task given each navigable's active
    // window (HTML 8.1.7.3, the in-parallel steps, step 3), so its start is
    // "record task start time" for each document it renders (step 2.4) -
    // the start Long Animation Frames' step 20 takes as the update the
    // rendering start time. One task serves the tab's documents here. On the
    // loop's clock, the Browser's, as every Long Animation Frames moment
    // (GH #573: it was the process clock, while the window realm's HR-Time
    // reads the Browser's).
    const task_start = frames.nowNs();
    // The update's cost for the load's pacing, on the loop's clock (a
    // virtual clock gives an update no cost: `recordUpdate`).
    const update_start = task_start;
    for (documents.items) |document| {
        if (!document.current()) continue;
        dom_mod.frame_timing.recordTaskStartTime(document.document, task_start);
        // Its frame is in its update-the-rendering phase until step 21: a
        // promise resolved there opens no script entry point (Chrome's
        // single-shipper behaviour - dom.script_timing
        // recordTimingInfoForPromiseResolver).
        dom_mod.frame_timing.beginRenderingUpdate(document.document);
    }
    defer {
        for (documents.items) |document| {
            if (document.current()) dom_mod.frame_timing.endRenderingUpdate(document.document);
        }
    }

    // Step 1: frameTimestamp.
    var frame: update_the_rendering.Frame = .{ .timestamp_ns = frames.last_render_opportunity_ns };
    frames.frame_number += 1;
    const frame_number = frames.frame_number;

    var token: u8 = 0;
    frames.dispatch_token = &token;
    defer if (dispatchState(frames, &token)) |current| {
        current.running = &.{};
        current.dispatch_token = null;
        // Before the next opportunity is armed (`schedule`, below): whether
        // this update paces it (GitHub #427).
        recordUpdate(current, update_start, documents.items);
        // The requests this frame answered are spent; owners with work left
        // keep theirs (`ownersPending`).
        for (current.requests.items) |*request| {
            if (request.asked_in >= frame_number) continue;
            for (documents.items) |document| {
                if (document.document == request.document.document and document.document_generation == request.document.document_generation) request.fresh = false;
            }
        }
        retireAnimationFrameCallbacks(current);
        schedule(current);
    };

    // 6. Reveal.
    runOwnerStep(frames, &token, documents.items, .reveal, frame);
    // 7. Flush autofocus candidates, for top-level traversables' documents.
    // Every one is visited even when its autofocus handler will request the
    // first script callback. Revalidate after any script ran.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (!document.current()) continue;
        if (html_mod.focus.topLevelDocumentOf(document.document) != document.document) continue;
        html_mod.autofocus.flush(document.document);
    }
    // 8. The resize steps.
    runOwnerStep(frames, &token, documents.items, .resize, frame);
    // 9. The scroll steps (CSSOM View 13.2). Listeners run script: revalidate.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.scroll_events.runScrollSteps(document.document, frame);
    }
    // 10. Evaluate media queries and report changes (CSSOM View 4.2).
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.style.reportMediaQueryChanges(document.document);
    }
    // 11. Update animations and send events (Web Animations 4.4), passing
    // in frameTimestamp, for each document in turn: its timelines, pending
    // tasks and finished states, removed animations, a microtask
    // checkpoint, then its events. Script runs: revalidate after each.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (!document.current()) continue;
        dom_mod.animations.updateAnimationsAndSendEvents(document.document, frame);
        // SVG animation elements' timelines move in the same step (Blink
        // PageAnimator::ServiceScriptedAnimations ->
        // SVGDocumentExtensions::ServiceSmilOnAnimationFrame); their
        // TimeEvents are queued as tasks, so no script runs here.
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.smil.document_animations.serviceAnimations(document.document);
    }
    // 12. The fullscreen steps.
    runOwnerStep(frames, &token, documents.items, .fullscreen, frame);
    // 13. The canvas context lost steps (HTML 8.1.7.3 step 13). Listeners run
    // script: revalidate.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.canvas_2d.runContextLostSteps(document.document, frame);
    }

    // 14. Run the animation frame callbacks, passing in the relative high
    // resolution time given frameTimestamp and the document's relevant
    // global.
    var last_realm: ?runtime.Context = null;
    for (documents.items) |document| {
        const current = dispatchState(frames, &token) orelse break;
        // Removal cancels a turn; adding/removing a render blocker does not
        // recalculate the eligibility captured before JS began.
        if (!document.current()) continue;
        var batch = takeAnimationFrameBatch(current.allocator, current, document.realm) catch break;
        defer batch.deinit(current.allocator);
        current.running = batch.items;
        defer if (dispatchState(frames, &token)) |live| {
            live.running = &.{};
        };
        const timestamp = runtime.JSValue{ .number = relativeHighResolutionTime(document.realm, frame.timestamp_ns) };
        for (batch.items) |*entry| {
            defer entry.deinit();
            if (entry.cancelled or dispatchState(frames, &token) == null) continue;
            if (!document.current() or targetReplaced(entry.*)) continue;
            // HTML run-animation-callbacks step 3.2: remove the handle before
            // JS so cancellation of an already-invoked handle is a no-op.
            entry.consumed = true;
            // Only active documents' callbacks were collected.
            dom_mod.bfcache.assertNotCached(entry.realm);
            // Timed for a host's handler violation (Blink's
            // FrameRequestCallbackCollection probe::UserCallback
            // "requestAnimationFrame", recurring) - one load while none
            // listens.
            const monitor = dom_mod.performance_monitor.active(entry.realm);
            const started: ?i64 = if (monitor) |m| m.willCallback(true) else null;
            Context.invokeFrameRequestCallback(entry.realm, entry.callback, timestamp.number);
            if (monitor) |m| if (m.didCallback(true, started)) |duration| m.reportHandler(entry.realm, "requestAnimationFrame", true, duration);
            last_realm = entry.realm;
        }
    }
    if (dispatchState(frames, &token) != null) {
        if (last_realm) |realm| if (realm.hasEngine()) Context.performMicrotaskCheckpoint(realm);
    }

    // 15. Let unsafeStyleAndLayoutStartTime be the unsafe shared current time.
    frame.style_and_layout_start_ns = frames.nowNs();

    // 16. For each doc of docs: style and layout, the step's one owner
    // (dom.update_the_rendering.styleAndLayout runs its parts in order: the
    // used CSS resources, then the pending animations). Script can run:
    // revalidate after each.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (!document.current()) continue;
        update_the_rendering.styleAndLayout(document.document, frame);
    }
    // 17. The focus fixup. Retain focusedAreaOf's existing no-blur deviation;
    // never fix up in a selector.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (!document.current()) continue;
        if (dom_mod.focused_area.get(document.document) == null) continue;
        if (!dom_mod.document_activity.fullyActive(document.document, document.document_generation)) continue;
        _ = html_mod.focus.focusedAreaOf(document.document);
        // Still an element: the next mutation that may unfocus it asks for
        // the next fixup (dom.update_the_rendering's watch).
        if (!document.current()) continue;
        if (dom_mod.focused_area.get(document.document) != null) update_the_rendering.watchFocusedArea(document.document);
    }
    // 18. View transitions. 19. Intersection observations.
    runOwnerStep(frames, &token, documents.items, .view_transitions, frame);
    // 19: the lazy load intersection observer's part (HTML 2.5.7,
    // dom.lazy_load_observer, an owner outside the impls); it runs no
    // script - its callbacks are tasks.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (!document.current()) continue;
        dom_mod.lazy_load_observer.updateObservations(document.document);
    }
    runOwnerStep(frames, &token, documents.items, .intersection_observations, frame);
    // 20. Long Animation Frames "record rendering time" given step 15's
    // unsafeStyleAndLayoutStartTime.
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.frame_timing.recordRenderingTime(document.document, frame);
    }
    // 21. Paint Timing "mark paint timing".
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.frame_timing.markPaintTiming(document.document, frame);
    }
    // Event Timing 3.2, right after the step that calls mark paint timing:
    // for each fully active document, "dispatch pending Event Timing
    // entries" (dom.event_timing; a document whose Window has none pending
    // reads one list and makes no Performance).
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.event_timing.dispatchPendingEntries(document.document);
    }
    // 22. Update the rendering or user interface (the host's: Crane draws nothing).
    // 23. CSS Position 4 "process top layer removals".
    for (documents.items) |document| {
        if (dispatchState(frames, &token) == null) break;
        if (document.current()) dom_mod.top_layer.processTopLayerRemovals(document.document, frame);
    }
}

/// One owner-installed step, for each document still current, in order.
fn runOwnerStep(frames: *Frames, token: *const u8, documents: []const FrameDocument, step: update_the_rendering.Step, frame: update_the_rendering.Frame) void {
    if (!update_the_rendering.isInstalled(step)) return;
    for (documents) |document| {
        if (dispatchState(frames, token) == null) return;
        if (!document.current()) continue;
        update_the_rendering.run(step, document.document, frame);
    }
}

/// A token is borrowed from the turn's stack, and covers all document
/// turns. Re-read it after JS: teardown can end the page's state.
fn dispatchState(frames: *Frames, token: *const u8) ?*Frames {
    if (frames.dispatch_token != token) return null;
    return frames;
}

/// HR-Time's relative high resolution time given `moment` (monotonic ns)
/// and the global of `realm`, in milliseconds: the coarsened moment less the
/// time origin of the global's Performance - exactly how performance.now()
/// measures (the navigation's start once a navigation set it), so a frame's
/// timestamp is never after its callback's now.
fn relativeHighResolutionTime(realm: runtime.Context, moment: i64) f64 {
    const unsafe_ms = @as(f64, @floatFromInt(moment)) / std.time.ns_per_ms;
    return dom_mod.performance_timeline.relativeCoarseTime(realm, unsafe_ms) orelse 0;
}

/// Reserve storage before moving any callback owner. Snapshot only THIS
/// document's handles when its turn starts (HTML run-animation-callbacks 1–2).
/// Parent callbacks can therefore register callbacks for a later child turn.
///
/// The document's map holds every world's callbacks (`sameWindow`): an
/// isolated world's requestAnimationFrame registers in the same document map
/// as the page's, and runs in the same frame, in handle order, each in the
/// realm it came from - Blink's FrameRequestCallbackCollection is one per
/// document for every world (frame_request_callback_collection.cc, BSD-3 -
/// reproduced, not copied), as cancelAnimationFrame already reads it. The
/// batch was collected by `realm == document.realm` alone, so a world's
/// callback was never taken and never ran (lane tpf: Playwright's and
/// Puppeteer's utility worlds wait on requestAnimationFrame).
fn takeAnimationFrameBatch(
    allocator: Allocator,
    frames: *Frames,
    realm: runtime.Context,
) error{OutOfMemory}!std.ArrayListUnmanaged(AnimationFrameEntry) {
    var count: usize = 0;
    for (frames.pending.items) |entry| if (sameWindow(entry.realm, realm)) {
        count += 1;
    };
    var batch: std.ArrayListUnmanaged(AnimationFrameEntry) = .empty;
    errdefer batch.deinit(allocator);
    try batch.ensureTotalCapacity(allocator, count);
    var index: usize = 0;
    while (index < frames.pending.items.len) {
        if (sameWindow(frames.pending.items[index].realm, realm)) {
            batch.appendAssumeCapacity(frames.pending.orderedRemove(index));
        } else index += 1;
    }
    return batch;
}

/// HTML update-rendering steps 2–3 collect and filter all documents before JS.
/// The no-callback documents matter: an earlier parent turn can add their
/// first callback. Documents created during a callback wait until next frame.
/// A tab's clock visits its own tab's documents (`tab`; null: every one of
/// the loop's, a test's clock).
fn collectDocuments(
    allocator: Allocator,
    tab: ?*runtime.TabScope,
    seed: runtime.Context,
) error{OutOfMemory}!std.ArrayListUnmanaged(FrameDocument) {
    return collectDocumentsCounting(allocator, tab, seed, null);
}

/// What putting a rendering update's documents in step 2's order cost: the
/// nodes its comparisons read (tests; GitHub #119, where ordering 31 frames
/// on a news page took 46-61% of the Browser thread).
const OrderStats = struct {
    visits: usize = 0,
};

/// The sort's context: what it counts.
const OrderContext = struct {
    stats: ?*OrderStats,

    fn visit(self: OrderContext) void {
        if (self.stats) |stats| stats.visits += 1;
    }
};

/// A document being ordered, with its navigable: read once, when collected,
/// so no comparison looks it up among the Browser's navigables.
const OrderEntry = struct {
    document: FrameDocument,
    navigable: *const html_mod.window.BrowsingContext,
};

/// `collectDocuments`, counting what ordering them read into `stats`.
fn collectDocumentsCounting(
    allocator: Allocator,
    tab: ?*runtime.TabScope,
    seed: runtime.Context,
    stats: ?*OrderStats,
) error{OutOfMemory}!std.ArrayListUnmanaged(FrameDocument) {
    const navigables = dom_mod.browser_state.navigablesOf(seed) orelse return .empty;
    const contexts = navigables.contexts();
    var documents: std.ArrayListUnmanaged(FrameDocument) = .empty;
    errdefer documents.deinit(allocator);
    try documents.ensureTotalCapacity(allocator, contexts.len);
    var entries: std.ArrayListUnmanaged(OrderEntry) = .empty;
    defer entries.deinit(allocator);
    try entries.ensureTotalCapacity(allocator, contexts.len);
    const loop = seed.getOptionalEventLoop();
    for (contexts) |navigable| {
        if (navigable.is_closed or navigable.orphaned) continue;
        if (tab) |own| if (navigable.tab != own) continue;
        const window: *runtime.Instance = @ptrCast(@alignCast(navigable.active_window orelse continue));
        if (runtime.SlabAllocator.generationOf(window) == runtime.SlabAllocator.dead_generation) continue;
        if (instance_lifecycle.isCleanupStarted(window)) continue;
        const realm = window.ctx;
        const document_loop = realm.getOptionalEventLoop();
        if (loop) |expected| {
            const actual = document_loop orelse continue;
            if (actual.ptr != expected.ptr or actual.vtable != expected.vtable) continue;
        } else if (document_loop != null or realm.agent != seed.agent) continue;
        if (disposition(realm) != .ready) continue;
        const document: *runtime.Instance = @ptrCast(@alignCast(navigable.active_document orelse continue));
        entries.appendAssumeCapacity(.{ .navigable = navigable, .document = .{
            .navigable_id = navigable.id,
            .window = window,
            .window_generation = runtime.SlabAllocator.generationOf(window),
            .document = document,
            .document_generation = runtime.SlabAllocator.generationOf(document),
            .realm = realm,
        } });
    }
    // No script runs while sorting, so the live navigable tree and every
    // container's node tree are stable.
    std.mem.sort(OrderEntry, entries.items, OrderContext{ .stats = stats }, documentLessThan);
    for (entries.items) |entry| documents.appendAssumeCapacity(entry.document);
    return documents;
}

/// Step 2's order: a document after its container document, and siblings in
/// the shadow-including tree order of their navigable containers.
fn documentLessThan(order: OrderContext, a: OrderEntry, b: OrderEntry) bool {
    var left = a.navigable;
    var right = b.navigable;
    var left_depth: usize = 0;
    var right_depth: usize = 0;
    var left_root = left;
    while (left_root.parent) |parent| : (left_depth += 1) left_root = parent;
    var right_root = right;
    while (right_root.parent) |parent| : (right_depth += 1) right_root = parent;
    // HTML permits arbitrary order between unrelated top-level documents.
    if (left_root != right_root) return left_root.id < right_root.id;
    const original_left_depth = left_depth;
    const original_right_depth = right_depth;
    while (left_depth > right_depth) : (left_depth -= 1) left = left.parent.?;
    while (right_depth > left_depth) : (right_depth -= 1) right = right.parent.?;
    if (left == right) return original_left_depth < original_right_depth;
    while (left.parent != right.parent) {
        left = left.parent.?;
        right = right.parent.?;
    }
    const parent = left.parent orelse return left.id < right.id;
    const document: *runtime.Instance = @ptrCast(@alignCast(parent.active_document orelse return left.id < right.id));
    const left_container: *runtime.Instance = @ptrCast(@alignCast(left.container orelse return left.id < right.id));
    const right_container: *runtime.Instance = @ptrCast(@alignCast(right.container orelse return left.id < right.id));
    return shadowIncludingContainerOrder(order, document, left_container, right_container) orelse (left.id < right.id);
}

/// The deepest shadow-including ancestor chain `shadowIncludingContainerOrder`
/// compares on its stack; a deeper container takes the walk from the root.
const max_container_depth = 256;

/// Whether `a` comes before `b` in shadow-including tree order (DOM 4.2.2:
/// the shadow-including preorder, depth-first traversal, which visits a
/// host's shadow root before its children), both in `root`'s tree; null when
/// either is not. Compared where their shadow-including ancestor chains part,
/// as Blink's Node::compareDocumentPosition does (core/dom/node.cc: both
/// ancestor chains, then a scan of the siblings where they part): the cost
/// is the two depths and the siblings between them, not the document.
fn shadowIncludingContainerOrder(order: OrderContext, root: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance) ?bool {
    var a_chain: [max_container_depth]*runtime.Instance = undefined;
    var b_chain: [max_container_depth]*runtime.Instance = undefined;
    const a_ancestors = ancestorChain(order, a, &a_chain) orelse return walkContainerOrder(order, root, a, b);
    const b_ancestors = ancestorChain(order, b, &b_chain) orelse return walkContainerOrder(order, root, a, b);
    // Both chains end at their shadow-including root.
    if (a_ancestors[a_ancestors.len - 1] != root or b_ancestors[b_ancestors.len - 1] != root) return null;
    // From the root down, while the chains agree: then a_ancestors[i] (=
    // b_ancestors[j]) is the closest common ancestor.
    var i = a_ancestors.len - 1;
    var j = b_ancestors.len - 1;
    while (i > 0 and j > 0 and a_ancestors[i - 1] == b_ancestors[j - 1]) {
        i -= 1;
        j -= 1;
    }
    // An inclusive ancestor comes first (an iframe in an object's fallback
    // content after the object).
    if (i == 0) return true;
    if (j == 0) return false;
    // Where they part: the children of the common ancestor on each side, a
    // host's shadow root before its light children.
    const x = a_ancestors[i - 1];
    const y = b_ancestors[j - 1];
    if (isShadowRoot(x)) return true;
    if (isShadowRoot(y)) return false;
    return siblingPrecedes(order, x, y);
}

/// `node` and its shadow-including ancestors, nearest first, in `buffer`;
/// null when the chain is deeper than the buffer.
fn ancestorChain(order: OrderContext, node: *runtime.Instance, buffer: *[max_container_depth]*runtime.Instance) ?[]const *runtime.Instance {
    var len: usize = 0;
    var current: ?*runtime.Instance = node;
    while (current) |n| : (current = shadowIncludingParent(n)) {
        if (len == buffer.len) return null;
        order.visit();
        buffer[len] = n;
        len += 1;
    }
    return buffer[0..len];
}

/// DOM "shadow-including parent" as far as order needs it: a node's parent,
/// or a shadow root's host.
fn shadowIncludingParent(node: *runtime.Instance) ?*runtime.Instance {
    if (interfaces.Node.get_parentNode(node) catch null) |parent| return parent;
    if (isShadowRoot(node)) return interfaces.ShadowRoot.get_host(node) catch null;
    return null;
}

fn isShadowRoot(node: *runtime.Instance) bool {
    return std.mem.eql(u8, node.vtable.name, "ShadowRoot");
}

/// Whether sibling `x` comes before sibling `y`: both scanned forward one
/// step at a time, so the cost is the siblings between them (or after the
/// later one, whichever is fewer) - a body with thousands of children costs
/// what separates the two.
fn siblingPrecedes(order: OrderContext, x: *runtime.Instance, y: *runtime.Instance) bool {
    var from_x: ?*runtime.Instance = x;
    var from_y: ?*runtime.Instance = y;
    while (true) {
        order.visit();
        from_x = interfaces.Node.get_nextSibling(from_x.?) catch null;
        const after_x = from_x orelse return false;
        if (after_x == y) return true;
        order.visit();
        from_y = interfaces.Node.get_nextSibling(from_y.?) catch null;
        const after_y = from_y orelse return true;
        if (after_y == x) return false;
    }
}

/// The order of `a` and `b` found by walking `root`'s tree in shadow-including
/// tree order until one of them: for containers deeper than
/// `max_container_depth`. Pure IDL getters and the owning Element hook; no
/// JS getters or allocations.
fn walkContainerOrder(order: OrderContext, root: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance) ?bool {
    var node = root;
    while (true) {
        order.visit();
        if (node == a) return true;
        if (node == b) return false;
        if (dom_mod.shadow_hosts.rootForHost(node)) |shadow| {
            node = shadow;
            continue;
        }
        if (interfaces.Node.get_firstChild(node) catch null) |child| {
            node = child;
            continue;
        }
        while (true) {
            if (node == root) return null;
            if (interfaces.Node.get_nextSibling(node) catch null) |sibling| {
                node = sibling;
                break;
            }
            if (interfaces.Node.get_parentNode(node) catch null) |parent| {
                node = parent;
            } else if (isShadowRoot(node)) {
                const host = interfaces.ShadowRoot.get_host(node) catch return null;
                if (interfaces.Node.get_firstChild(host) catch null) |child| {
                    node = child;
                    break;
                }
                node = host;
            } else return null;
        }
    }
}

// ============================================================================
// Documents and windows
// ============================================================================

/// Whether `realm`'s Window belongs to a page the back/forward cache keeps:
/// asked of the realm's event loop first, where a cached page always has its
/// suspended task group: a realm on no Browser loop, or on one with none,
/// has no cached page (and its Window is not read).
fn windowIsCached(realm: runtime.Context, window: *runtime.Instance) bool {
    const loop = EventLoop.of(realm) orelse return false;
    if (loop.suspended.items.len == 0) return false;
    return dom_mod.bfcache.holds(window);
}

/// A removed/replaced Window has no active navigable; no future frame can
/// invoke its callback map. The realm itself may remain callable from script.
/// A live navigable with no document yet is temporary, and keeps callbacks.
/// So does a Window the back/forward cache keeps: its map of animation frame
/// callbacks is its document's, which may be shown again.
fn realmIsTerminal(realm: runtime.Context) bool {
    if (!realm.hasEngine()) return true;
    const window = Context.realmWindow(realm) orelse return true;
    if (instance_lifecycle.isCleanupStarted(window)) return true;
    const navigable = Context.realmNavigable(realm, window) orelse return !windowIsCached(realm, window);
    if (navigable.is_closed or navigable.orphaned) return true;
    if (navigable.active_document) |ptr| {
        const document: *runtime.Instance = @ptrCast(@alignCast(ptr));
        if (runtime.SlabAllocator.generationOf(document) == runtime.SlabAllocator.dead_generation) return true;
        if (instance_lifecycle.isCleanupStarted(document)) return true;
    }
    return false;
}

/// The rAF map belongs to the associated Document, not a reusable Window.
/// When the Window adopts its successor, retire the old document's owners.
fn targetReplaced(entry: AnimationFrameEntry) bool {
    const target = entry.target_document orelse return false;
    if (entry.target_document_generation == runtime.SlabAllocator.dead_generation) return true;
    if (runtime.SlabAllocator.generationOf(target) != entry.target_document_generation) return true;
    const window = Context.realmWindow(entry.realm) orelse return true;
    // A cached page's map stays its document's (`realmIsTerminal`).
    const navigable = Context.realmNavigable(entry.realm, window) orelse return !windowIsCached(entry.realm, window);
    // A temporarily unassigned active document is deferred. A different
    // document is a permanent replacement of this entry's target map.
    const active = navigable.active_document orelse return false;
    return active != @as(*anyopaque, @ptrCast(target));
}

/// HTML update-rendering steps 2–3: eligibility is a document decision made
/// before any callback, distinct from permanent destruction of its target.
fn disposition(realm: runtime.Context) Disposition {
    if (realmIsTerminal(realm)) return .terminal;
    const window = Context.realmWindow(realm) orelse return .terminal;
    const navigable = Context.realmNavigable(realm, window) orelse return .terminal;
    const document: *runtime.Instance = @ptrCast(@alignCast(navigable.active_document orelse return .deferred));
    if (!dom_mod.document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return .deferred;
    if ((interfaces.Document.get_visibilityState(document) catch return .deferred) == ._hidden_) return .deferred;
    if (dom_mod.document_rendering.isBlocked(document)) return .deferred;
    return .ready;
}

// ============================================================================
// The window and page lifecycle (Context's window operations and hooks)
// ============================================================================

/// A frame's document is being destroyed, and with it its window's map of
/// animation frame callbacks and its requests.
pub fn windowDestroyed(realm: runtime.Context) void {
    const frames = existingFramesOf(realm) orelse return;
    // The batch in progress sees its own entries through `running`; one of
    // this window's is skipped rather than removed from under the loop.
    for (frames.running) |*entry| {
        if (entry.realm == realm) entry.cancelled = true;
    }
    var index: usize = 0;
    while (index < frames.pending.items.len) {
        if (frames.pending.items[index].realm == realm) {
            var removed = frames.pending.orderedRemove(index);
            removed.deinit();
        } else index += 1;
    }
    index = 0;
    while (index < frames.requests.items.len) {
        if (frames.requests.items[index].document.realm == realm) {
            _ = frames.requests.orderedRemove(index);
        } else index += 1;
    }
    // Its documents' queued animation events go undispatched, and its
    // animations stop keeping themselves alive.
    frames.animations.windowDestroyed(realm);
}

/// HTML "reactivate" step 2's share: `realm`'s window's animation frame
/// callbacks and its document's pending native work (autofocus candidates)
/// get a rendering opportunity again (lesson: restoring a document must
/// restore native rendering work).
pub fn windowResumed(realm: runtime.Context) void {
    const frames = framesOf(realm) orelse return;
    if (Context.realmWindow(realm)) |window| if (Context.realmNavigable(realm, window)) |navigable| {
        if (navigable.getActiveDocument()) |document| {
            const instance: *runtime.Instance = @ptrCast(@alignCast(document));
            // Its animations, pending top-layer removals, scroll events, and
            // lost 2D contexts wait for its document's next frame.
            if (ownersPending(instance) or
                dom_mod.animations.registry.needsFrames(instance) or
                dom_mod.top_layer.hasPendingRemovals(instance) or
                dom_mod.scroll_events.hasPending(instance) or
                dom_mod.canvas_2d.hasPendingContextLost(instance)) requestFrame(instance);
            // A running SVG timeline asks for its next frame again.
            dom_mod.smil.document_animations.requestFrameIfNeeded(instance);
        }
    };
    schedule(frames);
}

/// The page ends (Context.deinit, before its realm ends) - its tab's: the
/// tab's frame timer is cancelled and every callback still in its maps is
/// released, never run. Another tab's frames are its own. A turn in progress
/// only has its entries cancelled: it releases each one exactly once when it
/// reaches it.
pub fn endPage(realm: runtime.Context) void {
    const frames = existingFramesOf(realm) orelse return;
    if (frames.timer_id) |id| {
        if (frames.event_loop) |loop| if (loop.timerInterface()) |timers| {
            _ = timers.clearTimeout(id);
        };
        frames.timer_id = null;
    }
    for (frames.running) |*entry| entry.cancelled = true;
    for (frames.pending.items) |*entry| entry.deinit();
    frames.pending.clearAndFree(frames.allocator);
    frames.requests.clearAndFree(frames.allocator);
    frames.identifiers.clearAndFree(frames.allocator);
    // The queued animation events are released, never dispatched.
    frames.animations.endPage();
    // A turn in progress keeps its token, and finds its state emptied.
}

// ============================================================================
// Helpers
// ============================================================================

/// Give back a value the engine handed over (OWNED).
fn releaseValue(value: runtime.JSValue) void {
    engine.releaseValue(.{ .value = value });
}

// ============================================================================
// Tests
// ============================================================================

test "an update paces the next opportunity only when it overran its frame while the page loads, inside the period (GitHub #427)" {
    const interval = update_the_rendering.default_refresh_interval_ns;
    // Shorter than a frame: nothing, loading or not.
    try std.testing.expect(!pacesNext(interval - 1, interval, true, 100));
    // One interval, and three: while the page loads.
    try std.testing.expect(pacesNext(interval, interval, true, 100));
    try std.testing.expect(pacesNext(3 * interval, interval, true, 4999));
    // After the load completed, or past the period (Gecko's 5000 ms).
    try std.testing.expect(!pacesNext(3 * interval, interval, false, 100));
    try std.testing.expect(!pacesNext(3 * interval, interval, true, load_pacing_period_ms));
}

test "a paced update puts the next opportunity 3 times its cost after its start, never before the grid's bound (GitHub #427)" {
    const interval = update_the_rendering.default_refresh_interval_ns;
    // Nothing paced: the grid's bound.
    try std.testing.expectEqual(@as(i64, 1000), pacedFrom(1000, 0, 0));
    // An update of one interval from 0: 3 intervals on.
    try std.testing.expectEqual(3 * interval, pacedFrom(interval + 1, 0, interval));
    // Of three intervals: nine on.
    try std.testing.expectEqual(9 * interval, pacedFrom(3 * interval + 1, 0, 3 * interval));
    // The grid's bound when it is later.
    try std.testing.expectEqual(20 * interval, pacedFrom(20 * interval, 0, interval));
}

test "per-document frame batches include parent additions but defer their own additions" {
    const allocator = std.testing.allocator;
    var parent = try runtime.ContextData.init(allocator, .{});
    defer parent.deinit();
    var child = try runtime.ContextData.init(allocator, .{});
    defer child.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    try frames.pending.appendSlice(allocator, &.{
        .{ .handle = 1, .callback = .{ .number = 1 }, .realm = &child },
        .{ .handle = 2, .callback = .{ .number = 2 }, .realm = &parent },
    });
    var parent_batch = try takeAnimationFrameBatch(allocator, &frames, &parent);
    defer parent_batch.deinit(allocator);
    try std.testing.expectEqual(@as(u32, 2), parent_batch.items[0].handle);
    try frames.pending.append(allocator, .{ .handle = 3, .callback = .{ .number = 3 }, .realm = &child });
    var child_batch = try takeAnimationFrameBatch(allocator, &frames, &child);
    defer child_batch.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 2), child_batch.items.len);
    try std.testing.expectEqual(@as(u32, 1), child_batch.items[0].handle);
    try std.testing.expectEqual(@as(u32, 3), child_batch.items[1].handle);
    try frames.pending.append(allocator, .{ .handle = 4, .callback = .{ .number = 4 }, .realm = &child });
    try std.testing.expectEqual(@as(usize, 1), frames.pending.items.len);
    try std.testing.expectEqual(@as(u32, 4), frames.pending.items[0].handle);
    // Three distinct owners moved once; the new child owner remains pending.
    try std.testing.expectEqual(@as(f64, 6), parent_batch.items[0].callback.number + child_batch.items[0].callback.number + child_batch.items[1].callback.number);
}

test "per-document frame reserve failure leaves every owner and handle pending" {
    const allocator = std.testing.allocator;
    var realm = try runtime.ContextData.init(allocator, .{});
    defer realm.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    try frames.pending.append(allocator, .{ .handle = 7, .callback = .{ .number = 17 }, .realm = &realm });
    var failing = std.testing.FailingAllocator.init(allocator, .{ .fail_index = 0 });
    try std.testing.expectError(error.OutOfMemory, takeAnimationFrameBatch(failing.allocator(), &frames, &realm));
    try std.testing.expectEqual(@as(usize, 1), frames.pending.items.len);
    try std.testing.expectEqual(@as(u32, 7), frames.pending.items[0].handle);
    try std.testing.expectEqual(@as(f64, 17), frames.pending.items[0].callback.number);
    var batch = try takeAnimationFrameBatch(allocator, &frames, &realm);
    defer batch.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 0), frames.pending.items.len);
    try std.testing.expectEqual(@as(usize, 1), batch.items.len);
}

test "terminal frame requests advance handles without retaining owners" {
    const allocator = std.testing.allocator;
    var realm = try runtime.ContextData.init(allocator, .{});
    defer realm.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    defer frames.identifiers.deinit(allocator);
    try std.testing.expectEqual(Disposition.terminal, disposition(&realm));
    try std.testing.expectEqual(@as(u32, 1), requestAnimationFrameIn(&frames, &realm, .undefined));
    try std.testing.expectEqual(@as(u32, 2), requestAnimationFrameIn(&frames, &realm, .undefined));
    try std.testing.expectEqual(@as(usize, 0), frames.pending.items.len);
    try std.testing.expect(frames.timer_id == null);
    // An entry accepted before its realm ended is retired as well.
    try frames.pending.append(allocator, .{ .handle = 3, .callback = .undefined, .realm = &realm });
    retireAnimationFrameCallbacks(&frames);
    try std.testing.expectEqual(@as(usize, 0), frames.pending.items.len);
}

test "an opportunity armed only for Event Timing is no rendering deadline; work for a whole update makes it one" {
    const allocator = std.testing.allocator;
    var frames = Frames.init(allocator, 0);
    defer frames.requests.deinit(allocator);
    // Identities only: nothing here dereferences them.
    var window: runtime.Instance = undefined;
    var document: runtime.Instance = undefined;
    var realm: runtime.ContextData = undefined;
    const identity: FrameDocument = .{ .navigable_id = 1, .window = &window, .window_generation = 1, .document = &document, .document_generation = 1, .realm = &realm };
    // As if armed (no timer exists: the frames have no loop).
    frames.timer_id = 7;
    frames.timer_due_ns = 100;
    defer frames.timer_id = null;
    try frames.requests.append(allocator, .{ .document = identity, .event_timing_only = true });
    try std.testing.expect(nextRenderDeadline(&frames) == null);
    try std.testing.expect(!wantsRenderingUpdate(&frames));
    try frames.requests.append(allocator, .{ .document = identity });
    try std.testing.expectEqual(@as(?i64, 100), nextRenderDeadline(&frames));
    try std.testing.expect(wantsRenderingUpdate(&frames));
}

test "animation frame callback owner is released exactly once after transfer" {
    const allocator = std.testing.allocator;
    var realm = try runtime.ContextData.init(allocator, .{});
    defer realm.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    try frames.pending.append(allocator, .{ .handle = 7, .callback = .{ .number = 17 }, .realm = &realm });
    var batch = try takeAnimationFrameBatch(allocator, &frames, &realm);
    defer batch.deinit(allocator);
    const Counter = struct {
        fn release(count: *usize, value: runtime.JSValue) void {
            if (value == .number) {
                std.debug.assert(value.number == 17);
                count.* += 1;
            }
        }
    };
    var released: usize = 0;
    Counter.release(&released, batch.items[0].takeCallback());
    Counter.release(&released, batch.items[0].takeCallback());
    try std.testing.expectEqual(@as(usize, 1), released);
    try std.testing.expect(batch.items[0].consumed);
    try std.testing.expect(batch.items[0].callback == .undefined);
    try std.testing.expectEqual(@as(usize, 0), frames.pending.items.len);
}

test "frame cancellation reaches pending and running maps without canceling a consumed handle" {
    const allocator = std.testing.allocator;
    var realm = try runtime.ContextData.init(allocator, .{});
    defer realm.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    var running = [_]AnimationFrameEntry{
        .{ .handle = 1, .callback = .undefined, .realm = &realm, .consumed = true },
        .{ .handle = 2, .callback = .undefined, .realm = &realm },
    };
    frames.running = &running;
    try frames.pending.append(allocator, .{ .handle = 3, .callback = .undefined, .realm = &realm });
    cancelAnimationFrameIn(&frames, &realm, 1);
    try std.testing.expect(!running[0].cancelled);
    cancelAnimationFrameIn(&frames, &realm, 2);
    try std.testing.expect(running[1].cancelled);
    cancelAnimationFrameIn(&frames, &realm, 3);
    retireAnimationFrameCallbacks(&frames);
    try std.testing.expectEqual(@as(usize, 0), frames.pending.items.len);
}

test "callable removed Window is terminal but a live navigable awaiting its document is deferred" {
    const allocator = std.testing.allocator;
    var dummy_engine: u32 = 0;
    // The realm's Browser, whose list its navigable is on.
    var scope = runtime.BrowserScope.init(allocator);
    defer scope.deinit();
    var realm = try runtime.ContextData.init(allocator, .{ .engine_ctx = &dummy_engine });
    defer realm.deinit();
    realm.browser_scope = &scope;
    // No engine operation reaches the fake context. These objects are only
    // read as runtime identities, and no slab-generation check is needed.
    var window: runtime.Instance = undefined;
    const record = try runtime.Realm.init(allocator, .{ .global_object = &window });
    defer record.deinit();
    realm.setRealm(record);
    defer realm.clearRealm();
    const navigable = try html_mod.window.BrowsingContext.init(allocator, try scope.table(.navigables, html_mod.Navigables));
    defer navigable.deinit();
    navigable.active_window = &window;
    try std.testing.expectEqual(Disposition.deferred, disposition(&realm));
    navigable.is_closed = true;
    try std.testing.expectEqual(Disposition.terminal, disposition(&realm));
    navigable.is_closed = false;
    navigable.orphaned = true;
    try std.testing.expectEqual(Disposition.terminal, disposition(&realm));
    navigable.orphaned = false;
    navigable.active_window = null;
    try std.testing.expectEqual(Disposition.terminal, disposition(&realm));
    try std.testing.expect(realm.hasEngine());
}

test "frame document collection reserve failure leaves callback owners untouched" {
    const allocator = std.testing.allocator;
    var scope = runtime.BrowserScope.init(allocator);
    defer scope.deinit();
    var realm = try runtime.ContextData.init(allocator, .{});
    defer realm.deinit();
    realm.browser_scope = &scope;
    const navigable = try html_mod.window.BrowsingContext.init(allocator, try scope.table(.navigables, html_mod.Navigables));
    defer navigable.deinit();
    var frames = Frames.init(allocator, 0);
    defer frames.pending.deinit(allocator);
    try frames.pending.append(allocator, .{ .handle = 7, .callback = .{ .number = 17 }, .realm = &realm });
    var failing = std.testing.FailingAllocator.init(allocator, .{ .fail_index = 0 });
    try std.testing.expectError(error.OutOfMemory, collectDocuments(failing.allocator(), null, &realm));
    try std.testing.expectEqual(@as(usize, 1), frames.pending.items.len);
    try std.testing.expectEqual(@as(f64, 17), frames.pending.items[0].callback.number);
    try std.testing.expectEqual(@as(u32, 7), frames.pending.items[0].handle);
}

test "whole frame dispatch token survives empty document batches and detects replaced state" {
    var frames = Frames.init(std.testing.allocator, 0);
    var token: u8 = 0;
    frames.dispatch_token = &token;
    try std.testing.expect(frames.running.len == 0);
    try std.testing.expect(dispatchState(&frames, &token) != null);
    frames.dispatch_token = null;
    try std.testing.expect(dispatchState(&frames, &token) == null);
}

test "frame document identities reject replacement and slab reuse of the same address" {
    // This test needs a fresh per-thread slab, independent of earlier files'
    // Browser/V8 startup. No engine operation reaches the fake engine pointer.
    const Worker = struct {
        fn run(failure: *?anyerror) void {
            body() catch |err| {
                failure.* = err;
            };
        }
        fn body() !void {
            const allocator = std.testing.allocator;
            var scope = runtime.BrowserScope.init(allocator);
            defer scope.deinit();
            var dummy_engine: u32 = 0;
            var realm = try runtime.ContextData.init(allocator, .{ .engine_ctx = &dummy_engine });
            defer realm.deinit();
            realm.browser_scope = &scope;
            const vtable: runtime.VTable = .{ .name = "Window", .deinit = null, .methods_ptr = &dummy_engine };
            const slab = &scope.slab;
            const window = try slab.alloc(&vtable);
            defer slab.free(window);
            window.ctx = &realm;
            const original = try slab.alloc(&vtable);
            var original_alive = true;
            defer if (original_alive) slab.free(original);
            original.ctx = &realm;
            const replacement = try slab.alloc(&vtable);
            defer slab.free(replacement);
            replacement.ctx = &realm;
            const record = try runtime.Realm.init(allocator, .{ .global_object = window });
            defer record.deinit();
            realm.setRealm(record);
            defer realm.clearRealm();
            const navigable = try html_mod.window.BrowsingContext.init(allocator, try scope.table(.navigables, html_mod.Navigables));
            defer navigable.deinit();
            navigable.active_window = window;
            navigable.active_document = original;
            const document: FrameDocument = .{
                .navigable_id = navigable.id,
                .window = window,
                .window_generation = runtime.SlabAllocator.generationOf(window),
                .document = original,
                .document_generation = runtime.SlabAllocator.generationOf(original),
                .realm = &realm,
            };
            const callback: AnimationFrameEntry = .{
                .handle = 1,
                .callback = .undefined,
                .realm = &realm,
                .target_document = original,
                .target_document_generation = document.document_generation,
            };
            try std.testing.expect(document.current());
            try std.testing.expect(!targetReplaced(callback));
            navigable.active_document = replacement;
            try std.testing.expect(!document.current());
            try std.testing.expect(targetReplaced(callback));
            navigable.active_document = original;
            slab.free(original);
            original_alive = false;
            const reused = try slab.alloc(&vtable);
            defer slab.free(reused);
            reused.ctx = &realm;
            try std.testing.expect(reused == original);
            try std.testing.expect(!document.current());
            try std.testing.expect(targetReplaced(callback));
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Worker.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

/// For the autofocus tests: the condition a rendering opportunity meets once
/// it has run the queued work - no request left and no frame armed. A test
/// waits for it through the event loop (Browser.spinEventLoopUntil), never for
/// a fixed wall-clock budget: a 50 ms budget failed on a loaded host
/// (lane tmpl1, 2026-11-20). The cap is a failure guard only.
const RenderedGoal = struct {
    frames: *Frames,

    const cap_ms: u64 = 10_000;

    fn met(context: *anyopaque) bool {
        const self: *RenderedGoal = @ptrCast(@alignCast(context));
        return self.frames.requests.items.len == 0 and self.frames.timer_id == null;
    }

    fn waitFor(browser: *@import("Browser.zig").Browser, frames: *Frames) !void {
        var goal: RenderedGoal = .{ .frames = frames };
        const outcome = try browser.spinEventLoopUntil(.{ .context = &goal, .met = met }, cap_ms);
        try std.testing.expectEqual(@import("Browser.zig").Browser.SpinOutcome.met, outcome);
    }
};

test "native autofocus rendering retires replaced and destroyed documents and exhausted queues" {
    const Exercise = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            self.exercise() catch |err| {
                self.failure = err;
            };
        }
        fn exercise(_: *@This()) !void {
            const browser = try @import("Browser.zig").Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate("about:blank", .window);
            const context = browser.current_context.?;
            const frames = framesOf(context.realm.?) orelse return error.NoFrameClock;
            // The candidate goes in after the load: a load is a navigation,
            // which turns the event loop until it settles (lane loadpath1), and
            // a rendering opportunity in those turns - one 16 ms frame on a
            // loaded host - flushes a parser-inserted candidate first (the
            // test went FLAKY under three concurrent builds). Script inserts
            // it with no turn between.
            try context.loadHTML("<!doctype html><body>", .{ .base_url = "about:blank" });
            try context.runScript("document.body.innerHTML = '<input autofocus>'");
            const old_document = context.document_instance.?;
            try std.testing.expect(frames.requests.items.len == 1);
            const request = frames.requests.items[0];
            // Replacement changes the navigable's active Document while the
            // old identity can still exist. A rendering request must not move
            // to the replacement along with its reusable Window.
            try context.loadHTML("<!doctype html><body>replacement", .{ .base_url = "about:blank" });
            try std.testing.expect(context.document_instance.? != old_document);
            try std.testing.expect(!request.document.current());
            retireRequests(frames);
            // The old document's request is gone: none is left that names it.
            // The replacement may hold one of its own - HTML "update the
            // rendering" step 6 reveals each document at its first rendering
            // opportunity, which it asks for once it has completely finished
            // loading (Document's has_been_revealed) - and the load's turns
            // reach that point on some runs and not on others: the load waits
            // only for "interactive" (Context.loadByNavigating). A count of 0
            // failed whenever they did (lane tmpl1, 2026-11-20: 3 runs in 150
            // on a loaded host, this check 74 ms into the test).
            for (frames.requests.items) |remaining| {
                try std.testing.expect(remaining.document.document != old_document);
                try std.testing.expect(remaining.document.document == context.document_instance.?);
                try std.testing.expect(remaining.document.current());
            }

            try context.runScript("document.body.innerHTML = '<input autofocus>'");
            try std.testing.expect(frames.requests.items.len == 1);
            windowDestroyed(context.document_instance.?.ctx);
            try std.testing.expectEqual(@as(usize, 0), frames.requests.items.len);
            // Register its live document again and process the last candidate.
            requestFrame(context.document_instance.?);
            try std.testing.expect(frames.requests.items.len == 1);
            html_mod.autofocus.flush(context.document_instance.?);
            try RenderedGoal.waitFor(browser, frames);
            try std.testing.expectEqual(@as(usize, 0), frames.requests.items.len);
            try std.testing.expect(frames.timer_id == null);
        }
    };
    var exercise: Exercise = .{};
    const thread = try std.Thread.spawn(.{}, Exercise.run, .{&exercise});
    thread.join();
    if (exercise.failure) |err| return err;
}

test "ordering a rendering update's documents reads their frames' containers' ancestors, not their document" {
    // GitHub #119: news pages with 31-52 frames spent 18-61% of the Browser
    // thread putting their documents in step 2's order, each comparison of
    // two sibling frames walking their parent document from its root.
    const Exercise = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            self.exercise() catch |err| {
                self.failure = err;
            };
        }
        fn exercise(_: *@This()) !void {
            const browser = try @import("Browser.zig").Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate("about:blank", .window);
            const context = browser.current_context.?;
            try context.loadHTML("<!doctype html><body>", .{ .base_url = "about:blank" });
            // 10,000 elements (500 chains 20 deep), then 30 frames after
            // them: each keeps its initial about:blank document.
            try context.runScript(
                \\for (let i = 0; i < 500; i++) { let parent = document.body; for (let j = 0; j < 20; j++) parent = parent.appendChild(document.createElement('div')); }
                \\for (let i = 0; i < 30; i++) document.body.appendChild(document.createElement('iframe'));
            );
            var stats: OrderStats = .{};
            var documents = try collectDocumentsCounting(std.testing.allocator, null, context.realm.?, &stats);
            defer documents.deinit(std.testing.allocator);
            try std.testing.expectEqual(@as(usize, 31), documents.items.len);
            // The container document first, then its frames in their
            // containers' tree order: the order they were inserted in, so
            // their navigables' ids rise.
            try std.testing.expect(documents.items[0].document == context.document_instance.?);
            for (documents.items[1 .. documents.items.len - 1], documents.items[2..]) |earlier, later| {
                try std.testing.expect(earlier.navigable_id < later.navigable_id);
            }
            // The whole sort reads fewer nodes than one walk of the document.
            if (stats.visits >= 10_000) std.debug.print("ordering 31 documents read {d} nodes\n", .{stats.visits});
            try std.testing.expect(stats.visits < 10_000);
        }
    };
    var exercise: Exercise = .{};
    const thread = try std.Thread.spawn(.{}, Exercise.run, .{&exercise});
    thread.join();
    if (exercise.failure) |err| return err;
}

test "a container inside a container comes after it: an object's frame after the object's document" {
    // HTML 8.1.7.3 step 2: two documents with the same container document
    // in the shadow-including tree order of their containers - here one
    // container is the other's ancestor (an iframe in an object's fallback
    // content), and tree order puts the ancestor first.
    const Exercise = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            self.exercise() catch |err| {
                self.failure = err;
            };
        }
        fn exercise(_: *@This()) !void {
            const browser = try @import("Browser.zig").Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate("about:blank", .window);
            const context = browser.current_context.?;
            try context.loadHTML("<!doctype html><body>", .{ .base_url = "about:blank" });
            // The inner frame's navigable is made at the object's insertion,
            // the object's when its about:blank data is fetched: after the
            // following frame's, so ids alone would put it last.
            try context.runScript(
                \\const object = document.createElement('object');
                \\object.data = 'about:blank';
                \\object.appendChild(document.createElement('iframe'));
                \\document.body.appendChild(object);
                \\document.body.appendChild(document.createElement('iframe'));
            );
            var documents = try collectDocuments(std.testing.allocator, null, context.realm.?);
            defer documents.deinit(std.testing.allocator);
            var turns: usize = 0;
            while (documents.items.len != 4 and turns < 200) : (turns += 1) {
                _ = try browser.runEventLoopBlocking(10);
                documents.deinit(std.testing.allocator);
                documents = .empty;
                documents = try collectDocuments(std.testing.allocator, null, context.realm.?);
            }
            try std.testing.expectEqual(@as(usize, 4), documents.items.len);
            const navigables = dom_mod.browser_state.navigablesOf(context.realm.?).?;
            var names: [4][]const u8 = undefined;
            for (documents.items, &names) |document, *name| {
                const navigable = navigables.byId(document.navigable_id).?;
                const container: *runtime.Instance = @ptrCast(@alignCast(navigable.container orelse {
                    name.* = "top";
                    continue;
                }));
                name.* = (dom_mod.element_data.of(container) orelse return error.NoElementData).localName();
            }
            try std.testing.expectEqualStrings("top", names[0]);
            try std.testing.expectEqualStrings("object", names[1]);
            try std.testing.expectEqualStrings("iframe", names[2]);
            try std.testing.expectEqualStrings("iframe", names[3]);
            // The object's frame (inserted first) before the following one.
            try std.testing.expect(documents.items[2].navigable_id < documents.items[3].navigable_id);
        }
    };
    var exercise: Exercise = .{};
    const thread = try std.Thread.spawn(.{}, Exercise.run, .{&exercise});
    thread.join();
    if (exercise.failure) |err| return err;
}

test "reactivation restores pending native autofocus rendering without an idle timer" {
    const Exercise = struct {
        failure: ?anyerror = null,
        fn run(self: *@This()) void {
            self.exercise() catch |err| {
                self.failure = err;
            };
        }
        fn exercise(_: *@This()) !void {
            const browser = try @import("Browser.zig").Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate("about:blank", .window);
            const context = browser.current_context.?;
            const frames = framesOf(context.realm.?) orelse return error.NoFrameClock;
            // Inserted after the load, as in the test above: a rendering
            // opportunity during the load's turns would flush it first.
            try context.loadHTML("<!doctype html><body>", .{ .base_url = "about:blank" });
            try context.runScript("document.body.innerHTML = '<input autofocus>'");
            const document = context.document_instance.?;
            const realm = document.ctx;
            const window = Context.realmWindow(realm).?;
            const navigable = Context.realmNavigable(realm, window).?;
            const saved = navigable.active_document;
            defer navigable.active_document = saved;
            // A cached Document is retained but not the active document of
            // its navigable. Keep its native owner while simulating that gap.
            navigable.active_document = null;
            _ = try browser.runEventLoopBlocking(50);
            try std.testing.expectEqual(@as(usize, 0), frames.requests.items.len);
            try std.testing.expect(frames.timer_id == null);

            navigable.active_document = saved;
            windowResumed(realm);
            try std.testing.expectEqual(@as(usize, 1), frames.requests.items.len);
            try std.testing.expect(frames.timer_id != null);
            html_mod.autofocus.flush(document);
            try RenderedGoal.waitFor(browser, frames);
            windowResumed(realm);
            try std.testing.expectEqual(@as(usize, 0), frames.requests.items.len);
            try std.testing.expect(frames.timer_id == null);
        }
    };
    var exercise: Exercise = .{};
    const thread = try std.Thread.spawn(.{}, Exercise.run, .{&exercise});
    thread.join();
    if (exercise.failure) |err| return err;
}
