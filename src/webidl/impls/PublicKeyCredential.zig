//! Implementation for PublicKeyCredential interface
//!
//! WebAuthn Level 3 5.1: the credential a create() or get() ceremony
//! returns - its [[identifier]] (rawId), its authenticator attachment, its
//! response, and its [[clientExtensionsResults]] - and the interface
//! object's static methods. The ceremonies run in src/credentials/client.zig,
//! which makes this object with the construction argument
//! `public_key_credential` (a credentials.client.CredentialRecord) once it
//! succeeded; Credential's slots (`id`, [[type]] "public-key") are given with
//! it.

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
const PublicKeyCredential = interfaces.PublicKeyCredential;

pub const State = PublicKeyCredential.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
    EncodingError,
    NotAllowedError,
};

pub const construction_args = .{"public_key_credential"};

/// The IDL ArrayBuffer a BufferSource's `.array_buffer` arm points at.
const IdlArrayBuffer = @typeInfo(@FieldType(typedefs.BufferSource, "array_buffer")).pointer.child;

pub const InternalState = struct {
    /// The record's memory.
    arena: std.heap.ArenaAllocator,
    record: client.CredentialRecord,
    /// rawId ([SameObject]).
    raw_id: client.SameObjectBuffer = .{},
    /// The prf extension's results as the IDL ArrayBuffers
    /// getClientExtensionResults() returns in its BufferSource members
    /// (each conversion makes a new ArrayBuffer of their bytes).
    prf_first: ?IdlArrayBuffer = null,
    prf_second: ?IdlArrayBuffer = null,

    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const internal = getInternal(instance) orelse return;
        internal.raw_id.trace(tracer);
    }
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "public_key_credential")) return;
    const given: *const client.CredentialRecord = args.public_key_credential;
    const internal = try allocator.create(InternalState);
    errdefer allocator.destroy(internal);
    internal.* = .{ .arena = std.heap.ArenaAllocator.init(allocator), .record = undefined };
    errdefer internal.arena.deinit();
    internal.record = try client.copyRecord(internal.arena.allocator(), given);
    if (internal.record.extensions.prf) |prf| {
        const a = internal.arena.allocator();
        if (prf.first) |bytes| internal.prf_first = .{ .data = try a.dupe(u8, bytes), .detached = false };
        if (prf.second) |bytes| internal.prf_second = .{ .data = try a.dupe(u8, bytes), .detached = false };
    }
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    engine.forgetUnwrappedTracedOwner(instance);
    const internal = state.own._internal orelse return;
    internal.raw_id.release();
    const allocator = internal.arena.child_allocator;
    internal.arena.deinit();
    allocator.destroy(internal);
    state.own._internal = null;
}

/// Getter for rawId: the ArrayBuffer of [[identifier]] ([SameObject]).
pub fn get_rawId(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.raw_id.get(instance, internal.record.raw_id);
}

/// Getter for response: an AuthenticatorAttestationResponse for create(),
/// an AuthenticatorAssertionResponse for get(), associated with this
/// object's global. Made here, at the first read; the binding keeps it
/// ([SameObject]).
pub fn get_response(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const r = &internal.record;
    return switch (r.kind) {
        .attestation => interfaces.AuthenticatorAttestationResponse.initWith(instance.ctx.allocator, instance.ctx, .{
            .client_data_json = r.client_data_json,
            .attestation_response = client.AttestationResponseData{
                .attestation_object = r.attestation_object,
                .authenticator_data = r.authenticator_data,
                .transports = r.transports,
                .public_key = r.public_key,
                .public_key_algorithm = r.public_key_algorithm,
            },
        }),
        .assertion => interfaces.AuthenticatorAssertionResponse.initWith(instance.ctx.allocator, instance.ctx, .{
            .client_data_json = r.client_data_json,
            .assertion_response = client.AssertionResponseData{
                .authenticator_data = r.authenticator_data,
                .signature = r.signature,
                .user_handle = r.user_handle,
            },
        }),
    };
}

/// Getter for authenticatorAttachment: the attachment modality in effect
/// when the ceremony completed.
pub fn get_authenticatorAttachment(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return runtime.DOMString.initInterned(internal.record.attachment.name());
}

/// toJSON(): RegistrationResponseJSON or AuthenticationResponseJSON.
pub fn call_toJSON(instance: *runtime.Instance) anyerror!typedefs.PublicKeyCredentialJSON {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const text = try client.toJsonText(instance.ctx.allocator, &internal.record);
    defer instance.ctx.allocator.free(text);
    const realm = engine.currentRealm() orelse instance.ctx;
    return (try engine.parseJsonToValue(realm, text)).take();
}

/// getClientExtensionResults(): [[clientExtensionsResults]], each client
/// extension output (credentials/extensions.zig). Its ArrayBuffers are new
/// for each call: largeBlob's `blob` and getCredBlob handed over
/// (engine.Owned.take; the binding releases them once the object holds
/// them), prf's results IDL ArrayBuffers the conversion copies.
pub fn call_getClientExtensionResults(instance: *runtime.Instance) anyerror!dictionaries.AuthenticationExtensionsClientOutputs {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const ext = internal.record.extensions;
    const realm = instance.ctx;
    var outputs: dictionaries.AuthenticationExtensionsClientOutputs = .{};
    if (ext.cred_props) |cred_props| outputs.credProps = .{ .rk = cred_props.rk };
    if (ext.prf) |prf| {
        outputs.prf = .{ .enabled = prf.enabled };
        if (internal.prf_first) |*first| {
            outputs.prf.?.results = .{
                .first = .{ .array_buffer = first },
                .second = if (internal.prf_second) |*second| .{ .array_buffer = second } else null,
            };
        }
    }
    if (ext.cred_blob) |stored| outputs.credBlob = stored;
    // The two made here: held until both exist, then handed over.
    var blob: ?engine.Owned = null;
    errdefer if (blob) |b| b.release();
    if (ext.large_blob) |large_blob| {
        if (large_blob.blob) |bytes| blob = try engine.createArrayBuffer(realm, bytes);
    }
    var cred_blob: ?engine.Owned = null;
    errdefer if (cred_blob) |b| b.release();
    if (ext.get_cred_blob) |bytes| cred_blob = try engine.createArrayBuffer(realm, bytes);
    if (ext.large_blob) |large_blob| {
        outputs.largeBlob = .{
            .supported = large_blob.supported,
            .written = large_blob.written,
            .blob = if (blob) |b| b.take() else null,
        };
    }
    if (cred_blob) |b| outputs.getCredBlob = b.take();
    return outputs;
}

/// PublicKeyCredential.isConditionalMediationAvailable() (5.1).
pub fn call_static_isConditionalMediationAvailable(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return client.isConditionalMediationAvailable(instance);
}

/// isUserVerifyingPlatformAuthenticatorAvailable() (5.1.6).
pub fn call_static_isUserVerifyingPlatformAuthenticatorAvailable(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return client.isUserVerifyingPlatformAuthenticatorAvailable(instance);
}

/// getClientCapabilities() (5.1.7).
pub fn call_static_getClientCapabilities(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return client.getClientCapabilities(instance);
}

/// parseCreationOptionsFromJSON(options) (5.1.8): an EncodingError names a
/// value that is not base64url.
pub fn call_static_parseCreationOptionsFromJSON(instance: *runtime.Instance, options: dictionaries.PublicKeyCredentialCreationOptionsJSON) anyerror!dictionaries.PublicKeyCredentialCreationOptions {
    var converter = try client.parseConverter(instance);
    return client.parseCreationOptions(&converter, options) catch |err| switch (err) {
        error.Encoding => return encodingError(converter.failure),
        else => return err,
    };
}

/// parseRequestOptionsFromJSON(options) (5.1.9).
pub fn call_static_parseRequestOptionsFromJSON(instance: *runtime.Instance, options: dictionaries.PublicKeyCredentialRequestOptionsJSON) anyerror!dictionaries.PublicKeyCredentialRequestOptions {
    var converter = try client.parseConverter(instance);
    return client.parseRequestOptions(&converter, options) catch |err| switch (err) {
        error.Encoding => return encodingError(converter.failure),
        else => return err,
    };
}

/// The "EncodingError" DOMException "with a description of the
/// incompatible value".
fn encodingError(field: client.ParseField) anyerror {
    return switch (field) {
        inline else => |f| runtime.exception_text.fail(error.EncodingError, comptime client.ParseField.message(f)),
    };
}

/// signalUnknownCredential(options) (5.1.10.2).
pub fn call_static_signalUnknownCredential(instance: *runtime.Instance, options: dictionaries.UnknownCredentialOptions) anyerror!runtime.JSValue {
    return client.signalUnknownCredential(instance, options);
}

/// signalAllAcceptedCredentials(options) (5.1.10.3).
pub fn call_static_signalAllAcceptedCredentials(instance: *runtime.Instance, options: dictionaries.AllAcceptedCredentialsOptions) anyerror!runtime.JSValue {
    return client.signalAllAcceptedCredentials(instance, options);
}

/// signalCurrentUserDetails(options) (5.1.10.4).
pub fn call_static_signalCurrentUserDetails(instance: *runtime.Instance, options: dictionaries.CurrentUserDetailsOptions) anyerror!runtime.JSValue {
    return client.signalCurrentUserDetails(instance, options);
}
