//! Implementation for PromiseRejectionEvent interface
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#promiserejectionevent
//! HTML Standard §8.1.4.7 Unhandled promise rejections
//!
//! Fired at the global as "unhandledrejection" and "rejectionhandled" by the
//! promise rejection tracker (src/html/rejected_promises.zig), and constructible
//! from script.
//!
//! This was the codegen stub until now: the constructor ignored its arguments,
//! both getters threw NotImplemented, and `init` never set up the Event state -
//! so even `new PromiseRejectionEvent(...)` produced an event dispatchEvent
//! rejected as uninitialized.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const performance_timeline = @import("dom").performance_timeline;
const engine = @import("engine");
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;
const PromiseRejectionEvent = interfaces.PromiseRejectionEvent;

pub const State = PromiseRejectionEvent.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state: the two attributes, held by this event (OWNED) - the
/// values arrive borrowed from their owners (a dictionary member's is the
/// conversion's; the tracker's is the tracker's), so storing them as they came
/// would leave the getters reading values someone else releases.
pub const InternalState = struct {
    /// The promise this notification is about (required by the init dict).
    promise: ?engine.TracedValueHold = null,
    /// The rejection reason, or null for undefined.
    reason: ?engine.TracedValueHold = null,

    /// VTable.trace_held_nodes (lane rc9 items 11-12): trace promise and
    /// reason holds from this event's wrapper (or unwrapped-owner registry).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        if (internal.promise) |h| h.trace(tracer);
        if (internal.reason) |h| h.trace(tracer);
    }
};

const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

/// Process-wide hook installation (called once at process start by
/// crane.Process): the promise rejection tracker's record of a discarded
/// global - its about-to-be-notified list and outstanding set - goes with it
/// (html.rejected_promises.globalDiscarded, a global teardown step: a
/// Window the next document reuses keeps its record). Lane hleakoac1: the
/// record's promise and reason roots kept a closed popup's detached realm,
/// Window and record alive for its Browser's life.
pub fn installHooks() void {
    @import("dom").unloading_cleanup.installGlobalTeardown(&@import("html").rejected_promises.globalDiscarded);
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    engine.forgetUnwrappedTracedOwner(instance);
    if (state.own._internal) |internal| {
        if (internal.promise) |value| value.release();
        if (internal.reason) |value| value.release();
        runtime.arenaOf(instance).destroy(InternalState, internal);
        state.own._internal = null;
    }
    // Event's own resources (type string, internal state).
    interfaces.Event.deinit(instance);
}

/// Constructor implementation
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#promiserejectionevent
/// The event constructing steps (DOM "inner event creation steps"): the Event
/// attributes from EventInit, then promise and reason from the dictionary.
pub fn call_constructor(instance: *runtime.Instance, @"type": runtime.DOMString, eventInitDict: dictionaries.PromiseRejectionEventInit) !void {
    const ctx = instance.ctx;
    const state = instance.getState(State);

    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = .{};
    state.own._internal = internal;

    // Event base attributes (state.base.own), as ErrorEvent sets them.
    const event_init = eventInitDict.base;
    state.base.own.type = try @"type".clone(ctx.allocator);
    state.base.own.bubbles = event_init.bubbles orelse false;
    state.base.own.cancelable = event_init.cancelable orelse false;
    state.base.own.composed = event_init.composed orelse false;
    state.base.own.cancelBubble = false;
    state.base.own.returnValue = true;
    state.base.own.defaultPrevented = false;
    // DOM inner event creation step 3: relative to the relevant global.
    state.base.own.timeStamp = performance_timeline.now(instance.ctx) orelse 0;

    internal.promise = try hold(instance, ctx, eventInitDict.promise);
    if (eventInitDict.reason) |reason| internal.reason = try hold(instance, ctx, reason);

    // Without the initialized flag dispatchEvent throws InvalidStateError.
    try webidl.utils.initEventBase(&state.base.own, runtime.arenaOf(instance), ctx.allocator);
}

/// This event's own traced hold on `value` (borrowed), or null for undefined -
/// the attributes' initial value. A platform object is held as its wrapper in
/// its relevant realm; `realm` is the event's.
fn hold(owner: *runtime.Instance, realm: runtime.Context, value: runtime.JSValue) !?engine.TracedValueHold {
    if (value == .undefined) return null;
    return try engine.keepValueTracedFor(owner, if (value == .instance) value.instance.ctx else realm, value);
}

/// Getter for promise
/// Spec: "The promise attribute must return the value it was initialized to."
pub fn get_promise(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return runtime.JSValue.jsUndefined;
    // The event keeps it; the binding gets a hold of its own.
    if (internal.promise) |value| return (try engine.retainValue(instance.ctx, value.value())).take();
    return runtime.JSValue.jsUndefined;
}

/// Getter for reason
/// Spec: "The reason attribute must return the value it was initialized to."
pub fn get_reason(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return runtime.JSValue.jsUndefined;
    if (internal.reason) |value| return (try engine.retainValue(instance.ctx, value.value())).take();
    return runtime.JSValue.jsUndefined;
}
