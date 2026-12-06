//! macOS's TLS trust store (protocol systemTrustAnchors; GitHub #132): the
//! certificates of the user, admin and system trust settings domains,
//! through Security.framework, each judged by its trust settings for TLS
//! server authentication with the kit's rules (kit/curl/system_trust.zig).
//!
//! What a Keychain holds is trusted only through trust settings, as in
//! Chrome and Firefox: Chrome's TrustStoreMac reads the user and admin
//! domains beside its own root store (net/cert/internal/trust_store_mac.cc,
//! TrustDomainCacheFullCerts::Initialize, IsCertificateTrustedForPolicy;
//! Chromium 9521cd97d3f3), Firefox's enterprise roots do the same
//! (security/manager/ssl/EnterpriseRoots.cpp GatherEnterpriseCertsMacOS;
//! security.enterprise_roots.enabled, true by default). So a root a TLS
//! inspecting agent, antivirus or a developer proxy installs and trusts
//! (Keychain Access "Always Trust", `security add-trusted-cert`) is an
//! anchor, and one marked "Never Trust" is denied - even a public root.
//! Crane has no root store of its own: its public roots are the system
//! domain's, the roots macOS ships and Safari trusts (157 on macOS 27, where
//! the static /etc/ssl/cert.pem holds 128 and misses GlobalSign Root E46,
//! which a production host chains to). Apple's precedence: user settings
//! override admin settings, which override the system's (SecTrustSettings.h;
//! Firefox's GetCertificateTrustResult).
//!
//! Each certificate is evaluated once, with the settings of every domain
//! that lists it (SecTrustSettingsCopyCertificates) - a certificate's
//! settings are asked only of a domain that has some, as Chrome's
//! per-domain caches do. Security.framework's SecTrust*, SecPolicy* and
//! SecKeychain* calls must not run concurrently (Chromium's
//! crypto/apple/security_framework_lock.h, which serializes them behind one
//! process lock): `security_framework_lock` does that here (ruling tls1-4).
//!
//! The decision 6 of the platform protocol (2026-10-09) named SecTrust in
//! the TLS library's verify callback; macOS takes these anchors instead (for
//! Chrome's own verifier, kit/curl trust.zig, since queue 276), as Chrome
//! and Firefox do (ruling tls1-5): SecTrustEvaluate can block on AIA and
//! OCSP fetches inside curl's network thread. Decision 6 stays open for
//! iOS, which has no trust settings API.

const std = @import("std");
const platform = @import("platform");
const system_trust = @import("kit_curl").system_trust;

const log = std.log.scoped(.trust_store);

const CFTypeRef = *const anyopaque;
const CFIndex = isize;
const OSStatus = i32;

extern "c" fn CFRelease(cf: CFTypeRef) void;
extern "c" fn CFEqual(a: CFTypeRef, b: CFTypeRef) u8;
extern "c" fn CFGetTypeID(cf: CFTypeRef) usize;
extern "c" fn CFNumberGetTypeID() usize;
extern "c" fn CFNumberGetValue(number: CFTypeRef, the_type: CFIndex, value: *anyopaque) u8;
extern "c" fn CFArrayGetCount(array: CFTypeRef) CFIndex;
// The same declarations fonts.zig makes, type for type: one symbol, one type.
extern "c" fn CFArrayGetValueAtIndex(array: CFTypeRef, index: CFIndex) CFTypeRef;
extern "c" fn CFDataGetBytePtr(data: CFTypeRef) [*]const u8;
extern "c" fn CFDataGetLength(data: CFTypeRef) CFIndex;
extern "c" fn CFDictionaryContainsKey(dictionary: CFTypeRef, key: CFTypeRef) u8;
extern "c" fn CFDictionaryGetValue(dictionary: CFTypeRef, key: CFTypeRef) ?CFTypeRef;
extern "c" fn CFStringCreateWithCString(allocator: ?CFTypeRef, string: [*:0]const u8, encoding: u32) ?CFTypeRef;

extern "c" fn SecTrustSettingsCopyCertificates(domain: u32, certificates: *?CFTypeRef) OSStatus;
extern "c" fn SecTrustSettingsCopyTrustSettings(certificate: CFTypeRef, domain: u32, settings: *?CFTypeRef) OSStatus;
extern "c" fn SecCertificateCopyData(certificate: CFTypeRef) ?CFTypeRef;
extern "c" fn SecCertificateCopyNormalizedSubjectSequence(certificate: CFTypeRef) ?CFTypeRef;
extern "c" fn SecCertificateCopyNormalizedIssuerSequence(certificate: CFTypeRef) ?CFTypeRef;
extern "c" fn SecPolicyGetTypeID() usize;
extern "c" fn SecPolicyCopyProperties(policy: CFTypeRef) ?CFTypeRef;
extern "c" const kSecPolicyOid: CFTypeRef;
extern "c" const kSecPolicyAppleSSL: CFTypeRef;

/// CFNumberType kCFNumberSInt32Type, CFStringEncoding kCFStringEncodingUTF8.
const kCFNumberSInt32Type: CFIndex = 3;
const kCFStringEncodingUTF8: u32 = 0x08000100;
/// SecBase.h.
const errSecItemNotFound: OSStatus = -25300;
const errSecNoTrustSettings: OSStatus = -25263;

// process-wide: Security.framework's SecTrust*/SecPolicy*/SecKeychain* calls must not run concurrently (Chromium crypto/apple/security_framework_lock.h serializes them behind one process lock), and two Browsers' first HTTPS connections may walk the trust settings at once on their own network threads; a lock, ruling tls1-4
var security_framework_lock: std.Io.Mutex = .init;

/// The trust settings dictionary keys (SecTrustSettings.h): CFSTR() macros,
/// not exported symbols, so made here; a dictionary finds a key by value.
const Keys = struct {
    application: CFTypeRef,
    policy: CFTypeRef,
    policy_string: CFTypeRef,
    key_usage: CFTypeRef,
    result: CFTypeRef,

    fn make() ?Keys {
        var keys: Keys = undefined;
        var made: usize = 0;
        inline for (.{ .{ "application", "kSecTrustSettingsApplication" }, .{ "policy", "kSecTrustSettingsPolicy" }, .{ "policy_string", "kSecTrustSettingsPolicyString" }, .{ "key_usage", "kSecTrustSettingsKeyUsage" }, .{ "result", "kSecTrustSettingsResult" } }) |entry| {
            if (CFStringCreateWithCString(null, entry[1], kCFStringEncodingUTF8)) |string| {
                @field(keys, entry[0]) = string;
                made += 1;
            } else {
                keys.releaseFirst(made);
                return null;
            }
        }
        return keys;
    }

    fn releaseFirst(self: *const Keys, count: usize) void {
        inline for (.{ "application", "policy", "policy_string", "key_usage", "result" }, 0..) |name, i| {
            if (i < count) CFRelease(@field(self, name));
        }
    }

    fn release(self: *const Keys) void {
        self.releaseFirst(5);
    }
};

const domains = [_]system_trust.Domain{ .user, .admin, .system };

/// systemTrustAnchors on macOS.
pub fn systemTrustAnchors(allocator: std.mem.Allocator, browser: ?*platform.BrowserPlatform, sink: platform.TrustAnchorSink) void {
    _ = browser;
    std.Io.Threaded.mutexLockUncancelable(&security_framework_lock);
    defer std.Io.Threaded.mutexUnlock(&security_framework_lock);
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    walk(arena_state.allocator(), sink) catch |err| log.warn("the macOS trust settings could not be read whole: {s}", .{@errorName(err)});
}

const Listed = std.AutoHashMapUnmanaged([32]u8, void);

fn walk(arena: std.mem.Allocator, sink: platform.TrustAnchorSink) error{OutOfMemory}!void {
    const keys = Keys.make() orelse return error.OutOfMemory;
    defer keys.release();

    // Each domain's certificates, and which certificates each lists.
    var lists: [domains.len]?CFTypeRef = @splat(null);
    defer {
        for (lists) |list| if (list) |l| CFRelease(l);
    }
    var listed: [domains.len]Listed = @splat(.empty);
    for (domains, 0..) |domain, i| {
        var list: ?CFTypeRef = null;
        const status = SecTrustSettingsCopyCertificates(@backingInt(domain), &list);
        if (status != 0) {
            // No settings in that domain - the usual answer for admin.
            if (status != errSecNoTrustSettings) log.warn("SecTrustSettingsCopyCertificates({s}): OSStatus {d}", .{ @tagName(domain), status });
            continue;
        }
        lists[i] = list;
        const count = CFArrayGetCount(list.?);
        try listed[i].ensureTotalCapacity(arena, @intCast(@max(count, 0)));
        var at: CFIndex = 0;
        while (at < count) : (at += 1) {
            const certificate = CFArrayGetValueAtIndex(list.?, at);
            const der = copyData(certificate) orelse continue;
            defer CFRelease(der.data);
            listed[i].putAssumeCapacity(hash(der.bytes), {});
        }
    }

    // Each certificate once, with its settings in every domain that lists it.
    var seen: Listed = .empty;
    for (lists) |maybe_list| {
        const list = maybe_list orelse continue;
        const count = CFArrayGetCount(list);
        var at: CFIndex = 0;
        while (at < count) : (at += 1) {
            const certificate = CFArrayGetValueAtIndex(list, at);
            const der = copyData(certificate) orelse continue;
            defer CFRelease(der.data);
            const digest = hash(der.bytes);
            if ((try seen.getOrPut(arena, digest)).found_existing) continue;
            var trust: system_trust.CertificateTrust = .{ .der = der.bytes, .self_issued = selfIssued(certificate, der.bytes) };
            for (domains, 0..) |domain, i| {
                if (!listed[i].contains(digest)) continue;
                trust.settings[i] = try settingsIn(arena, &keys, certificate, domain);
            }
            system_trust.anchorsOf(&.{trust}, sink);
        }
    }
}

const Data = struct { data: CFTypeRef, bytes: []const u8 };

fn copyData(certificate: CFTypeRef) ?Data {
    const data = SecCertificateCopyData(certificate) orelse return null;
    const len = CFDataGetLength(data);
    if (len <= 0) {
        CFRelease(data);
        return null;
    }
    return .{ .data = data, .bytes = CFDataGetBytePtr(data)[0..@intCast(len)] };
}

fn hash(bytes: []const u8) [32]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    return digest;
}

/// Whether the certificate's normalized subject is its normalized issuer
/// (Chrome: `normalized_subject() == normalized_issuer()`), by
/// Security.framework's normalized sequences; the raw names when it has none.
fn selfIssued(certificate: CFTypeRef, der: []const u8) bool {
    const subject = SecCertificateCopyNormalizedSubjectSequence(certificate);
    defer if (subject) |s| CFRelease(s);
    const issuer = SecCertificateCopyNormalizedIssuerSequence(certificate);
    defer if (issuer) |s| CFRelease(s);
    if (subject != null and issuer != null) return CFEqual(subject.?, issuer.?) != 0;
    return system_trust.selfIssued(der) orelse false;
}

/// The certificate's trust settings in `domain`, as the kit's rules read
/// them; null when it has none there.
fn settingsIn(arena: std.mem.Allocator, keys: *const Keys, certificate: CFTypeRef, domain: system_trust.Domain) error{OutOfMemory}!?[]const system_trust.TrustSetting {
    var array: ?CFTypeRef = null;
    const status = SecTrustSettingsCopyTrustSettings(certificate, @backingInt(domain), &array);
    if (status != 0) {
        if (status != errSecItemNotFound) log.warn("SecTrustSettingsCopyTrustSettings({s}): OSStatus {d}", .{ @tagName(domain), status });
        return null;
    }
    defer CFRelease(array.?);
    const count: usize = @intCast(@max(CFArrayGetCount(array.?), 0));
    const settings = try arena.alloc(system_trust.TrustSetting, count);
    for (settings, 0..) |*setting, i| {
        setting.* = .{};
        const dictionary = CFArrayGetValueAtIndex(array.?, @intCast(i));
        setting.application = CFDictionaryContainsKey(dictionary, keys.application) != 0;
        setting.policy_string = CFDictionaryContainsKey(dictionary, keys.policy_string) != 0;
        if (CFDictionaryContainsKey(dictionary, keys.policy) != 0) setting.ssl_policy = isSslPolicy(CFDictionaryGetValue(dictionary, keys.policy));
        if (CFDictionaryContainsKey(dictionary, keys.key_usage) != 0) setting.key_usage = if (int32(CFDictionaryGetValue(dictionary, keys.key_usage))) |usage| @as(u32, @bitCast(usage)) else 0;
        if (CFDictionaryContainsKey(dictionary, keys.result) != 0) setting.result = if (int32(CFDictionaryGetValue(dictionary, keys.result))) |result| system_trust.Result.of(result) else .invalid;
    }
    return settings;
}

/// Whether `value` is a SecPolicy whose OID is TLS server authentication's
/// (kSecPolicyAppleSSL).
fn isSslPolicy(value: ?CFTypeRef) bool {
    const policy = value orelse return false;
    if (CFGetTypeID(policy) != SecPolicyGetTypeID()) return false;
    const properties = SecPolicyCopyProperties(policy) orelse return false;
    defer CFRelease(properties);
    const oid = CFDictionaryGetValue(properties, kSecPolicyOid) orelse return false;
    return CFEqual(oid, kSecPolicyAppleSSL) != 0;
}

/// `value` as an SInt32 CFNumber; null when it is none.
fn int32(value: ?CFTypeRef) ?i32 {
    const number = value orelse return null;
    if (CFGetTypeID(number) != CFNumberGetTypeID()) return null;
    var out: i32 = 0;
    if (CFNumberGetValue(number, kCFNumberSInt32Type, &out) == 0) return null;
    return out;
}
