//! The WebAuthn WebDriver extension commands' remote end steps (WebAuthn
//! 11.3-11.10), on a tab's virtual authenticator environment
//! (virtual.TabState). Crane's WebDriver remote end runs these
//! (src/webdriver/state_commands.zig), for its HTTP routes and for the WPT
//! runner's testdriver, which is a WebDriver client of that remote end
//! (tests/wpt_runner/testdriver_client.zig); the CDP WebAuthn domain reaches
//! the same environment through its own handlers
//! (src/devtools/domains/webauthn.zig).
//!
//! Each command first enables the tab's environment, as chromedriver sends
//! "WebAuthn.enable" before every WebAuthn command
//! (chrome/test/chromedriver/webauthn_commands.cc, ExecuteWebAuthnCommand):
//! enabling an enabled environment changes nothing.
//!
//! A command's parameters are the request body's JSON object; its result is
//! the JSON text of WebDriver's "success with data", or a WebDriver error.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const json = std.json;
const authenticator = @import("authenticator.zig");
const keys = @import("keys.zig");
const virtual = @import("virtual.zig");
const base64url = @import("base64url.zig");
const rp_id = @import("rp_id.zig");

pub const TabState = virtual.TabState;
pub const Random = keys.Random;

/// WebDriver error codes these commands answer with.
pub const ErrorCode = enum {
    invalid_argument,
    unsupported_operation,

    /// WebDriver 6.6's "error code" string.
    pub fn text(self: ErrorCode) []const u8 {
        return switch (self) {
            .invalid_argument => "invalid argument",
            .unsupported_operation => "unsupported operation",
        };
    }
};

pub const Outcome = union(enum) {
    /// The JSON text of the success's data. Owned.
    success: []u8,
    failure: struct { code: ErrorCode, message: []const u8 },

    pub fn deinit(self: Outcome, allocator: Allocator) void {
        switch (self) {
            .success => |text| allocator.free(text),
            .failure => {},
        }
    }
};

fn fail(code: ErrorCode, message: []const u8) Outcome {
    return .{ .failure = .{ .code = code, .message = message } };
}

fn successNull(allocator: Allocator) Allocator.Error!Outcome {
    return .{ .success = try allocator.dupe(u8, "null") };
}

/// The authenticator extensions a virtual authenticator can support - the
/// ones chromedriver maps to CDP options (ExecuteAddVirtualAuthenticator:
/// largeBlob, credBlob, minPinLength, prf) - and the WebDriver capabilities
/// that announce them (11.1.1).
pub const supported_extensions = [_][]const u8{ "largeBlob", "credBlob", "minPinLength", "prf" };

/// WebAuthn 11.3 Add Virtual Authenticator.
pub fn addVirtualAuthenticator(allocator: Allocator, tab: *TabState, random: Random, parameters: json.Value) Allocator.Error!Outcome {
    // 1. "If parameters is not a JSON Object, return ... invalid argument."
    if (parameters != .object) return fail(.invalid_argument, "parameters must be a JSON object");
    // 2. "Let authenticator be a new Virtual Authenticator."
    var options: authenticator.Options = .{};
    var have_protocol = false;
    var have_transport = false;
    // 3. Each enumerable own property: a key the Authenticator
    // Configuration has, with one of its valid values.
    var it = parameters.object.iterator();
    while (it.next()) |entry| {
        const key = entry.key_ptr.*;
        const value = entry.value_ptr.*;
        if (std.mem.eql(u8, key, "protocol")) {
            if (value != .string) return fail(.invalid_argument, "protocol must be a string");
            if (std.mem.eql(u8, value.string, "ctap1/u2f")) {
                options.protocol = .u2f;
            } else if (std.mem.eql(u8, value.string, "ctap2")) {
                options.protocol = .ctap2;
                options.ctap2_version = .ctap2_0;
            } else if (std.mem.eql(u8, value.string, "ctap2_1")) {
                options.protocol = .ctap2;
                options.ctap2_version = .ctap2_1;
            } else return fail(.invalid_argument, "protocol is not a recognized protocol version");
            have_protocol = true;
        } else if (std.mem.eql(u8, key, "transport")) {
            if (value != .string) return fail(.invalid_argument, "transport must be a string");
            options.transport = authenticator.Transport.fromName(value.string) orelse
                return fail(.invalid_argument, "transport is not an AuthenticatorTransport value");
            have_transport = true;
        } else if (std.mem.eql(u8, key, "hasResidentKey")) {
            options.has_resident_key = boolean(value) orelse return fail(.invalid_argument, "hasResidentKey must be a boolean");
        } else if (std.mem.eql(u8, key, "hasUserVerification")) {
            options.has_user_verification = boolean(value) orelse return fail(.invalid_argument, "hasUserVerification must be a boolean");
        } else if (std.mem.eql(u8, key, "isUserConsenting")) {
            options.is_user_consenting = boolean(value) orelse return fail(.invalid_argument, "isUserConsenting must be a boolean");
        } else if (std.mem.eql(u8, key, "isUserVerified")) {
            options.is_user_verified = boolean(value) orelse return fail(.invalid_argument, "isUserVerified must be a boolean");
        } else if (std.mem.eql(u8, key, "defaultBackupEligibility")) {
            options.default_backup_eligibility = boolean(value) orelse return fail(.invalid_argument, "defaultBackupEligibility must be a boolean");
        } else if (std.mem.eql(u8, key, "defaultBackupState")) {
            options.default_backup_state = boolean(value) orelse return fail(.invalid_argument, "defaultBackupState must be a boolean");
        } else if (std.mem.eql(u8, key, "extensions")) {
            if (value != .array) return fail(.invalid_argument, "extensions must be a list of strings");
            for (value.array.items) |item| {
                if (item != .string) return fail(.invalid_argument, "extensions must be a list of strings");
            }
            // 6 (below): each must be one this implementation supports.
            for (value.array.items) |item| {
                const name = item.string;
                if (std.mem.eql(u8, name, "largeBlob")) {
                    options.has_large_blob = true;
                } else if (std.mem.eql(u8, name, "credBlob")) {
                    options.has_cred_blob = true;
                } else if (std.mem.eql(u8, name, "minPinLength")) {
                    options.has_min_pin_length = true;
                } else if (std.mem.eql(u8, name, "prf")) {
                    options.has_prf = true;
                } else return fail(.unsupported_operation, "an extension is not supported by this implementation");
            }
        } else {
            return fail(.invalid_argument, "unknown Authenticator Configuration key");
        }
    }
    // 4. Defaults are the Options' own; 5. protocol and transport have none.
    if (!have_protocol) return fail(.invalid_argument, "protocol is required");
    if (!have_transport) return fail(.invalid_argument, "transport is required");
    // 7-9. A unique authenticatorId; stored in the database.
    const env = try tab.enable(random, false);
    const va = try tab.addAuthenticator(env, options);
    // 10. "Return success with data authenticatorId."
    return .{ .success = try jsonString(allocator, va.idText()) };
}

fn boolean(value: json.Value) ?bool {
    return if (value == .bool) value.bool else null;
}

/// WebAuthn 11.4 Remove Virtual Authenticator.
pub fn removeVirtualAuthenticator(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8) Allocator.Error!Outcome {
    _ = try tab.enable(random, false);
    // 1-2.
    if (!tab.removeAuthenticator(authenticator_id)) return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    // 3.
    return successNull(allocator);
}

/// WebAuthn 11.5 Add Credential.
pub fn addCredential(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8, parameters: json.Value) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    // 1.
    if (parameters != .object) return fail(.invalid_argument, "parameters must be a JSON object");
    const p = parameters.object;
    // 2-3. credentialId. The parameters are decoded with `allocator`; what
    // the credential keeps is copied into the authenticator's own allocator
    // below (a Browser's heap frees only blocks it issued).
    const credential_id = (try decodeMember(allocator, p, "credentialId")) orelse return fail(.invalid_argument, "credentialId must be a base64url encoded string");
    defer allocator.free(credential_id);
    // 4-5. isResidentCredential.
    const is_resident = switch (p.get("isResidentCredential") orelse return fail(.invalid_argument, "isResidentCredential is required")) {
        .bool => |b| b,
        else => return fail(.invalid_argument, "isResidentCredential must be a boolean"),
    };
    // 6-7. rpId.
    const rp = switch (p.get("rpId") orelse return fail(.invalid_argument, "rpId must be a valid RP ID")) {
        .string => |s| s,
        else => return fail(.invalid_argument, "rpId must be a valid RP ID"),
    };
    if (!try rp_id.isValidDomain(allocator, rp)) return fail(.invalid_argument, "rpId must be a valid RP ID");
    // 8-10. privateKey: an RFC 5958 package with one P-256 ECDSA key.
    const private_bytes = (try decodeMember(allocator, p, "privateKey")) orelse return fail(.invalid_argument, "privateKey must be a base64url encoded string");
    defer {
        std.crypto.secureZero(u8, private_bytes);
        allocator.free(private_bytes);
    }
    const key = keys.PrivateKey.fromPkcs8(private_bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidKey => return fail(.invalid_argument, "privateKey must hold one ECDSA P-256 private key"),
    };
    if (key != .es256) return fail(.invalid_argument, "privateKey must hold one ECDSA P-256 private key");
    // 11-12. userHandle.
    var user_handle: ?[]u8 = null;
    defer if (user_handle) |h| allocator.free(h);
    if (p.get("userHandle")) |value| {
        if (value != .string) return fail(.invalid_argument, "userHandle must be a base64url encoded string");
        user_handle = base64url.decode(allocator, value.string) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Invalid => return fail(.invalid_argument, "userHandle must be a base64url encoded string"),
        };
        // A user handle is at most 64 bytes (WebAuthn 4, "User Handle").
        if (user_handle.?.len > authenticator.max_user_handle_length) return fail(.invalid_argument, "userHandle must be at most 64 bytes");
    } else if (is_resident) {
        return fail(.invalid_argument, "a resident credential needs a userHandle");
    }
    // 13-14.
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    // 15.
    if (is_resident and !va.model.options.has_resident_key) return fail(.invalid_argument, "the authenticator has no resident key support");
    // 16-17. largeBlob, when the authenticator supports the extension.
    var large_blob: ?[]u8 = null;
    defer if (large_blob) |b| allocator.free(b);
    if (va.model.options.has_large_blob) {
        if (p.get("largeBlob")) |value| {
            if (value != .string) return fail(.invalid_argument, "largeBlob must be a base64url encoded string");
            large_blob = base64url.decode(allocator, value.string) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Invalid => return fail(.invalid_argument, "largeBlob must be a base64url encoded string"),
            };
        }
    }
    // 18-21. backup eligibility and state, defaulting to the authenticator's.
    const backup_eligibility = switch (p.get("backupEligibility") orelse json.Value{ .bool = va.model.options.default_backup_eligibility }) {
        .bool => |b| b,
        else => return fail(.invalid_argument, "backupEligibility must be a boolean"),
    };
    const backup_state = switch (p.get("backupState") orelse json.Value{ .bool = va.model.options.default_backup_state }) {
        .bool => |b| b,
        else => return fail(.invalid_argument, "backupState must be a boolean"),
    };
    // 22-25. userName and userDisplayName, defaulting to "".
    const user_name = switch (p.get("userName") orelse json.Value{ .string = "" }) {
        .string => |s| s,
        else => return fail(.invalid_argument, "userName must be a string"),
    };
    const user_display_name = switch (p.get("userDisplayName") orelse json.Value{ .string = "" }) {
        .string => |s| s,
        else => return fail(.invalid_argument, "userDisplayName must be a string"),
    };
    // 29-33. signCount: required; a u32, or null for no counter.
    const sign_count_value = p.get("signCount") orelse return fail(.invalid_argument, "signCount is required");
    const sign_count: ?u32 = switch (signCount(sign_count_value)) {
        .counter => |c| c,
        .none => null,
        .invalid => return fail(.invalid_argument, "signCount must be an unsigned 32-bit integer or null"),
    };
    // 26-28, 34-35. The credential, stored in the authenticator: every
    // byte of it the authenticator's.
    const a = va.model.allocator;
    const credential = try a.create(authenticator.Credential);
    credential.* = .{
        .id = &.{},
        .key = key,
        .rp_id = &.{},
        .user_handle = null,
        .user_name = &.{},
        .user_display_name = &.{},
        .resident = is_resident,
        .sign_count = sign_count,
        .backup_eligible = backup_eligibility,
        .backup_state = backup_state,
    };
    fill: {
        credential.id = a.dupe(u8, credential_id) catch break :fill;
        credential.rp_id = a.dupe(u8, rp) catch break :fill;
        if (user_handle) |h| credential.user_handle = a.dupe(u8, h) catch break :fill;
        credential.user_name = a.dupe(u8, user_name) catch break :fill;
        credential.user_display_name = a.dupe(u8, user_display_name) catch break :fill;
        if (large_blob) |b| credential.large_blob = a.dupe(u8, b) catch break :fill;
        // The spec's database keeps one credential per ID; storing a second
        // with an ID it has fails, as Chromium's (RegistrationsMap::emplace).
        // `store` ends the credential when it does not keep it.
        if (!try va.model.store(credential)) return fail(.invalid_argument, "a credential with this credentialId already exists");
        // 36.
        return successNull(allocator);
    }
    credential.deinit(a);
    return error.OutOfMemory;
}

const SignCount = union(enum) { counter: u32, none, invalid };

fn signCount(value: json.Value) SignCount {
    return switch (value) {
        .null => .none,
        .integer => |n| if (n >= 0 and n <= std.math.maxInt(u32)) .{ .counter = @intCast(n) } else .invalid,
        .float => |f| if (f >= 0 and f <= std.math.maxInt(u32) and @floor(f) == f) .{ .counter = @intFromFloat(f) } else .invalid,
        else => .invalid,
    };
}

fn decodeMember(allocator: Allocator, object: json.ObjectMap, name: []const u8) Allocator.Error!?[]u8 {
    const value = object.get(name) orelse return null;
    if (value != .string) return null;
    return base64url.decode(allocator, value.string) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.Invalid => null,
    };
}

/// WebAuthn 11.6 Get Credentials.
pub fn getCredentials(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    // 1.
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    // 2-4. One Credential Parameters object per credential source.
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    var s: json.Stringify = .{ .writer = &out.writer };
    s.beginArray() catch return error.OutOfMemory;
    for (va.model.credentials.items) |credential| {
        writeCredentialParameters(allocator, &s, credential) catch return error.OutOfMemory;
    }
    s.endArray() catch return error.OutOfMemory;
    return .{ .success = try out.toOwnedSlice() };
}

/// A Credential Parameters object (11.5's table) for `credential`, in
/// Chromium's field order (WebAuthn.Credential through chromedriver's
/// ExecuteGetCredentials): byte strings base64url encoded, a missing counter
/// null.
pub fn writeCredentialParameters(allocator: Allocator, s: *json.Stringify, credential: *const authenticator.Credential) !void {
    try s.beginObject();
    try s.objectField("credentialId");
    try writeBase64url(allocator, s, credential.id);
    try s.objectField("isResidentCredential");
    try s.write(credential.resident);
    try s.objectField("rpId");
    try s.write(credential.rp_id);
    try s.objectField("privateKey");
    const pkcs8 = try credential.key.toPkcs8(allocator);
    defer {
        std.crypto.secureZero(u8, pkcs8);
        allocator.free(pkcs8);
    }
    try writeBase64url(allocator, s, pkcs8);
    if (credential.user_handle) |h| {
        try s.objectField("userHandle");
        try writeBase64url(allocator, s, h);
    }
    try s.objectField("signCount");
    if (credential.sign_count) |c| try s.write(c) else try s.write(null);
    if (credential.large_blob) |b| {
        try s.objectField("largeBlob");
        try writeBase64url(allocator, s, b);
    }
    try s.objectField("backupEligibility");
    try s.write(credential.backup_eligible);
    try s.objectField("backupState");
    try s.write(credential.backup_state);
    try s.objectField("userName");
    try s.write(credential.user_name);
    try s.objectField("userDisplayName");
    try s.write(credential.user_display_name);
    try s.endObject();
}

fn writeBase64url(allocator: Allocator, s: *json.Stringify, bytes: []const u8) !void {
    const text = try base64url.encode(allocator, bytes);
    defer allocator.free(text);
    try s.write(text);
}

/// WebAuthn 11.7 Remove Credential (`credential_id` as the URL carries it,
/// base64url encoded).
pub fn removeCredential(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8, credential_id: []const u8) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    // 1-2.
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    const id = base64url.decode(allocator, credential_id) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Invalid => return fail(.invalid_argument, "credentialId must be a base64url encoded string"),
    };
    defer allocator.free(id);
    // 3-4.
    if (!va.removeCredential(id)) return fail(.invalid_argument, "no credential matches credentialId");
    // 5.
    return successNull(allocator);
}

/// WebAuthn 11.8 Remove All Credentials.
pub fn removeAllCredentials(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    va.clearCredentials();
    return successNull(allocator);
}

/// WebAuthn 11.9 Set User Verified.
pub fn setUserVerified(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8, parameters: json.Value) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    // 1.
    if (parameters != .object) return fail(.invalid_argument, "parameters must be a JSON object");
    // 2.
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    // 3.
    const value = parameters.object.get("isUserVerified") orelse return fail(.invalid_argument, "isUserVerified is required");
    if (value != .bool) return fail(.invalid_argument, "isUserVerified must be a boolean");
    // 4-5.
    va.model.options.is_user_verified = value.bool;
    // 6.
    return successNull(allocator);
}

/// WebAuthn 11.10 Set Credential Properties.
pub fn setCredentialProperties(allocator: Allocator, tab: *TabState, random: Random, authenticator_id: []const u8, credential_id: []const u8, parameters: json.Value) Allocator.Error!Outcome {
    const env = try tab.enable(random, false);
    // 1.
    if (parameters != .object) return fail(.invalid_argument, "parameters must be a JSON object");
    const p = parameters.object;
    // 2.
    const va = env.find(authenticator_id) orelse return fail(.invalid_argument, "no Virtual Authenticator matches authenticatorId");
    // 3-4.
    const id = base64url.decode(allocator, credential_id) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Invalid => return fail(.invalid_argument, "credentialId must be a base64url encoded string"),
    };
    defer allocator.free(id);
    const credential = va.model.lookup(id) orelse return fail(.invalid_argument, "no credential matches credentialId");
    // Every value is checked before any is set: a command that fails
    // changes nothing (chromedriver checks signCount before it sends).
    const backup_eligibility: ?bool = if (p.get("backupEligibility")) |v| switch (v) {
        .bool => |b| b,
        else => return fail(.invalid_argument, "backupEligibility must be a boolean"),
    } else null;
    const backup_state: ?bool = if (p.get("backupState")) |v| switch (v) {
        .bool => |b| b,
        else => return fail(.invalid_argument, "backupState must be a boolean"),
    } else null;
    const sign_count: ?SignCount = if (p.get("signCount")) |v| signCount(v) else null;
    if (sign_count) |c| if (c == .invalid) return fail(.invalid_argument, "signCount must be an unsigned 32-bit integer or null");
    // 5-6.
    if (backup_eligibility) |b| credential.backup_eligible = b;
    // 7-8.
    if (backup_state) |b| credential.backup_state = b;
    // 9-10.
    if (sign_count) |c| switch (c) {
        .counter => |n| credential.sign_count = n,
        .none => credential.sign_count = null,
        .invalid => invariant.fail(@src(), "an invalid signCount returned above"),
    };
    // 11.
    return successNull(allocator);
}

fn jsonString(allocator: Allocator, text: []const u8) Allocator.Error![]u8 {
    return json.Stringify.valueAlloc(allocator, text, .{});
}

// ============================================================================
// Tests
// ============================================================================

const TestRandom = keys.TestRandom;

fn parse(text: []const u8) !json.Parsed(json.Value) {
    return json.parseFromSlice(json.Value, std.testing.allocator, text, .{});
}

fn expectFailure(outcome: Outcome, code: ErrorCode) !void {
    switch (outcome) {
        .success => |text| {
            defer std.testing.allocator.free(text);
            return error.TestUnexpectedResult;
        },
        .failure => |f| try std.testing.expectEqual(code, f.code),
    }
}

test "Add Virtual Authenticator validates the configuration (11.3)" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 30 };
    var tab = TabState.init(a);
    defer tab.deinit();
    const cases = [_]struct { body: []const u8, code: ErrorCode }{
        .{ .body = "[]", .code = .invalid_argument },
        .{ .body = "{\"transport\":\"usb\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap3\",\"transport\":\"usb\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\",\"transport\":\"carrier-pigeon\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"hasResidentKey\":\"yes\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"colour\":\"blue\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"extensions\":\"prf\"}", .code = .invalid_argument },
        .{ .body = "{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"extensions\":[\"teleport\"]}", .code = .unsupported_operation },
    };
    for (cases) |case| {
        const parsed = try parse(case.body);
        defer parsed.deinit();
        try expectFailure(try addVirtualAuthenticator(a, &tab, stream.random(), parsed.value), case.code);
    }
    const parsed = try parse("{\"protocol\":\"ctap2_1\",\"transport\":\"internal\",\"hasResidentKey\":true,\"hasUserVerification\":true,\"isUserVerified\":true,\"extensions\":[\"largeBlob\",\"prf\"]}");
    defer parsed.deinit();
    const outcome = try addVirtualAuthenticator(a, &tab, stream.random(), parsed.value);
    defer outcome.deinit(a);
    const id = try json.parseFromSlice([]const u8, a, outcome.success, .{});
    defer id.deinit();
    const va = tab.environment.?.find(id.value).?;
    try std.testing.expectEqual(authenticator.Ctap2Version.ctap2_1, va.model.options.ctap2_version);
    try std.testing.expect(va.model.options.has_large_blob and va.model.options.has_prf);
    try std.testing.expect(va.model.options.is_user_consenting);
    try std.testing.expectEqual(authenticator.Attachment.platform, va.model.attachment());

    const removed = try removeVirtualAuthenticator(a, &tab, stream.random(), id.value);
    defer removed.deinit(a);
    try std.testing.expectEqualStrings("null", removed.success);
    try expectFailure(try removeVirtualAuthenticator(a, &tab, stream.random(), id.value), .invalid_argument);
}

test "Add Credential, Get Credentials, Set Credential Properties and the removals (11.5-11.10)" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 31 };
    var tab = TabState.init(a);
    defer tab.deinit();
    const config = try parse("{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"hasResidentKey\":true}");
    defer config.deinit();
    const added = try addVirtualAuthenticator(a, &tab, stream.random(), config.value);
    defer added.deinit(a);
    const id_parsed = try json.parseFromSlice([]const u8, a, added.success, .{});
    defer id_parsed.deinit();
    const authenticator_id = id_parsed.value;

    const key = keys.PrivateKey.generate(.es256, stream.random());
    const pkcs8 = try key.toPkcs8(a);
    defer a.free(pkcs8);
    const private_text = try base64url.encode(a, pkcs8);
    defer a.free(private_text);
    const body = try std.fmt.allocPrint(a, "{{\"credentialId\":\"AQID\",\"isResidentCredential\":true,\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\",\"userHandle\":\"dXNlcg\",\"signCount\":5,\"userName\":\"madeline\"}}", .{private_text});
    defer a.free(body);
    const credential = try parse(body);
    defer credential.deinit();
    const stored = try addCredential(a, &tab, stream.random(), authenticator_id, credential.value);
    defer stored.deinit(a);
    try std.testing.expectEqualStrings("null", stored.success);
    // The same ID again fails.
    try expectFailure(try addCredential(a, &tab, stream.random(), authenticator_id, credential.value), .invalid_argument);

    const listed = try getCredentials(a, &tab, stream.random(), authenticator_id);
    defer listed.deinit(a);
    const list = try json.parseFromSlice(json.Value, a, listed.success, .{});
    defer list.deinit();
    const first = list.value.array.items[0].object;
    try std.testing.expectEqualStrings("AQID", first.get("credentialId").?.string);
    try std.testing.expectEqualStrings("dXNlcg", first.get("userHandle").?.string);
    try std.testing.expectEqual(@as(i64, 5), first.get("signCount").?.integer);
    try std.testing.expectEqualStrings(private_text, first.get("privateKey").?.string);
    try std.testing.expectEqualStrings("madeline", first.get("userName").?.string);
    try std.testing.expectEqualStrings("", first.get("userDisplayName").?.string);

    const props = try parse("{\"backupEligibility\":true,\"signCount\":null}");
    defer props.deinit();
    const set = try setCredentialProperties(a, &tab, stream.random(), authenticator_id, "AQID", props.value);
    defer set.deinit(a);
    const c = tab.environment.?.find(authenticator_id).?.model.lookup("\x01\x02\x03").?;
    try std.testing.expect(c.backup_eligible);
    try std.testing.expect(c.sign_count == null);
    const bad_props = try parse("{\"backupState\":true,\"signCount\":-1}");
    defer bad_props.deinit();
    try expectFailure(try setCredentialProperties(a, &tab, stream.random(), authenticator_id, "AQID", bad_props.value), .invalid_argument);
    try std.testing.expect(!c.backup_state);

    const uv = try parse("{\"isUserVerified\":true}");
    defer uv.deinit();
    const set_uv = try setUserVerified(a, &tab, stream.random(), authenticator_id, uv.value);
    defer set_uv.deinit(a);
    try std.testing.expect(tab.environment.?.find(authenticator_id).?.model.options.is_user_verified);

    try expectFailure(try removeCredential(a, &tab, stream.random(), authenticator_id, "BAUG"), .invalid_argument);
    const removed = try removeCredential(a, &tab, stream.random(), authenticator_id, "AQID");
    defer removed.deinit(a);
    const cleared = try removeAllCredentials(a, &tab, stream.random(), authenticator_id);
    defer cleared.deinit(a);
    try expectFailure(try removeAllCredentials(a, &tab, stream.random(), "no-such-id"), .invalid_argument);
}

test "Add Credential refuses what 11.5 refuses" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 32 };
    var tab = TabState.init(a);
    defer tab.deinit();
    const config = try parse("{\"protocol\":\"ctap2\",\"transport\":\"usb\"}");
    defer config.deinit();
    const added = try addVirtualAuthenticator(a, &tab, stream.random(), config.value);
    defer added.deinit(a);
    const id_parsed = try json.parseFromSlice([]const u8, a, added.success, .{});
    defer id_parsed.deinit();
    const key = keys.PrivateKey.generate(.es256, stream.random());
    const pkcs8 = try key.toPkcs8(a);
    defer a.free(pkcs8);
    const private_text = try base64url.encode(a, pkcs8);
    defer a.free(private_text);
    const bodies = [_][]const u8{
        // 3: credentialId not base64url.
        "{{\"credentialId\":\"!!\",\"isResidentCredential\":false,\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\",\"signCount\":0}}",
        // 5: no isResidentCredential.
        "{{\"credentialId\":\"AQID\",\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\",\"signCount\":0}}",
        // 7: an IP address is not an RP ID.
        "{{\"credentialId\":\"AQID\",\"isResidentCredential\":false,\"rpId\":\"127.0.0.1\",\"privateKey\":\"{s}\",\"signCount\":0}}",
        // 15: a resident credential on an authenticator without resident keys.
        "{{\"credentialId\":\"AQID\",\"isResidentCredential\":true,\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\",\"userHandle\":\"dQ\",\"signCount\":0}}",
        // 30: no signCount.
        "{{\"credentialId\":\"AQID\",\"isResidentCredential\":false,\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\"}}",
        // 33: a signCount past u32.
        "{{\"credentialId\":\"AQID\",\"isResidentCredential\":false,\"rpId\":\"web-platform.test\",\"privateKey\":\"{s}\",\"signCount\":4294967296}}",
    };
    inline for (bodies) |template| {
        const body = try std.fmt.allocPrint(a, template, .{private_text});
        defer a.free(body);
        const parsed = try parse(body);
        defer parsed.deinit();
        try expectFailure(try addCredential(a, &tab, stream.random(), id_parsed.value, parsed.value), .invalid_argument);
    }
    // 10: not a P-256 key.
    const parsed = try parse("{\"credentialId\":\"AQID\",\"isResidentCredential\":false,\"rpId\":\"web-platform.test\",\"privateKey\":\"AQID\",\"signCount\":0}");
    defer parsed.deinit();
    try expectFailure(try addCredential(a, &tab, stream.random(), id_parsed.value, parsed.value), .invalid_argument);
    try std.testing.expectEqual(@as(usize, 0), tab.environment.?.find(id_parsed.value).?.model.credentials.items.len);
}
