//! The V8 adapter's node wrappers (the wrapper redesign,
//! tmp/redesign/wrapper-redesign-design.md sections 3.3, 3.5, 4.1-4.5, 4.9
//! and 7's P2 and P4).
//!
//! A node's one wrapper per agent lives in the node itself: its
//! engine.NodeWrapperSlot (8 bytes of its NodeBase, reached only through
//! runtime.lifetime.slotOf) holds a `v8::TracedReference<v8::Object>` - Blink's
//! `ScriptWrappable::wrapper_` (a TraceWrapperV8Reference). The wrapper has no
//! internal field: it points at a NodeAnchor on its agent's C++ heap through
//! `v8::Object::Wrap` (v8_wrapper.cpp, "Node wrappers on the agent's C++
//! heap"), which holds the slot. The slot's ADDRESS is still the handle every
//! borrower of the node's wrapper gets (`wrapperOf`), read as P2's in-place
//! Global was. A node wrapper never enters the WrapperCache.
//!
//! - **Wrap** (`adopt`, from WrapperCache.set): the count first
//!   (runtime.lifetime.wrapperAcquired), then the anchor, the Wrap, the slot
//!   and the anchor registry (design 4.2). The binding's `box` holds the
//!   wrapper strongly until `arm` disposes it - or, while the node has a
//!   pending-activity keep, a root on its anchor holds it from `arm` on.
//! - **Unwrap**: `Object::Unwrap` under the node anchors' tag, the anchor's
//!   slot, the node (runtime.lifetime.targetOfSlot), its instance
//!   (`instanceOfSlot`; design 4.3).
//! - **Collection**: V8's marker keeps a reachable wrapper's anchor, whose
//!   Trace keeps its slot. In the atomic pause the anchor registry's weak
//!   processing hands each dead anchor's slot here (`collected`): the slot
//!   written empty (raw: V8 frees the TracedNode in the same pause), the
//!   release recorded - no V8 call, no count change, no free. A
//!   young-generation collection that drops an unmodified wrapper does the
//!   same from its roots handler (v8_wrapper.cpp NodeWrapperRootsHandler).
//!   After the collection, at the agent's safe point (v8_wrapper.cpp
//!   `runQueuedFinalizers`, never inside the collector: lane v8up's
//!   finalizer queue, which the releases join where the collection records
//!   them, as every other finalizer joins it in V8's first pass -
//!   `noteNodeWrappersCollected`), `drainCallback` releases
//!   the recorded references - unless a walk holds the agent's teardowns
//!   (engine.deferTeardowns), whose last resume drains instead. A release
//!   only counts: a tree it leaves with no hold is queued by the counts
//!   (dom.refcount_teardown) - A COLLECTION NEVER FREES A NODE.
//! - **A realm's end** frees no node (refcount step 7b, lane rc7b): the
//!   releases its collected wrappers still owe run (`releaseRealm`, before
//!   the realm's teardown judges its trees), and the counts decide the rest.
//!   A node a live wrapper still reaches - script of another realm may hold
//!   it - keeps its tree until that wrapper goes, as Blink keeps a node past
//!   its frame (LocalWindowProxy::DisposeContext leaves node wrappers alone).
//!   Step 7a's net - a realm's detached trees freed at its end whatever their
//!   counts, and an ended realm's trees when their last wrapper went - is
//!   gone: the realm's end lets go of the references the realm itself held
//!   (its Window's, its documents' tasks, its watchers), so a tree only its
//!   own work held is the counts' to free like any other.
//! - **A wrap between the collection and the drain** makes a new wrapper with
//!   its own reference; the drain releases the collected one's only (refcount
//!   design 2.1, "wrapped again between the passes").
//! - **Keeps** (engine.keepPlatformObjectAlive on a node: pending activity, a
//!   window's document): the agent's keep table, counted. While a keep
//!   remains the wrapper's anchor is a traced root (a cppgc::Persistent: its
//!   own slot only, design 7 P4); in a detached realm the wrapper is kept by
//!   an edge from the realm's global object instead (as WrapperCache.detach
//!   does for its entries).
//! - **The node's teardown under a live wrapper** (engine.
//!   platformObjectDestroyed: a forced realm end's coordinated teardown frees
//!   a tree whatever the counts say): the anchor lets go of the slot - the
//!   wrapper reaches no node from here - and the slot is Reset, the wrapper's
//!   reference released.
//! - **The walk** (the redesign's P5, design 4.4): a reachable wrapper's
//!   anchor, in the collection's atomic pause, traces its own slot and then
//!   asks the host which wrappers its node keeps (runtime.lifetime.traceTree,
//!   dom.wrapper_tracing: its host-including tree's and its node document's)
//!   - `traceAnchor`, v8_wrapper.cpp NodeAnchor::Trace. The anchors'
//!   registry walks the kept nodes' trees the same way (`traceKeeps`). Since
//!   P7 the walk alone keeps trees: node tracing's JS edges are gone, and a
//!   wrapper no binding code changed is droppable in a scavenge (P8).
//! - **The agent's end** (engine.releaseNodeWrappers, which the host calls
//!   before its last drain and its sweeps, and destroyAgent): every live
//!   wrapper the same way, so the host's drain frees the trees only wrappers
//!   held and its sweeps meet no node an anchor points at (design 4.9; lane
//!   wr2's dated note there). The registry itself ends with the isolate
//!   (v8_wrapper.cpp v8_Isolate_Dispose).

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const ffi = @import("ffi.zig");
const tombstones = @import("webidl").utils.tombstones;
const address_map = @import("infra").address_map;

const log = std.log.scoped(.node_wrappers);

/// -Dv8-wrapper-trace-check: the walk's oracle runs in every major collection's
/// weak processing (`checkWalk`).
const wrapper_trace_check = @import("adapter_options").wrapper_trace_check;

/// engine.NodeWrapperSlot on V8: one `v8::TracedReference<v8::Object>`, whose
/// one word this is.
pub const NodeWrapperSlot = extern struct {
    /// The TracedReference's slot pointer (V8's `internal::Address*`, a
    /// TracedNode): null for a node with no wrapper in this agent. Written by
    /// V8 (v8_NodeWrapper_Attach, v8_NodeWrapper_End), and by `collected`
    /// alone in Zig - raw, in a collection's atomic pause, for a TracedNode V8
    /// frees itself there.
    handle: ?*anyopaque = null,

    pub const empty: NodeWrapperSlot = .{};

    pub fn isEmpty(self: *const NodeWrapperSlot) bool {
        return self.handle == null;
    }
};

/// The slot's wrapper as the `Global<Object>*` every borrower holds - the
/// slot's own address, read as a Global is (v8_wrapper.cpp: a TracedReference
/// and a Global are both one IndirectHandleBase word, and a borrower only
/// reads it) - BORROWED, or null for an empty slot. Valid while the node
/// lives and the slot is not emptied: take a reference of your own (a Local,
/// a clone) before anything that can collect. Never disposed, armed or
/// tagged.
pub fn wrapperOf(slot: *NodeWrapperSlot) ?*ffi.Object {
    if (slot.isEmpty()) return null;
    return @ptrCast(slot);
}

/// The counted object (a NodeBase) behind `instance`, without a reference;
/// null for an instance that is not a node, or whose NodeBase is gone.
fn targetOf(instance: *runtime.Instance) ?*anyopaque {
    if (instance.vtable.counted == null) return null;
    const node = @import("dom").instance_bridge.getNodeBase(@ptrCast(instance)) orelse return null;
    return node;
}

/// The instance whose counted object `target` is.
fn instanceOfTarget(target: *anyopaque) ?*runtime.Instance {
    const raw = @import("dom").instance_bridge.getInstance(@ptrCast(@alignCast(target))) orelse return null;
    return @ptrCast(@alignCast(raw));
}

/// The instance of the node whose wrapper slot `slot` is - a node wrapper's
/// unwrap after its anchor (design 4.3; the binding's node receivers,
/// v8_FunctionCallbackInfo_ThisNodeSlot).
pub fn instanceOfSlot(slot: *anyopaque) ?*runtime.Instance {
    return instanceOfTarget(runtime.lifetime.targetOfSlot(@ptrCast(@alignCast(slot))));
}

/// `instanceOfSlot` for v8_wrapper.cpp's generic unwraps (IsolateData::
/// node_wrapper_instance).
fn instanceOfSlotC(slot: ?*anyopaque) callconv(.c) ?*anyopaque {
    return instanceOfSlot(slot orelse return null);
}

/// `instance`'s node slot, or null when it is no node (or its NodeBase went).
pub fn slotOfInstance(instance: *runtime.Instance) ?*NodeWrapperSlot {
    return runtime.lifetime.slotOf(targetOf(instance) orelse return null);
}

/// Whether `instance`, a node, has a wrapper now (engine.hasWrapper).
pub fn hasWrapper(instance: *runtime.Instance) bool {
    const slot = slotOfInstance(instance) orelse return false;
    return !slot.isEmpty();
}

/// `instance`'s node wrapper, BORROWED (`wrapperOf`), or null.
pub fn wrapperOfInstance(instance: *runtime.Instance) ?*ffi.Object {
    return wrapperOf(slotOfInstance(instance) orelse return null);
}

/// The isolate of `instance`'s realm's agent - or, for a realm made with
/// none (a test's own ContextData), the isolate current on this thread,
/// whose registry its wraps used - or null.
fn isolateOfInstance(instance: *runtime.Instance) ?*ffi.Isolate {
    const agent = instance.ctx.agent orelse return ffi.v8_Isolate_GetCurrent();
    return @ptrCast(@alignCast(agent));
}

/// A collected wrapper's reference, waiting for the drain: its counted
/// object, and the instance with the slab generation it had at the
/// collection - a forced teardown can free the node in between, and is then
/// recognised the way the wrapper cache's `releaseCounted` recognises one.
/// (runtime.lifetime.DeadWrapper: the record the owner of the counts is
/// handed at the end of a full collection's marking, `markedCallback`.)
const Released = runtime.lifetime.DeadWrapper;

/// The capacity `Registry.released` keeps after a drain empties it: P2 kept
/// its high-water mark (24 B times the most wrappers one collection found)
/// for the agent's life (design 7 P4, "From P2's measurements").
const released_floor = 64;

/// A node's pending-activity keeps (engine.keepPlatformObjectAlive), counted.
const Keep = struct {
    /// The instance's slab generation when the keep was taken: an entry left
    /// by a freed node at a reissued address is not the newcomer's.
    generation: u64,
    count: u32 = 0,
    /// The traced root holding the wrapper's anchor (v8_NodeWrapper_Root),
    /// OWNED, or null - no wrapper, or one kept by its detached realm.
    root: ?*anyopaque = null,
    /// Kept by an edge from its detached realm's global object instead, until
    /// the last keep ends (`release` withdraws it).
    retained: bool = false,
};

/// One agent's node wrappers: the releases waiting for the drain, the keep
/// table, the count of live wrappers. OWNED by the isolate's record
/// (v8_wrapper.cpp IsolateData::node_wrappers), made on its first node wrap
/// or keep - with its anchors' registry on the agent's C++ heap; used on the
/// agent's thread only.
pub const Registry = struct {
    isolate: *ffi.Isolate,
    /// The agent's allocator (its Browser's heap allocator).
    allocator: std.mem.Allocator,
    /// Wrappers whose anchor holds their slot now.
    live: usize = 0,
    released: std.ArrayListUnmanaged(Released) = .empty,
    /// Inside a full collection's atomic pause, from its marking (the
    /// anchors' registry's Trace, `traceKeeps`) to the end of its weak
    /// processing (`markedCallback`): how long `released` was when marking
    /// reached the registry. The entries from there on are the wrappers
    /// THIS collection's marking found dead; the ones before it were
    /// recorded by an earlier young collection (or an earlier full one)
    /// and wait for a drain. Null outside that window.
    marking_from: ?usize = null,
    keeps: address_map.AddressHashMapUnmanaged(*runtime.Instance, Keep) = .empty,
    /// Bounds `keeps`' tombstones: every keep ends with a removal.
    keeps_guard: tombstones.TombstoneGuard = .{},
    /// The agent's teardown holds (engine.deferTeardowns), BORROWED from its
    /// record until the agent's end; null for an isolate createAgent did not
    /// make.
    holds: ?*const @import("wrapper_cache.zig").TeardownHolds = null,
    /// The agent will run no more script (engine.releaseNodeWrappers): no
    /// node is wrapped from here on.
    ended: bool = false,
    /// Releases a collection could not record (no memory): references kept,
    /// so those trees are freed only at the agent's end. Diagnostics.
    lost_releases: u64 = 0,
    /// How many of `released`, from its start, a callback's safe point
    /// judged OLD (`releaseFresh`): made before the outermost callback on
    /// the stack, they wait for the drain and are not looked at again -
    /// every later callback began later still. A drain empties the list and
    /// resets it; anything else that reorders the list resets it to 0 (look
    /// again).
    judged_old: usize = 0,
    /// A fresh release is on the stack (`releaseFresh`): a binding's return
    /// beneath it releases nothing.
    releasing_fresh: bool = false,
    /// Releases run at a callback's safe point, cumulative (diagnostics,
    /// tests).
    fresh_released: u64 = 0,
    /// The walk's per-collection set of tree roots already walked
    /// (engine.traceVisitOnce): filled in a collection's atomic pause, emptied
    /// at the end of its marking (`markedCallback`), its capacity kept.
    visited: std.AutoHashMapUnmanaged(usize, void) = .empty,
    /// The key `visited` answered last - in front of its hash: every
    /// detached node of a document asks for that document's tree in turn
    /// (design R4c). Zero when `visited` is empty.
    last_visited: usize = 0,
    /// -Dv8-wrapper-trace-check: the slots the walk named in this collection.
    traced: std.AutoHashMapUnmanaged(usize, void) = .empty,
    /// No walk was installed for a trace this collection (a test's override
    /// removed it): the oracle has nothing to check then.
    walk_absent: bool = false,
    /// Anchors and keeps whose walk ran, cumulative (diagnostics, tests).
    walks: u64 = 0,
    /// Holder anchors whose holder's nodes were traced, cumulative
    /// (diagnostics, tests; the redesign's P6).
    holder_traces: u64 = 0,
    /// The oracle's findings, cumulative (-Dv8-wrapper-trace-check).
    trace_check_failures: u64 = 0,
    /// Debug: a walk is running (inside the collector): no wrap may start.
    in_walk: bool = false,
    /// The agent's isolated worlds (protocol_worlds.AgentWorlds), BORROWED
    /// from its record from its first world realm until its end: the walk
    /// keeps every world's wrapper of a node it names (`traceNodeWrapper`).
    /// Null - the walk asks nothing more - while the agent has no world.
    worlds: ?*const @import("protocol_worlds.zig").AgentWorlds = null,

    /// Release what the collections recorded - unless a walk holds the
    /// agent's teardowns: its last resume drains (`drainOf`).
    pub fn drain(self: *Registry) void {
        if (self.ended) return;
        if (self.holds) |holds| if (holds.count != 0) return;
        // One at a time, the next taken afresh: a release can run what wraps
        // and collects, whose weak processing appends here.
        while (self.released.pop()) |released| releaseOne(released);
        self.judged_old = 0;
        self.shrinkReleased();
        // Every recorded reference is released: what a collection's end of
        // marking predicted dead has been queued by now, or lived.
        @import("external_memory.zig").releasesDone(self.isolate);
    }

    /// THE SAFE POINT INSIDE A CALLBACK for the recorded releases (lane
    /// mem1): a binding returned into the script of the innermost callback
    /// invocation, which began at `innermost` on the agent's callback clock
    /// (the outermost on the stack at `outermost`). A release whose node
    /// was made inside that invocation - its slab generation, recorded by
    /// the collection, at or above the invocation's entry
    /// (DeferredTeardown.freshSerialOf) - runs here: the frames below the
    /// invocation were suspended before the node existed, so none holds it,
    /// the argument by which the invocation's fresh finalizers run here too
    /// (finalizer_safe_point.zig). A release only counts: the tree it
    /// leaves with no hold is QUEUED (dom.refcount_teardown.settle) and
    /// freed by the queue's rules - inside a callback, only a tree made
    /// inside it (DeferredTeardown.runFreshTrees). One made inside an outer
    /// invocation waits for script to be back there (its stamp in
    /// `waiting`); anything older waits for the drain (`judged_old`).
    ///
    /// Before this, every recorded release waited for depth zero, and a
    /// garbage tree whose nodes script had wrapped stayed whole for the
    /// rest of the callback: 3,000 delete-joins in one timer callback
    /// peaked at 1.9x the same joins spread over callbacks
    /// (tests/html/perf1_garbage_weight_test).
    ///
    /// Not here, and not done (the queue owes the look again): a
    /// collection's marking window is open (`marking_from`: its end of
    /// marking reads the list from that index), a walk holds the agent's
    /// teardowns (its last resume drains), or a fresh release is already on
    /// the stack. Nothing at all once the registry has ended. The caller
    /// has checked the engine's own rules (no finalizer running, no
    /// exception pending: v8_Isolate_RunFreshFinalizers answered done).
    pub fn releaseFresh(self: *Registry, queue: *const runtime.gc.DeferredTeardown, innermost: u32, outermost: u32) runtime.gc.DeferredTeardown.FinalizerSteps.Fresh {
        if (self.ended) return .{ .done = true, .waiting = 0 };
        if (self.marking_from != null or self.releasing_fresh) return .{ .done = false, .waiting = 0 };
        if (self.holds) |holds| if (holds.count != 0) return .{ .done = false, .waiting = 0 };
        self.releasing_fresh = true;
        defer self.releasing_fresh = false;
        var waiting: u32 = 0;
        var at = @min(self.judged_old, self.released.items.len);
        self.judged_old = at;
        while (at < self.released.items.len) {
            const released = self.released.items[at];
            const stamp = queue.freshSerialOf(runtime.SlabAllocator.ownerOf(released.instance), released.generation);
            if (stamp != 0 and stamp >= innermost) {
                // Off the list before it runs: a release can run what wraps
                // and collects, whose weak processing appends here.
                _ = self.released.swapRemove(at);
                self.fresh_released += 1;
                releaseOne(released);
                continue;
            }
            if (stamp != 0 and stamp >= outermost) {
                waiting = @max(waiting, stamp);
            } else {
                // OLD: into the judged prefix. What it trades places with
                // was judged waiting in this pass (the entries between are).
                std.mem.swap(Released, &self.released.items[at], &self.released.items[self.judged_old]);
                self.judged_old += 1;
            }
            at += 1;
        }
        return .{ .done = true, .waiting = waiting };
    }

    /// The list a drain emptied keeps a small capacity, not its high water.
    fn shrinkReleased(self: *Registry) void {
        if (self.released.items.len != 0 or self.released.capacity <= released_floor) return;
        self.released.clearAndFree(self.allocator);
        self.released.ensureTotalCapacityPrecise(self.allocator, released_floor) catch {};
    }

    /// Every node wrapper's reference goes, its anchor's slot cleared and the
    /// slot emptied - the recorded releases first, and every keep's root
    /// (design 4.9 steps 2-3). No node is wrapped again (`ended`), so one
    /// pass ends every wrapper.
    fn releaseAll(self: *Registry) void {
        self.judged_old = 0;
        while (self.released.pop()) |released| releaseOne(released);
        var keeps = self.keeps.valueIterator();
        while (keeps.next()) |entry| {
            if (entry.root) |root| ffi.v8_NodeWrapper_Unroot(root);
            entry.root = null;
        }
        ffi.v8_NodeWrappers_EndAll(self.isolate, self, &endedCallback);
        while (self.released.pop()) |released| releaseOne(released);
        @import("external_memory.zig").releasesDone(self.isolate);
        if (self.live != 0) log.err("{d} node wrapper(s) still live after the agent's end", .{self.live});
    }

    fn deinit(self: *Registry) void {
        self.released.deinit(self.allocator);
        self.keeps.deinit(self.allocator);
        self.visited.deinit(self.allocator);
        self.traced.deinit(self.allocator);
        self.* = undefined;
    }

    /// The live keep of `instance`, or null.
    fn liveKeep(self: *Registry, instance: *runtime.Instance) ?*Keep {
        const entry = self.keeps.getPtr(instance) orelse return null;
        if (entry.generation != runtime.SlabAllocator.generationOf(instance) or entry.count == 0) return null;
        return entry;
    }
};

/// A collected or ended wrapper's reference goes - only while its node is
/// still the one it was taken on (`released.generation`) and its teardown
/// has not begun (that teardown let it go or forgot it). It only counts: a
/// tree the release leaves with no hold is queued by the counts
/// (dom.refcount_teardown), whatever realm it is of and whether that realm
/// still lives (refcount step 7b).
fn releaseOne(released: Released) void {
    if (runtime.SlabAllocator.generationOf(released.instance) != released.generation or
        runtime.instance_lifecycle.isCleanupStarted(released.instance))
    {
        runtime.lifetime.wrapperForgotten();
        return;
    }
    // No wrapper since ([wrap_tracking]): nothing in script reaches the node
    // now, so its teardown may return its storage.
    if (runtime.lifetime.slotOf(released.target).isEmpty()) runtime.instance_lifecycle.markWrapperGone(released.instance);
    runtime.lifetime.wrapperReleased(released.target);
}

/// A live wrapper ended outside a collection (its slot emptied by the
/// caller): no wrapper reaches the node now, and the wrapper's reference
/// goes.
fn endReference(target: *anyopaque) void {
    if (instanceOfTarget(target)) |instance| runtime.instance_lifecycle.markWrapperGone(instance);
    runtime.lifetime.wrapperReleased(target);
}

/// `isolate`'s registry, or null before its first node wrap or keep.
pub fn registryOf(isolate: *ffi.Isolate) ?*Registry {
    const raw = ffi.v8_Isolate_NodeWrappers(isolate) orelse return null;
    return @ptrCast(@alignCast(raw));
}

/// `isolate`'s registry, made (and handed to its record, with its anchors'
/// registry on the agent's C++ heap) on first use.
fn ensureRegistry(isolate: *ffi.Isolate) error{ OutOfMemory, NoIsolateRecord }!*Registry {
    if (registryOf(isolate)) |registry| return registry;
    const protocol_agents = @import("protocol_agents.zig");
    const alloc = protocol_agents.allocatorOf(isolate);
    const registry = try alloc.create(Registry);
    errdefer alloc.destroy(registry);
    registry.* = .{ .isolate = isolate, .allocator = alloc, .holds = protocol_agents.teardownHoldsOf(isolate) };
    if (!ffi.v8_Isolate_SetNodeWrappers(isolate, registry, &collected, &drainCallback, &endCallback, &instanceOfSlotC)) return error.NoIsolateRecord;
    _ = ffi.v8_Isolate_SetNodeWrapperTracing(isolate, &traceAnchor, &traceKeeps, &markedCallback, if (wrapper_trace_check) &checkWalk else null, &traceHolder);
    return registry;
}

/// A node wrapper's anchor was found dead in a collection's atomic pause
/// (v8_wrapper.cpp NodeWrapperRegistry::ProcessWeak): its slot is written
/// empty - raw, V8 frees the unmarked TracedNode itself in the same pause
/// (TracedHandles::ResetDeadNodes; a Reset would free it twice) - and the
/// release recorded. No V8 call, no count change, no free.
fn collected(raw_registry: ?*anyopaque, raw_slot: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry.?));
    const slot: *NodeWrapperSlot = @ptrCast(@alignCast(raw_slot.?));
    const target = runtime.lifetime.targetOfSlot(slot);
    slot.* = .empty;
    registry.live -= 1;
    // The node is alive: its wrapper's reference holds it, and a teardown
    // under a live wrapper clears the anchor's slot first.
    if (instanceOfTarget(target)) |instance| {
        // No engine object reaches the node from here ([wrap_tracking]; a
        // slab bit, no allocation): a teardown that runs before the drain
        // returns its storage itself, and a wrap meanwhile clears it.
        runtime.instance_lifecycle.markWrapperGone(instance);
        registry.released.append(registry.allocator, .{
            .target = target,
            .instance = instance,
            .generation = runtime.SlabAllocator.generationOf(instance),
        }) catch {
            registry.lost_releases += 1;
        };
    } else registry.lost_releases += 1;
}

/// The agent's end told the registry a wrapper ended (v8_NodeWrappers_EndAll:
/// its anchor let go of the slot, which is Reset): its reference goes.
fn endedCallback(raw_registry: ?*anyopaque, raw_slot: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry.?));
    const slot: *NodeWrapperSlot = @ptrCast(@alignCast(raw_slot.?));
    registry.live -= 1;
    endReference(runtime.lifetime.targetOfSlot(slot));
}

/// The agent's safe point after a collection (v8_wrapper.cpp
/// `runQueuedFinalizers` -> `drainNodeWrappers`): the agent's drain.
fn drainCallback(raw_registry: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry.?));
    registry.drain();
}

/// The registry's end, at the start of v8_Isolate_Dispose (the isolate and
/// its record still alive): whatever is still wrapped ends, then its memory.
/// The record unroots the anchors' registry after this.
fn endCallback(raw_registry: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry.?));
    const alloc = registry.allocator;
    registry.ended = true;
    registry.releaseAll();
    registry.deinit();
    alloc.destroy(registry);
}

/// `isolate`'s drain, after a walk's last resume (engine.resumeTeardowns).
pub fn drainOf(isolate: *ffi.Isolate) void {
    const registry = registryOf(isolate) orelse return;
    registry.drain();
}

/// A wrap `adopt` made, held strongly by the binding's box until `arm`.
pub const Adopted = struct {
    /// The slot's handle (`wrapperOf`), BORROWED.
    handle: *ffi.Object,
    /// The binding's fresh Global for the wrapper: the strong hold until
    /// `arm`, which disposes it.
    box: *ffi.Object,
};

/// The wrap of `instance`, a node (WrapperCache.set), design 4.2: the
/// wrapper's reference first (step 1), then - `box`'s object being the
/// wrapper, made from the interface's template with no internal field (step
/// 2) - its anchor, the Wrap, the node's slot and the anchor registry
/// (v8_NodeWrapper_Attach, steps 3-6). `box` keeps holding the wrapper
/// strongly until `arm`, so what the caller does between - the edges traced
/// from the node before script saw it, which allocate - cannot take it. On an
/// error
/// nothing was taken and `box` is the caller's as before.
pub fn adopt(isolate: *ffi.Isolate, instance: *runtime.Instance, box: *ffi.Object) error{ OutOfMemory, NoIsolateRecord, AgentEnded, NotANode, AlreadyWrapped, NotAnApiObject }!Adopted {
    const registry = try ensureRegistry(isolate);
    if (registry.ended) return error.AgentEnded;
    // The walk runs inside the collector and makes nothing (design 4.4).
    invariant.assert(!registry.in_walk, @src());
    const node = targetOf(instance) orelse return error.NotANode;
    const slot = runtime.lifetime.slotOf(node);
    if (!slot.isEmpty()) return error.AlreadyWrapped;
    // Object::Wrap points an API object at the anchor: one made from a
    // template, as the binding's are. Asked before the count is taken.
    if (!ffi.v8_NodeWrapper_Wrappable(isolate, box)) return error.NotAnApiObject;
    // 1. The wrapper's reference, before anything can see the wrapper: a
    //    node's first wrapper adopts its creator's.
    const target = runtime.lifetime.wrapperAcquired(instance) orelse return error.NotANode;
    invariant.assert(target == node, @src());
    // 3-6. The slot's reference is droppable - V8 may reclaim an unmodified
    // wrapper nothing reaches in a young collection - unless the node keeps
    // values for script (a listener, a registered observer: refcount step 8),
    // which the walk traces only while the node is held
    // (engine.keepWrapperInYoungCollections).
    ffi.v8_NodeWrapper_Attach(isolate, box, @ptrCast(slot), !runtime.lifetime.keepsValues(node));
    registry.live += 1;
    return .{ .handle = @ptrCast(slot), .box = box };
}

/// The end of `adopt`: a kept node's anchor becomes a traced root, then the
/// box's strong hold goes - from here only script, the walk and the keeps
/// hold the wrapper.
pub fn arm(isolate: *ffi.Isolate, instance: *runtime.Instance, adopted: Adopted) void {
    defer ffi.v8_Object_Dispose(adopted.box);
    const slot: *NodeWrapperSlot = @ptrCast(@alignCast(adopted.handle));
    if (slot.isEmpty()) return;
    if (registryOf(isolate)) |registry| if (registry.liveKeep(instance)) |entry| holdKept(isolate, instance, slot, entry);
}

/// A kept node's wrapper (`slot`, not empty) is held: its anchor a traced
/// root, or - in a detached realm, which lives on only while script reaches
/// anything of it - by an edge from the realm's global object
/// (WrapperCache.detach's rule for its entries).
fn holdKept(isolate: *ffi.Isolate, instance: *runtime.Instance, slot: *NodeWrapperSlot, kept: *Keep) void {
    const wrapper_cache = @import("wrapper_cache.zig");
    if (wrapper_cache.detachedHolderOf(instance)) |holder| {
        if (!kept.retained) {
            wrapper_cache.retainKept(holder, @ptrCast(slot));
            kept.retained = true;
        }
        if (kept.root) |root| ffi.v8_NodeWrapper_Unroot(root);
        kept.root = null;
        return;
    }
    if (kept.root == null) kept.root = ffi.v8_NodeWrapper_Root(isolate, @ptrCast(slot));
}

/// engine.keepWrapperInYoungCollections for a node
/// (wrapper_cache.keepWrapperInYoungCollections): `instance` keeps values
/// for script from now on. Each wrapper it has - the main world's, in its
/// slot, and each isolated world's, in that world's wrapper cache
/// (protocol_worlds.keepNodeWrappersInYoungCollections) - has its droppable
/// reference made again as a default one: a root in a young-generation
/// collection, traced by the walk in a full one as before (v8_NodeWrapper_
/// KeepInYoungCollections). A world it is not wrapped in yet needs nothing
/// now: the wrap asks runtime.lifetime.keepsValues when it makes the wrapper
/// (`adopt`; WrapperCache.set for a world's). So a node with no wrapper at
/// all costs two loads and one call into the isolate's record here. A node
/// of an ended agent, or an instance that is no node, is left alone.
pub fn keepInYoungCollections(instance: *runtime.Instance) void {
    const slot = slotOfInstance(instance) orelse return;
    const isolate = isolateOfInstance(instance) orelse return;
    const registry = registryOf(isolate) orelse return;
    if (registry.ended) return;
    if (!slot.isEmpty()) ffi.v8_NodeWrapper_KeepInYoungCollections(isolate, @ptrCast(slot), true);
    if (registry.worlds) |worlds| @import("protocol_worlds.zig").keepNodeWrappersInYoungCollections(worlds, isolate, instance);
}

/// engine.keepPlatformObjectAliveChecked for a node: one more counted keep.
/// The first holds the wrapper, if the node has one, and a wrap made while a
/// keep remains (`arm`). `error.OutOfMemory` when the agent's keep table (or
/// the registry it lives in) could not take the node: no keep was taken
/// then, and the caller releases none (lane traceerr1 - it was dropped, and
/// the owner's release ended another's keep or none). A node of an agent
/// that ended, or of an isolate with no record, is kept by nothing and
/// needs nothing, as before.
pub fn keepChecked(instance: *runtime.Instance) error{OutOfMemory}!void {
    const isolate = isolateOfInstance(instance) orelse return;
    const registry = ensureRegistry(isolate) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.NoIsolateRecord => return,
    };
    const generation = runtime.SlabAllocator.generationOf(instance);
    registry.keeps_guard.beforeInsert(&registry.keeps);
    const gop = try registry.keeps.getOrPut(registry.allocator, instance);
    if (!gop.found_existing or gop.value_ptr.generation != generation) {
        // A keep a freed node left at a reissued address: its root goes.
        if (gop.found_existing) if (gop.value_ptr.root) |root| ffi.v8_NodeWrapper_Unroot(root);
        gop.value_ptr.* = .{ .generation = generation };
    }
    gop.value_ptr.count +|= 1;
    if (gop.value_ptr.count != 1) return;
    const slot = slotOfInstance(instance) orelse return;
    if (slot.isEmpty()) return;
    holdKept(isolate, instance, slot, gop.value_ptr);
}

/// engine.releasePlatformObject for a node: one keep ends; at the last its
/// root goes. A release with no keep - never taken, or taken once and
/// released twice - changes nothing and is reported in Debug, as the
/// wrapper cache's `unmatchedRelease` does; one whose node was freed since
/// (its slot reissued) just goes.
pub fn release(instance: *runtime.Instance) void {
    const isolate = isolateOfInstance(instance) orelse return;
    const registry = registryOf(isolate) orelse return unmatchedRelease(instance);
    const entry = registry.keeps.getPtr(instance) orelse return unmatchedRelease(instance);
    if (entry.generation != runtime.SlabAllocator.generationOf(instance)) {
        if (entry.root) |root| ffi.v8_NodeWrapper_Unroot(root);
        if (registry.keeps.remove(instance)) registry.keeps_guard.noteRemoval(&registry.keeps);
        return;
    }
    if (entry.count == 0) return unmatchedRelease(instance);
    entry.count -= 1;
    if (entry.count != 0) return;
    if (entry.root) |root| ffi.v8_NodeWrapper_Unroot(root);
    // A detached realm's kept node: its retained store's edge goes with the
    // last keep, as a root does in an attached realm (wrapper_cache
    // syncEntry; lane keepaudit1, queue 245) - a node an element task held
    // past its frame's detach is collectable again once that task is
    // dropped.
    if (entry.retained) withdrawRetained(instance);
    if (registry.keeps.remove(instance)) registry.keeps_guard.noteRemoval(&registry.keeps);
}

/// `instance`'s last keep ended in a detached realm: the retained store's edge
/// to its wrapper (`holdKept`, `detachRealm`) is withdrawn. Nothing when the
/// realm has ended, or its wrapper was severed with the node
/// (`nodeDestroyed`): what the store keeps then reaches nothing.
fn withdrawRetained(instance: *runtime.Instance) void {
    const wrapper_cache = @import("wrapper_cache.zig");
    const holder = wrapper_cache.detachedHolderOf(instance) orelse return;
    const slot = slotOfInstance(instance) orelse return;
    if (slot.isEmpty()) return;
    wrapper_cache.withdrawKept(holder, @ptrCast(slot));
}

fn unmatchedRelease(instance: *runtime.Instance) void {
    if (@import("builtin").mode == .debug) log.err("releasePlatformObject on a {s} with no keep left: an owner released a keep it did not take", .{instance.vtable.name});
}

/// A realm is detached (WrapperCache.detach, `holder` its global object):
/// each kept, wrapped node of it is kept by an edge from that global instead
/// of a root on its anchor, as the cache's own entries are - until its last
/// keep ends (`release`).
pub fn detachRealm(cache_storage: *anyopaque, holder: *ffi.Value) void {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return;
    const registry = registryOf(isolate) orelse return;
    // Collected first, then held: a retain allocates, and nothing below
    // may meet the table changing under its iterator.
    var kept: std.ArrayListUnmanaged(*runtime.Instance) = .empty;
    defer kept.deinit(registry.allocator);
    var it = registry.keeps.iterator();
    while (it.next()) |kv| {
        const instance = kv.key_ptr.*;
        if (kv.value_ptr.generation != runtime.SlabAllocator.generationOf(instance) or kv.value_ptr.count == 0 or kv.value_ptr.retained) continue;
        if (instance.ctx.getV8WrapperCacheStorage() != cache_storage) continue;
        kept.append(registry.allocator, instance) catch return;
    }
    for (kept.items) |instance| {
        const entry = registry.liveKeep(instance) orelse continue;
        const slot = slotOfInstance(instance) orelse continue;
        if (slot.isEmpty() or entry.retained) continue;
        @import("wrapper_cache.zig").retainKept(holder, @ptrCast(slot));
        entry.retained = true;
        if (entry.root) |root| ffi.v8_NodeWrapper_Unroot(root);
        entry.root = null;
    }
}

/// engine.platformObjectDestroyed for a node: its teardown began (a forced
/// realm end's, or a tree's). A wrapper still in its slot is severed - its
/// anchor lets go of the slot, so nothing in script reaches the node through
/// it from here - and the slot emptied, its keep's root dropped and its
/// reference released, while the node is still there (the wrapper cache's
/// markAsCleanedUp did the same for an entry).
pub fn nodeDestroyed(instance: *runtime.Instance) void {
    const target = targetOf(instance) orelse return;
    const slot = runtime.lifetime.slotOf(target);
    if (slot.isEmpty()) return;
    const isolate = isolateOfInstance(instance);
    const registry = if (isolate) |i| registryOf(i) else null;
    if (registry) |r| if (r.keeps.getPtr(instance)) |entry| {
        if (entry.root) |root| ffi.v8_NodeWrapper_Unroot(root);
        entry.root = null;
    };
    if (isolate == null) log.err("a node wrapper ended with no isolate to sever it in", .{});
    ffi.v8_NodeWrapper_End(isolate, @ptrCast(slot));
    if (registry) |r| r.live -= 1 else log.err("a node wrapper ended with no registry", .{});
    if (instanceOfTarget(target)) |node_instance| runtime.instance_lifecycle.markWrapperGone(node_instance);
    runtime.lifetime.wrapperReleased(target);
}

/// A realm's end (context_manager.removeContextByKey, before its
/// coordinated teardown judges its trees): the references of the realm's
/// node wrappers that a collection found dead and whose release still waits
/// for the agent's drain are released now - a walk holding the agent's
/// teardowns (engine.deferTeardowns) does not hold these back: the realm's
/// end is no walk. They only count (`releaseOne`): a tree they leave with no
/// hold is queued by the counts and freed with the realm's other garbage.
/// Refcount step 7b: no node is freed here, whatever its counts.
pub fn releaseRealm(realm: runtime.Context) void {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return;
    const registry = registryOf(isolate) orelse return;
    // Its removals reorder the list: the next callback's look judges afresh.
    registry.judged_old = 0;
    var at: usize = 0;
    while (at < registry.released.items.len) {
        const released = registry.released.items[at];
        if (released.instance.ctx != realm) {
            at += 1;
            continue;
        }
        _ = registry.released.swapRemove(at);
        releaseOne(released);
    }
}

// ============================================================================
// The walk (the wrapper redesign's P5, design 3.3 and 4.4)
// ============================================================================

/// engine.Tracer on V8: the cppgc visitor of the collection's atomic pause
/// that reached a node anchor (or the anchors' registry, for the keeps), and
/// the agent's registry, whose `visited` set dedupes the walk. Made on the
/// stack of `traceAnchor` / `traceKeeps` for one walk; never stored.
pub const Tracer = struct {
    /// The cppgc::Visitor, BORROWED for the Trace call.
    visitor: *anyopaque,
    registry: *Registry,
};

/// engine.traceNodeWrapper: the slot's wrapper is kept - its TracedReference
/// traced through the collection's visitor (v8_NodeTracer_TraceSlot), which
/// marks the TracedNode and the wrapper and, through it, its anchor.
pub fn traceNodeWrapper(tracer: *Tracer, slot: *const NodeWrapperSlot) void {
    // And the node's wrappers in the agent's other worlds (protocol_worlds:
    // a world's wrapper lives while the walk keeps its node's tree, as
    // Blink's DOMDataStore for a non-main world keeps it by an ephemeron),
    // whether or not the main world wrapped the node.
    if (tracer.registry.worlds) |worlds| traceWorldWrappersOfSlot(worlds, tracer, slot);
    if (slot.isEmpty()) return;
    if (wrapper_trace_check) tracer.registry.traced.put(tracer.registry.allocator, @intFromPtr(slot), {}) catch {};
    ffi.v8_NodeTracer_TraceSlot(tracer.visitor, @ptrCast(@constCast(slot)));
}

/// `traceNodeWrapper`'s world half: the node whose slot `slot` is, and its
/// wrapper in each world realm of its relevant realm.
fn traceWorldWrappersOfSlot(worlds: *const @import("protocol_worlds.zig").AgentWorlds, tracer: *Tracer, slot: *const NodeWrapperSlot) void {
    const instance = instanceOfTarget(runtime.lifetime.targetOfSlot(@constCast(slot))) orelse return;
    @import("protocol_worlds.zig").traceWorldWrappers(worlds, instance, tracer.visitor);
}

/// The agent whose isolate this is has isolated worlds (`worlds`, from its
/// record), or - null, its end - no longer: its walks keep world wrappers
/// from now on (`Registry.worlds`). The registry is made if the agent has
/// none yet; without one (no memory) world wrappers are only script's.
pub fn noteWorlds(isolate: *ffi.Isolate, worlds: ?*const @import("protocol_worlds.zig").AgentWorlds) void {
    if (worlds == null) {
        if (registryOf(isolate)) |registry| registry.worlds = null;
        return;
    }
    const registry = ensureRegistry(isolate) catch return;
    registry.worlds = worlds;
}

/// engine.traceVisitOnce: true the first time `key` is offered in this
/// collection. Malloc in the pause (never the V8 or C++ heap); with no
/// memory, true - the tree is walked again, which costs time, never a
/// wrapper.
pub fn traceVisitOnce(tracer: *Tracer, key: *const anyopaque) bool {
    const registry = tracer.registry;
    if (registry.last_visited == @intFromPtr(key)) return false;
    const entry = registry.visited.getOrPut(registry.allocator, @intFromPtr(key)) catch return true;
    registry.last_visited = @intFromPtr(key);
    return !entry.found_existing;
}

/// NodeAnchor::Trace's step 2 (v8_wrapper.cpp; design 4.4): the anchor of
/// the node slot `raw_slot` was reached in a collection's atomic pause, and
/// its own slot traced; every wrapper its node keeps is traced through
/// `visitor` - the walk (runtime.lifetime.traceTree). The registry is the
/// collecting isolate's: the anchor holds only its slot (16 bytes, design
/// 4.1), so the C++ side finds the record as the current isolate's, which
/// it checks is the one collecting (collectingRecord; the integrator,
/// 2026-11-09 16:45).
fn traceAnchor(raw_registry: ?*anyopaque, raw_slot: ?*anyopaque, visitor: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry orelse return));
    const slot: *NodeWrapperSlot = @ptrCast(@alignCast(raw_slot orelse return));
    var tracer: Tracer = .{ .visitor = visitor orelse return, .registry = registry };
    walk(registry, runtime.lifetime.targetOfSlot(slot), &tracer);
    // The anchor's own node's world wrappers: the walk names a lone root's
    // other nodes, never the anchor's own (its slot is traced by the anchor).
    if (registry.worlds) |worlds| traceWorldWrappersOfSlot(worlds, &tracer, slot);
}

/// One walk from `target`, the registry's diagnostics around it.
fn walk(registry: *Registry, target: *anyopaque, tracer: *Tracer) void {
    registry.in_walk = true;
    defer registry.in_walk = false;
    if (runtime.lifetime.traceTree(target, tracer)) registry.walks += 1 else registry.walk_absent = true;
}

/// HolderAnchor::Trace's work (v8_wrapper.cpp; the redesign's P6, design
/// 4.4 "Holders", rule 3.2 (d)): a holder wrapper was reached in a
/// collection's atomic pause; the nodes its instance holds for script are
/// traced through `visitor` - its type's VTable.trace_held_nodes, which
/// asks the walk for each (dom.wrapper_tracing.traceHeld). An instance
/// whose slot was freed or reissued since its anchor was made (the anchor's
/// generation) is not read: the anchor's wrapper outlived it.
fn traceHolder(raw_registry: ?*anyopaque, raw_instance: ?*anyopaque, generation: u64, visitor: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry orelse return));
    const instance: *runtime.Instance = @ptrCast(@alignCast(raw_instance orelse return));
    if (runtime.SlabAllocator.generationOf(instance) != generation) return;
    if (runtime.instance_lifecycle.isCleanupStarted(instance)) return;
    // A test that removed the walk removed the holders' walks with it.
    if (!runtime.lifetime.walkInstalled()) return;
    var tracer: Tracer = .{ .visitor = visitor orelse return, .registry = registry };
    // An isolated world's wrapper of a NODE (protocol_worlds.zig; bound to a
    // holder anchor by platform_anchor.bindInWorld): reached, it keeps what a
    // reached NodeAnchor keeps - its node's wrapper in every world (the main
    // world's slot included: `traceNodeWrapper`) and the walk from its node
    // (`walk`: every wrapper its host-including tree and its node document's
    // tree keep). Blink: the world's wrapper reaches the C++ Node, whose
    // Trace reaches its tree and its main-world wrapper.
    if (instance.vtable.counted != null) {
        const target = targetOf(instance) orelse return;
        traceNodeWrapper(&tracer, runtime.lifetime.slotOf(target));
        walk(registry, target, &tracer);
    }
    const trace = instance.vtable.trace_held_nodes orelse return;
    registry.in_walk = true;
    defer registry.in_walk = false;
    trace(instance, &tracer);
    registry.holder_traces += 1;
}

/// A holder's wrapper is about to be bound to its HolderAnchor
/// (platform_anchor.bind, for a type with VTable.trace_held_nodes), so that
/// a collection that keeps the wrapper traces what the holder holds (the
/// redesign's P6): the agent's registry is made first if this is its first
/// wrap - the anchor's Trace reaches the walk's per-collection set through
/// it. Without one (no memory, an isolate with no record) the anchor is
/// bound all the same and traces nothing: its holder's nodes are counted
/// holds, never freed under it.
pub fn prepareHolderTracing(isolate: *ffi.Isolate) void {
    _ = ensureRegistry(isolate) catch {};
}

/// The kept nodes' trees (design 4.4 "Kept nodes", rule 3.2 c), from the
/// anchors' registry's Trace in the atomic pause: every node with a live
/// keep (pending activity) keeps its tree's wrappers, wrapped or not itself
/// - Blink's ActiveScriptWrappableManager traces each active
/// ScriptWrappable. A keep of a realm that is detached or ended keeps
/// nothing (Blink: ScriptWrappableIsActive answers false once its context
/// is destroyed, active_script_wrappable_manager.cc) - its wrapper, if any,
/// is held by an edge from its realm's global object (`holdKept`).
fn traceKeeps(raw_registry: ?*anyopaque, visitor: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry orelse return));
    // Marking reached the registry: what its weak processing records from
    // here on died in this collection (`Registry.marking_from`).
    registry.marking_from = registry.released.items.len;
    if (registry.ended) return;
    var tracer: Tracer = .{ .visitor = visitor orelse return, .registry = registry };
    var entries = registry.keeps.iterator();
    while (entries.next()) |kv| {
        const instance = kv.key_ptr.*;
        const kept = kv.value_ptr;
        if (kept.count == 0 or kept.retained) continue;
        if (kept.generation != runtime.SlabAllocator.generationOf(instance)) continue;
        if (runtime.instance_lifecycle.isCleanupStarted(instance)) continue;
        if (!instance.ctx.hasEngine()) continue;
        if (@import("wrapper_cache.zig").detachedHolderOf(instance) != null) continue;
        const target = targetOf(instance) orelse continue;
        walk(registry, target, &tracer);
    }
    // The agent's stack roots (refcount step 8): the paths of the event
    // dispatches in flight, whose nodes' listeners are values traced from
    // their wrappers. The queue is read as every binding entry reads it
    // (dom_algorithm.zig: the isolate's own adapter storage, a data slot) -
    // no lock in the pause.
    const storage = @import("isolate_templates.zig").getTemplateStorage(registry.isolate) orelse return;
    const queue = storage.deferred_teardown orelse return;
    if (queue.stack_roots == null) return;
    registry.in_walk = true;
    defer registry.in_walk = false;
    queue.traceStackRoots(&tracer);
}

/// The end of a collection's marking (the anchors' registry's weak
/// processing, every major GC): the walk's sets of this collection go,
/// their capacity kept (a quarter used or less above 4,096 entries gives the
/// rest back).
///
/// [external_memory_at_collection] First, while the walk's set still says
/// which trees this collection kept: the wrappers its marking found dead -
/// recorded since marking reached the registry (`Registry.marking_from`),
/// their references not released yet - are offered to the owner of the
/// counts, and V8 is told the figure less the trees that die with them,
/// before it computes its next limits (external_memory.zig `endOfMarking`).
/// A wrapper an earlier young collection dropped is not offered: this
/// collection's marks say nothing about its tree, and its release decides.
/// The tracer carries the set alone - nothing is marked any more, and the
/// owner calls only traceVisitOnce with it.
fn markedCallback(raw_registry: ?*anyopaque) callconv(.c) void {
    const registry: *Registry = @ptrCast(@alignCast(raw_registry orelse return));
    const recorded = registry.released.items;
    const from = @min(registry.marking_from orelse recorded.len, recorded.len);
    registry.marking_from = null;
    if (!registry.ended) {
        var tracer: Tracer = .{ .visitor = undefined, .registry = registry };
        @import("external_memory.zig").endOfMarking(registry.isolate, recorded[from..], &tracer);
    }
    endSet(&registry.visited, registry.allocator);
    registry.last_visited = 0;
    endSet(&registry.traced, registry.allocator);
    registry.walk_absent = false;
}

fn endSet(set: *std.AutoHashMapUnmanaged(usize, void), alloc: std.mem.Allocator) void {
    if (set.capacity() > 4096 and set.count() * 4 < set.capacity()) {
        set.clearAndFree(alloc);
    } else set.clearRetainingCapacity();
}

/// The walk's oracle (-Dv8-wrapper-trace-check; design 7 P5, R2-R3), in every
/// major collection's weak processing before any slot is emptied: `live`
/// are the slots of the anchors the collection kept, `dead` of those it did
/// not. It checks, logging each finding (an error log fails a unit test):
/// 1. every kept anchor's node was reached by the walk itself, not only by
///    its anchor's own slot - a pruning or a dedupe mistake shows here even
///    while the JS edges keep the wrapper (a lone root's walk names nothing:
///    its anchor's own slot is the whole of it);
/// 2. walked UNPRUNED, no tree a kept anchor's node or a live keep keeps
///    holds a wrapper the collection is dropping - what the browsers keep;
/// 3. no dropped anchor's node is in a tree the walk visited.
fn checkWalk(raw_registry: ?*anyopaque, raw_live: ?[*]const ?*anyopaque, live_len: usize, raw_dead: ?[*]const ?*anyopaque, dead_len: usize) callconv(.c) void {
    const live: []const ?*anyopaque = if (raw_live) |l| l[0..live_len] else &.{};
    const dead: []const ?*anyopaque = if (raw_dead) |d| d[0..dead_len] else &.{};
    const registry: *Registry = @ptrCast(@alignCast(raw_registry orelse return));
    // A test's override removed the walk: nothing it should have kept.
    if (registry.walk_absent or runtime.lifetime.installedHooks().trace_tree == null) return;
    const dom = @import("dom");
    const gpa = registry.allocator;
    var dropped: std.AutoHashMapUnmanaged(usize, void) = .empty;
    defer dropped.deinit(gpa);
    for (dead) |slot| if (slot) |s| dropped.put(gpa, @intFromPtr(s), {}) catch return;
    var walked: std.AutoHashMapUnmanaged(usize, void) = .empty;
    defer walked.deinit(gpa);
    const Check = struct {
        registry: *Registry,
        dropped: *const std.AutoHashMapUnmanaged(usize, void),

        fn wrapped(self: @This(), slot: *NodeWrapperSlot) void {
            if (!self.dropped.contains(@intFromPtr(slot))) return;
            self.registry.trace_check_failures += 1;
            log.err("wrapper-trace-check: a wrapper in a tree a kept wrapper keeps was collected (node type {d})", .{nodeTypeOfSlot(slot)});
        }
    };
    const check: Check = .{ .registry = registry, .dropped = &dropped };
    for (live) |maybe_slot| {
        const slot: *NodeWrapperSlot = @ptrCast(@alignCast(maybe_slot orelse continue));
        const node: *dom.NodeBase = @ptrCast(@alignCast(runtime.lifetime.targetOfSlot(slot)));
        // 1. (A lone root is not walked: its anchor's own slot is all.)
        const lone_self = dom.refcount.root(null, node) == node and dom.wrapper_tracing.isLone(node);
        if (!lone_self and !registry.traced.contains(@intFromPtr(slot))) {
            registry.trace_check_failures += 1;
            log.err("wrapper-trace-check: a kept node wrapper's node was not reached by the walk (node type {d})", .{nodeTypeOfSlot(slot)});
        }
        // 2.
        for (dom.wrapper_tracing.treeRoots(node)) |maybe_root| {
            const tree_root = maybe_root orelse continue;
            const entry = walked.getOrPut(gpa, @intFromPtr(tree_root)) catch return;
            if (entry.found_existing) continue;
            dom.wrapper_tracing.forEachWrapped(tree_root, check, Check.wrapped);
        }
    }
    var entries = registry.keeps.iterator();
    while (entries.next()) |kv| {
        const instance = kv.key_ptr.*;
        const kept = kv.value_ptr;
        if (kept.count == 0 or kept.retained or kept.generation != runtime.SlabAllocator.generationOf(instance)) continue;
        if (runtime.instance_lifecycle.isCleanupStarted(instance) or !instance.ctx.hasEngine()) continue;
        if (@import("wrapper_cache.zig").detachedHolderOf(instance) != null) continue;
        const node: *dom.NodeBase = @ptrCast(@alignCast(targetOf(instance) orelse continue));
        for (dom.wrapper_tracing.treeRoots(node)) |maybe_root| {
            const tree_root = maybe_root orelse continue;
            const entry = walked.getOrPut(gpa, @intFromPtr(tree_root)) catch return;
            if (entry.found_existing) continue;
            dom.wrapper_tracing.forEachWrapped(tree_root, check, Check.wrapped);
        }
    }
    // 3.
    for (dead) |maybe_slot| {
        const slot: *NodeWrapperSlot = @ptrCast(@alignCast(maybe_slot orelse continue));
        const node: *dom.NodeBase = @ptrCast(@alignCast(runtime.lifetime.targetOfSlot(slot)));
        const tree_root = dom.refcount.root(null, node);
        if (!registry.visited.contains(@intFromPtr(tree_root))) continue;
        registry.trace_check_failures += 1;
        log.err("wrapper-trace-check: the walk visited a tree whose wrapper the collection dropped (node type {d})", .{node.node_type});
    }
}

fn nodeTypeOfSlot(slot: *NodeWrapperSlot) u16 {
    const node: *@import("dom").NodeBase = @ptrCast(@alignCast(runtime.lifetime.targetOfSlot(slot)));
    return node.node_type;
}

/// The current isolate's walks so far (anchors and keeps), its holder
/// anchors' traces and the oracle's findings (diagnosticCounters'
/// `node_wrapper_walks`, `node_wrapper_holder_traces` and
/// `wrapper_trace_check_failures`).
pub fn walkCountsOfCurrent() struct { walks: u64, holder_traces: u64, check_failures: u64 } {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return .{ .walks = 0, .holder_traces = 0, .check_failures = 0 };
    const registry = registryOf(isolate) orelse return .{ .walks = 0, .holder_traces = 0, .check_failures = 0 };
    return .{ .walks = registry.walks, .holder_traces = registry.holder_traces, .check_failures = registry.trace_check_failures };
}

/// engine.releaseNodeWrappers: `isolate`'s agent will run no more script.
/// Every node wrapper ends (`Registry.releaseAll`), the keep table goes, and
/// no node is wrapped from here on. Idempotent.
pub fn releaseNodeWrappers(isolate: *ffi.Isolate) void {
    const registry = registryOf(isolate) orelse return;
    registry.ended = true;
    registry.releaseAll();
    registry.keeps.clearAndFree(registry.allocator);
    registry.keeps_guard.reset();
    // Its agent's record goes after this; the holds with it.
    registry.holds = null;
}

/// Live node wrappers of the current isolate's agent (diagnostics:
/// `node_wrappers`).
pub fn liveCount() usize {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return 0;
    const registry = registryOf(isolate) orelse return 0;
    return registry.live;
}
