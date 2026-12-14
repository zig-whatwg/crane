//! HTML §4.13.6: select the relevant agent and invoke its queued reactions.
const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");
const callbacks = @import("callbacks");
const dom = @import("dom");
const interfaces = @import("interfaces");
const core = @import("html_core");
const ce = dom.custom_elements;
pub const AgentState = ce.AgentState;
pub const Definition = ce.Definition;
pub const Reaction = ce.Reaction;
pub const CallbackType = ce.CallbackType;

/// The custom element reactions state of the similar-origin window agent
/// `realm` is in (HTML: "each similar-origin window agent has a custom element
/// reactions stack" and its backup element queue), made on first use:
/// [window_agent_microtask_queues] each window agent's own (html
/// AgentHost.customElementsOf; lane mtq1, GH #162), since its backup queue's
/// microtask goes into that window agent's own microtask queue. Blink:
/// CustomElementReactionStack, a Supplement<Agent>.
pub fn stateForRealm(realm: runtime.Context) ?*AgentState {
    const host: *core.agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(realm) orelse return null;
    const window_agent = host.windowAgentOfRealm(realm.window_agent_state, dom.mutation_observer_algorithms.windowAgentKeyOf(realm)) orelse return &host.custom_elements;
    return &window_agent.custom_elements;
}

/// `stateForRealm`, made by nothing: for a teardown that only takes
/// something out.
fn existingStateForRealm(realm: runtime.Context) ?*AgentState {
    const host: *core.agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(realm) orelse return null;
    return host.existingCustomElementsOf(dom.mutation_observer_algorithms.windowAgentKeyOf(realm));
}

pub fn hasDefinitions(realm: runtime.Context) bool {
    return (stateForRealm(realm) orelse return false).definition_count != 0;
}

pub fn pushConstructor(realm: runtime.Context, definition: *Definition) !*AgentState {
    const state = stateForRealm(realm) orelse return error.InvalidStateError;
    // A definition that outlived its registry has none to construct with
    // (Definition.setRegistry: teardown order only).
    const registry = definition.liveRegistry() orelse return error.InvalidStateError;
    const constructor = try engine.retainValue(realm, definition.constructorValue());
    errdefer constructor.release();
    const registry_root = try engine.retainValue(realm, .{ .instance = registry });
    errdefer registry_root.release();
    try state.pushConstructor(.{ .constructor = constructor, .registry = registry, .registry_root = registry_root, .realm = realm });
    return state;
}

pub fn activeRegistry(realm: runtime.Context, constructor: runtime.JSValue) ?*runtime.Instance {
    const state = stateForRealm(realm) orelse return null;
    var index = state.active_constructors.len;
    while (index != 0) {
        index -= 1;
        const entry = state.active_constructors.get(index).?;
        const held = entry.constructor orelse continue;
        if (engine.sameValue(realm, held.value, constructor)) return entry.registry;
    }
    return null;
}

fn relevantRealm(instance: ?*runtime.Instance) ?runtime.Context {
    return if (instance) |object| object.ctx else engine.currentRealm();
}

pub fn begin(instance: ?*runtime.Instance) runtime.CEReactions.Scope {
    const realm = relevantRealm(instance) orelse return .{};
    const agent = realm.agent orelse return .{};
    const state = stateForRealm(realm) orelse return .{};
    state.begin();
    return .{ .agent = agent, .agent_state = state };
}

pub fn end(scope: runtime.CEReactions.Scope) void {
    const state: *AgentState = @ptrCast(@alignCast(scope.agent_state orelse return));
    // [CEReactions] step 3 invokes even after abrupt completion. Empty queues
    // make no exception operation, which is the common no-definition path.
    if (!state.hasCurrentQueue()) {
        state.end({}, invokeReaction);
        return;
    }
    // Neither the receiver nor any realm survives by assumption. The engine
    // suspends the agent's pending exception while the popped queue invokes.
    const agent = scope.agent orelse invariant.fail(@src(), "a scope that runs reactions has an agent");
    var current: CurrentQueue = .{ .state = state };
    engine.withPendingExceptionSetAside(agent, CurrentQueue.invoke, &current) catch {
        // [CEReactions] step 3 pops the scope once, whatever its reactions
        // did (Blink: ~CEReactionsScope calls
        // CustomElementReactionStack::PopInvokingReactions once, then
        // rethrows what its v8::TryCatch holds - ce_reactions_scope.cc). The
        // closure pops it when it runs, so only a closure that did not run
        // leaves the pop to this path: GH #468, where a termination that began
        // in a reaction came back as an error after the closure had popped,
        // and this popped again - the open-scope assertion at depth 1, the
        // enclosing scope's queue at depth 2.
        if (current.popped) return;
        // NotSupported/termination before the closure: pop without script
        // and defer the elements until the exception unwinds.
        const schedule = state.deferCurrent() catch return;
        if (schedule) engine.queueMicrotask(agent, runBackup, state) catch state.cancelBackup();
    };
}

/// The current element queue, invoked and popped by the closure
/// withPendingExceptionSetAside runs; `popped` says whether it ran.
const CurrentQueue = struct {
    state: *AgentState,
    popped: bool = false,

    fn invoke(data: ?*anyopaque) void {
        const self: *CurrentQueue = @ptrCast(@alignCast(data orelse return));
        self.popped = true;
        self.state.end({}, invokeReaction);
    }
};

/// A queued element's record holds it with a GCReachableRef in shadow mode
/// (refcount step 5e): its wrapper rooted and one counted reference.
fn acquireRoot(_: void, element: *runtime.Instance) !ce.ElementHold {
    return ce.ElementHold.take(element);
}

fn enqueue(state: *AgentState, element: *runtime.Instance, reaction: Reaction) !void {
    const schedule = try state.enqueue({}, element, element.ctx, reaction, acquireRoot);
    ce.markEnqueued(element);
    if (!schedule) return;
    if (element.ctx.agent == null) invariant.fail(@src(), "an element that enqueues a reaction has an agent");
    // [window_agent_microtask_queues] In the element's window agent's queue
    // (engine.queueAgentMicrotask): the backup element queue is that agent's.
    engine.queueAgentMicrotask(element.ctx, runBackup, state) catch {
        // No microtask was accepted. Drop the queued work; it must not stay
        // held on a queue that no future checkpoint will visit.
        state.cancelBackup();
    };
}

fn runBackup(data: ?*anyopaque) void {
    const state: *AgentState = @ptrCast(@alignCast(data orelse return));
    state.invokeBackup({}, invokeReaction);
}

/// An Instance return is not a wrapper root. Bridge the owned constructor
/// result across CEReactions.end and the binding's return conversion. Takes
/// value on EVERY exit. A separate Owned cannot end a built-in's activity hold.
pub fn takeReturnedValue(realm: runtime.Context, value: engine.Owned) !void {
    var accepted = false;
    defer if (!accepted) value.release();
    const state = stateForRealm(realm) orelse return error.InvalidStateError;
    if (realm.agent == null) return error.InvalidStateError;
    const schedule = try state.returns.append(realm, value);
    accepted = true;
    if (schedule) engine.queueAgentMicrotask(realm, releaseReturns, state) catch |err| {
        // No callback can release this list. Drop every accepted root now and
        // reject the operation instead of exposing an unrooted Instance result.
        state.returns.releaseAll();
        return err;
    };
}

fn releaseReturns(data: ?*anyopaque) void {
    const state: *AgentState = @ptrCast(@alignCast(data orelse return));
    state.returns.releaseAll();
}

pub fn clearRealm(realm: runtime.Context) void {
    const state = existingStateForRealm(realm) orelse return;
    state.clearRealm(realm);
}

pub fn clearElement(element: *runtime.Instance) void {
    const state = existingStateForRealm(element.ctx) orelse return;
    state.clearElement(element);
}

pub fn cancelElement(element: *runtime.Instance) void {
    // endAgent may already have forgotten its host during final collection.
    const state = existingStateForRealm(element.ctx) orelse return;
    state.cancelElement(element);
}

/// Mutation hooks enqueue callbacks only for custom elements. Upgrade's
/// pre-construction callbacks use enqueueCallback with the definition directly.
pub fn callbackFromMutation(element: *runtime.Instance, kind: CallbackType, args: Reaction.CallbackArgs) void {
    const data = ce.get(element) orelse return;
    if (data.state != .custom) return;
    enqueueCallback(element, data.definition orelse return, kind, args) catch {};
}

pub fn enqueueCallback(element: *runtime.Instance, definition: *Definition, kind: CallbackType, args: Reaction.CallbackArgs) !void {
    // Enqueue a callback reaction steps 1–2: select the callback, or for a
    // missing connectedMoveCallback enqueue disconnected then connected.
    if (kind == .connected_move and definition.lifecycle_callbacks.connectedMoveCallback == null) {
        try enqueueCallback(element, definition, .disconnected, .none);
        return enqueueCallback(element, definition, .connected, .none);
    }
    const traced_callback = switch (kind) {
        .connected => definition.lifecycle_callbacks.connectedCallback,
        .disconnected => definition.lifecycle_callbacks.disconnectedCallback,
        .connected_move => definition.lifecycle_callbacks.connectedMoveCallback,
        .adopted => definition.lifecycle_callbacks.adoptedCallback,
        .attribute_changed => definition.lifecycle_callbacks.attributeChangedCallback,
        .form_associated => definition.lifecycle_callbacks.formAssociatedCallback,
        .form_reset => definition.lifecycle_callbacks.formResetCallback,
        .form_disabled => definition.lifecycle_callbacks.formDisabledCallback,
        .form_state_restore => definition.lifecycle_callbacks.formStateRestoreCallback,
    } orelse return;
    if (traced_callback.hold.isEmpty()) return;
    const callback = traced_callback.asFunction();
    // Step 3: attributeChangedCallback observes local names, in every namespace.
    if (kind == .attribute_changed) {
        const attribute = args.attribute_changed;
        var observed = false;
        for (definition.observed_attributes) |name| {
            if (std.mem.eql(u8, name, attribute.local_name)) {
                observed = true;
                break;
            }
        }
        if (!observed) return;
    }
    const state = stateForRealm(element.ctx) orelse return;
    var reaction = try Reaction.initCallback(state.allocator, element.ctx, callback, kind, args);
    errdefer reaction.deinit();
    try enqueue(state, element, reaction);
}

pub fn enqueueUpgrade(element: *runtime.Instance, definition: *Definition) !void {
    const state = stateForRealm(element.ctx) orelse return;
    var reaction = try Reaction.initUpgrade(state.allocator, definition);
    errdefer reaction.deinit();
    try enqueue(state, element, reaction);
}

fn invokeReaction(_: void, element: *runtime.Instance, reaction: *Reaction) void {
    switch (reaction.reaction_type) {
        .upgrade => {
            const realm = element.ctx;
            const exception = @import("../upgrade.zig").upgradeElement(element, reaction.definition orelse return) catch return;
            if (exception) |value| {
                defer value.release();
                if (realm.hasEngine()) reportThrown(realm, value.value);
            }
        },
        .callback => {
            const callback = reaction.callbackFunction() orelse return;
            var arguments: [4]runtime.JSValue = undefined;
            const args = switch (reaction.callback_args orelse .none) {
                .none => arguments[0..0],
                .adopted => blk: {
                    const values = reaction.adoptedValues() orelse return;
                    arguments[0] = values[0];
                    arguments[1] = values[1];
                    break :blk arguments[0..2];
                },
                .attribute_changed => |attribute| blk: {
                    arguments = .{
                        runtime.JSValue.fromStringRef(attribute.local_name),
                        stringOrNull(attribute.old_value),
                        stringOrNull(attribute.new_value),
                        stringOrNull(attribute.namespace),
                    };
                    break :blk arguments[0..4];
                },
                .form_associated => blk: {
                    arguments[0] = reaction.formValue();
                    break :blk arguments[0..1];
                },
                .form_disabled => |disabled| blk: {
                    arguments[0] = .{ .boolean = disabled };
                    break :blk arguments[0..1];
                },
                .form_state_restore => |restore| blk: {
                    arguments[0] = reaction.formValue();
                    arguments[1] = runtime.JSValue.fromStringRef(@tagName(restore.mode));
                    break :blk arguments[0..2];
                },
            };
            // Invoke reactions step 1.2.2: "Invoke callback with reaction's
            // arguments and "report", and callback this value set to
            // element" - a lifecycle callback is a Function, its arguments
            // its `any...` (the generated invoker). WebIDL invocation reports
            // a callback exception in its own realm and continues with the
            // next reaction.
            const allocator = element.ctx.allocator;
            const returned = callbacks.call.Function.invoke(element.ctx, callback, .{ .value = .{ .instance = element } }, .{ .arguments = args }, .{
                .report = .{ .report = reportException, .host = element.ctx },
            }, allocator) catch return;
            switch (returned) {
                .normal => |held| held.release(allocator),
                .throw => |thrown| thrown.release(),
            }
        },
    }
}

fn stringOrNull(value: ?[]const u8) runtime.JSValue {
    return if (value) |text| runtime.JSValue.fromStringRef(text) else .null;
}

pub fn reportException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const fallback: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse fallback;
    if (!realm.hasEngine()) return;
    const record = realm.getRealm() orelse return;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return));
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = @import("../report_exception.zig").reportErrorInfo(global, &extracted, .{});
}

pub fn reportThrown(realm: runtime.Context, value: runtime.JSValue) void {
    const allocator = realm.allocator;
    const info = engine.extractErrorInformation(realm, value, allocator) catch return;
    defer allocator.free(info.message);
    defer allocator.free(info.filename);
    reportException(realm, &info);
}
