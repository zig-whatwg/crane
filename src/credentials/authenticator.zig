//! The WebAuthn Authenticator Model (WebAuthn 6) for a software
//! authenticator: its credentials map, authenticatorMakeCredential (6.3.2),
//! authenticatorGetAssertion (6.3.3), silentCredentialDiscovery (6.3.5),
//! the authenticator data it signs (6.1), its attested credential data
//! (6.5.1) and its attestation objects (6.5.4) in the "none" (8.7),
//! "packed" self attestation (8.2) and "fido-u2f" (8.6) formats.
//!
//! A virtual authenticator (WebAuthn 11.2; virtual.zig) is one of these
//! with automation settings. Its behaviour where the model leaves a choice
//! follows Chromium's virtual FIDO devices, which the CDP WebAuthn domain
//! and chromedriver drive (device/fido/virtual_ctap2_device.cc,
//! virtual_u2f_device.cc; content/browser/webauth/virtual_authenticator.cc):
//! - a request it must collect an authorization gesture for, while the
//!   user does not consent (WebDriver's isUserConsenting false, CDP's
//!   automaticPresenceSimulation false), never answers: `.pending` - the
//!   client's request stays issued until its lifetimeTimer or an abort;
//! - credentials are kept in credential ID order (Chromium's
//!   RegistrationsMap is a std::map keyed by the ID), which is the order
//!   CDP getCredentials and WebDriver Get Credentials list them in;
//! - every credential has its own signature counter: 0 in the attestation
//!   (6.3.2 step 10, "initialize the counter value as zero"), and
//!   incremented by 1 before each assertion's authenticator data (6.3.3
//!   steps 9-10). The browsers' virtual authenticators differ from the spec
//!   and from each other here - Chromium's starts at 1 and increments first
//!   (virtual_ctap2_device.cc: RegistrationData counter=1, `counter++`),
//!   Firefox's starts at 0 and increments after (authrs_bridge/src/
//!   test_token.rs: `fetch_add`) - so with no majority the spec decides;
//! - the AAGUID is 16 zero bytes.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const Sha256 = std.crypto.hash.sha2.Sha256;
const cbor = @import("cbor.zig");
const keys = @import("keys.zig");
const x509 = @import("x509.zig");

pub const Random = keys.Random;
pub const PrivateKey = keys.PrivateKey;

/// WebAuthn 11.2 `protocol`: CTAP1/U2F or CTAP2 (FIDO-CTAP).
pub const Protocol = enum { u2f, ctap2 };

/// CTAP2 versions a virtual authenticator speaks (CDP WebAuthn.Ctap2Version).
pub const Ctap2Version = enum { ctap2_0, ctap2_1, ctap2_2 };

/// WebAuthn 5.8.4 AuthenticatorTransport.
pub const Transport = enum {
    usb,
    nfc,
    ble,
    smart_card,
    hybrid,
    internal,

    pub fn name(self: Transport) []const u8 {
        return switch (self) {
            .usb => "usb",
            .nfc => "nfc",
            .ble => "ble",
            .smart_card => "smart-card",
            .hybrid => "hybrid",
            .internal => "internal",
        };
    }

    pub fn fromName(text: []const u8) ?Transport {
        for ([_]Transport{ .usb, .nfc, .ble, .smart_card, .hybrid, .internal }) |t| {
            if (std.mem.eql(u8, text, t.name())) return t;
        }
        return null;
    }
};

/// WebAuthn 6.2.1 authenticator attachment modality.
pub const Attachment = enum {
    platform,
    cross_platform,

    pub fn name(self: Attachment) []const u8 {
        return switch (self) {
            .platform => "platform",
            .cross_platform => "cross-platform",
        };
    }
};

pub const Options = struct {
    protocol: Protocol = .ctap2,
    ctap2_version: Ctap2Version = .ctap2_0,
    transport: Transport = .usb,
    has_resident_key: bool = false,
    has_user_verification: bool = false,
    has_large_blob: bool = false,
    has_cred_blob: bool = false,
    has_min_pin_length: bool = false,
    has_prf: bool = false,
    has_hmac_secret: bool = false,
    has_hmac_secret_mc: bool = false,
    /// WebAuthn 11.2 isUserConsenting; CDP automaticPresenceSimulation.
    is_user_consenting: bool = true,
    is_user_verified: bool = false,
    default_backup_eligibility: bool = false,
    default_backup_state: bool = false,

    /// WebAuthn 11.2 `transport`: "internal" simulates platform attachment,
    /// any other cross-platform. A U2F authenticator is always a roaming one
    /// (Chromium's webauthn_handler.cc AddVirtualAuthenticator sets
    /// kCrossPlatform for kU2f).
    pub fn attachment(self: Options) Attachment {
        if (self.protocol == .u2f) return .cross_platform;
        return if (self.transport == .internal) .platform else .cross_platform;
    }

    /// Whether the authenticator can do hmac-secret (the prf extension's
    /// authenticator side, WebAuthn 10.1.4).
    pub fn hmacSecret(self: Options) bool {
        return self.protocol == .ctap2 and (self.has_prf or self.has_hmac_secret or self.has_hmac_secret_mc);
    }
};

/// A public key credential source (WebAuthn 4) and what the authenticator
/// keeps with it.
pub const Credential = struct {
    id: []u8,
    key: PrivateKey,
    rp_id: []u8,
    user_handle: ?[]u8,
    /// otherUI: the user entity's name and displayName.
    user_name: []u8,
    user_display_name: []u8,
    /// A client-side discoverable credential (WebAuthn 6.2.2).
    resident: bool,
    /// Its signature counter (6.1.1), or none.
    sign_count: ?u32,
    backup_eligible: bool,
    backup_state: bool,
    /// The large, per-credential blob (WebAuthn 10.1.5; CTAP 2.1 6.10).
    large_blob: ?[]u8 = null,
    /// CTAP 2.1 12.2 credBlob.
    cred_blob: ?[]u8 = null,
    /// CTAP 2.1 12.5 hmac-secret: CredRandomWithUV, CredRandomWithoutUV.
    cred_random: ?[2][32]u8 = null,
    /// Creation order: the newest discoverable credential is chosen first
    /// (CTAP 2.1 6.2.2 step 12).
    created: u64 = 0,

    /// A copy, every byte of it its own (`allocator`'s) - a credential a
    /// virtual authenticator keeps across its tab's renderer crash (GH #420:
    /// Chrome keeps virtual authenticators in the browser).
    pub fn clone(self: *const Credential, allocator: Allocator) Allocator.Error!*Credential {
        const copy = try allocator.create(Credential);
        errdefer allocator.destroy(copy);
        copy.* = self.*;
        copy.id = try allocator.dupe(u8, self.id);
        errdefer allocator.free(copy.id);
        copy.rp_id = try allocator.dupe(u8, self.rp_id);
        errdefer allocator.free(copy.rp_id);
        copy.user_handle = if (self.user_handle) |h| try allocator.dupe(u8, h) else null;
        errdefer if (copy.user_handle) |h| allocator.free(h);
        copy.user_name = try allocator.dupe(u8, self.user_name);
        errdefer allocator.free(copy.user_name);
        copy.user_display_name = try allocator.dupe(u8, self.user_display_name);
        errdefer allocator.free(copy.user_display_name);
        copy.large_blob = if (self.large_blob) |b| try allocator.dupe(u8, b) else null;
        errdefer if (copy.large_blob) |b| allocator.free(b);
        copy.cred_blob = if (self.cred_blob) |b| try allocator.dupe(u8, b) else null;
        return copy;
    }

    pub fn deinit(self: *Credential, allocator: Allocator) void {
        allocator.free(self.id);
        allocator.free(self.rp_id);
        if (self.user_handle) |h| allocator.free(h);
        allocator.free(self.user_name);
        allocator.free(self.user_display_name);
        if (self.large_blob) |b| allocator.free(b);
        if (self.cred_blob) |b| allocator.free(b);
        std.crypto.secureZero(u8, std.mem.asBytes(&self.key));
        if (self.cred_random) |*r| std.crypto.secureZero(u8, std.mem.asBytes(r));
        allocator.destroy(self);
    }
};

/// What an authenticator answers in place of a result: "an error code
/// equivalent to" each DOMException (6.3.2, 6.3.3).
pub const Status = enum { unknown, not_supported, invalid_state, not_allowed, constraint };

/// A credential descriptor of the right type (the client keeps only
/// "public-key" ones).
pub const Descriptor = struct { id: []const u8 };

/// The PRF salts hmac-secret takes (WebAuthn 10.1.4: SHA-256("WebAuthn
/// PRF" || 0x00 || input) per value).
pub const Salts = struct {
    first: [32]u8,
    second: ?[32]u8 = null,
};

/// One credential's PRF salts (GetAssertionExtensions).
pub const CredentialSalts = struct {
    id: []const u8,
    salts: Salts,
};

pub const MakeCredentialExtensions = struct {
    /// CTAP 2.1 12.5 hmac-secret: the credential gets its CredRandom.
    hmac_secret: bool = false,
    /// CTAP 2.2 hmac-secret-mc: evaluate the salts at creation.
    hmac_secret_mc: ?Salts = null,
    /// CTAP 2.1 12.2 credBlob, to store with the credential.
    cred_blob: ?[]const u8 = null,
    /// CTAP 2.1 12.4 minPinLength.
    min_pin_length: bool = false,
    /// CTAP 2.1 12.3 largeBlobKey: the credential can hold a large blob.
    large_blob_key: bool = false,
};

pub const MakeCredentialInput = struct {
    client_data_hash: [32]u8,
    rp_id: []const u8,
    rp_name: []const u8 = "",
    user_id: []const u8,
    user_name: []const u8 = "",
    user_display_name: []const u8 = "",
    require_resident_key: bool,
    require_user_presence: bool = true,
    require_user_verification: bool,
    /// credTypesAndPubKeyAlgs' algorithms, most preferred first (all of
    /// type "public-key").
    algorithms: []const i64,
    exclude: []const Descriptor = &.{},
    enterprise_attestation_possible: bool = false,
    attestation_formats: []const []const u8 = &.{},
    extensions: MakeCredentialExtensions = .{},
};

pub const MakeCredentialOutput = struct {
    attestation_object: []u8,
    auth_data: []u8,
    credential_id: []u8,
    public_key: []u8,
    algorithm: i32,
    /// The credential, for observers (CDP credentialAdded); valid until the
    /// authenticator changes.
    credential: *Credential,
    /// Unsigned and client-relevant extension results.
    hmac_secret_output: ?[]u8 = null,
    /// The "hmac-secret" authenticator extension output (true when the
    /// credential got its CredRandom; WebAuthn 10.1.4 registration step
    /// 3.3 reads it as prf's `enabled`).
    hmac_secret: bool = false,
    cred_blob_stored: ?bool = null,
    large_blob_supported: bool = false,
    rk: bool = false,

    pub fn deinit(self: *MakeCredentialOutput, allocator: Allocator) void {
        allocator.free(self.attestation_object);
        allocator.free(self.auth_data);
        allocator.free(self.credential_id);
        allocator.free(self.public_key);
        if (self.hmac_secret_output) |o| allocator.free(o);
    }
};

pub const MakeCredentialResult = union(enum) {
    /// The authorization gesture never comes; the request stays issued.
    pending,
    failed: Status,
    ok: MakeCredentialOutput,
};

pub const GetAssertionExtensions = struct {
    /// CTAP 2.1 12.5 hmac-secret salts.
    hmac_secret: ?Salts = null,
    /// Salts for particular credentials, used in place of `hmac_secret`
    /// when the selected credential is listed (WebAuthn 10.1.4
    /// authentication step 4.1: evalByCredential's entry for "the
    /// credential ID that will be returned").
    hmac_secret_by_credential: []const CredentialSalts = &.{},
    /// CTAP 2.1 12.2 getCredBlob.
    get_cred_blob: bool = false,
};

pub const GetAssertionInput = struct {
    rp_id: []const u8,
    client_data_hash: [32]u8,
    /// allowCredentialDescriptorList, or null when not supplied.
    allow: ?[]const Descriptor = null,
    require_user_presence: bool = true,
    require_user_verification: bool,
    extensions: GetAssertionExtensions = .{},
};

pub const GetAssertionOutput = struct {
    /// The selected credential's ID (always, for the client's bookkeeping).
    credential_id: []u8,
    /// Whether 6.3.3 step 13 returns it: a list of 2 or more, or none.
    id_returned: bool,
    auth_data: []u8,
    signature: []u8,
    user_handle: ?[]u8,
    credential: *Credential,
    hmac_secret_output: ?[]u8 = null,
    /// CTAP 2.1 12.2 getCredBlob: the credential's blob (empty when it has
    /// none), when asked of an authenticator that supports credBlob - the
    /// value the authenticator data's "credBlob" output carries.
    cred_blob: ?[]u8 = null,

    pub fn deinit(self: *GetAssertionOutput, allocator: Allocator) void {
        allocator.free(self.credential_id);
        allocator.free(self.auth_data);
        allocator.free(self.signature);
        if (self.user_handle) |h| allocator.free(h);
        if (self.hmac_secret_output) |o| allocator.free(o);
        if (self.cred_blob) |b| allocator.free(b);
    }
};

pub const GetAssertionResult = union(enum) {
    pending,
    failed: Status,
    ok: GetAssertionOutput,
};

/// CDP WebAuthn.setResponseOverrideBits: answers made wrong on purpose.
pub const Overrides = struct {
    /// The signature is zeroed.
    bogus_signature: bool = false,
    /// The UV flag is cleared.
    bad_uv: bool = false,
    /// The UP flag is cleared.
    bad_up: bool = false,
};

/// 6.1 flags.
pub const flag_up: u8 = 0x01;
pub const flag_uv: u8 = 0x04;
pub const flag_be: u8 = 0x08;
pub const flag_bs: u8 = 0x10;
pub const flag_at: u8 = 0x40;
pub const flag_ed: u8 = 0x80;

/// Firefox's virtual token makes 32 random bytes (dom/webauthn/authrs_bridge/
/// src/test_token.rs, make_credential step 16).
pub const credential_id_length = 32;
pub const max_user_handle_length = 64;

pub const Authenticator = struct {
    allocator: Allocator,
    options: Options,
    aaguid: [16]u8 = @splat(0),
    /// The credentials map, in credential ID order.
    credentials: std.ArrayListUnmanaged(*Credential) = .empty,
    next_created: u64 = 0,
    overrides: Overrides = .{},
    /// A U2F authenticator's attestation key and self-signed certificate
    /// (8.6 x5c), made at its first registration.
    u2f_attestation: ?U2fAttestation = null,

    const U2fAttestation = struct { key: PrivateKey, certificate: []u8 };

    pub fn init(allocator: Allocator, options: Options) Authenticator {
        return .{ .allocator = allocator, .options = options };
    }

    pub fn deinit(self: *Authenticator) void {
        for (self.credentials.items) |c| c.deinit(self.allocator);
        self.credentials.deinit(self.allocator);
        if (self.u2f_attestation) |*a| {
            self.allocator.free(a.certificate);
            std.crypto.secureZero(u8, std.mem.asBytes(&a.key));
        }
    }

    /// A copy with credentials of its own (`allocator`'s): the authenticator
    /// as a crashed tab's reload finds it again (GH #420).
    pub fn clone(self: *const Authenticator, allocator: Allocator) Allocator.Error!Authenticator {
        var copy: Authenticator = .{ .allocator = allocator, .options = self.options, .aaguid = self.aaguid, .next_created = self.next_created, .overrides = self.overrides };
        errdefer copy.deinit();
        try copy.credentials.ensureTotalCapacity(allocator, self.credentials.items.len);
        for (self.credentials.items) |c| copy.credentials.appendAssumeCapacity(try c.clone(allocator));
        if (self.u2f_attestation) |a| copy.u2f_attestation = .{ .key = a.key, .certificate = try allocator.dupe(u8, a.certificate) };
        return copy;
    }

    pub fn attachment(self: *const Authenticator) Attachment {
        return self.options.attachment();
    }

    /// 6.3.1 "looking up" a credential ID.
    pub fn lookup(self: *const Authenticator, id: []const u8) ?*Credential {
        const index = self.indexOf(id) orelse return null;
        return self.credentials.items[index];
    }

    fn indexOf(self: *const Authenticator, id: []const u8) ?usize {
        for (self.credentials.items, 0..) |c, i| if (std.mem.eql(u8, c.id, id)) return i;
        return null;
    }

    /// Stores `credential` (owned from now on, made with the authenticator's
    /// allocator). False - and `credential` destroyed - when one with its ID
    /// is already stored.
    pub fn store(self: *Authenticator, credential: *Credential) Allocator.Error!bool {
        if (self.indexOf(credential.id) != null) {
            credential.deinit(self.allocator);
            return false;
        }
        credential.created = self.next_created;
        self.next_created += 1;
        var at: usize = self.credentials.items.len;
        for (self.credentials.items, 0..) |c, i| {
            if (std.mem.order(u8, credential.id, c.id) == .lt) {
                at = i;
                break;
            }
        }
        self.credentials.insert(self.allocator, at, credential) catch |err| {
            credential.deinit(self.allocator);
            return err;
        };
        return true;
    }

    /// Removes the credential with `id`; whether there was one.
    pub fn remove(self: *Authenticator, id: []const u8) bool {
        const index = self.indexOf(id) orelse return false;
        const c = self.credentials.orderedRemove(index);
        c.deinit(self.allocator);
        return true;
    }

    pub fn clear(self: *Authenticator) void {
        for (self.credentials.items) |c| c.deinit(self.allocator);
        self.credentials.clearRetainingCapacity();
    }

    /// Whether the authenticator can create a credential with `algorithm`
    /// (a COSE identifier): a U2F authenticator only ES256 (FIDO U2F raw
    /// message formats: P-256 keys).
    pub fn supportsAlgorithm(self: *const Authenticator, algorithm: i64) bool {
        const alg = keys.Algorithm.fromCose(algorithm) orelse return false;
        return switch (self.options.protocol) {
            .u2f => alg == .es256,
            .ctap2 => true,
        };
    }

    pub fn canStoreDiscoverable(self: *const Authenticator) bool {
        return self.options.protocol == .ctap2 and self.options.has_resident_key;
    }

    pub fn canVerifyUser(self: *const Authenticator) bool {
        return self.options.protocol == .ctap2 and self.options.has_user_verification;
    }

    /// The test of user presence and, when asked, user verification (6.3.2
    /// step 6, 6.3.3 step 7): null when the user never answers; else whether
    /// verification succeeded.
    fn gesture(self: *const Authenticator, verify: bool) ?bool {
        if (!self.options.is_user_consenting) return null;
        if (!verify) return true;
        return self.options.is_user_verified;
    }

    /// 6.3.2 authenticatorMakeCredential.
    pub fn makeCredential(self: *Authenticator, random: Random, input: MakeCredentialInput) Allocator.Error!MakeCredentialResult {
        // 1. Well-formed parameters: a user handle is at most 64 bytes
        // (WebAuthn 4 "user handle"; it has no minimum).
        if (input.user_id.len > max_user_handle_length or input.rp_id.len == 0) {
            return .{ .failed = .unknown };
        }
        // 2. A supported type/algorithm combination.
        var algorithm: ?keys.Algorithm = null;
        for (input.algorithms) |alg| {
            if (self.supportsAlgorithm(alg)) {
                algorithm = keys.Algorithm.fromCose(alg).?;
                break;
            }
        }
        const chosen = algorithm orelse return .{ .failed = .not_supported };
        // 3. excludeCredentialDescriptorList.
        for (input.exclude) |descriptor| {
            const found = self.lookup(descriptor.id) orelse continue;
            if (!std.mem.eql(u8, found.rp_id, input.rp_id)) continue;
            // An authorization gesture with a test of user presence: consent
            // reveals the binding (InvalidStateError); refusal looks like a
            // declined creation.
            if (self.gesture(false) == null) return .pending;
            return .{ .failed = .invalid_state };
        }
        // 4. requireResidentKey on an authenticator that cannot.
        if (input.require_resident_key and !self.canStoreDiscoverable()) return .{ .failed = .constraint };
        // 5. requireUserVerification on an authenticator that cannot.
        if (input.require_user_verification and !self.canVerifyUser()) return .{ .failed = .constraint };
        // 6. The authorization gesture: consent, user verification if asked.
        const verified = self.gesture(input.require_user_verification) orelse return .pending;
        if (!verified) return .{ .failed = .not_allowed };

        // 7. The new credential.
        const key = PrivateKey.generate(chosen, random);
        const credential = try self.allocator.create(Credential);
        var credential_owned = true;
        defer if (credential_owned) credential.deinit(self.allocator);
        credential.* = .{
            .id = &.{},
            .key = key,
            .rp_id = &.{},
            .user_handle = null,
            .user_name = &.{},
            .user_display_name = &.{},
            .resident = false,
            .sign_count = 0,
            .backup_eligible = self.options.default_backup_eligibility,
            .backup_state = self.options.default_backup_state,
        };
        credential.id = try self.allocator.alloc(u8, credential_id_length);
        random.fill(credential.id);
        credential.rp_id = try self.allocator.dupe(u8, input.rp_id);
        credential.user_handle = try self.allocator.dupe(u8, input.user_id);
        credential.user_name = try self.allocator.dupe(u8, input.user_name);
        credential.user_display_name = try self.allocator.dupe(u8, input.user_display_name);
        // 7.4: a discoverable credential when asked. Chromium's CTAP2 device
        // makes one only for rk (virtual_ctap2_device.cc OnMakeCredential).
        credential.resident = input.require_resident_key;
        if (self.options.protocol == .u2f) credential.backup_eligible = false;
        if (self.options.protocol == .u2f) credential.backup_state = false;

        // 9. Extensions (CTAP 2.1 12).
        var ext = cbor.MapBuilder.init(self.allocator);
        defer ext.deinit();
        var hmac_output: ?[]u8 = null;
        errdefer if (hmac_output) |o| self.allocator.free(o);
        var cred_blob_stored: ?bool = null;
        var hmac_secret = false;
        if (self.options.protocol == .ctap2) {
            if (self.options.has_cred_blob) {
                if (input.extensions.cred_blob) |blob| {
                    // CTAP 2.1 12.2: stored when it fits maxCredBlobLength (32).
                    const fits = blob.len <= max_cred_blob_length;
                    if (fits) credential.cred_blob = try self.allocator.dupe(u8, blob);
                    cred_blob_stored = fits;
                    try ext.putTextKey("credBlob", if (fits) "\xf5" else "\xf4");
                }
            }
            if (self.options.hmacSecret() and (input.extensions.hmac_secret or input.extensions.hmac_secret_mc != null)) {
                var r: [2][32]u8 = undefined;
                random.fill(std.mem.asBytes(&r));
                credential.cred_random = r;
                try ext.putTextKey("hmac-secret", "\xf5");
                hmac_secret = true;
                if (input.extensions.hmac_secret_mc) |salts| {
                    if (self.options.has_hmac_secret_mc or self.options.has_prf) {
                        hmac_output = try hmacSecretOutput(self.allocator, r, input.require_user_verification, salts);
                    }
                }
            }
            if (self.options.has_min_pin_length and input.extensions.min_pin_length) {
                // CTAP 2.1 12.4: the current minimum PIN length; Chromium's
                // virtual device reports its default, 4 (kMinPinLength).
                var buf: std.ArrayListUnmanaged(u8) = .empty;
                defer buf.deinit(self.allocator);
                try (cbor.Writer{ .allocator = self.allocator, .out = &buf }).uint(default_min_pin_length);
                try ext.putTextKey("minPinLength", buf.items);
            }
        }
        const large_blob_supported = self.options.protocol == .ctap2 and self.options.has_large_blob and
            input.extensions.large_blob_key and credential.resident;

        // 10. The signature counter: per credential, from zero (U2F: zero).
        const counter: u32 = 0;
        credential.sign_count = 0;

        // 11. The attested credential data.
        // A key generate() made is valid.
        const public_key = credential.key.cosePublicKey(self.allocator) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.InvalidKey => invariant.fail(@src(), "the new credential's key is one generate() made"),
        };
        defer self.allocator.free(public_key);

        // 13. The authenticator data.
        var flags: u8 = flag_at;
        if (input.require_user_presence) flags |= flag_up;
        if (input.require_user_verification) flags |= flag_uv;
        if (credential.backup_eligible) flags |= flag_be;
        if (credential.backup_state) flags |= flag_bs;
        flags = self.applyOverrides(flags);
        const ext_bytes = try encodeMap(self.allocator, &ext);
        defer if (ext_bytes) |b| self.allocator.free(b);
        const auth_data = try authenticatorData(self.allocator, input.rp_id, flags, counter, .{
            .aaguid = self.aaguid,
            .credential_id = credential.id,
            .public_key = public_key,
        }, ext_bytes);
        errdefer self.allocator.free(auth_data);

        // 12, 14. The attestation statement format and object.
        const format = self.chooseFormat(input.attestation_formats);
        const attestation_object = try self.attestationObject(random, format, auth_data, input.client_data_hash, credential);
        errdefer self.allocator.free(attestation_object);

        const credential_id = try self.allocator.dupe(u8, credential.id);
        errdefer self.allocator.free(credential_id);
        const public_key_copy = try self.allocator.dupe(u8, public_key);
        errdefer self.allocator.free(public_key_copy);

        // 7.4.4: credentials[(rpEntity.id, userHandle)] - a discoverable
        // credential replaces the one stored for the same RP and user. A
        // server-side one is stored too: a virtual authenticator decrypts
        // nothing, it looks its credentials up (6.3.1 step 2).
        if (credential.resident) self.removeDiscoverable(input.rp_id, input.user_id);
        credential_owned = false;
        if (!try self.store(credential)) {
            // A credential ID already stored (32 random bytes: never in
            // practice) - 6.3.2 step 8's "any error occurred".
            self.allocator.free(public_key_copy);
            self.allocator.free(credential_id);
            self.allocator.free(attestation_object);
            self.allocator.free(auth_data);
            if (hmac_output) |o| self.allocator.free(o);
            return .{ .failed = .unknown };
        }

        return .{ .ok = .{
            .attestation_object = attestation_object,
            .auth_data = auth_data,
            .credential_id = credential_id,
            .public_key = public_key_copy,
            .algorithm = chosen.cose(),
            .credential = credential,
            .hmac_secret_output = hmac_output,
            .hmac_secret = hmac_secret,
            .cred_blob_stored = cred_blob_stored,
            .large_blob_supported = large_blob_supported,
            .rk = credential.resident,
        } };
    }

    fn removeDiscoverable(self: *Authenticator, rp_id: []const u8, user_handle: []const u8) void {
        var i: usize = 0;
        while (i < self.credentials.items.len) {
            const c = self.credentials.items[i];
            if (c.resident and std.mem.eql(u8, c.rp_id, rp_id) and c.user_handle != null and std.mem.eql(u8, c.user_handle.?, user_handle)) {
                _ = self.credentials.orderedRemove(i);
                c.deinit(self.allocator);
                continue;
            }
            i += 1;
        }
    }

    fn applyOverrides(self: *const Authenticator, flags: u8) u8 {
        var f = flags;
        if (self.overrides.bad_up) f &= ~flag_up;
        if (self.overrides.bad_uv) f &= ~flag_uv;
        return f;
    }

    pub const Format = enum { none, packed_self, fido_u2f };

    /// 6.3.2 step 12: the first supported of `formats`, else the one this
    /// authenticator prefers - "packed" for CTAP2 (self attestation, 8.2),
    /// "fido-u2f" for U2F (a CTAP1 device always attests; the client
    /// conveys "none" by replacing it, 5.1.3 step 22 constructCredentialAlg
    /// 1).
    pub fn chooseFormat(self: *const Authenticator, formats: []const []const u8) Format {
        switch (self.options.protocol) {
            .u2f => return .fido_u2f,
            .ctap2 => {
                for (formats) |f| {
                    if (std.mem.eql(u8, f, "none")) return .none;
                    if (std.mem.eql(u8, f, "packed")) return .packed_self;
                }
                return .packed_self;
            },
        }
    }

    /// 6.5.4 Generating an Attestation Object.
    fn attestationObject(self: *Authenticator, random: Random, format: Format, auth_data: []const u8, client_data_hash: [32]u8, credential: *const Credential) Allocator.Error![]u8 {
        const a = self.allocator;
        var out: std.ArrayListUnmanaged(u8) = .empty;
        errdefer out.deinit(a);
        const w: cbor.Writer = .{ .allocator = a, .out = &out };
        // { "fmt", "attStmt", "authData" } - canonical: by key length.
        try w.mapHeader(3);
        try w.text("fmt");
        switch (format) {
            .none => {
                try w.text("none");
                try w.text("attStmt");
                try w.mapHeader(0);
            },
            .packed_self => {
                // 8.2 self attestation: alg and sig over authData ||
                // clientDataHash with the credential private key; no x5c.
                try w.text("packed");
                try w.text("attStmt");
                const message = try concat(a, auth_data, &client_data_hash);
                defer a.free(message);
                const sig = credential.key.sign(a, message) catch |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    error.InvalidKey => invariant.fail(@src(), "the new credential's key is one generate() made"),
                };
                defer a.free(sig);
                try w.mapHeader(2);
                try w.text("alg");
                try w.int(credential.key.algorithm().cose());
                try w.text("sig");
                try w.bytes(self.maybeBogus(sig));
            },
            .fido_u2f => {
                try w.text("fido-u2f");
                try w.text("attStmt");
                const attestation = try self.u2fAttestation(random);
                // 8.6: sig over 0x00 || rpIdHash || clientDataHash ||
                // credentialId || publicKeyU2F, by the attestation key.
                var signed: std.ArrayListUnmanaged(u8) = .empty;
                defer signed.deinit(a);
                try signed.append(a, 0x00);
                try signed.appendSlice(a, auth_data[0..32]);
                try signed.appendSlice(a, &client_data_hash);
                try signed.appendSlice(a, credential.id);
                const point = es256Point(credential.key);
                try signed.appendSlice(a, &point);
                const sig = attestation.key.sign(a, signed.items) catch |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    error.InvalidKey => invariant.fail(@src(), "the U2F attestation key is one generate() made"),
                };
                defer a.free(sig);
                // { "sig", "x5c" }: same length, bytewise.
                try w.mapHeader(2);
                try w.text("sig");
                try w.bytes(self.maybeBogus(sig));
                try w.text("x5c");
                try w.arrayHeader(1);
                try w.bytes(attestation.certificate);
            },
        }
        try w.text("authData");
        try w.bytes(auth_data);
        return out.toOwnedSlice(a);
    }

    fn maybeBogus(self: *const Authenticator, sig: []u8) []u8 {
        if (self.overrides.bogus_signature) @memset(sig, 0);
        return sig;
    }

    fn u2fAttestation(self: *Authenticator, random: Random) Allocator.Error!*const U2fAttestation {
        if (self.u2f_attestation == null) {
            const key = PrivateKey.generate(.es256, random);
            var serial: [8]u8 = undefined;
            random.fill(&serial);
            const certificate = x509.selfSigned(self.allocator, key, &serial, "Crane Virtual U2F Authenticator") catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.InvalidKey => invariant.fail(@src(), "the U2F attestation key is one generate() made"),
            };
            self.u2f_attestation = .{ .key = key, .certificate = certificate };
        }
        return &self.u2f_attestation.?;
    }

    /// 6.3.3 authenticatorGetAssertion.
    pub fn getAssertion(self: *Authenticator, input: GetAssertionInput) Allocator.Error!GetAssertionResult {
        const a = self.allocator;
        // 1. Well-formed parameters.
        if (input.rp_id.len == 0) return .{ .failed = .unknown };
        // 2-5. credentialOptions.
        var options: std.ArrayListUnmanaged(*Credential) = .empty;
        defer options.deinit(a);
        if (input.allow) |allow| {
            for (allow) |descriptor| {
                const found = self.lookup(descriptor.id) orelse continue;
                if (std.mem.indexOfScalar(*Credential, options.items, found) != null) continue;
                try options.append(a, found);
            }
        } else {
            // Without a list, a U2F authenticator has nothing to offer (it
            // can sign only with a key handle it is given), and a CTAP2 one
            // offers its discoverable credentials.
            for (self.credentials.items) |c| if (c.resident) try options.append(a, c);
        }
        var i: usize = 0;
        while (i < options.items.len) {
            if (!std.mem.eql(u8, options.items[i].rp_id, input.rp_id)) {
                _ = options.orderedRemove(i);
            } else i += 1;
        }
        // 6. None left.
        if (options.items.len == 0) return .{ .failed = .not_allowed };
        // 7. The user selects one, with an authorization gesture: the newest
        // first (CTAP 2.1 6.2.2 step 12), the only one with a list.
        if (input.require_user_verification and !self.canVerifyUser()) return .{ .failed = .not_allowed };
        const verified = self.gesture(input.require_user_verification) orelse return .pending;
        if (!verified) return .{ .failed = .not_allowed };
        var selected = options.items[0];
        if (input.allow == null) {
            for (options.items) |c| {
                if (c.created > selected.created) selected = c;
            }
        }

        // 8. Extensions.
        var ext = cbor.MapBuilder.init(a);
        defer ext.deinit();
        var hmac_output: ?[]u8 = null;
        errdefer if (hmac_output) |o| a.free(o);
        var cred_blob: ?[]u8 = null;
        errdefer if (cred_blob) |b| a.free(b);
        if (self.options.protocol == .ctap2) {
            if (self.options.has_cred_blob and input.extensions.get_cred_blob) {
                var buf: std.ArrayListUnmanaged(u8) = .empty;
                defer buf.deinit(a);
                try (cbor.Writer{ .allocator = a, .out = &buf }).bytes(selected.cred_blob orelse "");
                try ext.putTextKey("credBlob", buf.items);
                cred_blob = try a.dupe(u8, selected.cred_blob orelse "");
            }
            var chosen_salts = input.extensions.hmac_secret;
            for (input.extensions.hmac_secret_by_credential) |entry| {
                if (std.mem.eql(u8, entry.id, selected.id)) chosen_salts = entry.salts;
            }
            if (chosen_salts) |salts| {
                if (self.options.hmacSecret()) {
                    if (selected.cred_random) |r| {
                        hmac_output = try hmacSecretOutput(a, r, input.require_user_verification, salts);
                    }
                }
            }
        }

        // 9. The signature counter.
        if (selected.sign_count) |*count| count.* +%= 1;
        const counter: u32 = selected.sign_count orelse 0;

        // 10. The authenticator data, without attested credential data.
        var flags: u8 = 0;
        if (input.require_user_presence) flags |= flag_up;
        if (input.require_user_verification) flags |= flag_uv;
        if (selected.backup_eligible) flags |= flag_be;
        if (selected.backup_state) flags |= flag_bs;
        flags = self.applyOverrides(flags);
        const ext_bytes = try encodeMap(a, &ext);
        defer if (ext_bytes) |b| a.free(b);
        const auth_data = try authenticatorData(a, input.rp_id, flags, counter, null, ext_bytes);
        errdefer a.free(auth_data);

        // 11. The assertion signature over authenticatorData || hash.
        const message = try concat(a, auth_data, &input.client_data_hash);
        defer a.free(message);
        const signature = selected.key.sign(a, message) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.InvalidKey => return .{ .failed = .unknown },
        };
        errdefer a.free(signature);
        _ = self.maybeBogus(signature);

        const credential_id = try a.dupe(u8, selected.id);
        errdefer a.free(credential_id);
        const user_handle: ?[]u8 = if (selected.user_handle) |h| try a.dupe(u8, h) else null;

        // 13. What is returned.
        return .{ .ok = .{
            .credential_id = credential_id,
            .id_returned = if (input.allow) |allow| allow.len != 1 else true,
            .auth_data = auth_data,
            .signature = signature,
            .user_handle = user_handle,
            .credential = selected,
            .hmac_secret_output = hmac_output,
            .cred_blob = cred_blob,
        } };
    }

    /// Whether `credential` can hold a large blob (CTAP 2.1 6.10
    /// authenticatorLargeBlobs, which WebAuthn 10.1.5 uses): a CTAP2
    /// authenticator with large blob storage keeps them for discoverable
    /// credentials only (Chromium's webauthn_handler.cc AddCredential
    /// refuses a large blob on a non-resident credential,
    /// kRequiresResidentKey).
    pub fn largeBlobSupported(self: *const Authenticator, credential: *const Credential) bool {
        return self.options.protocol == .ctap2 and self.options.has_large_blob and credential.resident;
    }

    /// Stores `blob` as `credential`'s large blob, replacing any earlier one
    /// (the caller checked largeBlobSupported).
    pub fn setLargeBlob(self: *Authenticator, credential: *Credential, blob: []const u8) Allocator.Error!void {
        const copy = try self.allocator.dupe(u8, blob);
        if (credential.large_blob) |old| self.allocator.free(old);
        credential.large_blob = copy;
    }

    /// 6.3.5 silentCredentialDiscovery: the discoverable credentials scoped
    /// to `rp_id`, borrowed.
    pub fn silentCredentialDiscovery(self: *const Authenticator, allocator: Allocator, rp_id: []const u8) Allocator.Error![]*Credential {
        var found: std.ArrayListUnmanaged(*Credential) = .empty;
        errdefer found.deinit(allocator);
        for (self.credentials.items) |c| {
            if (!c.resident) continue;
            if (!std.mem.eql(u8, c.rp_id, rp_id)) continue;
            try found.append(allocator, c);
        }
        return found.toOwnedSlice(allocator);
    }
};

pub const max_cred_blob_length = 32;
pub const default_min_pin_length = 4;

/// CTAP 2.1 12.5 hmac-secret's output: HMAC-SHA-256(CredRandom, salt1) [||
/// HMAC-SHA-256(CredRandom, salt2)], with CredRandomWithUV when the user was
/// verified, else CredRandomWithoutUV. The PIN protocol's encryption is the
/// transport between client and authenticator, which an in-process
/// authenticator does not have; the client gets the plain outputs.
fn hmacSecretOutput(allocator: Allocator, cred_random: [2][32]u8, uv: bool, salts: Salts) Allocator.Error![]u8 {
    const HmacSha256 = std.crypto.auth.hmac.sha2.HmacSha256;
    const secret = if (uv) cred_random[0] else cred_random[1];
    const out = try allocator.alloc(u8, if (salts.second != null) 64 else 32);
    HmacSha256.create(out[0..32], &salts.first, &secret);
    if (salts.second) |second| HmacSha256.create(out[32..64], &second, &secret);
    return out;
}

fn es256Point(key: PrivateKey) [65]u8 {
    return switch (key) {
        .es256 => |scalar| blk: {
            const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
            const secret = Es256.SecretKey.fromBytes(scalar) catch |err| invariant.unexpected(err, @src());
            const pair = Es256.KeyPair.fromSecretKey(secret) catch |err| invariant.unexpected(err, @src());
            break :blk pair.public_key.toUncompressedSec1();
        },
        .eddsa => invariant.fail(@src(), "fido-u2f attests only U2F credentials, which are ES256"),
    };
}

fn concat(allocator: Allocator, first: []const u8, second: []const u8) Allocator.Error![]u8 {
    const out = try allocator.alloc(u8, first.len + second.len);
    @memcpy(out[0..first.len], first);
    @memcpy(out[first.len..], second);
    return out;
}

fn encodeMap(allocator: Allocator, map: *cbor.MapBuilder) Allocator.Error!?[]u8 {
    if (map.count() == 0) return null;
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try map.finish(.{ .allocator = allocator, .out = &out });
    return try out.toOwnedSlice(allocator);
}

pub const AttestedCredentialData = struct {
    aaguid: [16]u8,
    credential_id: []const u8,
    /// The COSE_Key.
    public_key: []const u8,
};

/// 6.1 "perform the following steps to generate an authenticator data
/// structure": rpIdHash || flags || signCount (big-endian) || attested
/// credential data (6.5.1: aaguid || credentialIdLength (big-endian, 2) ||
/// credentialId || credentialPublicKey) || extensions. AT and ED follow
/// what is included.
pub fn authenticatorData(allocator: Allocator, rp_id: []const u8, flags: u8, counter: u32, attested: ?AttestedCredentialData, extensions: ?[]const u8) Allocator.Error![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    var rp_id_hash: [32]u8 = undefined;
    Sha256.hash(rp_id, &rp_id_hash, .{});
    try out.appendSlice(allocator, &rp_id_hash);
    var f = flags & ~(flag_at | flag_ed);
    if (attested != null) f |= flag_at;
    if (extensions != null) f |= flag_ed;
    try out.append(allocator, f);
    var count: [4]u8 = undefined;
    std.mem.writeInt(u32, &count, counter, .big);
    try out.appendSlice(allocator, &count);
    if (attested) |data| {
        try out.appendSlice(allocator, &data.aaguid);
        var length: [2]u8 = undefined;
        std.mem.writeInt(u16, &length, @intCast(data.credential_id.len), .big);
        try out.appendSlice(allocator, &length);
        try out.appendSlice(allocator, data.credential_id);
        try out.appendSlice(allocator, data.public_key);
    }
    if (extensions) |e| try out.appendSlice(allocator, e);
    return out.toOwnedSlice(allocator);
}

/// A parsed authenticator data structure (views into the bytes).
pub const ParsedAuthenticatorData = struct {
    rp_id_hash: []const u8,
    flags: u8,
    sign_count: u32,
    aaguid: ?[]const u8 = null,
    credential_id: ?[]const u8 = null,
    /// The COSE_Key's bytes.
    public_key: ?[]const u8 = null,
    extensions: ?[]const u8 = null,
};

/// Parses authenticator data, reading the COSE_Key's extent with the CBOR
/// decoder (`scratch` holds its tree).
pub fn parseAuthenticatorData(scratch: Allocator, bytes: []const u8) cbor.DecodeError!ParsedAuthenticatorData {
    if (bytes.len < 37) return error.Malformed;
    var result: ParsedAuthenticatorData = .{
        .rp_id_hash = bytes[0..32],
        .flags = bytes[32],
        .sign_count = std.mem.readInt(u32, bytes[33..37], .big),
    };
    var pos: usize = 37;
    if (result.flags & flag_at != 0) {
        if (bytes.len < pos + 18) return error.Malformed;
        result.aaguid = bytes[pos..][0..16];
        pos += 16;
        const length = std.mem.readInt(u16, bytes[pos..][0..2], .big);
        pos += 2;
        if (bytes.len - pos < length) return error.Malformed;
        result.credential_id = bytes[pos..][0..length];
        pos += length;
        var consumed: usize = 0;
        _ = try cbor.decodePrefix(scratch, bytes[pos..], &consumed);
        result.public_key = bytes[pos..][0..consumed];
        pos += consumed;
    }
    if (result.flags & flag_ed != 0) {
        var consumed: usize = 0;
        _ = try cbor.decodePrefix(scratch, bytes[pos..], &consumed);
        result.extensions = bytes[pos..][0..consumed];
        pos += consumed;
    }
    if (pos != bytes.len) return error.Malformed;
    return result;
}

// ============================================================================
// Tests
// ============================================================================

const TestRandom = keys.TestRandom;

fn hashOf(text: []const u8) [32]u8 {
    var h: [32]u8 = undefined;
    Sha256.hash(text, &h, .{});
    return h;
}

fn testAuthenticator(options: Options) Authenticator {
    return Authenticator.init(std.testing.allocator, options);
}

test "makeCredential then getAssertion: authenticator data, counters and a verifiable signature" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 7 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .transport = .usb });
    defer auth.deinit();

    var made = switch (try auth.makeCredential(stream.random(), .{
        .client_data_hash = hashOf("create"),
        .rp_id = "web-platform.test",
        .user_id = "user-1",
        .user_name = "madeline",
        .user_display_name = "Madeline",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
        .attestation_formats = &.{"none"},
    })) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer made.deinit(a);

    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    const object = try cbor.decode(arena.allocator(), made.attestation_object);
    try std.testing.expectEqualStrings("none", object.getText("fmt").?.text);
    try std.testing.expectEqualSlices(u8, made.auth_data, object.getText("authData").?.bytes);
    const parsed = try parseAuthenticatorData(arena.allocator(), made.auth_data);
    try std.testing.expectEqualSlices(u8, &hashOf("web-platform.test"), parsed.rp_id_hash);
    try std.testing.expectEqual(flag_up | flag_at, parsed.flags);
    try std.testing.expectEqual(@as(u32, 0), parsed.sign_count);
    try std.testing.expectEqualSlices(u8, made.credential_id, parsed.credential_id.?);
    try std.testing.expectEqualSlices(u8, made.public_key, parsed.public_key.?);
    try std.testing.expectEqual(@as(usize, 1), auth.credentials.items.len);

    var got = switch (try auth.getAssertion(.{
        .rp_id = "web-platform.test",
        .client_data_hash = hashOf("get"),
        .allow = &.{.{ .id = made.credential_id }},
        .require_user_verification = false,
    })) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer got.deinit(a);
    try std.testing.expect(!got.id_returned);
    try std.testing.expectEqualSlices(u8, "user-1", got.user_handle.?);
    const assertion = try parseAuthenticatorData(arena.allocator(), got.auth_data);
    try std.testing.expectEqual(flag_up, assertion.flags);
    try std.testing.expectEqual(@as(u32, 1), assertion.sign_count);
    try std.testing.expect(assertion.credential_id == null);

    const cose = try cbor.decode(arena.allocator(), made.public_key);
    var point: [65]u8 = undefined;
    point[0] = 4;
    @memcpy(point[1..33], cose.getInt(-2).?.bytes);
    @memcpy(point[33..65], cose.getInt(-3).?.bytes);
    const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
    const public = try Es256.PublicKey.fromSec1(&point);
    const signed = try concat(a, got.auth_data, &hashOf("get"));
    defer a.free(signed);
    try (try Es256.Signature.fromDer(got.signature)).verify(signed, public);
}

test "makeCredential follows the model's error order" {
    var stream: TestRandom = .{ .seed = 8 };
    var auth = testAuthenticator(.{ .protocol = .ctap2 });
    defer auth.deinit();
    const base: MakeCredentialInput = .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
    };
    // 2: no supported algorithm.
    var input = base;
    input.algorithms = &.{ 42, -257 };
    try std.testing.expectEqual(Status.not_supported, (try auth.makeCredential(stream.random(), input)).failed);
    // 4: resident key on an authenticator without.
    input = base;
    input.require_resident_key = true;
    try std.testing.expectEqual(Status.constraint, (try auth.makeCredential(stream.random(), input)).failed);
    // 5: user verification on an authenticator without.
    input = base;
    input.require_user_verification = true;
    try std.testing.expectEqual(Status.constraint, (try auth.makeCredential(stream.random(), input)).failed);
    // 1: a user handle of 65 bytes.
    input = base;
    const long_handle: [65]u8 = @splat('x');
    input.user_id = &long_handle;
    try std.testing.expectEqual(Status.unknown, (try auth.makeCredential(stream.random(), input)).failed);
    // 6: no consent - the request never answers.
    auth.options.is_user_consenting = false;
    try std.testing.expect((try auth.makeCredential(stream.random(), base)) == .pending);
    try std.testing.expectEqual(@as(usize, 0), auth.credentials.items.len);
}

test "an excluded credential answers InvalidStateError, a failed verification NotAllowedError" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 9 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .has_user_verification = true, .is_user_verified = false });
    defer auth.deinit();
    const base: MakeCredentialInput = .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
    };
    var made = (try auth.makeCredential(stream.random(), base)).ok;
    defer made.deinit(a);
    var input = base;
    input.exclude = &.{.{ .id = made.credential_id }};
    try std.testing.expectEqual(Status.invalid_state, (try auth.makeCredential(stream.random(), input)).failed);
    // Another RP's exclude list does not match.
    input.rp_id = "other.example";
    var other = (try auth.makeCredential(stream.random(), input)).ok;
    defer other.deinit(a);
    input = base;
    input.require_user_verification = true;
    try std.testing.expectEqual(Status.not_allowed, (try auth.makeCredential(stream.random(), input)).failed);
    auth.options.is_user_verified = true;
    var verified = (try auth.makeCredential(stream.random(), input)).ok;
    defer verified.deinit(a);
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    const parsed = try parseAuthenticatorData(arena.allocator(), verified.auth_data);
    try std.testing.expectEqual(flag_up | flag_uv | flag_at, parsed.flags);
}

test "a discoverable credential replaces the one for the same RP and user, and is found without a list" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 10 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .has_resident_key = true });
    defer auth.deinit();
    const base: MakeCredentialInput = .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "user",
        .require_resident_key = true,
        .require_user_verification = false,
        .algorithms = &.{-7},
    };
    var first = (try auth.makeCredential(stream.random(), base)).ok;
    defer first.deinit(a);
    var second = (try auth.makeCredential(stream.random(), base)).ok;
    defer second.deinit(a);
    try std.testing.expectEqual(@as(usize, 1), auth.credentials.items.len);
    var got = (try auth.getAssertion(.{ .rp_id = "example.com", .client_data_hash = hashOf("g"), .require_user_verification = false })).ok;
    defer got.deinit(a);
    try std.testing.expect(got.id_returned);
    try std.testing.expectEqualSlices(u8, second.credential_id, got.credential_id);
    // Another RP finds nothing.
    try std.testing.expectEqual(Status.not_allowed, (try auth.getAssertion(.{ .rp_id = "other.example", .client_data_hash = hashOf("g"), .require_user_verification = false })).failed);
    const found = try auth.silentCredentialDiscovery(a, "example.com");
    defer a.free(found);
    try std.testing.expectEqual(@as(usize, 1), found.len);
}

test "a U2F authenticator attests with fido-u2f and a self-signed certificate" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 11 };
    var auth = testAuthenticator(.{ .protocol = .u2f, .transport = .usb });
    defer auth.deinit();
    var made = (try auth.makeCredential(stream.random(), .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{ -8, -7 },
        .attestation_formats = &.{"none"},
    })).ok;
    defer made.deinit(a);
    try std.testing.expectEqual(@as(i32, -7), made.algorithm);
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    const object = try cbor.decode(arena.allocator(), made.attestation_object);
    try std.testing.expectEqualStrings("fido-u2f", object.getText("fmt").?.text);
    const statement = object.getText("attStmt").?;
    try std.testing.expectEqual(@as(usize, 1), statement.getText("x5c").?.array.len);
    // The signature verifies with the certificate's key.
    const cert = statement.getText("x5c").?.array[0].bytes;
    const point = try x509.subjectPublicKey(cert);
    const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
    const public = try Es256.PublicKey.fromSec1(point);
    var signed: std.ArrayListUnmanaged(u8) = .empty;
    defer signed.deinit(a);
    try signed.append(a, 0);
    try signed.appendSlice(a, &hashOf("example.com"));
    try signed.appendSlice(a, &hashOf("c"));
    try signed.appendSlice(a, made.credential_id);
    const cose = try cbor.decode(arena.allocator(), made.public_key);
    try signed.append(a, 4);
    try signed.appendSlice(a, cose.getInt(-2).?.bytes);
    try signed.appendSlice(a, cose.getInt(-3).?.bytes);
    try (try Es256.Signature.fromDer(statement.getText("sig").?.bytes)).verify(signed.items, public);
    // U2F cannot sign without a key handle list.
    try std.testing.expectEqual(Status.not_allowed, (try auth.getAssertion(.{ .rp_id = "example.com", .client_data_hash = hashOf("g"), .require_user_verification = false })).failed);
}

test "packed self attestation signs authData || clientDataHash with the credential key" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 12 };
    var auth = testAuthenticator(.{ .protocol = .ctap2 });
    defer auth.deinit();
    var made = (try auth.makeCredential(stream.random(), .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
        .attestation_formats = &.{},
    })).ok;
    defer made.deinit(a);
    var arena = std.heap.ArenaAllocator.init(a);
    defer arena.deinit();
    const object = try cbor.decode(arena.allocator(), made.attestation_object);
    try std.testing.expectEqualStrings("packed", object.getText("fmt").?.text);
    const statement = object.getText("attStmt").?;
    try std.testing.expectEqual(@as(i64, -7), statement.getText("alg").?.asInt().?);
    try std.testing.expect(statement.getText("x5c") == null);
    const cose = try cbor.decode(arena.allocator(), made.public_key);
    var point: [65]u8 = undefined;
    point[0] = 4;
    @memcpy(point[1..33], cose.getInt(-2).?.bytes);
    @memcpy(point[33..65], cose.getInt(-3).?.bytes);
    const Es256 = std.crypto.sign.ecdsa.EcdsaP256Sha256;
    const signed = try concat(a, made.auth_data, &hashOf("c"));
    defer a.free(signed);
    try (try Es256.Signature.fromDer(statement.getText("sig").?.bytes)).verify(signed, try Es256.PublicKey.fromSec1(&point));
}

test "response override bits clear UP and UV and zero the signature" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 13 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .has_user_verification = true, .is_user_verified = true });
    defer auth.deinit();
    var made = (try auth.makeCredential(stream.random(), .{
        .client_data_hash = hashOf("c"),
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = true,
        .algorithms = &.{-7},
    })).ok;
    defer made.deinit(a);
    auth.overrides = .{ .bogus_signature = true, .bad_uv = true, .bad_up = true };
    var got = (try auth.getAssertion(.{
        .rp_id = "example.com",
        .client_data_hash = hashOf("g"),
        .allow = &.{.{ .id = made.credential_id }},
        .require_user_verification = true,
    })).ok;
    defer got.deinit(a);
    try std.testing.expectEqual(@as(u8, 0), got.auth_data[32] & (flag_up | flag_uv));
    for (got.signature) |b| try std.testing.expectEqual(@as(u8, 0), b);
}

test "credentials are kept in ID order and removed by ID" {
    const a = std.testing.allocator;
    var auth = testAuthenticator(.{});
    defer auth.deinit();
    for ([_][]const u8{ "\x03", "\x01", "\x02" }) |id| {
        const c = try a.create(Credential);
        c.* = .{
            .id = try a.dupe(u8, id),
            .key = .{ .es256 = @splat(1) },
            .rp_id = try a.dupe(u8, "example.com"),
            .user_handle = null,
            .user_name = try a.dupe(u8, ""),
            .user_display_name = try a.dupe(u8, ""),
            .resident = false,
            .sign_count = null,
            .backup_eligible = false,
            .backup_state = false,
        };
        try std.testing.expect(try auth.store(c));
    }
    try std.testing.expectEqualSlices(u8, "\x01", auth.credentials.items[0].id);
    try std.testing.expectEqualSlices(u8, "\x03", auth.credentials.items[2].id);
    try std.testing.expect(auth.remove("\x02"));
    try std.testing.expect(!auth.remove("\x02"));
    try std.testing.expectEqual(@as(usize, 2), auth.credentials.items.len);
}

test "getCredBlob returns the stored blob, or an empty one, and large blobs are kept per discoverable credential" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 9 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .ctap2_version = .ctap2_1, .has_resident_key = true, .has_cred_blob = true, .has_large_blob = true });
    defer auth.deinit();
    const base: MakeCredentialInput = .{
        .client_data_hash = hashOf("create"),
        .rp_id = "web-platform.test",
        .user_id = "user-1",
        .require_resident_key = true,
        .require_user_verification = false,
        .algorithms = &.{-7},
    };
    var with_blob_input = base;
    with_blob_input.extensions = .{ .cred_blob = "sixteen bytes!!!", .large_blob_key = true };
    var with_blob = switch (try auth.makeCredential(stream.random(), with_blob_input)) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer with_blob.deinit(a);
    try std.testing.expectEqual(@as(?bool, true), with_blob.cred_blob_stored);
    try std.testing.expect(with_blob.large_blob_supported);

    var got = switch (try auth.getAssertion(.{
        .rp_id = "web-platform.test",
        .client_data_hash = hashOf("get"),
        .allow = &.{.{ .id = with_blob.credential_id }},
        .require_user_verification = false,
        .extensions = .{ .get_cred_blob = true },
    })) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer got.deinit(a);
    try std.testing.expectEqualSlices(u8, "sixteen bytes!!!", got.cred_blob.?);

    // Large blobs: none yet; one written is read back; a non-discoverable
    // credential cannot hold one.
    const credential = auth.lookup(with_blob.credential_id).?;
    try std.testing.expect(auth.largeBlobSupported(credential));
    try std.testing.expect(credential.large_blob == null);
    try auth.setLargeBlob(credential, "a certificate");
    try auth.setLargeBlob(credential, "a newer certificate");
    try std.testing.expectEqualSlices(u8, "a newer certificate", credential.large_blob.?);

    var plain_input = base;
    plain_input.require_resident_key = false;
    plain_input.user_id = "user-2";
    var plain = switch (try auth.makeCredential(stream.random(), plain_input)) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer plain.deinit(a);
    try std.testing.expect(!auth.largeBlobSupported(auth.lookup(plain.credential_id).?));
    var no_blob = switch (try auth.getAssertion(.{
        .rp_id = "web-platform.test",
        .client_data_hash = hashOf("get"),
        .allow = &.{.{ .id = plain.credential_id }},
        .require_user_verification = false,
        .extensions = .{ .get_cred_blob = true },
    })) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer no_blob.deinit(a);
    try std.testing.expectEqualSlices(u8, "", no_blob.cred_blob.?);
}

test "hmac-secret: enabled at creation, evaluated there with salts, and per credential at assertion" {
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 10 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .ctap2_version = .ctap2_1, .has_prf = true });
    defer auth.deinit();
    const one: Salts = .{ .first = @splat(1) };
    const two: Salts = .{ .first = @splat(1), .second = @splat(2) };
    var made = switch (try auth.makeCredential(stream.random(), .{
        .client_data_hash = hashOf("create"),
        .rp_id = "web-platform.test",
        .user_id = "user-1",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
        .extensions = .{ .hmac_secret = true, .hmac_secret_mc = two },
    })) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer made.deinit(a);
    try std.testing.expect(made.hmac_secret);
    try std.testing.expectEqual(@as(usize, 64), made.hmac_secret_output.?.len);

    const assert_with = struct {
        fn run(au: *Authenticator, id: []const u8, ext: GetAssertionExtensions) ![]u8 {
            var got = switch (try au.getAssertion(.{
                .rp_id = "web-platform.test",
                .client_data_hash = hashOf("get"),
                .allow = &.{.{ .id = id }},
                .require_user_verification = false,
                .extensions = ext,
            })) {
                .ok => |o| o,
                else => return error.TestUnexpectedResult,
            };
            defer got.deinit(std.testing.allocator);
            return std.testing.allocator.dupe(u8, got.hmac_secret_output.?);
        }
    }.run;
    const by_eval = try assert_with(&auth, made.credential_id, .{ .hmac_secret = one });
    defer a.free(by_eval);
    try std.testing.expectEqual(@as(usize, 32), by_eval.len);
    // The same salt evaluates the same at creation and at assertion.
    try std.testing.expectEqualSlices(u8, made.hmac_secret_output.?[0..32], by_eval);
    // An entry for the selected credential wins over eval.
    const by_credential = try assert_with(&auth, made.credential_id, .{
        .hmac_secret = one,
        .hmac_secret_by_credential = &.{.{ .id = made.credential_id, .salts = .{ .first = @splat(3) } }},
    });
    defer a.free(by_credential);
    try std.testing.expect(!std.mem.eql(u8, by_eval, by_credential));
    // An entry for another credential does not.
    const other = try assert_with(&auth, made.credential_id, .{
        .hmac_secret = one,
        .hmac_secret_by_credential = &.{.{ .id = "another", .salts = .{ .first = @splat(3) } }},
    });
    defer a.free(other);
    try std.testing.expectEqualSlices(u8, by_eval, other);
}

test "an empty user handle is well formed; one over 64 bytes is not" {
    // WebAuthn 4 "user handle": "an opaque byte sequence with a maximum size
    // of 64 bytes" - no minimum (Chromium's virtual CTAP2 device takes any
    // user.id); the client accepts an empty user.id (integrator ruling,
    // 2026-11-28 6:11 AM ET).
    const a = std.testing.allocator;
    var stream: TestRandom = .{ .seed = 11 };
    var auth = testAuthenticator(.{ .protocol = .ctap2, .ctap2_version = .ctap2_1 });
    defer auth.deinit();
    const base: MakeCredentialInput = .{
        .client_data_hash = hashOf("create"),
        .rp_id = "web-platform.test",
        .user_id = "",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
    };
    var made = switch (try auth.makeCredential(stream.random(), base)) {
        .ok => |o| o,
        else => return error.TestUnexpectedResult,
    };
    defer made.deinit(a);
    var too_long = base;
    const long_handle: [65]u8 = @splat(1);
    too_long.user_id = &long_handle;
    try std.testing.expectEqual(MakeCredentialResult{ .failed = .unknown }, try auth.makeCredential(stream.random(), too_long));
}
