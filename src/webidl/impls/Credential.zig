//! Implementation for Credential interface
//!
//! Credential Management Level 1 2.2: a credential's id, and its interface
//! object's [[type]] slot - "public-key" for a PublicKeyCredential, the one
//! Credential Crane makes (src/credentials/client.zig). Both are given when
//! the object is made (construction argument `credential`).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const engine = @import("engine");
const credentials = @import("credentials");
const Credential = interfaces.Credential;

pub const State = Credential.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
};

/// The construction argument: a credentials.client.Credential.
pub const construction_args = .{"credential"};

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// 2.2 `id`: for a PublicKeyCredential, the base64url encoding of its
    /// [[identifier]] (WebAuthn 5.1). Owned.
    id: []u8,
    /// The interface object's [[type]]. Static.
    type: []const u8,
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "credential")) return;
    const given: credentials.client.Credential = args.credential;
    const internal = try allocator.create(InternalState);
    errdefer allocator.destroy(internal);
    internal.* = .{ .allocator = allocator, .id = try allocator.dupe(u8, given.id), .type = given.type };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    internal.allocator.free(internal.id);
    internal.allocator.destroy(internal);
    state.own._internal = null;
}

/// Getter for id.
pub fn get_id(instance: *runtime.Instance) anyerror!runtime.USVString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The binding frees the string it is handed.
    return instance.ctx.allocator.dupe(u8, internal.id);
}

/// Getter for type: the interface object's [[type]].
pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return runtime.DOMString.initInterned(internal.type);
}

/// Credential.isConditionalMediationAvailable(): Credential's default
/// resolves with false (2.2).
pub fn call_static_isConditionalMediationAvailable(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const realm = engine.currentRealm() orelse instance.ctx;
    return (try engine.createResolvedPromise(realm, runtime.JSValue.fromBoolean(false))).take();
}
