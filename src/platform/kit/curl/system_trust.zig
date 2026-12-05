//! The platform's TLS trust store, the kit's part of it (protocol
//! systemTrustAnchors; GitHub #132): the rules every platform shares, in
//! plain Zig, so the testing platform runs the same code the shipped ones do
//! (docs/lessons/testing-a-test-reaches-platform-code-only-through-the-testing-adapter.md).
//!
//! - `bundleTrustAnchors`: the bundle file of a Linux distribution (first
//!   match, trust.zig `system_bundles`), every certificate in it trusted -
//!   where update-ca-certificates and update-ca-trust put the roots an
//!   administrator adds, and leave out the ones they block. linux answers
//!   this, and the testing platform when a test set no fake store.
//! - `statusOf`, `statusAcrossDomains`, `anchorsOf`: macOS's trust settings,
//!   evaluated as Chrome evaluates them (net/cert/internal/trust_store_mac.cc,
//!   IsTrustSettingsTrustedForPolicy, IsTrustDictionaryTrustedForPolicy,
//!   IsCertificateTrustedForPolicy; read at Chromium 9521cd97d3f3, BSD-3, the
//!   algorithm reproduced) with the key-usage constraint Firefox
//!   (security/manager/ssl/EnterpriseRoots.cpp ProcessCertificateTrustSettings)
//!   and Safari apply. darwin converts what Security.framework answers into
//!   `TrustSetting`s (darwin/trust_anchors.zig); the testing platform's fake
//!   store holds them directly.

const std = @import("std");
const platform = @import("platform");

const log = std.log.scoped(.trust_store);

// ---------------------------------------------------------------------------
// Bundle files

/// The bundle files this build's OS keeps, first match wins (trust.zig
/// `system_bundles`, which a handle made outside a Browser also reads).
const system_bundles = @import("kit_curl_share").trust.system_bundles;

/// The largest bundle read: Debian's is 220 KB, Fedora's 230 KB.
const max_bundle_bytes = 8 * 1024 * 1024;

/// The first of `system_bundles` that can be read, each certificate in it
/// handed to `sink` as trusted. Nothing when there is none (iOS) or it
/// cannot be read.
pub fn bundleTrustAnchors(allocator: std.mem.Allocator, sink: platform.TrustAnchorSink) void {
    // A plain read of a file: the single-threaded Io (kit/curl root.zig's
    // futexIo, for the same reason).
    const io = std.Io.Threaded.global_single_threaded.io();
    for (system_bundles) |path| {
        const pem = std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(max_bundle_bytes)) catch continue;
        defer allocator.free(pem);
        const handed = pemCertificates(allocator, pem, sink) catch |err| {
            log.warn("the system bundle {s} could not be read: {s}", .{ path, @errorName(err) });
            return;
        };
        if (handed == 0) log.warn("the system bundle {s} holds no certificate", .{path});
        return;
    }
}

/// Every "CERTIFICATE" block of the PEM text `pem` (RFC 7468 2, 5.1),
/// decoded and handed to `sink` as trusted; how many. Text between blocks is
/// skipped, and so is a block whose base64 does not decode (mbedTLS's PEM
/// reader skips what it cannot parse the same way).
pub fn pemCertificates(allocator: std.mem.Allocator, pem: []const u8, sink: platform.TrustAnchorSink) error{OutOfMemory}!usize {
    const begin = "-----BEGIN CERTIFICATE-----";
    const end = "-----END CERTIFICATE-----";
    const decoder = std.base64.standard.decoderWithIgnore(" \t\r\n");
    var der: std.ArrayList(u8) = .empty;
    defer der.deinit(allocator);
    var handed: usize = 0;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, pem, at, begin)) |start| {
        const body_start = start + begin.len;
        const stop = std.mem.indexOfPos(u8, pem, body_start, end) orelse break;
        at = stop + end.len;
        const body = pem[body_start..stop];
        try der.resize(allocator, decoder.calcSizeUpperBound(body.len));
        const n = decoder.decode(der.items, body) catch continue;
        if (n == 0) continue;
        sink.add(sink.context, .trusted, .from(der.items[0..n]));
        handed += 1;
    }
    return handed;
}

// ---------------------------------------------------------------------------
// macOS trust settings

/// One usage-constraints dictionary of a certificate's trust settings
/// (SecTrustSettings.h: SecTrustSettingsCopyTrustSettings's array), as the
/// rules below read it.
pub const TrustSetting = struct {
    /// kSecTrustSettingsApplication is present: the setting is scoped to one
    /// application's code signature.
    application: bool = false,
    /// kSecTrustSettingsPolicyString is present: the setting is scoped to a
    /// host name (SSL) or an email address (S/MIME).
    policy_string: bool = false,
    /// kSecTrustSettingsPolicy: null when absent (every policy); otherwise
    /// whether its OID is kSecPolicyAppleSSL, TLS server authentication
    /// (false also for a policy that could not be read).
    ssl_policy: ?bool = null,
    /// kSecTrustSettingsKeyUsage: null when absent; otherwise its bits
    /// (kSecTrustSettingsKeyUse*), 0 for a value that could not be read.
    key_usage: ?u32 = null,
    /// kSecTrustSettingsResult: null when absent, which means
    /// kSecTrustSettingsResultTrustRoot; `.invalid` for a value that could not
    /// be read or is none of the four.
    result: ?Result = null,
};

/// SecTrustSettingsResult.
pub const Result = enum(u32) {
    invalid = 0,
    trust_root = 1,
    trust_as_root = 2,
    deny = 3,
    unspecified = 4,

    pub fn of(value: i64) Result {
        return switch (value) {
            1 => .trust_root,
            2 => .trust_as_root,
            3 => .deny,
            4 => .unspecified,
            else => .invalid,
        };
    }
};

/// kSecTrustSettingsKeyUse* (SecTrustSettings.h).
pub const key_use_signature: u32 = 0x00000001;
pub const key_use_sign_cert: u32 = 0x00000008;
pub const key_use_any: u32 = 0xffffffff;

/// What a certificate's trust settings make it for TLS server
/// authentication (Chrome's TrustStatus, less its UNKNOWN).
pub const Status = enum(u8) {
    /// Nothing said: the certificate is no anchor (it may still be an
    /// intermediate a server sends).
    unspecified,
    /// A trust anchor.
    trusted,
    /// Distrusted wherever it appears.
    denied,
};

/// The trust settings domains (SecTrustSettingsDomain), in the order Apple
/// applies them: user settings override admin settings, which override the
/// system's (SecTrustSettings.h; Firefox's GetCertificateTrustResult; Chrome
/// reads user then admin).
pub const Domain = enum(u8) { user = 0, admin = 1, system = 2 };

/// One usage-constraints dictionary, for TLS server authentication
/// (Chrome: IsTrustDictionaryTrustedForPolicy).
pub fn statusOfSetting(setting: TrustSetting, self_issued: bool) Status {
    // A setting scoped to one application: Chrome does not check the code
    // signature it names and skips the setting (Firefox distrusts the whole
    // certificate; Safari applies it to that application only - for Crane,
    // another application, so skipped: the majority, golden rule 2).
    if (setting.application) return .unspecified;
    // A setting scoped by a policy string (an SSL host name): Chrome and
    // Safari's other hosts skip it (Firefox distrusts the certificate).
    if (setting.policy_string) return .unspecified;
    // A key usage: the certificate is trusted for those operations only.
    // Firefox and Safari apply it (Firefox: signing, signing certificates or
    // any); Chrome ignores it. A setting for neither does not apply here.
    if (setting.key_usage) |usage| {
        if (usage != key_use_any and usage & (key_use_signature | key_use_sign_cert) == 0) return .unspecified;
    }
    // A policy: only TLS server authentication's applies.
    if (setting.ssl_policy) |is_ssl| if (!is_ssl) return .unspecified;
    // "If kSecTrustSettingsResult is not present in the trust dict,
    // kSecTrustSettingsResultTrustRoot is assumed."
    const result = setting.result orelse .trust_root;
    return switch (result) {
        .deny => .denied,
        // TrustRoot can only be set on a root, TrustAsRoot on any other; a
        // self-issued certificate takes either (Chrome's "bit of a hack",
        // which spares a signature check).
        .trust_root => if (self_issued) .trusted else .unspecified,
        .trust_as_root => .trusted,
        .unspecified, .invalid => .unspecified,
    };
}

/// A certificate's trust settings array in one domain (Chrome:
/// IsTrustSettingsTrustedForPolicy): the first dictionary that says
/// something decides. An empty array is "always trust this certificate",
/// kSecTrustSettingsResultTrustRoot - for a root.
pub fn statusOf(settings: []const TrustSetting, self_issued: bool) Status {
    if (settings.len == 0) return if (self_issued) .trusted else .unspecified;
    for (settings) |setting| {
        const status = statusOfSetting(setting, self_issued);
        if (status != .unspecified) return status;
    }
    return .unspecified;
}

/// One certificate of the platform's trust settings: its DER, whether it is
/// self-issued (its normalized subject is its normalized issuer), and its
/// settings in each domain (null: none there).
pub const CertificateTrust = struct {
    der: []const u8,
    self_issued: bool,
    settings: [3]?[]const TrustSetting = .{ null, null, null },
};

/// The domains in order: the first whose settings say something decides.
pub fn statusAcrossDomains(certificate: CertificateTrust) Status {
    for (certificate.settings) |maybe| {
        const settings = maybe orelse continue;
        const status = statusOf(settings, certificate.self_issued);
        if (status != .unspecified) return status;
    }
    return .unspecified;
}

/// Hand each of `certificates` that its settings trust or deny to `sink`.
pub fn anchorsOf(certificates: []const CertificateTrust, sink: platform.TrustAnchorSink) void {
    for (certificates) |certificate| switch (statusAcrossDomains(certificate)) {
        .trusted => sink.add(sink.context, .trusted, .from(certificate.der)),
        .denied => sink.add(sink.context, .denied, .from(certificate.der)),
        .unspecified => {},
    };
}

// ---------------------------------------------------------------------------
// DER

/// Whether the X.509 certificate `der` is self-issued - its issuer Name is
/// its subject Name, byte for byte (RFC 5280 6.1: "self-issued if the same
/// DN appears in the subject and issuer fields"); null when `der` is not a
/// certificate. The testing platform's fake store asks it; darwin asks
/// Security.framework for the normalized names.
pub fn selfIssued(der: []const u8) ?bool {
    var certificate = Reader{ .bytes = der };
    var tbs = Reader{ .bytes = certificate.sequence() orelse return null };
    var fields = Reader{ .bytes = tbs.sequence() orelse return null };
    // version [0] EXPLICIT, optional.
    if (fields.peekTag() == 0xa0) _ = fields.element() orelse return null;
    _ = fields.element() orelse return null; // serialNumber
    _ = fields.element() orelse return null; // signature
    const issuer = fields.element() orelse return null;
    _ = fields.element() orelse return null; // validity
    const subject = fields.element() orelse return null;
    return std.mem.eql(u8, issuer, subject);
}

const Reader = struct {
    bytes: []const u8,
    at: usize = 0,

    fn peekTag(self: *const Reader) ?u8 {
        return if (self.at < self.bytes.len) self.bytes[self.at] else null;
    }

    /// The next element, tag and length included.
    fn element(self: *Reader) ?[]const u8 {
        const start = self.at;
        const content = self.contents() orelse return null;
        _ = content;
        return self.bytes[start..self.at];
    }

    /// The next element's contents, if it is a SEQUENCE.
    fn sequence(self: *Reader) ?[]const u8 {
        if (self.peekTag() != 0x30) return null;
        return self.contents();
    }

    fn contents(self: *Reader) ?[]const u8 {
        if (self.at + 2 > self.bytes.len) return null;
        self.at += 1; // tag (one byte: every tag here is low-numbered)
        var length: usize = self.bytes[self.at];
        self.at += 1;
        if (length & 0x80 != 0) {
            const count = length & 0x7f;
            if (count == 0 or count > 4 or self.at + count > self.bytes.len) return null;
            length = 0;
            for (self.bytes[self.at..][0..count]) |byte| length = length << 8 | byte;
            self.at += count;
        }
        if (self.at + length > self.bytes.len) return null;
        const out = self.bytes[self.at..][0..length];
        self.at += length;
        return out;
    }
};
