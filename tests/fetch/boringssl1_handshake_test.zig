//! Handshakes that use what Chrome's ClientHello offers (queue 276 step 6):
//! a loopback BoringSSL server (boringssl1_handshake_server.zig) that takes
//! only X25519MLKEM768, sends its certificate compressed with Brotli and
//! answers ALPS for h2. A Browser's connection (kit/curl's handle options
//! and trust store) completes the handshake with it - the key agreement,
//! the certificate decompression (net/ssl/cert_compression.cc
//! DecompressBrotliCert, in kit/curl chrome_tls.zig) and the verification
//! of the decompressed chain all work - and ALPS is negotiated with
//! Chrome's empty HTTP/2 settings. Fixtures: tests/fetch/fixtures/
//! boringssl1/ (README there).

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;
const server_mod = @import("boringssl1_handshake_server.zig");

const root = "tests/fetch/fixtures/boringssl1/server-root.pem";
const leaf = "tests/fetch/fixtures/boringssl1/server-leaf.pem";
const leaf_key = "tests/fetch/fixtures/boringssl1/server-leaf.key";

/// One request from a Browser that trusts the fixture root, to the server
/// at `port` as https://boringssl1.test. What curl answered.
fn request(port: u16, store: *kit.trust.Store) !curl.CURLcode {
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    var url_buffer: [64]u8 = undefined;
    const url = try std.fmt.bufPrintSentinel(&url_buffer, "https://boringssl1.test:{d}/", .{port}, 0);
    var resolve_buffer: [64]u8 = undefined;
    const resolve = try std.fmt.bufPrintSentinel(&resolve_buffer, "boringssl1.test:{d}:127.0.0.1", .{port}, 0);
    const resolve_list = curl.slist_append(null, resolve.ptr) orelse return error.OutOfMemory;
    defer curl.slist_free_all(resolve_list);
    try kit.options.apply(handle, testing.allocator, .{ .ca_bundle_path = root, .trust = store });
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, url.ptr);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_RESOLVE, resolve_list);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_TIMEOUT_MS, @as(c_long, 20_000));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_NOSIGNAL, @as(c_long, 1));
    return curl.easy_perform(handle);
}

test "a Browser's connection completes a handshake that takes only X25519MLKEM768, compresses the certificate with Brotli and answers ALPS" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try server_mod.Server.start(testing.allocator, leaf, leaf_key);
    defer server.deinit(testing.allocator);
    var store = kit.trust.Store.init(testing.allocator);
    defer store.deinit();

    const code = try request(server.port, &store);
    var waited: usize = 0;
    while (server.count.load(.acquire) < 1 and waited < 2000) : (waited += 1) platform.sleepThread(5 * std.time.ns_per_ms);
    try testing.expectEqual(@as(u32, 1), server.count.load(.acquire));
    const report = server.reports[0];

    // The handshake completed on both ends: neither a connect error (35)
    // nor a verification failure (60) - the server closes it after.
    try testing.expectEqual(@as(c_int, 1), report.accepted);
    try testing.expect(code != curl.c.CURLE_SSL_CONNECT_ERROR);
    try testing.expect(code != curl.c.CURLE_PEER_FAILED_VERIFICATION);
    // The hybrid post-quantum group, the one the server allows.
    try testing.expectEqual(@as(u16, 0x11ec), report.group);
    // The certificate went compressed, and the client took it.
    try testing.expect(report.compressed >= 1);
    // h2 with ALPS, and Chrome's settings for it: none.
    try testing.expectEqualStrings("h2", report.protocol());
    try testing.expect(report.alps);
    try testing.expectEqual(@as(usize, 0), report.client_alps_len);
}
