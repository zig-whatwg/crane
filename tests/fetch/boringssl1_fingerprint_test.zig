//! Crane's TLS ClientHello is Chrome 157's (queue 276 step 5): the settings
//! net/socket/ssl_client_socket_impl.cc gives BoringSSL at 157.0.8103.51,
//! made by Crane's handle options (kit/curl options.zig) on every TLS
//! connection. Checked against Chrome 157's own ClientHellos, recorded by
//! lane net2's fingerprint echo (wpt-results/lanes/net2/probes/
//! fingerprint-248/out/chrome1.jsonl, a headless Chrome 157 against
//! https://localhost): the JA4, the extension set and its per-connection
//! order, groups and key shares, signature algorithms, ALPN and ALPS,
//! certificate compression, ECH GREASE, OCSP and SCT requests, and trust
//! anchor IDs.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;
const server = @import("boringssl1_fingerprint_server.zig");

test {
    _ = server;
}

/// Chrome 157's JA4 for a fresh connection to https://localhost:<port>/.
const chrome_ja4 = "t13d1517h2_8daaf6152771_cb7bf5808d99";

/// Chrome 157's extensions, GREASE left out (chrome1.jsonl, every fresh
/// connection), sorted.
const chrome_extensions = [_]u16{ 0x0000, 0x0005, 0x000a, 0x000b, 0x000d, 0x0010, 0x0012, 0x0017, 0x001b, 0x0023, 0x002b, 0x002d, 0x0033, 0x44cd, 0xca34, 0xfe0d, 0xff01 };

/// Chrome 157's cipher suites after its GREASE value, in order.
const chrome_ciphers = [_]u16{ 0x1301, 0x1302, 0x1303, 0xc02b, 0xc02f, 0xc02c, 0xc030, 0xcca9, 0xcca8, 0xc013, 0xc014, 0x009c, 0x009d, 0x002f, 0x0035 };

/// Its supported_groups after GREASE: X25519MLKEM768, X25519, P-256, P-384.
const chrome_groups = [_]u16{ 0x11ec, 0x001d, 0x0017, 0x0018 };

/// Its key shares after GREASE's one byte: X25519MLKEM768's 1216 bytes and
/// X25519's 32.
const chrome_key_shares = [_]u16{ 0x11ec, 0x001d };
const chrome_key_share_lengths = [_]u16{ 1216, 32 };

/// Its signature_algorithms after GREASE: kVerifyPrefs.
const chrome_signature_algorithms = [_]u16{ 0x0904, 0x0905, 0x0906, 0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601 };

/// Its supported_versions after GREASE.
const chrome_versions = [_]u16{ 0x0304, 0x0303 };

/// The lengths an ECH GREASE extension takes (BoringSSL ssl/
/// encrypted_client_hello.cc setup_ech_grease, Chrome's as Crane's): the
/// outer type, cipher suite, config id and X25519 enc (42 bytes) and a
/// random payload of 32 * random_size(4, 7) bytes plus the AEAD's 16-byte
/// tag. chrome1.jsonl shows 186 three times and 250 once.
const ech_grease_lengths = [_]u16{ 42 + 32 * 4 + 16, 42 + 32 * 5 + 16, 42 + 32 * 6 + 16, 42 + 32 * 7 + 16 };

const connections = 3;

/// One connection to the echo server at `port`, made as a Browser's
/// connection is (kit/curl's handle options with the Browser's trust
/// store), each on a handle of its own so each is a new connection. The
/// server closes it after the ClientHello, so the transfer fails.
fn connect(port: u16, store: *kit.trust.Store) !void {
    return connectWith(port, store, .http2);
}

const Alpn = enum { http2, http11 };

/// `connect`, for a handle that offers h2 (curl's default, a fetch) or
/// speaks HTTP/1.1 alone (CURL_HTTP_VERSION_1_1: a WebSocket that does not
/// offer h2).
fn connectWith(port: u16, store: *kit.trust.Store, alpn: Alpn) !void {
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    var url_buffer: [64]u8 = undefined;
    const url = try std.fmt.bufPrintSentinel(&url_buffer, "https://localhost:{d}/", .{port}, 0);
    if (alpn == .http11) _ = curl.easy_setopt(handle, curl.c.CURLOPT_HTTP_VERSION, @as(c_long, curl.c.CURL_HTTP_VERSION_1_1));
    try kit.options.apply(handle, testing.allocator, .{ .trust = store, .offers_http2 = alpn == .http2 });
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, url.ptr);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_TIMEOUT_MS, @as(c_long, 20_000));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_NOSIGNAL, @as(c_long, 1));
    _ = curl.easy_perform(handle);
}

/// The ClientHellos of `connections` fresh connections.
fn hellos() !struct { srv: *server.Server, store: kit.trust.Store } {
    try fetch.network.globalInit();
    errdefer fetch.network.globalCleanup();
    const srv = try server.Server.start(testing.allocator);
    errdefer srv.deinit(testing.allocator);
    var store = kit.trust.Store.init(testing.allocator);
    errdefer store.deinit();
    for (0..connections) |_| try connect(srv.port, &store);
    var waited: usize = 0;
    while (srv.count.load(.acquire) < connections and waited < 2000) : (waited += 1) platform.sleepThread(5 * std.time.ns_per_ms);
    try testing.expectEqual(@as(u32, connections), srv.count.load(.acquire));
    for (srv.hellos[0..connections]) |*hello| try testing.expect(hello.parsed);
    return .{ .srv = srv, .store = store };
}

fn withoutGrease(values: []const u16, out: []u16) []u16 {
    var n: usize = 0;
    for (values) |v| {
        if (server.isGrease(v)) continue;
        out[n] = v;
        n += 1;
    }
    return out[0..n];
}

test "every fresh connection's JA4 is Chrome 157's" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var got = try hellos();
    defer {
        got.store.deinit();
        got.srv.deinit(testing.allocator);
        fetch.network.globalCleanup();
    }
    for (got.srv.hellos[0..connections]) |*hello| {
        var out: [36]u8 = undefined;
        try testing.expectEqualStrings(chrome_ja4, server.ja4(hello, &out));
    }
}

test "the extensions are Chrome 157's set, with GREASE first and last, in an order that changes between connections" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var got = try hellos();
    defer {
        got.store.deinit();
        got.srv.deinit(testing.allocator);
        fetch.network.globalCleanup();
    }
    var orders: [connections][64]u16 = undefined;
    for (got.srv.hellos[0..connections], 0..) |*hello, i| {
        const sent = hello.extensions.slice();
        // BoringSSL's GREASE extensions: an empty one first and a one-byte
        // one last, around the permuted rest (chrome1.jsonl's shape).
        try testing.expect(sent.len > 2);
        try testing.expect(server.isGrease(sent[0]));
        try testing.expect(server.isGrease(sent[sent.len - 1]));
        try testing.expectEqual(@as(u16, 0), hello.extension_lengths.items[0]);
        try testing.expectEqual(@as(u16, 1), hello.extension_lengths.items[sent.len - 1]);
        var buffer: [64]u16 = undefined;
        const set = withoutGrease(sent, &buffer);
        @memcpy(orders[i][0..set.len], set);
        const sorted = buffer[0..set.len];
        std.mem.sort(u16, sorted, {}, std.sort.asc(u16));
        try testing.expectEqualSlices(u16, &chrome_extensions, sorted);
    }
    // SSL_set_permute_extensions: three fresh connections do not all send
    // the same order (the chance that they do is 1 in (17!)^2).
    var differs = false;
    for (1..connections) |i| {
        if (!std.mem.eql(u16, orders[0][0..chrome_extensions.len], orders[i][0..chrome_extensions.len])) differs = true;
    }
    try testing.expect(differs);
}

test "cipher suites, groups, key shares, signature algorithms and versions are Chrome 157's, each after a GREASE value" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var got = try hellos();
    defer {
        got.store.deinit();
        got.srv.deinit(testing.allocator);
        fetch.network.globalCleanup();
    }
    for (got.srv.hellos[0..connections]) |*hello| {
        try testing.expectEqual(@as(u16, 0x0303), hello.legacy_version);
        const lists = [_]struct { got: []const u16, want: []const u16 }{
            .{ .got = hello.ciphers.slice(), .want = &chrome_ciphers },
            .{ .got = hello.groups.slice(), .want = &chrome_groups },
            .{ .got = hello.key_share_groups.slice(), .want = &chrome_key_shares },
            .{ .got = hello.signature_algorithms.slice(), .want = &chrome_signature_algorithms },
            .{ .got = hello.versions.slice(), .want = &chrome_versions },
        };
        for (lists) |list| {
            try testing.expect(list.got.len == list.want.len + 1);
            try testing.expect(server.isGrease(list.got[0]));
            try testing.expectEqualSlices(u16, list.want, list.got[1..]);
        }
        // The GREASE key share is one byte (BoringSSL's), then the two
        // real shares at their sizes.
        try testing.expectEqual(@as(u16, 1), hello.key_share_lengths.items[0]);
        try testing.expectEqualSlices(u16, &chrome_key_share_lengths, hello.key_share_lengths.slice()[1..]);
    }
}

test "ALPN offers h2 then http/1.1, ALPS h2 on the new codepoint, certificate compression brotli, ECH GREASE, OCSP and SCT, trust anchor IDs" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var got = try hellos();
    defer {
        got.store.deinit();
        got.srv.deinit(testing.allocator);
        fetch.network.globalCleanup();
    }
    for (got.srv.hellos[0..connections]) |*hello| {
        try testing.expectEqualStrings("localhost", hello.server_name.text());
        try testing.expectEqual(@as(usize, 2), hello.alpn.len);
        try testing.expectEqualStrings("h2", hello.alpn.items[0].text());
        try testing.expectEqualStrings("http/1.1", hello.alpn.items[1].text());
        // application_settings at 17613 (SSL_set_alps_use_new_codepoint):
        // h2 alone.
        try testing.expectEqual(@as(usize, 1), hello.alps.len);
        try testing.expectEqualStrings("h2", hello.alps.items[0].text());
        // compress_certificate: brotli (2) alone (RFC 8879).
        try testing.expectEqualSlices(u16, &.{2}, hello.compress_certificate.slice());
        // encrypted_client_hello GREASE, at one of the lengths Chrome's sends.
        const ech = hello.extensionLength(0xfe0d) orelse return error.NoEchGrease;
        try testing.expect(std.mem.indexOfScalar(u16, &ech_grease_lengths, ech) != null);
        // status_request and signed_certificate_timestamp (RFC 6066 8,
        // RFC 6962 3.3.1), an empty session ticket, trust anchor IDs.
        try testing.expect(hello.extensionLength(5) != null);
        try testing.expectEqual(@as(?u16, 0), hello.extensionLength(18));
        try testing.expectEqual(@as(?u16, 0), hello.extensionLength(35));
        try testing.expect((hello.extensionLength(0xca34) orelse 0) > 2);
        // No pre_shared_key on a fresh connection.
        try testing.expectEqual(@as(?u16, null), hello.extensionLength(41));
    }
}

test "an HTTP/1.1-only connection offers ALPN http/1.1 alone and no ALPS, as Chrome's does" {
    // Chrome adds ALPS only for the protocols its ALPN offers
    // (SSLClientSocketImpl::Init), and a connection that may speak HTTP/1.1
    // alone offers http/1.1 alone (connect_job_params_factory.cc
    // ConfigureAlpn, kHttp11Only: a WebSocket that does not offer h2).
    if (!kit.trust.enabled) return error.SkipZigTest;
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const srv = try server.Server.start(testing.allocator);
    defer srv.deinit(testing.allocator);
    var store = kit.trust.Store.init(testing.allocator);
    defer store.deinit();
    try connectWith(srv.port, &store, .http11);
    var waited: usize = 0;
    while (srv.count.load(.acquire) < 1 and waited < 2000) : (waited += 1) platform.sleepThread(5 * std.time.ns_per_ms);
    try testing.expectEqual(@as(u32, 1), srv.count.load(.acquire));
    const hello = &srv.hellos[0];
    try testing.expect(hello.parsed);
    try testing.expectEqual(@as(usize, 1), hello.alpn.len);
    try testing.expectEqualStrings("http/1.1", hello.alpn.items[0].text());
    try testing.expectEqual(@as(?u16, null), hello.extensionLength(17613));
    try testing.expectEqual(@as(?u16, null), hello.extensionLength(17513));
}
