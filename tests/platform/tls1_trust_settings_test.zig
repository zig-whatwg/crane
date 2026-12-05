//! macOS's trust settings, judged for TLS server authentication (GitHub
//! #132; kit/curl/system_trust.zig, which darwin runs over Security.framework's
//! answers and the testing platform over its fake store - reached here
//! through the testing platform's controls).
//!
//! The rules are Chrome's (net/cert/internal/trust_store_mac.cc,
//! IsTrustSettingsTrustedForPolicy and IsTrustDictionaryTrustedForPolicy, at
//! Chromium 9521cd97d3f3) with the key-usage constraint Firefox and Safari
//! apply, and Apple's domain precedence: user over admin over system
//! (SecTrustSettings.h).

const std = @import("std");
const platform = @import("platform");
const testing = std.testing;

const adapter = platform.adapter;
const Setting = adapter.TrustSetting;
const Status = adapter.TrustStatus;

fn status(settings: []const Setting, self_issued: bool) Status {
    return adapter.trustSettingsStatus(settings, self_issued);
}

test "an empty trust settings array is Always Trust: a trust anchor if the certificate is a root" {
    try testing.expectEqual(Status.trusted, status(&.{}, true));
    // kSecTrustSettingsResultTrustRoot is invalid for a non-root.
    try testing.expectEqual(Status.unspecified, status(&.{}, false));
}

test "a setting with no result is TrustRoot: for a root only" {
    try testing.expectEqual(Status.trusted, status(&.{.{}}, true));
    try testing.expectEqual(Status.unspecified, status(&.{.{}}, false));
    try testing.expectEqual(Status.trusted, status(&.{.{ .result = .trust_root }}, true));
}

test "TrustAsRoot makes any certificate a trust anchor" {
    try testing.expectEqual(Status.trusted, status(&.{.{ .result = .trust_as_root }}, false));
    try testing.expectEqual(Status.trusted, status(&.{.{ .result = .trust_as_root }}, true));
}

test "Deny (Never Trust) denies, root or not" {
    try testing.expectEqual(Status.denied, status(&.{.{ .result = .deny }}, true));
    try testing.expectEqual(Status.denied, status(&.{.{ .result = .deny }}, false));
}

test "Unspecified and an unreadable result say nothing" {
    try testing.expectEqual(Status.unspecified, status(&.{.{ .result = .unspecified }}, true));
    try testing.expectEqual(Status.unspecified, status(&.{.{ .result = .invalid }}, true));
}

test "a setting for another policy than TLS server authentication does not apply" {
    try testing.expectEqual(Status.unspecified, status(&.{.{ .ssl_policy = false, .result = .deny }}, true));
    try testing.expectEqual(Status.unspecified, status(&.{.{ .ssl_policy = false }}, true));
    try testing.expectEqual(Status.denied, status(&.{.{ .ssl_policy = true, .result = .deny }}, true));
    try testing.expectEqual(Status.trusted, status(&.{.{ .ssl_policy = true }}, true));
}

test "a setting scoped to one application or by a policy string does not apply" {
    try testing.expectEqual(Status.unspecified, status(&.{.{ .application = true }}, true));
    try testing.expectEqual(Status.unspecified, status(&.{.{ .application = true, .result = .deny }}, true));
    try testing.expectEqual(Status.unspecified, status(&.{.{ .policy_string = true }}, true));
}

test "a key usage constrains the setting to signing (Firefox and Safari)" {
    try testing.expectEqual(Status.trusted, status(&.{.{ .key_usage = adapter.trust_key_use_any }}, true));
    try testing.expectEqual(Status.trusted, status(&.{.{ .key_usage = adapter.trust_key_use_sign_cert }}, true));
    try testing.expectEqual(Status.trusted, status(&.{.{ .key_usage = adapter.trust_key_use_signature }}, true));
    // kSecTrustSettingsKeyUseEnDecryptData: not for a TLS anchor.
    try testing.expectEqual(Status.unspecified, status(&.{.{ .key_usage = 0x2 }}, true));
    // An unreadable usage reads as none.
    try testing.expectEqual(Status.unspecified, status(&.{.{ .key_usage = 0 }}, true));
}

test "the first setting that says something decides" {
    try testing.expectEqual(Status.trusted, status(&.{ .{ .ssl_policy = false, .result = .deny }, .{ .result = .trust_root } }, true));
    try testing.expectEqual(Status.trusted, status(&.{ .{ .result = .trust_root }, .{ .result = .deny } }, true));
    try testing.expectEqual(Status.denied, status(&.{ .{ .result = .unspecified }, .{ .result = .deny } }, true));
}

test "the user's settings override the admin's, which override the system's" {
    const der = "not read: self-issued is given";
    const trusted: []const Setting = &.{};
    const denied: []const Setting = &.{.{ .result = .deny }};
    const silent: []const Setting = &.{.{ .result = .unspecified }};
    const across = adapter.trustStatusAcrossDomains;
    // A public root (the system domain) the user marks Never Trust.
    try testing.expectEqual(Status.denied, across(.{ .der = der, .self_issued = true, .settings = .{ denied, null, trusted } }));
    // An administrator denies it; the user trusts it again.
    try testing.expectEqual(Status.trusted, across(.{ .der = der, .self_issued = true, .settings = .{ trusted, denied, trusted } }));
    try testing.expectEqual(Status.denied, across(.{ .der = der, .self_issued = true, .settings = .{ null, denied, trusted } }));
    // A domain whose settings say nothing passes to the next.
    try testing.expectEqual(Status.trusted, across(.{ .der = der, .self_issued = true, .settings = .{ silent, null, trusted } }));
    try testing.expectEqual(Status.unspecified, across(.{ .der = der, .self_issued = true, .settings = .{ silent, null, null } }));
    try testing.expectEqual(Status.unspecified, across(.{ .der = der, .self_issued = true, .settings = .{ null, null, null } }));
}

test "self-issued: a certificate whose issuer is its subject" {
    const root = try derOfFile("tests/fetch/fixtures/tls1/root.pem");
    defer testing.allocator.free(root);
    const leaf = try derOfFile("tests/fetch/fixtures/tls1/leaf.pem");
    defer testing.allocator.free(leaf);
    try testing.expectEqual(@as(?bool, true), adapter.certificateSelfIssued(root));
    try testing.expectEqual(@as(?bool, false), adapter.certificateSelfIssued(leaf));
    try testing.expectEqual(@as(?bool, null), adapter.certificateSelfIssued("not a certificate"));
    try testing.expectEqual(@as(?bool, null), adapter.certificateSelfIssued(root[0 .. root.len / 2]));
}

/// The DER of the one certificate in the PEM file at `path` (lane tls1's
/// fixtures, tests/fetch/fixtures/tls1/README.md).
fn derOfFile(path: []const u8) ![]u8 {
    const pem = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(64 * 1024));
    defer testing.allocator.free(pem);
    return derOfPem(testing.allocator, pem);
}

/// The DER of the one certificate in `pem`.
fn derOfPem(allocator: std.mem.Allocator, pem: []const u8) ![]u8 {
    const begin = "-----BEGIN CERTIFICATE-----";
    const end = "-----END CERTIFICATE-----";
    const start = (std.mem.indexOf(u8, pem, begin) orelse return error.NoCertificate) + begin.len;
    const stop = std.mem.indexOfPos(u8, pem, start, end) orelse return error.NoCertificate;
    const decoder = std.base64.standard.decoderWithIgnore(" \t\r\n");
    const out = try allocator.alloc(u8, decoder.calcSizeUpperBound(stop - start));
    errdefer allocator.free(out);
    const n = try decoder.decode(out, pem[start..stop]);
    return allocator.realloc(out, n);
}
