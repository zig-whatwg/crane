//! Implementation for AuthenticatorAssertionResponse interface
//!
//! WebAuthn Level 3 5.2.2: an assertion's authenticator data, its signature
//! over authenticatorData || hash(clientDataJSON), and the user handle the
//! authenticator returned. Construction argument `assertion_response` (a
//! credentials.client.AssertionResponseData).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const engine = @import("engine");
const credentials = @import("credentials");
const client = credentials.client;
const AuthenticatorAssertionResponse = interfaces.AuthenticatorAssertionResponse;

pub const State = AuthenticatorAssertionResponse.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
};

pub const construction_args = .{"assertion_response"};

pub const InternalState = struct {
    arena: std.heap.ArenaAllocator,
    data: client.AssertionResponseData,
    /// The three [SameObject] attributes.
    authenticator_data: client.SameObjectBuffer = .{},
    signature: client.SameObjectBuffer = .{},
    user_handle: client.SameObjectBuffer = .{},

    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        internal.authenticator_data.trace(tracer);
        internal.signature.trace(tracer);
        internal.user_handle.trace(tracer);
    }
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "assertion_response")) return;
    const given: client.AssertionResponseData = args.assertion_response;
    const internal = try allocator.create(InternalState);
    errdefer allocator.destroy(internal);
    internal.* = .{ .arena = std.heap.ArenaAllocator.init(allocator), .data = undefined };
    errdefer internal.arena.deinit();
    const a = internal.arena.allocator();
    internal.data = .{
        .authenticator_data = try a.dupe(u8, given.authenticator_data),
        .signature = try a.dupe(u8, given.signature),
        .user_handle = if (given.user_handle) |h| try a.dupe(u8, h) else null,
    };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    engine.forgetUnwrappedTracedOwner(instance);
    const internal = state.own._internal orelse return;
    internal.authenticator_data.release();
    internal.signature.release();
    internal.user_handle.release();
    const allocator = internal.arena.child_allocator;
    internal.arena.deinit();
    allocator.destroy(internal);
    state.own._internal = null;
}

/// Getter for authenticatorData ([SameObject]).
pub fn get_authenticatorData(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.authenticator_data.get(instance, internal.data.authenticator_data);
}

/// Getter for signature ([SameObject]).
pub fn get_signature(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.signature.get(instance, internal.data.signature);
}

/// Getter for userHandle ([SameObject]): null when the authenticator
/// returned none.
pub fn get_userHandle(instance: *runtime.Instance) anyerror!?runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const handle = internal.data.user_handle orelse return null;
    return try internal.user_handle.get(instance, handle);
}
