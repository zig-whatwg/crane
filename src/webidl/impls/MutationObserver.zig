//! Implementation for MutationObserver interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-mutationobserver
//! WHATWG DOM Standard §7.1
//!
//! MutationObservers can be used to observe mutations to the tree of nodes.
//! They maintain a list of observed nodes and a queue of pending mutation records.
//!
//! Migrated from: webidl/src/dom/MutationObserver.zig

const std = @import("std");
const log = std.log.scoped(.mutation_observer);
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const engine = @import("engine");
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;
const MutationObserver = interfaces.MutationObserver;

// DOM imports for registered observer integration
const dom_module = @import("dom");
const instance_bridge = dom_module.instance_bridge;
const RegisteredObserver = dom_module.node_base.RegisteredObserverType;
const RecordQueue = dom_module.observer_registrations.RecordQueue;
const handles = dom_module.handles;
const NodeBase = dom_module.NodeBase;

/// A weak reference to a node (refcount design 1.3 and 1.6, lane refcount5,
/// step 5c): its tree node, its Instance and the Instance's slab generation.
/// It never counts - DOM gives a MutationObserver's node list and transient
/// node set as lists of weak references, and a registry that counted its
/// node would keep it alive through its own registration. The node's own
/// teardown takes it off the lists (`dom.observer_registrations.releaseList`
/// runs before Node.deinit frees the NodeBase), and the generation is what
/// tells a list a teardown sweep that frees nodes and observers in no order
/// already took it.
const WeakNode = dom_module.refcount.WeakRef(NodeBase);

pub const State = MutationObserver.State;

pub const ImplError = error{
    NotImplemented,
    TypeError,
    OutOfMemory,
};

/// Internal state for MutationObserver
/// Spec: https://dom.spec.whatwg.org/#mutationobserver
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// The observer's callback, a MutationCallback value: OWNED, released in
    /// deinit - a TRACED hold (engine.TracedHold; refcount step 8, decision
    /// D7): the observer's holder anchor keeps it when a collection reaches
    /// the observer's wrapper (`traceHeldNodes`), and nothing roots it, so a
    /// callback that closes over its observer, or over the nodes it
    /// observes, no longer keeps them alive. Blink traces its delegate_
    /// (MutationObserver::Trace); WebKit marks the callback from the
    /// observer's wrapper (JSMutationObserver::
    /// visitAdditionalChildrenInGCThread). Strong on an engine with no
    /// traced values.
    callback: ?engine.TracedCallback = null,

    /// The nodes this observer is registered on - "a list of weak references
    /// to nodes". A node going away removes itself (through
    /// `dom.observer_registrations`); the slab generation in each reference
    /// covers the teardown sweep, which frees nodes and observers in no order.
    ///
    /// Spec: https://dom.spec.whatwg.org/#mutationobserver-node-list
    node_list: std.ArrayListUnmanaged(WeakNode),

    // What keeps an observer script no longer names (refcount step 8, the
    // cycle breakers): a node's registered observers are strong references
    // in the spec, and here they are EDGES - every node that lists this
    // observer's wrapper is kept by the walk where it visits that node
    // (dom.wrapper_tracing.traceNodeValues, engine.traceWrapperOf), as Blink's node
    // keeps MutationObserverRegistration's `Member<MutationObserver>
    // observer_` and WebKit's JSMutationObserverOwner answers "Reachable
    // from observed nodes" (MutationObserver::isReachableFromOpaqueRoots).
    // So an observer lives while a node it observes is reachable - in a
    // document, or held by script - and an observer, its callback and the
    // detached tree it observes, which keep one another, go together once
    // script holds none of them. Until step 8 the observer kept its own
    // wrapper while any node listed it (a pending-activity root): its
    // callback's closure kept its nodes, and nothing was ever freed before
    // the realm ended. Records waiting for delivery keep it too, as Blink's
    // HasPendingActivity (`!records_.empty()`) does: the agent's pending
    // mutation observers each hold a keep until notified
    // (dom.mutation_observer_algorithms).

    /// The observer's transient node set: the nodes that list a transient
    /// registered observer of this observer (DOM "remove" step 15), "a set
    /// of weak references to nodes" like the node list
    /// (https://dom.spec.whatwg.org/#mutationobserver-transient-node-set).
    /// Notify step 6.3 takes those registrations off again. Weak, not
    /// WebKit's HashSet<GCReachableRef<Node>> (MutationObserverRegistration
    /// m_transientRegistrationNodes): a transient registration lasts until
    /// the observer's next notify, which in Crane comes only with a record,
    /// so a strong hold would keep every removed subtree of an observer that
    /// records nothing; a removed node lives while anything in its tree is
    /// held (refcount decision D1) and takes itself off the set when it goes.
    transient_nodes: std.ArrayListUnmanaged(WeakNode) = .empty,

    /// Its wrapper is kept by young-generation collections
    /// (engine.keepWrapperInYoungCollections; lane worlds2, queue 180, GitHub
    /// #112) while a node lists it: set when it is registered on a node
    /// (observe() step 8, a transient registration), cleared once its node
    /// list and its transient node set are both empty (disconnect(), a node
    /// it was registered on going away, the notify step taking its transient
    /// registrations off) - `setYoungKeep`. The walk keeps a registered
    /// observer only in a FULL collection's marking (the node's edge above),
    /// so an observer script no longer names - its wrapper unmodified, a
    /// reference V8 may drop in a scavenge - was freed by a scavenge while a
    /// node still listed it, and its records were never delivered. While a
    /// node lists it, its wrapper is a root in every scavenge; a full
    /// collection still decides by the walk alone. The keep ends with the
    /// spec's: DOM 4.3 keeps an observer while a node's registered observer
    /// list names it, and a keep that outlived disconnect() kept every
    /// dropped observer through every scavenge until a full collection
    /// (perf_bench observers.mutation-construct: 4.3 times its base's peak
    /// memory). Records waiting for delivery keep the observer by the
    /// agent's pending mutation observers (above), not by this. Blink has no
    /// such step: MutationObserverRegistration's observer_ is a traced
    /// Member of the node, whatever the wrapper does.
    wrapper_kept_in_young_collections: bool = false,

    /// Queue of pending mutation records. Its type is the mutation observer
    /// algorithms' (dom.observer_registrations), which reach it through
    /// `recordQueueOf`; the state is this observer's.
    record_queue: RecordQueue,

    /// DOM 4.3: "a creation index (a number) set on creation" - its
    /// relevant agent's mutation observer counter when it was constructed.
    creation_index: u64 = 0,

    /// Records taken out of the queue that are being wrapped for script
    /// (takeRecords(), notify step 6.4) - unwrapped until the sequence holds
    /// them, so traced from here meanwhile, as the queue is (`traceHeldNodes`).
    /// Empty outside that step.
    delivering: []const *runtime.Instance = &.{},

    /// Every attributeFilter this observer has registered and not yet
    /// replaced or disconnected. The registrations on the observed nodes
    /// borrow these lists; the observer owns them.
    attribute_filters: std.ArrayListUnmanaged([]const []const u8) = .empty,

    pub fn init(allocator: std.mem.Allocator) InternalState {
        _ = allocator;
        return .{
            .allocator = undefined,
            .callback = null,
            .node_list = .empty,
            .record_queue = .{ .allocator = undefined },
        };
    }

    /// runtime.VTable.trace_held_nodes (the wrapper redesign's P6, design
    /// 4.4 "Holders"): the records waiting in this observer's queue, or being
    /// wrapped for delivery, are unwrapped - reached only through the
    /// observer - so the nodes they hold are traced from here, each record
    /// through its own VTable (no impl reaches another). Blink's
    /// MutationObserver::Trace visits records_ (core/dom/
    /// mutation_observer.cc, Chromium 131.0.6778.0). In the collector's
    /// atomic pause; reads only. A record already wrapped is traced from its
    /// own wrapper too - the walk's dedupe makes that cheap.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = Accessor.get(instance) orelse return;
        // The callback (refcount step 8).
        if (self.callback) |callback| engine.traceHeld(tracer, callback.hold);
        for (self.record_queue.records.items) |record| traceRecord(record, tracer);
        for (self.delivering) |record| traceRecord(record, tracer);
    }

    fn traceRecord(record: *runtime.Instance, tracer: *engine.Tracer) void {
        const trace = record.vtable.trace_held_nodes orelse return;
        trace(record, tracer);
    }

    pub fn initWithAllocator(allocator: std.mem.Allocator) InternalState {
        return .{
            .allocator = allocator,
            .callback = null,
            .node_list = .empty,
            .record_queue = .{ .allocator = allocator },
        };
    }

    /// An owned copy of an `attributeFilter` sequence, kept until released.
    fn keepFilter(self: *InternalState, filter: []const runtime.DOMString) ![]const []const u8 {
        const names = try self.allocator.alloc([]const u8, filter.len);
        var copied: usize = 0;
        errdefer {
            for (names[0..copied]) |name| self.allocator.free(name);
            self.allocator.free(names);
        }
        for (filter) |name| {
            names[copied] = try self.allocator.dupe(u8, name.asSlice());
            copied += 1;
        }
        try self.attribute_filters.append(self.allocator, names);
        return names;
    }

    /// Free one filter `keepFilter` returned, once no registration uses it.
    fn releaseFilter(self: *InternalState, filter: []const []const u8) void {
        for (self.attribute_filters.items, 0..) |kept, i| {
            if (kept.ptr != filter.ptr) continue;
            freeFilter(self.allocator, kept);
            _ = self.attribute_filters.swapRemove(i);
            return;
        }
    }

    fn releaseAllFilters(self: *InternalState) void {
        for (self.attribute_filters.items) |kept| freeFilter(self.allocator, kept);
        self.attribute_filters.clearAndFree(self.allocator);
    }

    fn freeFilter(allocator: std.mem.Allocator, filter: []const []const u8) void {
        for (filter) |name| allocator.free(name);
        allocator.free(filter);
    }

    pub fn deinit(self: *InternalState) void {
        if (self.callback) |callback| callback.release();
        self.callback = null;

        // Clear node list (don't free nodes, we don't own them)
        self.node_list.deinit(self.allocator);
        self.transient_nodes.deinit(self.allocator);

        // Free MutationRecord instances we own
        self.record_queue.deinit();

        self.releaseAllFilters();
    }
};

/// Helper to access internal state from instance
/// Get internal state from instance using shared accessor (pointer cast variant)
const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) *InternalState {
    return Accessor.getCast(instance);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // A node going away reaches its observers through this hook. Installed
    // before this observer can register anywhere.
    dom_module.observer_registrations.install(.{
        .node_released = &nodeReleasedHook,
        .transient_added = &transientAddedHook,
        .remove_transients = &removeTransientsHook,
        .record_queue = &recordQueueOf,
        .creation_index = &creationIndexOf,
        .invoke_callback = &invokeCallback,
    });
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);

    // Initialize internal state using ArenaAllocator
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = InternalState.initWithAllocator(allocator);

    // Store internal state in instance
    const state = instance.getState(State);
    state.own._internal = internal;

    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal_ptr| {
        const internal: *InternalState = @ptrCast(@alignCast(internal_ptr));
        // Nothing may name this observer once it is gone: not a node it is
        // registered on, not the agent's pending mutation observers.
        unregisterFromNodes(instance, internal);
        // Off the agent's pending mutation observers, and the keep that
        // membership held, if any (dom.mutation_observer_algorithms).
        dom_module.mutation_observer_algorithms.forgetObserver(instance);
        internal.deinit();
        // Note: Internal state memory is managed by arena allocator - do NOT destroy
        // Return the block itself, not just what it points to. The comment this
        // replaces said the arena manages it; the arena had no way to, so the
        // struct stayed allocated for the life of the process.
        runtime.arenaOf(instance).destroy(InternalState, internal);
        state.own._internal = null;
    }
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// Constructor implementation
/// DOM §7.1 - new MutationObserver(callback)
///
/// Constructs a MutationObserver and sets its callback to callback.
/// The callback is invoked with a list of MutationRecord objects as first
/// argument and the constructed MutationObserver object as second argument.
pub fn call_constructor(instance: *runtime.Instance, callback: callbacks.MutationCallback) !void {
    // The generated constructor made `instance` (WebIDL 3.7.1 step 1.8)
    // and frees it whole when a step fails (lane ctor1).

    // "Set this's callback to callback": the binding hands the converted
    // function over, and the observer keeps it (OWNED) with its callback
    // context.
    const internal = getInternal(instance);
    // A traced hold (refcount step 8): the observer's wrapper's anchor keeps
    // it once the binding wraps `this`; until then the call's argument does.
    internal.callback = callback.keepTraced();

    // Steps 2-3: "Set this's creation index to this's relevant agent's
    // mutation observer counter. Increase this's relevant agent's mutation
    // observer counter by 1."
    internal.creation_index = dom_module.mutation_observer_algorithms.takeCreationIndex(instance.ctx);

    std.log.debug("[MutationObserver] call_constructor returning instance={*}", .{instance});
}

/// DOM §7.1 - MutationObserver.observe(target, options)
///
/// Instructs the user agent to observe a given target (a node) and report
/// any mutations based on the criteria given by options (an object).
///
/// Spec: https://dom.spec.whatwg.org/#dom-mutationobserver-observe
pub fn call_observe(instance: *runtime.Instance, target: *runtime.Instance, options: webidl.Opt(dictionaries.MutationObserverInit)) anyerror!void {
    log.debug("[MO_OBSERVE] call_observe ENTRY: instance={*}, target={*}\n", .{ instance, target });

    const internal = getInternal(instance);

    // Get the options value, using defaults if not passed
    const opts = if (options.was_passed) options.value else dictionaries.MutationObserverInit{};

    // Step 1: If either options["attributeOldValue"] or options["attributeFilter"]
    // exists, and options["attributes"] does not exist, then set
    // options["attributes"] to true.
    var normalized_attributes = opts.attributes;
    if ((opts.attributeOldValue != null or opts.attributeFilter != null) and
        opts.attributes == null)
    {
        normalized_attributes = true;
    }

    // Step 2: If options["characterDataOldValue"] exists and
    // options["characterData"] does not exist, then set
    // options["characterData"] to true.
    var normalized_characterData = opts.characterData;
    if (opts.characterDataOldValue != null and opts.characterData == null) {
        normalized_characterData = true;
    }

    // Step 3: If none of options["childList"], options["attributes"], and
    // options["characterData"] is true, then throw a TypeError.
    const childList = opts.childList orelse false;
    const attributes = normalized_attributes orelse false;
    const characterData = normalized_characterData orelse false;

    if (!childList and !attributes and !characterData) {
        return error.TypeError;
    }

    // Step 4: If options["attributeOldValue"] is true and options["attributes"]
    // is false, then throw a TypeError.
    if ((opts.attributeOldValue orelse false) and !attributes) {
        return error.TypeError;
    }

    // Step 5: If options["attributeFilter"] is present and options["attributes"]
    // is false, then throw a TypeError.
    if (opts.attributeFilter != null and !attributes) {
        return error.TypeError;
    }

    // Step 6: If options["characterDataOldValue"] is true and
    // options["characterData"] is false, then throw a TypeError.
    if ((opts.characterDataOldValue orelse false) and !characterData) {
        return error.TypeError;
    }

    // Get the target node's NodeBase via instance_bridge for registering the observer
    const target_nodebase = instance_bridge.getNodeBase(@ptrCast(target));
    log.debug("[MO_OBSERVE] target_nodebase={?*}\n", .{target_nodebase});

    // The filter's strings belong to the binding and die with this call; the
    // registration keeps the observer's own copy. The observer tracks every
    // copy, so one a failed registration never used is still freed by
    // disconnect() or the observer's teardown.
    const attribute_filter: ?[]const []const u8 = if (opts.attributeFilter) |filter|
        try internal.keepFilter(filter)
    else
        null;

    const reg_options = RegisteredObserver.Options{
        .child_list = childList,
        .attributes = attributes,
        .character_data = characterData,
        .subtree = opts.subtree orelse false,
        .attribute_old_value = opts.attributeOldValue orelse false,
        .character_data_old_value = opts.characterDataOldValue orelse false,
        .attribute_filter = attribute_filter,
    };

    // Step 7: For each registered of target's registered observer list,
    // if registered's observer is this, update its options
    if (target_nodebase) |nodebase| {
        var found_existing = false;
        const observer_handle = handles.anyopaqueToMutationObserver(@ptrCast(instance));
        const instance_ptr: *anyopaque = @ptrCast(instance);

        var entries = nodebase.registeredObservers();
        while (entries.next()) |registered| {
            // Check if this registered observer belongs to this
            // MutationObserver. A transient one is not "registered" in
            // this sense: it is a copy that lasts until the next notify,
            // and Blink and Gecko keep them out of this lookup too, so
            // re-observing a removed node registers it for good.
            if (registered.transient_source != null) continue;
            if (handles.mutationObserverToAnyopaque(registered.observer) != instance_ptr) continue;
            // Step 7.1: "For each node of this's node list, remove all
            // transient registered observers whose source is registered
            // from node's registered observer list." They sit on the nodes
            // removed from under target, never on target's own list.
            removeTransientsWhere(instance, internal, nodebase);
            // Step 7.2: "Set registered's options to options" - in place:
            // the registration keeps its place in the list (WebKit's
            // MutationObserverRegistration::resetObservation).
            const replaced_filter = registered.options.attribute_filter;
            registered.observer_generation = runtime.SlabAllocator.generationOf(instance);
            registered.options = reg_options;
            if (replaced_filter) |filter| internal.releaseFilter(filter);
            found_existing = true;
            break;
        }

        // Step 8: If not found, append a new registered observer
        if (!found_existing) {
            if (observer_handle) |obs_handle| {
                _ = nodebase.appendRegisteredObserver(.{
                    .observer = obs_handle,
                    .observer_generation = runtime.SlabAllocator.generationOf(instance),
                    .options = reg_options,
                }) catch return error.OutOfMemory;
                // Registered: the walk keeps this observer from the target
                // (dom.wrapper_tracing.traceNodeValues) in a full
                // collection, and its wrapper is kept by young ones from its
                // first registration (`wrapper_kept_in_young_collections`).
                dom_module.wrapper_tracing.noteNodeHoldsValues(target, nodebase);
                setYoungKeep(instance, internal, true);
            }
        }
    } else {
        // Not a node with a tree position: there is nothing to register on.
        return;
    }

    // Step 8's other half: "Append a weak reference to target to this's node
    // list", once per node.
    const target_in_list = for (internal.node_list.items) |weak| {
        if (namesNode(weak, target)) break true;
    } else false;
    if (!target_in_list) {
        // Every node made through the WebIDL layer has its Instance beside
        // its NodeBase; a WeakRef has nothing else to compare.
        if (WeakNode.of(target_nodebase.?)) |weak| {
            internal.node_list.append(internal.allocator, weak) catch return error.OutOfMemory;
        }
    }
}

/// Remove every registration whose observer is `instance` from the nodes in
/// its node list that are still alive, and empty the list. The first step of
/// disconnect(), and the observer's own teardown.
fn unregisterFromNodes(instance: *runtime.Instance, internal: *InternalState) void {
    const instance_ptr: *anyopaque = @ptrCast(instance);
    for (internal.node_list.items) |weak| {
        const nodebase = liveNode(weak) orelse continue;
        var entries = nodebase.registeredObservers();
        while (entries.next()) |registered| {
            if (handles.mutationObserverToAnyopaque(registered.observer) == instance_ptr) {
                nodebase.removeRegisteredObserver(registered);
            }
        }
    }
    internal.node_list.clearRetainingCapacity();
    // And the transient copies, which borrow this observer's attribute
    // filters: Blink's disconnect clears them with the registrations.
    removeTransientsWhere(instance, internal, null);
}

/// Take this observer's transient registered observers - those whose source
/// is `source`, or all of them when it is null - off the nodes that list
/// them.
fn removeTransientsWhere(instance: *runtime.Instance, internal: *InternalState, source: ?*const anyopaque) void {
    const instance_ptr: *anyopaque = @ptrCast(instance);
    var kept: usize = 0;
    for (internal.transient_nodes.items) |weak| {
        var still_listed = false;
        if (liveNode(weak)) |nodebase| {
            var entries = nodebase.registeredObservers();
            while (entries.next()) |registered| {
                const mine = registered.transient_source != null and
                    handles.mutationObserverToAnyopaque(registered.observer) == instance_ptr;
                if (mine and (source == null or registered.transient_source == source)) {
                    nodebase.removeRegisteredObserver(registered);
                    continue;
                }
                if (mine) still_listed = true;
            }
        }
        if (still_listed) {
            internal.transient_nodes.items[kept] = weak;
            kept += 1;
        }
    }
    internal.transient_nodes.shrinkRetainingCapacity(kept);
}

/// `dom.observer_registrations`: DOM "remove" step 15 appended a transient
/// registered observer of this observer to `node`'s list.
fn transientAddedHook(observer: *runtime.Instance, generation: u64, node: *runtime.Instance) void {
    if (runtime.SlabAllocator.generationOf(observer) != generation) return;
    const state = observer.getState(State);
    const internal_ptr = state.own._internal orelse return;
    const internal: *InternalState = @ptrCast(@alignCast(internal_ptr));
    for (internal.transient_nodes.items) |weak| {
        if (namesNode(weak, node)) return;
    }
    const nodebase = instance_bridge.getNodeBase(@ptrCast(node)) orelse return;
    // The node keeps the observer it lists now (the walk's
    // traceNodeValues).
    dom_module.wrapper_tracing.noteNodeHoldsValues(node, nodebase);
    setYoungKeep(observer, internal, true);
    const weak = WeakNode.of(nodebase) orelse return;
    internal.transient_nodes.append(internal.allocator, weak) catch {};
}

/// Keep, or stop keeping, the observer's wrapper through young-generation
/// collections (`InternalState.wrapper_kept_in_young_collections`): one
/// engine call per change, none when it is already so.
fn setYoungKeep(instance: *runtime.Instance, internal: *InternalState, keep: bool) void {
    if (internal.wrapper_kept_in_young_collections == keep) return;
    engine.keepWrapperInYoungCollections(instance, keep);
    internal.wrapper_kept_in_young_collections = keep;
}

/// The keep ends once no node lists the observer: its node list and its
/// transient node set are both empty.
fn releaseYoungKeepIfUnlisted(instance: *runtime.Instance, internal: *InternalState) void {
    if (internal.node_list.items.len != 0 or internal.transient_nodes.items.len != 0) return;
    setYoungKeep(instance, internal, false);
}

/// Whether `weak` still names `instance`: the same Instance, at the slab
/// generation it was taken at. A field compare, not WeakRef.get's walk to
/// the root: a list entry is taken off by its node's teardown.
fn namesNode(weak: WeakNode, instance: *const runtime.Instance) bool {
    return weak.instance == instance and runtime.SlabAllocator.generationOf(weak.instance) == weak.generation;
}

/// The tree node `weak` names while its node lives - by the slab generation,
/// then through the instance bridge, which forgets a node in Node.deinit
/// before its NodeBase is freed (the net a teardown sweep's order needs:
/// docs/lessons/debugging-a-nodes-slab-generation-can-outlive-its-nodebase.md).
fn liveNode(weak: WeakNode) ?*NodeBase {
    if (runtime.SlabAllocator.generationOf(weak.instance) != weak.generation) return null;
    return instance_bridge.getNodeBase(@ptrCast(@constCast(weak.instance)));
}

/// `dom.observer_registrations`: "notify mutation observers" step 6.3 - "for
/// each node of mo's node list, remove all transient registered observers
/// whose observer is mo from node's registered observer list."
fn removeTransientsHook(observer: *runtime.Instance) void {
    const state = observer.getState(State);
    const internal_ptr = state.own._internal orelse return;
    const internal: *InternalState = @ptrCast(@alignCast(internal_ptr));
    removeTransientsWhere(observer, internal, null);
    releaseYoungKeepIfUnlisted(observer, internal);
}

/// `dom.observer_registrations`: `node` is going away while this observer is
/// registered on it. Forget it; with no node left, stop holding itself.
fn nodeReleasedHook(observer: *runtime.Instance, generation: u64, node: *runtime.Instance) void {
    // The teardown sweep may have freed the observer first.
    if (runtime.SlabAllocator.generationOf(observer) != generation) return;
    const state = observer.getState(State);
    const internal_ptr = state.own._internal orelse return;
    const internal: *InternalState = @ptrCast(@alignCast(internal_ptr));

    var i: usize = 0;
    while (i < internal.node_list.items.len) {
        if (internal.node_list.items[i].instance == node) {
            _ = internal.node_list.swapRemove(i);
            continue;
        }
        i += 1;
    }
    i = 0;
    while (i < internal.transient_nodes.items.len) {
        if (internal.transient_nodes.items[i].instance == node) {
            _ = internal.transient_nodes.swapRemove(i);
            continue;
        }
        i += 1;
    }
    // A node's teardown (Node.releaseNodeBase, through
    // dom.observer_registrations.releaseList): a deferred teardown slice or
    // a collected wrapper's finalizer at the agent's safe point - never
    // inside the collector - or the Browser's final sweep, after the engine
    // is gone, where the engine operation does nothing.
    releaseYoungKeepIfUnlisted(observer, internal);
}

/// DOM §7.1 - MutationObserver.disconnect()
///
/// Stops observer from observing any mutations. Until the observe() method
/// is used again, observer's callback will not be invoked.
///
/// Spec: https://dom.spec.whatwg.org/#dom-mutationobserver-disconnect
pub fn call_disconnect(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance);

    // Step 1: "For each node of this's node list, remove any registered
    // observer from node's registered observer list for which this is the
    // observer."
    unregisterFromNodes(instance, internal);

    // Step 2: Empty this's record queue after freeing records we own.
    internal.record_queue.freeRecords();

    // No registration is left to use a filter.
    internal.releaseAllFilters();

    // No node lists it now but a transient registration's.
    releaseYoungKeepIfUnlisted(instance, internal);
}

/// DOM §7.1 - MutationObserver.takeRecords()
///
/// Empties the record queue and returns what was in there.
///
/// Spec: https://dom.spec.whatwg.org/#dom-mutationobserver-takerecords
pub fn call_takeRecords(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance);

    // Step 1: Let records be a clone of this's record queue.
    // Step 2: Empty this's record queue.
    // Together a move. The pending targets go with the records, and are let
    // go once the records are the script's - after the sequence is made, as
    // WebKit's takeRecords hands its `m_pendingTargets` out with the records
    // (TakenRecords) until the binding has converted them.
    var taken = internal.record_queue.take();
    defer taken.deinit();
    const records = taken.records.items;
    // Traced from the observer until the sequence holds them (P6).
    internal.delivering = records;
    defer internal.delivering = &.{};

    // Step 3: Return records - as a sequence<MutationRecord>, an Array of the
    // current realm. Wrapping hands each record to the engine, exactly as
    // `invokeCallback` does for the callback's first argument; the wrapper
    // cache owns them from here.
    const array = engine.createSequenceOfPlatformObjects(engine.currentRealm() orelse instance.ctx, records) catch |err| {
        freeUnwrapped(records);
        return err;
    };
    // OWNED: the binding takes it.
    return array.take();
}

// ============================================================================
// Internal methods (for mutation algorithms)
// ============================================================================

/// dom.observer_registrations: this observer's creation index, which "notify
/// mutation observers" step 2 orders the pending observers by.
fn creationIndexOf(instance: *runtime.Instance) u64 {
    return getInternal(instance).creation_index;
}

/// dom.observer_registrations: this observer's record queue, which "queue a
/// mutation record" enqueues to and "notify mutation observers" empties.
fn recordQueueOf(instance: *runtime.Instance) *RecordQueue {
    return &getInternal(instance).record_queue;
}

/// Invoke the observer's callback with the given mutation records
///
/// This is called by the notify mutation observers algorithm to actually
/// execute the JavaScript callback. Records ownership is transferred to this
/// function which will clean them up after the callback returns.
///
/// Spec: https://dom.spec.whatwg.org/#notify-mutation-observers step 6.4
///
/// dom.observer_registrations: the notify algorithm reaches it there.
fn invokeCallback(instance: *runtime.Instance, records: []const *runtime.Instance) !void {
    std.log.debug("[MutationObserver.invokeCallback] Called with {} records", .{records.len});

    const internal = getInternal(instance);
    const realm = instance.ctx;

    // No callback - clean up records.
    // A collected callback (no trace reached its observer) delivers nothing.
    const traced = internal.callback orelse {
        for (records) |record| runtime.Instance.deinit(record);
        return;
    };
    if (traced.hold.isEmpty()) {
        for (records) |record| runtime.Instance.deinit(record);
        return;
    }
    // BORROWED from the hold, which outlives the call (the observer is
    // pending, and the call retains what it invokes).
    const callback = traced.asFunction();

    // The records are handed to the generated invoker, which makes them a
    // sequence<MutationRecord> in the callback's realm and world (WebIDL
    // invoke steps 5 and 10) - each wrap hands a record to its wrapper cache.
    // After the call, on every path, the records nothing wrapped are freed
    // (dom.callback_sequences.HandedObjects); a failed wrap fails the call.
    var handed: dom_module.callback_sequences.HandedObjects = undefined;
    handed.init(internal.allocator, records) catch |err| {
        dom_module.callback_sequences.HandedObjects.freeAllUnhanded(records);
        return err;
    };
    defer handed.end();
    // Traced from the observer while the invoker converts them (P6): a
    // collection a wrap starts finds them nowhere else. Cleared before
    // `handed.end()` frees what is left.
    internal.delivering = records;
    defer internal.delivering = &.{};

    // Step 6.4: "invoke mo's callback with « records, mo », "report", and
    // mo" - the observer is the callback this value as well as its second
    // argument. What the callback throws is reported for the global of its
    // associated realm, and does not stop the other observers.
    const returned = try callbacks.call.MutationCallback.invoke(realm, &callback, .{ .value = .{ .instance = instance } }, .{
        .mutations = records,
        .observer = instance,
    }, .{ .report = .{ .report = reportException, .host = realm } }, internal.allocator);
    switch (returned) {
        .normal => |held| held.release(internal.allocator),
        .throw => |thrown| thrown.release(),
    }
}

/// After a sequence of `records` could not be made: free the records it did
/// not wrap. Wrapping goes record by record, and a record wrapped before the
/// failure is the wrapper cache's, which frees it with its wrapper - freeing
/// it here too was a double free (lane leaks6).
fn freeUnwrapped(records: []const *runtime.Instance) void {
    for (records) |record| {
        if (!engine.hasWrapper(record)) runtime.Instance.deinit(record);
    }
}

/// HTML "report an exception" for the global of the realm the engine names -
/// the callback's associated realm - or else the observer's (`host`).
fn reportException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const observer_realm: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse observer_realm;
    const record = realm.getRealm() orelse return;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return));
    // Step 2's error information is the engine's, extracted where the
    // exception was thrown: a thrown value that is not an Error carries no
    // position of its own to extract it from again.
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = @import("html").report_exception.reportErrorInfo(global, &extracted, .{});
}
