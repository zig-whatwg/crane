//! The WebAuthn domain on page sessions: the tab's virtual authenticator
//! environment (credentials.virtual), as Chromium's browser-side
//! WebAuthnHandler drives its AuthenticatorEnvironment
//! (content/browser/devtools/protocol/webauthn_handler.cc, chromium main,
//! BSD-3-Clause; the algorithm and its error texts are reproduced, no code is
//! copied). The environment is the tab's - the one the WebDriver extension
//! commands and the WPT runner's test_driver reach too (virtual.zig's
//! module comment) - so a client may add authenticators from one session and
//! use them from another, and disabling the environment from any session
//! removes every authenticator in it, as in Chromium.
//!
//! - enable makes the environment, unless the tab has one; disable ends it,
//!   and so does the end of a session (WebAuthnHandler::Disable runs when the
//!   handler's frame goes or the session detaches).
//! - An authenticator's credentialAdded, credentialAsserted,
//!   credentialUpdated and credentialDeleted go to the session that added
//!   it (the handler observes the authenticators it added: `observations_`).
//! - Binary members (credentialId, privateKey, userHandle, largeBlob) are
//!   standard base64, as crdtp's Binary is.

const std = @import("std");
const credentials = @import("credentials");
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const frames = @import("../frames.zig");

const W = protocol.WebAuthn;
const authenticator = credentials.authenticator;
const virtual = credentials.virtual;

/// Chromium's messages (webauthn_handler.cc).
const msg = struct {
    const already_has_internal = "Chrome only supports one internal authenticator per environment";
    const authenticator_not_found = "Could not find a Virtual Authenticator matching the ID";
    const cable_not_supported_on_u2f = "U2F only supports the \"usb\", \"ble\" and \"nfc\" transports";
    const cmtg_not_supported = "CMTG is not supported by this authenticator";
    const could_not_create_credential = "An error occurred trying to create the credential";
    const credential_not_found = "Could not find a credential matching the ID";
    const devtools_not_attached = "The DevTools session is not attached to a frame";
    const error_creating_authenticator = "An error occurred when trying to create the authenticator";
    const handle_required_for_resident = "The User Handle is required for Resident Credentials";
    const invalid_signature_counter = "Signature counter must be greater than or equal to -1";
    const invalid_user_handle = "The User Handle must have a maximum size of 64";
    const requires_ctap2 = "Specified options require a CTAP 2 authenticator";
    const requires_ctap2_1 = "Specified options require a CTAP 2.1 authenticator";
    const requires_resident_key = "Specified options require an authenticator with resident key support";
    const resident_not_supported = "The Authenticator does not support Resident Credentials.";
    const rp_id_required = "The Relying Party ID is a required parameter";
    const environment_not_enabled = "The Virtual Authenticator Environment has not been enabled for this session";
};

/// Per-session state: whether this session enabled the environment.
pub const State = struct {
    enabled: bool = false,
};

const b64 = std.base64.standard;

/// The session's tab's WebAuthn state.
fn tabStateOf(session: *PageSession) !?*virtual.TabState {
    const bc = frames.navigable(session, session.tab) orelse return null;
    const tab_scope = bc.getTop().tabScope() orelse return null;
    return credentials.client.tabStateOf(tab_scope);
}

/// The enabled environment, or the error Chromium answers without one.
fn environmentOf(session: *PageSession) !*virtual.Environment {
    const tab = (try tabStateOf(session)) orelse return session.fail(msg.environment_not_enabled);
    return tab.environment orelse return session.fail(msg.environment_not_enabled);
}

/// WebAuthnHandler::FindAuthenticator.
fn findAuthenticator(session: *PageSession, id: []const u8) !*virtual.VirtualAuthenticator {
    const env = try environmentOf(session);
    return env.find(id) orelse return session.failWithCode(.invalid_params, msg.authenticator_not_found);
}

/// A binary member's bytes, from its base64 text; a malformed one is
/// crdtp's "Invalid parameters".
fn decodeBinary(session: *PageSession, text: []const u8) ![]u8 {
    const arena = session.arena.?;
    const size = b64.Decoder.calcSizeForSlice(text) catch return session.failWithCode(.invalid_params, "Invalid parameters");
    const out = try arena.alloc(u8, size);
    b64.Decoder.decode(out, text) catch return session.failWithCode(.invalid_params, "Invalid parameters");
    return out;
}

fn encodeBinary(arena: std.mem.Allocator, bytes: []const u8) ![]const u8 {
    const out = try arena.alloc(u8, b64.Encoder.calcSize(bytes.len));
    _ = b64.Encoder.encode(out, bytes);
    return out;
}

/// BuildCredentialFromRegistration: a credential as the protocol shows it.
fn credentialOf(arena: std.mem.Allocator, credential: *const authenticator.Credential) !W.Credential {
    const pkcs8 = try credential.key.toPkcs8(arena);
    var out: W.Credential = .{
        .credentialId = try encodeBinary(arena, credential.id),
        .isResidentCredential = credential.resident,
        .rpId = credential.rp_id,
        .privateKey = try encodeBinary(arena, pkcs8),
        // -1 is "no signature counter".
        .signCount = if (credential.sign_count) |c| @floatFromInt(c) else -1,
        .backupEligibility = credential.backup_eligible,
        .backupState = credential.backup_state,
    };
    if (credential.user_handle) |handle| {
        out.userHandle = try encodeBinary(arena, handle);
        out.userName = credential.user_name;
        out.userDisplayName = credential.user_display_name;
    }
    if (credential.large_blob) |blob| out.largeBlob = try encodeBinary(arena, blob);
    return out;
}

/// The observer of the authenticators a session added.
fn observerOf(session: *PageSession) virtual.Observer {
    return .{ .context = session, .notify = notify };
}

fn notify(context: *anyopaque, va: *virtual.VirtualAuthenticator, event: virtual.Event) void {
    const session: *PageSession = @ptrCast(@alignCast(context));
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const id = va.idText();
    switch (event) {
        .credential_added => |c| session.emit(W.credentialAdded, .{ .authenticatorId = id, .credential = credentialOf(arena, c) catch return }),
        .credential_asserted => |c| session.emit(W.credentialAsserted, .{ .authenticatorId = id, .credential = credentialOf(arena, c) catch return }),
        .credential_updated => |c| session.emit(W.credentialUpdated, .{ .authenticatorId = id, .credential = credentialOf(arena, c) catch return }),
        .credential_deleted => |credential_id| session.emit(W.credentialDeleted, .{ .authenticatorId = id, .credentialId = encodeBinary(arena, credential_id) catch return }),
        .removed => va.observer = null,
    }
}

pub fn enable(session: *PageSession, params: W.enable.Params) !W.enable.Result {
    const tab = (try tabStateOf(session)) orelse return session.fail(msg.devtools_not_attached);
    _ = try tab.enable(credentials.client.random, params.enableUI orelse false);
    session.states.WebAuthn.enabled = true;
    return .{};
}

pub fn disable(session: *PageSession, params: W.disable.Params) !W.disable.Result {
    _ = params;
    if (try tabStateOf(session)) |tab| tab.disable();
    session.states.WebAuthn.enabled = false;
    return .{};
}

/// The session ends: WebAuthnHandler::Disable, and this session's
/// authenticators no longer tell it anything.
pub fn sessionEnded(session: *PageSession) void {
    const tab = (tabStateOf(session) catch null) orelse return;
    if (tab.environment) |env| {
        for (env.authenticators.items) |va| {
            if (va.observer) |o| if (o.context == @as(*anyopaque, session)) {
                va.observer = null;
            };
        }
    }
    if (session.states.WebAuthn.enabled) tab.disable();
    session.states.WebAuthn.enabled = false;
}

pub fn addVirtualAuthenticator(session: *PageSession, params: W.addVirtualAuthenticator.Params) !W.addVirtualAuthenticator.Result {
    const tab = (try tabStateOf(session)) orelse return session.fail(msg.environment_not_enabled);
    const env = tab.environment orelse return session.fail(msg.environment_not_enabled);
    const o = params.options;
    // ConvertToFidoTransportProtocol: "cable" and "hybrid" are one transport.
    const transport: authenticator.Transport = switch (o.transport) {
        .usb => .usb,
        .nfc => .nfc,
        .ble => .ble,
        .cable, .hybrid => .hybrid,
        .@"smart-card" => .smart_card,
        .internal => .internal,
    };
    const protocol_version: authenticator.Protocol = switch (o.protocol) {
        .u2f => .u2f,
        .ctap2 => .ctap2,
    };
    // VirtualU2fDevice::IsTransportSupported (Chromium 157.0.8103.78
    // device/fido/virtual_u2f_device.cc): usb, ble, nfc, internal and
    // smart-card - every transport but hybrid, though the refusal's text
    // (kCableNotSupportedOnU2f) names three (lane mcp4, [ruling mcp4-5]).
    if (protocol_version == .u2f and transport == .hybrid) {
        return session.failWithCode(.invalid_params, msg.cable_not_supported_on_u2f);
    }
    const ctap2_version: authenticator.Ctap2Version = switch (o.ctap2Version orelse .ctap2_0) {
        .ctap2_0 => .ctap2_0,
        .ctap2_1 => .ctap2_1,
        .ctap2_2 => .ctap2_2,
    };
    const has_large_blob = o.hasLargeBlob orelse false;
    const has_cred_blob = o.hasCredBlob orelse false;
    const has_min_pin_length = o.hasMinPinLength orelse false;
    const has_resident_key = o.hasResidentKey orelse false;
    const has_cmtg_key = o.hasCmtgKey orelse false;
    if (!has_resident_key and (has_large_blob or has_cmtg_key)) return session.failWithCode(.invalid_params, msg.requires_resident_key);
    if (protocol_version != .ctap2 and has_cmtg_key) return session.failWithCode(.invalid_params, msg.requires_ctap2);
    if ((protocol_version != .ctap2 or ctap2_version == .ctap2_0) and (has_large_blob or has_cred_blob or has_min_pin_length)) {
        return session.failWithCode(.invalid_params, msg.requires_ctap2_1);
    }
    if (transport == .internal and env.hasInternal()) return session.failWithCode(.invalid_params, msg.already_has_internal);
    // Crane's virtual authenticators keep no CMTG keys (the cmtgKey
    // extension): one that must is not made.
    if (has_cmtg_key) return session.fail(msg.error_creating_authenticator);
    var options: authenticator.Options = .{
        .protocol = protocol_version,
        .transport = transport,
        // AddVirtualAuthenticator: SetUserPresence(automaticPresenceSimulation
        // default true), set_user_verified(isUserVerified default false).
        .is_user_consenting = o.automaticPresenceSimulation orelse true,
        .is_user_verified = o.isUserVerified orelse false,
    };
    if (protocol_version == .ctap2) {
        // A U2F authenticator takes none of these (Chromium sets them for
        // kCtap2 only).
        options.ctap2_version = ctap2_version;
        options.has_resident_key = has_resident_key;
        options.has_user_verification = o.hasUserVerification orelse false;
        options.has_large_blob = has_large_blob;
        options.has_cred_blob = has_cred_blob;
        options.has_min_pin_length = has_min_pin_length;
        options.has_prf = o.hasPrf orelse false;
        options.has_hmac_secret = o.hasHmacSecret orelse false;
        options.has_hmac_secret_mc = o.hasHmacSecretMc orelse false;
        options.default_backup_eligibility = o.defaultBackupEligibility orelse false;
        options.default_backup_state = o.defaultBackupState orelse false;
    }
    const va = try tab.addAuthenticator(env, options);
    va.observer = observerOf(session);
    return .{ .authenticatorId = try session.arena.?.dupe(u8, va.idText()) };
}

pub fn removeVirtualAuthenticator(session: *PageSession, params: W.removeVirtualAuthenticator.Params) !W.removeVirtualAuthenticator.Result {
    const tab = (try tabStateOf(session)) orelse return session.fail(msg.environment_not_enabled);
    if (tab.environment == null) return session.fail(msg.environment_not_enabled);
    if (!tab.removeAuthenticator(params.authenticatorId)) return session.failWithCode(.invalid_params, msg.authenticator_not_found);
    return .{};
}

pub fn setResponseOverrideBits(session: *PageSession, params: W.setResponseOverrideBits.Params) !W.setResponseOverrideBits.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    va.model.overrides = .{
        .bogus_signature = params.isBogusSignature orelse false,
        .bad_uv = params.isBadUV orelse false,
        .bad_up = params.isBadUP orelse false,
    };
    return .{};
}

pub fn addCredential(session: *PageSession, params: W.addCredential.Params) !W.addCredential.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    const c = params.credential;
    // This authenticator has no CMTG key support.
    if (c.cmtgKeys != null or c.activeCmtgKeyIndex != null or c.generateCmtgKeyOnNextOperation != null) {
        return session.failWithCode(.invalid_params, msg.cmtg_not_supported);
    }
    const user_handle: ?[]u8 = if (c.userHandle) |text| try decodeBinary(session, text) else null;
    if (user_handle) |h| if (h.len > authenticator.max_user_handle_length) return session.failWithCode(.invalid_params, msg.invalid_user_handle);
    const rp = c.rpId orelse return session.failWithCode(.invalid_params, msg.rp_id_required);
    if (c.largeBlob != null and !c.isResidentCredential) return session.failWithCode(.invalid_params, msg.requires_resident_key);
    const credential_id = try decodeBinary(session, c.credentialId);
    // IsValidSignCount: -1 (no counter) to 2^32-1, integral.
    if (!(c.signCount >= -1 and c.signCount <= std.math.maxInt(u32) and @floor(c.signCount) == c.signCount)) {
        return session.failWithCode(.invalid_params, msg.invalid_signature_counter);
    }
    const counter: ?u32 = if (c.signCount > -1) @intFromFloat(c.signCount) else null;
    if (c.isResidentCredential) {
        if (!va.model.options.has_resident_key) return session.failWithCode(.invalid_params, msg.resident_not_supported);
        if (user_handle == null) return session.failWithCode(.invalid_params, msg.handle_required_for_resident);
    }
    const private_key_bytes = try decodeBinary(session, c.privateKey);
    const key = credentials.keys.PrivateKey.fromPkcs8(private_key_bytes) catch return session.fail(msg.could_not_create_credential);
    const large_blob: ?[]u8 = if (c.largeBlob) |text| try decodeBinary(session, text) else null;
    // AddResidentRegistration keeps the user; AddRegistration only the RP.
    const a = va.model.allocator;
    const credential = try a.create(authenticator.Credential);
    credential.* = .{
        .id = &.{},
        .key = key,
        .rp_id = &.{},
        .user_handle = null,
        .user_name = &.{},
        .user_display_name = &.{},
        .resident = c.isResidentCredential,
        .sign_count = counter,
        // A credential injected with no backup flags has them unset
        // (RegistrationData's defaults); given ones are set after.
        .backup_eligible = c.backupEligibility orelse false,
        .backup_state = c.backupState orelse false,
    };
    var owned = true;
    errdefer if (owned) credential.deinit(a);
    credential.id = try a.dupe(u8, credential_id);
    credential.rp_id = try a.dupe(u8, rp);
    if (c.isResidentCredential) {
        credential.user_handle = try a.dupe(u8, user_handle.?);
        credential.user_name = try a.dupe(u8, c.userName orelse "");
        credential.user_display_name = try a.dupe(u8, c.userDisplayName orelse "");
    }
    if (large_blob) |blob| credential.large_blob = try a.dupe(u8, blob);
    // A credential ID already registered: the registration is refused
    // (`store` ends the credential then, and on failure).
    owned = false;
    if (!try va.model.store(credential)) return session.fail(msg.could_not_create_credential);
    return .{};
}

pub fn getCredential(session: *PageSession, params: W.getCredential.Params) !W.getCredential.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    const id = try decodeBinary(session, params.credentialId);
    const credential = va.model.lookup(id) orelse return session.failWithCode(.invalid_params, msg.credential_not_found);
    return .{ .credential = try credentialOf(session.arena.?, credential) };
}

pub fn getCredentials(session: *PageSession, params: W.getCredentials.Params) !W.getCredentials.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    const arena = session.arena.?;
    const list = try arena.alloc(W.Credential, va.model.credentials.items.len);
    for (va.model.credentials.items, list) |credential, *slot| slot.* = try credentialOf(arena, credential);
    return .{ .credentials = list };
}

pub fn removeCredential(session: *PageSession, params: W.removeCredential.Params) !W.removeCredential.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    const id = try decodeBinary(session, params.credentialId);
    if (!va.removeCredential(id)) return session.failWithCode(.invalid_params, msg.credential_not_found);
    return .{};
}

pub fn clearCredentials(session: *PageSession, params: W.clearCredentials.Params) !W.clearCredentials.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    va.clearCredentials();
    return .{};
}

pub fn setUserVerified(session: *PageSession, params: W.setUserVerified.Params) !W.setUserVerified.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    va.model.options.is_user_verified = params.isUserVerified;
    return .{};
}

pub fn setAutomaticPresenceSimulation(session: *PageSession, params: W.setAutomaticPresenceSimulation.Params) !W.setAutomaticPresenceSimulation.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    va.model.options.is_user_consenting = params.enabled;
    return .{};
}

pub fn setCredentialProperties(session: *PageSession, params: W.setCredentialProperties.Params) !W.setCredentialProperties.Result {
    const va = try findAuthenticator(session, params.authenticatorId);
    const id = try decodeBinary(session, params.credentialId);
    const credential = va.model.lookup(id) orelse return session.failWithCode(.invalid_params, msg.credential_not_found);
    // Chromium's order: the backup flags are set before the CMTG and
    // signature counter checks.
    if (params.backupEligibility) |value| credential.backup_eligible = value;
    if (params.backupState) |value| credential.backup_state = value;
    if (params.activeCmtgKeyIndex != null or params.generateCmtgKeyOnNextOperation != null) {
        return session.failWithCode(.invalid_params, msg.cmtg_not_supported);
    }
    if (params.signCount) |count| {
        if (!(count >= -1 and count <= std.math.maxInt(u32) and @floor(count) == count)) {
            return session.failWithCode(.invalid_params, msg.invalid_signature_counter);
        }
        credential.sign_count = if (count == -1) null else @intFromFloat(count);
    }
    return .{};
}

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// WebAuthnHandler's state, the browser's: its virtual environment enabled,
/// with its authenticators and their credentials (a copy of the tab's
/// credentials.virtual.TabState, restored on the tab's new Browser once - by
/// the first session that carries it), and the authenticators whose events
/// this session hears.
pub const Carry = struct {
    enabled: bool = false,
    environment: ?virtual.TabState.Snapshot = null,
    /// OWNED.
    observed: std.ArrayListUnmanaged([36]u8) = .empty,
};

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    carry.enabled = session.states.WebAuthn.enabled;
    if (!carry.enabled) return;
    const tab = (tabStateOf(session) catch null) orelse return;
    carry.environment = tab.snapshot(session.allocator) catch null;
    const env = tab.environment orelse return;
    for (env.authenticators.items) |va| {
        if (va.observer) |o| if (o.context == @as(*anyopaque, session)) {
            carry.observed.append(session.allocator, va.id) catch {};
        };
    }
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    if (!carry.enabled) return;
    const tab = (tabStateOf(session) catch null) orelse return;
    if (tab.environment == null) {
        if (carry.environment) |*kept| {
            tab.restore(credentials.client.random, kept, session.allocator) catch {};
        } else _ = tab.enable(credentials.client.random, false) catch return;
    }
    session.states.WebAuthn.enabled = true;
    const env = tab.environment orelse return;
    for (carry.observed.items) |id| {
        for (env.authenticators.items) |va| if (std.mem.eql(u8, &va.id, &id)) {
            va.observer = observerOf(session);
        };
    }
}

pub fn freeCarry(allocator: std.mem.Allocator, carry: *Carry) void {
    if (carry.environment) |*kept| kept.deinit(allocator);
    carry.observed.deinit(allocator);
    carry.* = .{};
}
