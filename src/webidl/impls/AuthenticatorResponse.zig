//! Implementation for AuthenticatorResponse interface
//!
//! WebAuthn Level 3 5.2: the client data a ceremony's authenticator signed
//! over, as its JSON-compatible serialization (5.8.1.1). Made by
//! PublicKeyCredential's `response` getter with the construction argument
//! `client_data_json`; its subclasses add their own.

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
const AuthenticatorResponse = interfaces.AuthenticatorResponse;

pub const State = AuthenticatorResponse.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
};

pub const construction_args = .{"client_data_json"};

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    client_data_json: []u8,
    /// clientDataJSON ([SameObject]).
    buffer: client.SameObjectBuffer = .{},

    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        internal.buffer.trace(tracer);
    }
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "client_data_json")) return;
    const internal = try allocator.create(InternalState);
    errdefer allocator.destroy(internal);
    internal.* = .{ .allocator = allocator, .client_data_json = try allocator.dupe(u8, args.client_data_json) };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    engine.forgetUnwrappedTracedOwner(instance);
    const internal = state.own._internal orelse return;
    internal.buffer.release();
    internal.allocator.free(internal.client_data_json);
    internal.allocator.destroy(internal);
    state.own._internal = null;
}

/// Getter for clientDataJSON ([SameObject]).
pub fn get_clientDataJSON(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.buffer.get(instance, internal.client_data_json);
}
