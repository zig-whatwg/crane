//! GitHub #122: a TLS 1.2 server that signs its ServerKeyExchange with
//! rsa_pss_rsae_sha256 (0x0804). Measured on the hosts the issue names
//! (streamable.com, acdn.adnxs.com, the ESPN and New York Times ad hosts,
//! and the Fastly-fronted hosts of a crawl): each negotiates TLS 1.2,
//! ECDHE-RSA, and signs its key exchange with 0x0804, which Crane's
//! ClientHello offers (mbedTLS lists RSA-PSS for TLS 1.3). Crane answered
//! the ServerKeyExchange with alert 47 (illegal_parameter) and curl error 35,
//! "ssl_handshake returned: (-0x6600)" - MBEDTLS_ERR_SSL_ILLEGAL_PARAMETER,
//! net::ERR_SSL_PROTOCOL_ERROR - while Chrome, Firefox and Safari load them.
//!
//! The cause was mbedTLS 3.6.6's TLS 1.2 client (Mbed-TLS/mbedtls#10668):
//! ssl_tls12_client.c ssl_parse_signature_algorithm checked the scheme with
//! mbedtls_ssl_tls12_sig_alg_is_supported, which knows no RSA-PSS, though
//! RFC 8446 4.2.3 lets a TLS 1.2 server use an offered rsa_pss_rsae_*
//! scheme. Fixed upstream by #10672 (3.6 backport #10674), released in
//! mbedTLS 3.6.7.
//!
//! The server here (tls1_tls12_server.zig) is shaped like those hosts; the
//! client is a curl easy handle with Crane's options (kit/curl options.zig)
//! and a trust store holding the fixture root as the Browser's extra anchor.
//! Fixtures: tests/fetch/fixtures/tls1/ (README there).

const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;
const tls12 = @import("tls1_tls12_server.zig");
const platform = @import("platform");

const fixture_root = "tests/fetch/fixtures/tls1/root.pem";
const fixture_leaf = "tests/fetch/fixtures/tls1/leaf.pem";
const fixture_leaf_key = "tests/fetch/fixtures/tls1/leaf.key";

fn serveOnce(scheme: tls12.Scheme) !struct { fetched: tls12.Fetched, report: tls12.Report } {
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try tls12.Server.start(testing.allocator, .{
        .chain_pem_paths = &.{fixture_leaf},
        .key_pem_path = fixture_leaf_key,
        .scheme = scheme,
    });
    defer server.deinit();
    var store = kit.trust.Store.init(testing.allocator);
    defer store.deinit();
    const fetched = try tls12.get(server.port, &store, fixture_root);
    // The server records the connection when it ends: wait for it.
    var waited: usize = 0;
    while (server.connections.load(.acquire) < 1 and waited < 2000) : (waited += 1) platform.sleepThread(5 * std.time.ns_per_ms);
    try testing.expectEqual(@as(u32, 1), server.connections.load(.acquire));
    return .{ .fetched = fetched, .report = server.report(0) };
}

test "a TLS 1.2 server signing its key exchange with rsa_pkcs1_sha256 loads (the control)" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    const result = try serveOnce(.rsa_pkcs1_sha256);
    if (result.fetched.code != curl.CURLE_OK) std.debug.print("curl {d}: {s}\n", .{ result.fetched.code, result.fetched.errorText() });
    try testing.expectEqual(@as(curl.CURLcode, curl.CURLE_OK), result.fetched.code);
    try testing.expectEqual(@as(c_long, 200), result.fetched.status);
    try testing.expectEqualStrings("tls1 ok", result.fetched.text());
    try testing.expectEqual(tls12.Outcome.answered, result.report.outcome);
}

test "GitHub #122: a TLS 1.2 server signing its key exchange with rsa_pss_rsae_sha256 loads" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    const result = try serveOnce(.rsa_pss_rsae_sha256);
    if (result.fetched.code != curl.CURLE_OK) std.debug.print("curl {d}: {s}; the server saw {s} (alert {d})\n", .{ result.fetched.code, result.fetched.errorText(), @tagName(result.report.outcome), result.report.alert });
    // Not an alert after the ServerKeyExchange: the client took the
    // signature and went on with its ClientKeyExchange...
    try testing.expect(result.report.outcome != .alert);
    // ...to the answer.
    try testing.expectEqual(@as(curl.CURLcode, curl.CURLE_OK), result.fetched.code);
    try testing.expectEqual(@as(c_long, 200), result.fetched.status);
    try testing.expectEqualStrings("tls1 ok", result.fetched.text());
    try testing.expectEqual(tls12.Outcome.answered, result.report.outcome);
}
