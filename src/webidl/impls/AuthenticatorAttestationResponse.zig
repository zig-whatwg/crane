//! Implementation for AuthenticatorAttestationResponse interface
//!
//! WebAuthn Level 3 5.2.1: a new credential's attestation object (6.5.4),
//! with "easily accessing credential data" (5.2.1.1): its authenticator data,
//! its public key as SPKI and its algorithm, and the [[transports]] of the
//! authenticator that made it. Construction argument `attestation_response`
//! (a credentials.client.AttestationResponseData).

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
const AuthenticatorAttestationResponse = interfaces.AuthenticatorAttestationResponse;

pub const State = AuthenticatorAttestationResponse.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
};

pub const construction_args = .{"attestation_response"};

pub const InternalState = struct {
    arena: std.heap.ArenaAllocator,
    data: client.AttestationResponseData,
    /// attestationObject ([SameObject]).
    attestation_object: client.SameObjectBuffer = .{},

    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        internal.attestation_object.trace(tracer);
    }
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "attestation_response")) return;
    const given: client.AttestationResponseData = args.attestation_response;
    const internal = try allocator.create(InternalState);
    errdefer allocator.destroy(internal);
    internal.* = .{ .arena = std.heap.ArenaAllocator.init(allocator), .data = undefined };
    errdefer internal.arena.deinit();
    const a = internal.arena.allocator();
    const transports = try a.alloc([]const u8, given.transports.len);
    for (given.transports, transports) |t, *slot| slot.* = try a.dupe(u8, t);
    internal.data = .{
        .attestation_object = try a.dupe(u8, given.attestation_object),
        .authenticator_data = try a.dupe(u8, given.authenticator_data),
        .transports = transports,
        .public_key = if (given.public_key) |k| try a.dupe(u8, k) else null,
        .public_key_algorithm = given.public_key_algorithm,
    };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    engine.forgetUnwrappedTracedOwner(instance);
    const internal = state.own._internal orelse return;
    internal.attestation_object.release();
    const allocator = internal.arena.child_allocator;
    internal.arena.deinit();
    allocator.destroy(internal);
    state.own._internal = null;
}

/// Getter for attestationObject ([SameObject]).
pub fn get_attestationObject(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.attestation_object.get(instance, internal.data.attestation_object);
}

/// getPublicKey() (5.2.1.1): a new ArrayBuffer of the credential public
/// key's SubjectPublicKeyInfo, or null for an algorithm the user agent does
/// not understand.
pub fn call_getPublicKey(instance: *runtime.Instance) anyerror!?runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const key = internal.data.public_key orelse return null;
    return try client.newArrayBuffer(engine.currentRealm() orelse instance.ctx, key);
}

/// getTransports() (5.2.1): [[transports]], a new sequence.
pub fn call_getTransports(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const text = try std.json.Stringify.valueAlloc(instance.ctx.allocator, internal.data.transports, .{});
    defer instance.ctx.allocator.free(text);
    return (try engine.parseJsonToValue(engine.currentRealm() orelse instance.ctx, text)).take();
}

/// getPublicKeyAlgorithm() (5.2.1.1): the credential public key's COSE
/// algorithm identifier.
pub fn call_getPublicKeyAlgorithm(instance: *runtime.Instance) anyerror!typedefs.COSEAlgorithmIdentifier {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.data.public_key_algorithm;
}

/// getAuthenticatorData() (5.2.1.1): a new ArrayBuffer of the attestation
/// object's authData.
pub fn call_getAuthenticatorData(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return client.newArrayBuffer(engine.currentRealm() orelse instance.ctx, internal.data.authenticator_data);
}
