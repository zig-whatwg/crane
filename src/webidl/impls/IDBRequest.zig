//! IndexedDB 4.1 request attributes and completion state.
const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");

pub const State = interfaces.IDBRequest.State;
pub const ImplError = error{InvalidStateError};
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    done: bool = false,
    result: runtime.JSValue = .jsUndefined,
    serialized_result: ?[]u8 = null,
    exception: ?*runtime.Instance = null,
    transaction: ?*runtime.Instance = null,
    transaction_realm: ?runtime.Context = null,
};

pub fn installHooks() void {
    dom.indexeddb.installRequests(.{ .set_pending = setPending, .set_source = setSource, .complete_serialized = completeSerialized, .get_the_parent = getParent, .complete = completeRequest, .set_transaction = setTransaction });
}

pub fn init(allocator: std.mem.Allocator, comptime StateType: type, vtable: *const runtime.VTable, ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.EventTarget.initWithState(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);
    const state = instance.getState(State);
    state.own._internal = null;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    state.own._internal = internal;
    return instance;
}

pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.serialized_result) |bytes| internal.allocator.free(bytes);
        engine.forgetTracedChild(instance, .{ .name = "idb.result" });
        engine.forgetTracedChild(instance, .{ .name = "idb.error" });
        engine.forgetTracedChild(instance, .{ .name = "idb.transaction" });
        engine.forgetTracedChild(instance, .{ .name = "idb.source" });
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    interfaces.EventTarget.deinit(instance);
}

fn completeRequest(instance: *runtime.Instance, result: runtime.JSValue, exception: ?*runtime.Instance) !void {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    if (internal.serialized_result) |bytes| internal.allocator.free(bytes);
    internal.serialized_result = null;
    engine.forgetTracedChild(instance, .{ .name = "idb.result" });
    // 5.6.5.6: keep the operation's result itself, including arrays containing
    // IDBRecords. Serializing it again would discard identity or reject records.
    // The edges first (lane traceerr1): a result or an error the request
    // could not keep fails the step before the request names it.
    switch (result) {
        .instance => |child| try engine.traceChildChecked(instance, child, .{ .name = "idb.result" }),
        .undefined, .null, .number, .boolean => {},
        else => try engine.traceValueChecked(instance, result, .{ .name = "idb.result" }),
    }
    if (exception) |child| {
        try engine.traceChildChecked(instance, child, .{ .name = "idb.error" });
    } else engine.forgetTracedChild(instance, .{ .name = "idb.error" });
    internal.result = switch (result) {
        .undefined, .null, .number, .boolean, .instance => result,
        else => .jsUndefined,
    };
    internal.exception = exception;
    internal.done = true;
}

fn setTransaction(instance: *runtime.Instance, transaction: ?*runtime.Instance) void {
    const internal = instance.getState(State).own._internal orelse return;
    engine.forgetTracedChild(instance, .{ .name = "idb.transaction" });
    // A transaction the request could not keep is not its transaction (lane
    // traceerr1): it would read one a collection freed; it reads null.
    const kept: ?*runtime.Instance = if (transaction) |child| (if (engine.traceChildChecked(instance, child, .{ .name = "idb.transaction" })) |_| child else |_| null) else null;
    internal.transaction = kept;
    internal.transaction_realm = if (kept) |child| child.ctx else null;
}

pub fn get_result(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    // Result getter step 1: a pending request has no observable result.
    if (!internal.done) return error.InvalidStateError;
    // Step 2: errors have undefined as their result; the binding owns its hold.
    return readResult(instance, internal);
}
pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    // Error getter step 1, then step 2.
    if (!internal.done) return error.InvalidStateError;
    return internal.exception;
}
pub fn get_source(instance: *runtime.Instance) anyerror!?runtime.JSValue {
    if (instance.getState(State).own._internal == null or !instance.ctx.hasEngine()) return error.InvalidStateError;
    // ED 4.1: return the associated JS object even when retirement has
    // severed its wrapper from its native Instance (protocol contract).
    return if (engine.tracedValue(instance, .{ .name = "idb.source" })) |value| value.take() else null;
}
pub fn get_transaction(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    return liveTransaction(internal);
}
pub fn get_readyState(instance: *runtime.Instance) anyerror!enums.IDBRequestReadyState {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    return if (internal.done) ._done_ else ._pending_;
}

fn getParent(instance: *runtime.Instance) ?*runtime.Instance {
    return liveTransaction(instance.getState(State).own._internal orelse return null);
}

fn liveTransaction(internal: *const InternalState) ?*runtime.Instance {
    const realm = internal.transaction_realm orelse return null;
    // Deviation (integrator Q25, 2026-10-03): these typed Instance results
    // cannot return the severed wrapper. Use null until reachable native
    // Instances survive realm retirement; never inspect a freed pointer.
    return if (realm.hasEngine()) internal.transaction else null;
}

/// 4.1 result getter: repeated reads return the same value, with a traced edge
/// so a result that refers to this request does not become a rooted cycle.
fn readResult(instance: *runtime.Instance, internal: *InternalState) !runtime.JSValue {
    if (!instance.ctx.hasEngine()) return error.InvalidStateError;
    if (engine.tracedValue(instance, .{ .name = "idb.result" })) |value| return value.take();
    if (internal.serialized_result) |bytes| {
        const value = try engine.structuredDeserialize(instance.ctx, bytes);
        errdefer value.release();
        try engine.traceValueChecked(instance, value.value, .{ .name = "idb.result" });
        return value.take();
    }
    return (try engine.retainValue(instance.ctx, internal.result)).take();
}

fn setPending(instance: *runtime.Instance) void {
    (instance.getState(State).own._internal orelse return).done = false;
}
fn setSource(instance: *runtime.Instance, source: ?*runtime.Instance) void {
    if (instance.getState(State).own._internal == null) return;
    engine.forgetTracedChild(instance, .{ .name = "idb.source" });
    // traced-edges: leak-shape: the source is read back only through the edge (tracedValue), never by a native pointer, so a lost edge reads as no source
    if (source) |child| engine.traceValue(instance, .{ .instance = child }, .{ .name = "idb.source" });
}
fn completeSerialized(instance: *runtime.Instance, bytes: []const u8) !void {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const copy = try internal.allocator.dupe(u8, bytes);
    errdefer internal.allocator.free(copy);
    try completeRequest(instance, .jsUndefined, null);
    internal.serialized_result = copy;
}
