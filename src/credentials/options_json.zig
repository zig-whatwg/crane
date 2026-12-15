//! WebAuthn 5.1.8 parseCreationOptionsFromJSON() and 5.1.9
//! parseRequestOptionsFromJSON(): "convert the options argument into a new,
//! identically-structured PublicKeyCredentialCreationOptions [or
//! PublicKeyCredentialRequestOptions] object, using base64url encoding to
//! decode any DOMString attributes ... that correspond to buffer source type
//! attributes", the client extension inputs included; a value that does not
//! decode is an "EncodingError" DOMException naming it.
//!
//! Everything the result points at - its strings, its ArrayBuffers' bytes -
//! is allocated in the caller's arena, which outlives the binding's
//! conversion of the returned dictionary (client.zig keeps one per Browser,
//! reset at each call). The ArrayBuffers are IDL values made in Zig: the
//! conversion makes a new ArrayBuffer of each one's bytes.

const std = @import("std");
const runtime = @import("runtime");
const dictionaries = @import("dictionaries");
const base64url = @import("base64url.zig");

const Allocator = std.mem.Allocator;
const DOMString = runtime.DOMString;
const BufferSource = @FieldType(dictionaries.PublicKeyCredentialCreationOptions, "challenge");
const IdlArrayBuffer = @typeInfo(@FieldType(BufferSource, "array_buffer")).pointer.child;

pub const Error = error{ OutOfMemory, Encoding };

/// The member whose value did not decode.
pub const Field = enum {
    challenge,
    user_id,
    exclude_credentials_id,
    allow_credentials_id,
    prf_first,
    prf_second,
    large_blob_write,

    /// The EncodingError's description of the incompatible value.
    pub fn message(comptime self: Field) []const u8 {
        return "Invalid base64url string for " ++ switch (self) {
            .challenge => "challenge",
            .user_id => "user.id",
            .exclude_credentials_id => "excludeCredentials.id",
            .allow_credentials_id => "allowCredentials.id",
            .prf_first => "the prf extension's first value",
            .prf_second => "the prf extension's second value",
            .large_blob_write => "largeBlob.write",
        } ++ ".";
    }
};

/// A conversion in progress: its arena, and the member that did not
/// decode.
pub const Converter = struct {
    a: Allocator,
    failure: Field = .challenge,

    /// A Base64URLString as the BufferSource it encodes.
    fn bytes(self: *Converter, text: DOMString, comptime field: Field) Error!BufferSource {
        const decoded = base64url.decode(self.a, text.asSlice()) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Invalid => {
                self.failure = field;
                return error.Encoding;
            },
        };
        const buffer = try self.a.create(IdlArrayBuffer);
        buffer.* = .{ .data = decoded, .detached = false };
        return .{ .array_buffer = buffer };
    }

    fn string(self: *Converter, text: DOMString) Error!DOMString {
        // Interned: the arena owns the bytes; nothing frees them one by one.
        return DOMString.initInterned(try self.a.dupe(u8, text.asSlice()));
    }

    fn optionalString(self: *Converter, text: ?DOMString) Error!?DOMString {
        return if (text) |t| try self.string(t) else null;
    }

    fn optionalUsvString(self: *Converter, text: ?runtime.USVString) Error!?runtime.USVString {
        return if (text) |t| try self.a.dupe(u8, t) else null;
    }

    fn strings(self: *Converter, list: ?[]const DOMString) Error!?[]const DOMString {
        const items = list orelse return null;
        const out = try self.a.alloc(DOMString, items.len);
        for (items, out) |item, *slot| slot.* = try self.string(item);
        return out;
    }

    fn descriptors(self: *Converter, list: ?[]const dictionaries.PublicKeyCredentialDescriptorJSON, comptime field: Field) Error!?[]const dictionaries.PublicKeyCredentialDescriptor {
        const items = list orelse return null;
        const out = try self.a.alloc(dictionaries.PublicKeyCredentialDescriptor, items.len);
        for (items, out) |item, *slot| slot.* = .{
            .type = try self.string(item.type),
            .id = try self.bytes(item.id, field),
            .transports = try self.strings(item.transports),
        };
        return out;
    }

    fn prfValues(self: *Converter, values: dictionaries.AuthenticationExtensionsPRFValuesJSON) Error!dictionaries.AuthenticationExtensionsPRFValues {
        return .{
            .first = try self.bytes(values.first, .prf_first),
            .second = if (values.second) |second| try self.bytes(second, .prf_second) else null,
        };
    }

    /// AuthenticationExtensionsClientInputsJSON's members, each to its
    /// AuthenticationExtensionsClientInputs counterpart - WebAuthn's own
    /// extensions' and the CTAP ones' (specs/supplementary/
    /// webauthn-ctap-extensions-json.idl), whether or not this client
    /// processes them, as Blink's json.cc
    /// AuthenticationExtensionsClientInputsFromJSON and Gecko's
    /// PublicKeyCredential.cpp ParseCreationOptionsFromJSON copy them.
    fn extensions(self: *Converter, json: dictionaries.AuthenticationExtensionsClientInputsJSON) Error!dictionaries.AuthenticationExtensionsClientInputs {
        var out: dictionaries.AuthenticationExtensionsClientInputs = .{};
        out.appid = try self.optionalString(json.appid);
        out.appidExclude = try self.optionalString(json.appidExclude);
        out.credProps = json.credProps;
        out.remoteClientDataJSON = try self.optionalString(json.remoteClientDataJSON);
        // FIDO CTAP credProtect, hmac-secret (create), minPinLength and
        // credBlob's getCredBlob. A member the input leaves out stays unset,
        // and the conversion to script writes CTAP's default for
        // enforceCredentialProtectionPolicy (false), as Blink's does.
        out.credentialProtectionPolicy = try self.optionalUsvString(json.credentialProtectionPolicy);
        out.enforceCredentialProtectionPolicy = json.enforceCredentialProtectionPolicy;
        out.hmacCreateSecret = json.hmacCreateSecret;
        out.minPinLength = json.minPinLength;
        out.getCredBlob = json.getCredBlob;
        if (json.prf) |prf| {
            var inputs: dictionaries.AuthenticationExtensionsPRFInputs = .{};
            if (prf.eval) |values| inputs.eval = try self.prfValues(values);
            if (prf.evalByCredential) |entries| {
                const Entry = @typeInfo(@typeInfo(@FieldType(dictionaries.AuthenticationExtensionsPRFInputs, "evalByCredential")).optional.child).pointer.child;
                const out_entries = try self.a.alloc(Entry, entries.len);
                for (entries, out_entries) |entry, *slot| slot.* = .{
                    // The record's keys are DOMStrings, kept as they are.
                    .key = try self.string(entry.key),
                    .value = try self.prfValues(entry.value),
                };
                inputs.evalByCredential = out_entries;
            }
            out.prf = inputs;
        }
        if (json.largeBlob) |large_blob| {
            out.largeBlob = .{
                .support = try self.optionalString(large_blob.support),
                .read = large_blob.read,
                .write = if (large_blob.write) |write| try self.bytes(write, .large_blob_write) else null,
            };
        }
        return out;
    }
};

/// 5.1.8: PublicKeyCredentialCreationOptionsJSON to
/// PublicKeyCredentialCreationOptions.
pub fn creationOptions(c: *Converter, json: dictionaries.PublicKeyCredentialCreationOptionsJSON) Error!dictionaries.PublicKeyCredentialCreationOptions {
    const params = try c.a.alloc(dictionaries.PublicKeyCredentialParameters, json.pubKeyCredParams.len);
    for (json.pubKeyCredParams, params) |param, *slot| slot.* = .{ .type = try c.string(param.type), .alg = param.alg };
    var selection: ?dictionaries.AuthenticatorSelectionCriteria = null;
    if (json.authenticatorSelection) |s| selection = .{
        .authenticatorAttachment = try c.optionalString(s.authenticatorAttachment),
        .residentKey = try c.optionalString(s.residentKey),
        .requireResidentKey = s.requireResidentKey,
        .userVerification = try c.optionalString(s.userVerification),
    };
    return .{
        .rp = .{
            .base = .{ .name = try c.string(json.rp.base.name) },
            .id = try c.optionalString(json.rp.id),
        },
        .user = .{
            .base = .{ .name = try c.string(json.user.name) },
            .id = try c.bytes(json.user.id, .user_id),
            .displayName = try c.string(json.user.displayName),
        },
        .challenge = try c.bytes(json.challenge, .challenge),
        .pubKeyCredParams = params,
        .timeout = json.timeout,
        .excludeCredentials = try c.descriptors(json.excludeCredentials, .exclude_credentials_id),
        .authenticatorSelection = selection,
        .hints = try c.strings(json.hints),
        .attestation = try c.optionalString(json.attestation),
        .attestationFormats = try c.strings(json.attestationFormats),
        .extensions = if (json.extensions) |e| try c.extensions(e) else null,
    };
}

/// 5.1.9: PublicKeyCredentialRequestOptionsJSON to
/// PublicKeyCredentialRequestOptions.
pub fn requestOptions(c: *Converter, json: dictionaries.PublicKeyCredentialRequestOptionsJSON) Error!dictionaries.PublicKeyCredentialRequestOptions {
    return .{
        .challenge = try c.bytes(json.challenge, .challenge),
        .timeout = json.timeout,
        .rpId = try c.optionalString(json.rpId),
        .allowCredentials = try c.descriptors(json.allowCredentials, .allow_credentials_id),
        .userVerification = try c.optionalString(json.userVerification),
        .hints = try c.strings(json.hints),
        .extensions = if (json.extensions) |e| try c.extensions(e) else null,
    };
}

test "creation options decode every Base64URLString, and name the one that does not" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var c: Converter = .{ .a = arena.allocator() };
    const json: dictionaries.PublicKeyCredentialCreationOptionsJSON = .{
        .rp = .{ .base = .{ .name = DOMString.initInterned("Example Inc") }, .id = DOMString.initInterned("example.com") },
        .user = .{ .id = DOMString.initInterned("dGVzdA"), .name = DOMString.initInterned("t"), .displayName = DOMString.initInterned("T") },
        .challenge = DOMString.initInterned("dGVzdA"),
        .pubKeyCredParams = &.{.{ .type = DOMString.initInterned("public-key"), .alg = -7 }},
        .extensions = .{ .largeBlob = .{ .support = DOMString.initInterned("required"), .write = DOMString.initInterned("dGVzdA") } },
    };
    const options = try creationOptions(&c, json);
    try std.testing.expectEqualStrings("test", options.challenge.array_buffer.data);
    try std.testing.expectEqualStrings("test", options.user.id.array_buffer.data);
    try std.testing.expectEqualStrings("Example Inc", options.rp.base.name.asSlice());
    try std.testing.expectEqualStrings("test", options.extensions.?.largeBlob.?.write.?.array_buffer.data);

    var bad = json;
    bad.user.id = DOMString.initInterned("not valid base64url");
    try std.testing.expectError(error.Encoding, creationOptions(&c, bad));
    try std.testing.expectEqual(Field.user_id, c.failure);
    try std.testing.expectEqualStrings("Invalid base64url string for user.id.", comptime Field.message(.user_id));
}

test "the CTAP extension inputs' JSON forms reach the extension inputs (GH #475)" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var c: Converter = .{ .a = arena.allocator() };
    // webauthn/public-key-credential-creation-options-from-json.https.window.html
    // "parseCreationOptionsFromJSON() with extensions": the credProtect,
    // hmac-secret and minPinLength inputs come back as they were given.
    var json: dictionaries.PublicKeyCredentialCreationOptionsJSON = .{
        .rp = .{ .base = .{ .name = DOMString.initInterned("Example Inc") }, .id = DOMString.initInterned("example.com") },
        .user = .{ .id = DOMString.initInterned("dGVzdA"), .name = DOMString.initInterned("t"), .displayName = DOMString.initInterned("T") },
        .challenge = DOMString.initInterned("dGVzdA"),
        .pubKeyCredParams = &.{.{ .type = DOMString.initInterned("public-key"), .alg = -7 }},
        .extensions = .{
            .credentialProtectionPolicy = "userVerificationRequired",
            .enforceCredentialProtectionPolicy = true,
            .hmacCreateSecret = true,
            .minPinLength = true,
        },
    };
    const created = (try creationOptions(&c, json)).extensions.?;
    try std.testing.expectEqualStrings("userVerificationRequired", created.credentialProtectionPolicy.?);
    try std.testing.expectEqual(@as(?bool, true), created.enforceCredentialProtectionPolicy);
    try std.testing.expectEqual(@as(?bool, true), created.hmacCreateSecret);
    try std.testing.expectEqual(@as(?bool, true), created.minPinLength);

    // An input that leaves them out leaves them unset: the conversion to
    // script then writes only enforceCredentialProtectionPolicy's default.
    json.extensions = .{};
    const plain = (try creationOptions(&c, json)).extensions.?;
    try std.testing.expectEqual(@as(?[]const u8, null), plain.credentialProtectionPolicy);
    try std.testing.expectEqual(@as(?bool, null), plain.enforceCredentialProtectionPolicy);
    try std.testing.expectEqual(@as(?bool, null), plain.hmacCreateSecret);
    try std.testing.expectEqual(@as(?bool, null), plain.minPinLength);
    try std.testing.expectEqual(@as(?bool, null), plain.getCredBlob);

    // getCredBlob is an authentication input
    // (public-key-credential-request-options-from-json.https.window.html).
    const request: dictionaries.PublicKeyCredentialRequestOptionsJSON = .{
        .challenge = DOMString.initInterned("dGVzdA"),
        .extensions = .{ .getCredBlob = true },
    };
    const requested = (try requestOptions(&c, request)).extensions.?;
    try std.testing.expectEqual(@as(?bool, true), requested.getCredBlob);
}
