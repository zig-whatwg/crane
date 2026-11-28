//! WebAuthn 9.4 "Client Extension Processing" for the extensions Crane's
//! client implements: credProps (10.1.3), prf (10.1.4), largeBlob (10.1.5),
//! and CTAP 2.1's credBlob / getCredBlob and minPinLength, whose client
//! processing passes their input to the authenticator and its output back
//! (FIDO CTAP 2.1 12.2, 12.4). Each reads its client extension input from the
//! IDL dictionary ([[Create]] steps 11-12, [[DiscoverFromExternalSource]]
//! steps 8-9), gives the authenticator its extension input, and builds its
//! client extension output from what the authenticator answered.
//!
//! The extensions not listed are not supported by this client, which 9.4
//! lets a client be: "If extensionId is not supported by this client
//! platform ... continue". appid and appidExclude (10.1.1, 10.1.2) need the
//! FIDO AppID and Facet algorithms and U2F check-only probes; hmacCreateSecret,
//! credentialProtectionPolicy and payment are not implemented either.
//! getClientCapabilities() reports exactly the ones here (client.zig).
//!
//! Two inputs the spec ignores are refused, because the browsers refuse them
//! (AGENTS.md golden rule 2, no newer spec involved, Chrome and Firefox
//! agreeing): appid given to create() and credProps: true given to get() are
//! a NotSupportedError in Blink (authentication_credentials_container.cc,
//! CredentialsContainer::create "The 'appid' extension is only valid when
//! requesting an assertion ..." and get "The 'credProps' extension is only
//! valid when creating a credential") and in Gecko (dom/webauthn/
//! WebAuthnHandler.cpp, MakeCredential's mAppid and GetAssertion's
//! mCredProps checks: NS_ERROR_DOM_NOT_SUPPORTED_ERR). The spec's steps
//! would skip each ("not a registration extension" / "not an authentication
//! extension": continue). webauthn/createcredential-extensions.https.html and
//! getcredential-extensions.https.html test both (wpt.fyi fb385fbf9c,
//! 2026-11-27: Chrome 158 7/7 and 10/10, Firefox 161 6/7 and 9/10).

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dictionaries = @import("dictionaries");
const authenticator = @import("authenticator.zig");
const base64url = @import("base64url.zig");

const Allocator = std.mem.Allocator;
const Sha256 = std.crypto.hash.sha2.Sha256;
const JSValue = runtime.JSValue;

pub const Error = error{OutOfMemory};

/// What an extension's processing returns in place of its output: "a
/// DOMException whose name is ...", or a TypeError for an input that is
/// not what its IDL type says.
pub const Rejection = union(enum) {
    dom: struct { name: []const u8, message: []const u8 },
    type_error: []const u8,
};

fn refuse(name: []const u8, message: []const u8) Rejection {
    return .{ .dom = .{ .name = name, .message = message } };
}

/// WebIDL "get a copy of the bytes held by the buffer source" of a
/// BufferSource IDL value; null when it holds none (not a buffer source).
pub fn copyBytes(a: Allocator, realm: runtime.Context, source: anytype) Error!?[]u8 {
    const value = source.jsValue(JSValue) orelse {
        const bytes = source.asBytes() catch return null;
        return try a.dupe(u8, bytes);
    };
    return copyValueBytes(a, realm, value);
}

/// The same for an `ArrayBuffer` IDL value the bindings hand over as a
/// JavaScript value (credBlob).
fn copyValueBytes(a: Allocator, realm: runtime.Context, value: JSValue) Error!?[]u8 {
    return engine.getCopyOfBufferSourceBytes(realm, value, a) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };
}

/// 10.1.4: "SHA-256(UTF8Encode("WebAuthn PRF") || 0x00 || input)".
pub fn prfSalt(input: []const u8) [32]u8 {
    var hash = Sha256.init(.{});
    hash.update("WebAuthn PRF");
    hash.update(&.{0});
    hash.update(input);
    return hash.finalResult();
}

/// salt1 and, when `second` is present, salt2 of an
/// AuthenticationExtensionsPRFValues; null when a value is not a buffer
/// source.
fn saltsOf(a: Allocator, realm: runtime.Context, values: dictionaries.AuthenticationExtensionsPRFValues) Error!?authenticator.Salts {
    const first = (try copyBytes(a, realm, values.first)) orelse return null;
    var salts: authenticator.Salts = .{ .first = prfSalt(first) };
    if (values.second) |second| {
        const bytes = (try copyBytes(a, realm, second)) orelse return null;
        salts.second = prfSalt(bytes);
    }
    return salts;
}

// ============================================================================
// Registration
// ============================================================================

pub const LargeBlobSupport = enum { preferred, required };

/// The registration extensions requested, as their client processing read
/// them.
pub const CreateInputs = struct {
    cred_props: bool = false,
    /// prf: requested, with salt1/salt2 when `eval` was given.
    prf: ?struct { salts: ?authenticator.Salts = null } = null,
    /// largeBlob: requested, with its `support`.
    large_blob: ?LargeBlobSupport = null,
    /// credBlob's bytes.
    cred_blob: ?[]const u8 = null,
    min_pin_length: bool = false,

    /// The authenticator extension inputs (9.4: "the authenticator
    /// extension input").
    pub fn authenticatorInputs(self: CreateInputs) authenticator.MakeCredentialExtensions {
        return .{
            // 10.1.4 registration 3.1-3.2: hmac-secret true, and its
            // inputs at creation when salt1 is defined (CTAP 2.2
            // hmac-secret-mc permits evaluation there).
            .hmac_secret = self.prf != null,
            .hmac_secret_mc = if (self.prf) |p| p.salts else null,
            .cred_blob = self.cred_blob,
            .min_pin_length = self.min_pin_length,
            // 10.1.5: a large blob needs a large blob key (CTAP 2.1 12.3).
            .large_blob_key = self.large_blob != null,
        };
    }

    /// 10.1.5 registration step 2.2: a candidate authenticator that is not
    /// capable of storing large blobs, when `support` is "required".
    pub fn excludes(self: CreateInputs, model: *const authenticator.Authenticator) bool {
        const support = self.large_blob orelse return false;
        if (support != .required) return false;
        return !(model.options.protocol == .ctap2 and model.options.has_large_blob);
    }
};

/// [[Create]] steps 11-12 for the extensions in `ext`; a Rejection is the
/// error the step returns.
pub fn readCreate(a: Allocator, realm: runtime.Context, ext: dictionaries.AuthenticationExtensionsClientInputs, out: *CreateInputs) Error!?Rejection {
    // appid: refused (see the file comment).
    if (ext.appid != null) {
        return refuse("NotSupportedError", "The 'appid' extension is only valid when requesting an assertion for a pre-existing credential that was registered using the legacy FIDO U2F API.");
    }
    // 10.1.3 credProps: no processing beyond the output.
    if (ext.credProps) |requested| out.cred_props = requested;
    // 10.1.5 largeBlob, registration.
    if (ext.largeBlob) |large_blob| {
        // 1. read or write present: NotSupportedError.
        if (large_blob.read != null) return refuse("NotSupportedError", "The 'largeBlob' extension's 'read' parameter is only valid when requesting an assertion");
        if (large_blob.write != null) return refuse("NotSupportedError", "The 'largeBlob' extension's 'write' parameter is only valid when requesting an assertion");
        // 2. "required"; 3. absent or "preferred" (a value of no
        // LargeBlobSupport is treated as absent, 2.1.1).
        out.large_blob = .preferred;
        if (large_blob.support) |support| {
            if (std.mem.eql(u8, support.asSlice(), "required")) out.large_blob = .required;
        }
    }
    // 10.1.4 prf, registration.
    if (ext.prf) |prf| {
        // 1. evalByCredential present: NotSupportedError.
        if (prf.evalByCredential != null) return refuse("NotSupportedError", "The 'evalByCredential' field cannot be set when creating a credential.");
        // 2. salt1 and salt2 of eval.
        out.prf = .{};
        if (prf.eval) |values| {
            out.prf.?.salts = (try saltsOf(a, realm, values)) orelse return .{ .type_error = "The 'prf' extension's 'eval' values are not BufferSources." };
        }
    }
    // CTAP 2.1 12.2 credBlob: the bytes to store.
    if (ext.credBlob) |blob| {
        out.cred_blob = (try copyValueBytes(a, realm, blob)) orelse return .{ .type_error = "The 'credBlob' extension's value is not an ArrayBuffer." };
    }
    // CTAP 2.1 12.4 minPinLength.
    if (ext.minPinLength) |requested| out.min_pin_length = requested;
    return null;
}

// ============================================================================
// Authentication
// ============================================================================

/// The authentication extensions requested, as their client processing
/// read them.
pub const GetInputs = struct {
    prf: ?struct {
        eval: ?authenticator.Salts = null,
        by_credential: []const authenticator.CredentialSalts = &.{},
    } = null,
    large_blob: LargeBlobRequest = .none,
    get_cred_blob: bool = false,

    pub const LargeBlobRequest = union(enum) {
        none,
        /// 10.1.5 authentication step 3: read is true.
        read,
        /// Step 4: write's bytes.
        write: []const u8,
    };

    pub fn authenticatorInputs(self: GetInputs) authenticator.GetAssertionExtensions {
        return .{
            .hmac_secret = if (self.prf) |p| p.eval else null,
            .hmac_secret_by_credential = if (self.prf) |p| p.by_credential else &.{},
            .get_cred_blob = self.get_cred_blob,
        };
    }
};

/// [[DiscoverFromExternalSource]] steps 8-9 for the extensions in `ext`.
/// `allow` is options.allowCredentials' credential IDs.
pub fn readGet(a: Allocator, realm: runtime.Context, ext: dictionaries.AuthenticationExtensionsClientInputs, allow: []const []const u8, out: *GetInputs) Error!?Rejection {
    // credProps: true refused (see the file comment).
    if (ext.credProps orelse false) return refuse("NotSupportedError", "The 'credProps' extension is only valid when creating a credential");
    // 10.1.5 largeBlob, authentication.
    if (ext.largeBlob) |large_blob| {
        // 1. support present.
        if (large_blob.support != null) return refuse("NotSupportedError", "The 'largeBlob' extension's 'support' parameter is only valid when creating a credential");
        // 2. read and write both present.
        if (large_blob.read != null and large_blob.write != null) return refuse("NotSupportedError", "Only one of the 'largeBlob' extension's 'read' and 'write' parameters is allowed at a time");
        // 3. read true.
        if (large_blob.read orelse false) out.large_blob = .read;
        // 4. write present.
        if (large_blob.write) |write| {
            // 4.1. allowCredentials not exactly one element.
            if (allow.len != 1) return refuse("NotSupportedError", "The 'largeBlob' extension's 'write' parameter can only be used with a single credential present on 'allowCredentials'");
            out.large_blob = .{ .write = (try copyBytes(a, realm, write)) orelse return .{ .type_error = "The 'largeBlob' extension's 'write' value is not a BufferSource." } };
        }
    }
    // 10.1.4 prf, authentication.
    if (ext.prf) |prf| {
        const by_credential = prf.evalByCredential orelse &.{};
        // 1. evalByCredential not empty but allowCredentials empty.
        if (by_credential.len > 0 and allow.len == 0) return refuse("NotSupportedError", "'prf' extension has 'evalByCredential' with an empty allow list");
        // 2. Every key a valid, non-empty base64url encoding of an
        // allowCredentials ID.
        const entries = try a.alloc(authenticator.CredentialSalts, by_credential.len);
        for (by_credential, entries) |entry, *slot| {
            const key = entry.key.asSlice();
            if (key.len == 0) return refuse("SyntaxError", "'prf' extension contains an empty credential ID in 'evalByCredential'");
            const id = base64url.decodeUnpadded(a, key) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Invalid => return refuse("SyntaxError", "'prf' extension contains invalid base64url data in 'evalByCredential'"),
            };
            var listed = false;
            for (allow) |allowed| {
                if (std.mem.eql(u8, allowed, id)) listed = true;
            }
            if (!listed) return refuse("SyntaxError", "'prf' extension contains 'evalByCredential' key that doesn't match any in allowedCredentials");
            slot.* = .{ .id = id, .salts = (try saltsOf(a, realm, entry.value)) orelse return .{ .type_error = "The 'prf' extension's 'evalByCredential' values are not BufferSources." } };
        }
        // 3. The output, initialized (getAssertionResults). 4. ev: the
        // credential's entry (the authenticator picks it once it knows the
        // credential), else eval.
        out.prf = .{ .by_credential = entries };
        if (prf.eval) |values| {
            out.prf.?.eval = (try saltsOf(a, realm, values)) orelse return .{ .type_error = "The 'prf' extension's 'eval' values are not BufferSources." };
        }
    }
    // CTAP 2.1 12.2 getCredBlob.
    if (ext.getCredBlob) |requested| out.get_cred_blob = requested;
    return null;
}

// ============================================================================
// The outputs ([[clientExtensionsResults]])
// ============================================================================

/// A credential's client extension outputs (getClientExtensionResults()).
pub const Results = struct {
    cred_props: ?struct { rk: ?bool = null } = null,
    prf: ?Prf = null,
    large_blob: ?LargeBlob = null,
    /// credBlob (registration): whether the blob was stored.
    cred_blob: ?bool = null,
    /// getCredBlob (authentication): the credential's blob.
    get_cred_blob: ?[]const u8 = null,

    pub const Prf = struct {
        enabled: ?bool = null,
        first: ?[]const u8 = null,
        second: ?[]const u8 = null,
    };

    pub const LargeBlob = struct {
        supported: ?bool = null,
        blob: ?[]const u8 = null,
        written: ?bool = null,
    };

    /// A deep copy in `a`.
    pub fn copy(self: Results, a: Allocator) Error!Results {
        var out = self;
        if (self.prf) |prf| {
            out.prf = prf;
            if (prf.first) |b| out.prf.?.first = try a.dupe(u8, b);
            if (prf.second) |b| out.prf.?.second = try a.dupe(u8, b);
        }
        if (self.large_blob) |large_blob| {
            out.large_blob = large_blob;
            if (large_blob.blob) |b| out.large_blob.?.blob = try a.dupe(u8, b);
        }
        if (self.get_cred_blob) |b| out.get_cred_blob = try a.dupe(u8, b);
        return out;
    }
};

/// prf's results: the hmac-secret output's first 32 bytes, and the next 32
/// when salt2 was given.
fn prfResults(a: Allocator, output: ?[]const u8, prf: *Results.Prf) Error!void {
    const bytes = output orelse return;
    if (bytes.len < 32) return;
    prf.first = try a.dupe(u8, bytes[0..32]);
    if (bytes.len >= 64) prf.second = try a.dupe(u8, bytes[32..64]);
}

/// credProps' rk (10.1.3): whether the credential is a client-side
/// discoverable credential - unknown, and so not set, where a CTAP 2.0
/// authenticator that can store discoverable credentials was not asked to:
/// CTAP 2.0 does not say whether it made one anyway (Chromium omits rk
/// there; webauthn/createcredential-resident-key.https.html, "CTAP2.0
/// authenticators may treat all credentials as discoverable, thus Chrome
/// omits 'rk' in this case").
pub fn credPropsRk(model: *const authenticator.Authenticator, resident: bool) ?bool {
    const o = model.options;
    if (!resident and o.protocol == .ctap2 and o.ctap2_version == .ctap2_0 and model.canStoreDiscoverable()) return null;
    return resident;
}

/// The registration outputs, from the authenticator's answer.
pub fn createResults(a: Allocator, inputs: CreateInputs, model: *const authenticator.Authenticator, out: *const authenticator.MakeCredentialOutput) Error!Results {
    var results: Results = .{};
    if (inputs.cred_props) results.cred_props = .{ .rk = credPropsRk(model, out.rk) };
    if (inputs.prf != null) {
        // 10.1.4 registration 3.3-3.4 (an authenticator without hmac-secret
        // gives no output: enabled false).
        var prf: Results.Prf = .{ .enabled = out.hmac_secret };
        try prfResults(a, out.hmac_secret_output, &prf);
        results.prf = prf;
    }
    if (inputs.large_blob) |support| {
        // 10.1.5 registration 2.1 ("required": only a capable authenticator
        // was used) and 3.1.
        results.large_blob = .{ .supported = switch (support) {
            .required => true,
            .preferred => out.large_blob_supported,
        } };
    }
    if (inputs.cred_blob != null) results.cred_blob = out.cred_blob_stored orelse false;
    return results;
}

/// The authentication outputs, from the authenticator's answer; the large
/// blob's outcome is the client's (`largeBlob`).
pub fn getResults(a: Allocator, inputs: GetInputs, out: *const authenticator.GetAssertionOutput, large_blob: ?Results.LargeBlob) Error!Results {
    var results: Results = .{};
    if (inputs.prf != null) {
        // 10.1.4 authentication 3, 5.3.2.
        var prf: Results.Prf = .{};
        try prfResults(a, out.hmac_secret_output, &prf);
        results.prf = prf;
    }
    results.large_blob = large_blob;
    if (inputs.get_cred_blob) {
        if (out.cred_blob) |blob| results.get_cred_blob = try a.dupe(u8, blob);
    }
    return results;
}

/// 10.1.5 authentication steps 3.2-3.3 and 4.2-4.3 on the asserted
/// credential, once the assertion succeeded: the blob read, or written.
pub fn largeBlob(model: *authenticator.Authenticator, credential: *authenticator.Credential, request: GetInputs.LargeBlobRequest, a: Allocator) Error!?Results.LargeBlob {
    switch (request) {
        .none => return null,
        .read => {
            // "If the read is not successful, largeBlob will be present ...
            // but the blob member will not be present."
            if (!model.largeBlobSupported(credential)) return .{};
            const blob = credential.large_blob orelse return .{};
            return .{ .blob = try a.dupe(u8, blob) };
        },
        .write => |bytes| {
            if (!model.largeBlobSupported(credential)) return .{ .written = false };
            model.setLargeBlob(credential, bytes) catch return .{ .written = false };
            return .{ .written = true };
        },
    }
}

// ============================================================================
// Tests
// ============================================================================

test "prfSalt hashes the context string, a zero byte and the input" {
    // WebAuthn 16.17.1 (prf test vectors): salt1 for input "first" is
    // SHA-256("WebAuthn PRF" || 0x00 || "first").
    var expected: [32]u8 = undefined;
    Sha256.hash("WebAuthn PRF\x00first", &expected, .{});
    try std.testing.expectEqualSlices(u8, &expected, &prfSalt("first"));
}

test "credProps rk is omitted only for a CTAP 2.0 discoverable-capable authenticator not asked for one" {
    var ctap20 = authenticator.Authenticator.init(std.testing.allocator, .{ .protocol = .ctap2, .ctap2_version = .ctap2_0, .has_resident_key = true });
    defer ctap20.deinit();
    try std.testing.expectEqual(@as(?bool, null), credPropsRk(&ctap20, false));
    try std.testing.expectEqual(@as(?bool, true), credPropsRk(&ctap20, true));
    var ctap21 = authenticator.Authenticator.init(std.testing.allocator, .{ .protocol = .ctap2, .ctap2_version = .ctap2_1, .has_resident_key = true });
    defer ctap21.deinit();
    try std.testing.expectEqual(@as(?bool, false), credPropsRk(&ctap21, false));
    var u2f = authenticator.Authenticator.init(std.testing.allocator, .{ .protocol = .u2f });
    defer u2f.deinit();
    try std.testing.expectEqual(@as(?bool, false), credPropsRk(&u2f, false));
}

test "a required large blob excludes an authenticator that cannot store one" {
    const inputs: CreateInputs = .{ .large_blob = .required };
    var without = authenticator.Authenticator.init(std.testing.allocator, .{ .protocol = .ctap2, .has_resident_key = true });
    defer without.deinit();
    var with = authenticator.Authenticator.init(std.testing.allocator, .{ .protocol = .ctap2, .has_resident_key = true, .has_large_blob = true });
    defer with.deinit();
    try std.testing.expect(inputs.excludes(&without));
    try std.testing.expect(!inputs.excludes(&with));
    try std.testing.expect(!(CreateInputs{ .large_blob = .preferred }).excludes(&without));
}

test "prf results split the hmac-secret output" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const ones: [32]u8 = @splat(1);
    const both: [64]u8 = ones ++ @as([32]u8, @splat(2));
    var two: Results.Prf = .{};
    try prfResults(arena.allocator(), &both, &two);
    try std.testing.expectEqual(@as(usize, 32), two.first.?.len);
    try std.testing.expectEqual(@as(u8, 2), two.second.?[0]);
    var one: Results.Prf = .{};
    try prfResults(arena.allocator(), &ones, &one);
    try std.testing.expect(one.second == null);
    var none: Results.Prf = .{};
    try prfResults(arena.allocator(), null, &none);
    try std.testing.expect(none.first == null);
}
