//! GitHub #132: a Browser trusts what its platform's trust store trusts and
//! refuses what it denies (protocol systemTrustAnchors; kit/curl trust.zig).
//!
//! On macOS Crane trusted one file, /etc/ssl/cert.pem, so a root installed in
//! the Keychain - by a TLS-inspecting corporate agent, antivirus web
//! protection, or a developer proxy (Proxyman, Charles, mitmproxy) - was not
//! trusted, and every HTTPS site failed on such a Mac while Chrome and Safari
//! loaded it. Chrome reads the macOS trust settings domains beside its root
//! store and honours "Never Trust" (net/cert/internal/trust_store_mac.cc);
//! Firefox does the same (EnterpriseRoots.cpp, security.enterprise_roots).
//!
//! These tests install certificates in the testing platform's fake trust
//! store (platform.adapter.setTrustStore): macOS's trust settings domains as
//! a test controls them, judged by the same kit rules darwin judges
//! Security.framework's answers with (kit/curl/system_trust.zig) - never the
//! machine's own Keychain, whose user and admin domains a test cannot write
//! without an authorization prompt, and whose user domain is the user's.
//! The server is a loopback TLS 1.2 server (tls1_tls12_server.zig); the
//! client a curl easy handle with Crane's handle options and the Browser's
//! trust store. Fixtures: tests/fetch/fixtures/tls1/ (README there).

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;
const tls12 = @import("tls1_tls12_server.zig");

const root_pem = "tests/fetch/fixtures/tls1/root.pem";
const leaf_pem = "tests/fetch/fixtures/tls1/leaf.pem";
const leaf_key = "tests/fetch/fixtures/tls1/leaf.key";
const inter_pem = "tests/fetch/fixtures/tls1/inter.pem";
const leaf2_pem = "tests/fetch/fixtures/tls1/leaf2.pem";
const leaf2_key = "tests/fetch/fixtures/tls1/leaf2.key";
/// A root that signed nothing these servers send (trust_store_test's).
const unrelated_pem = "tests/fetch/fixtures/trust_store/ca.pem";

const Entry = platform.adapter.TrustEntry;

fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

/// A Browser's platform state with a fake trust store, and its kit trust
/// store reading it, as a Browser's network context sets them up.
const Browser = struct {
    platform: *platform.BrowserPlatform,
    store: kit.trust.Store,

    fn init(entries: []const Entry) !Browser {
        const browser_platform = try platform.createBrowserPlatform(testing.allocator, &.{}, no_events);
        errdefer platform.destroyBrowserPlatform(browser_platform);
        try platform.adapter.setTrustStore(browser_platform, entries);
        var store = kit.trust.Store.init(testing.allocator);
        store.source = fetch.network.network_context.platformTrustSource(browser_platform);
        return .{ .platform = browser_platform, .store = store };
    }

    fn deinit(self: *Browser) void {
        self.store.deinit();
        platform.destroyBrowserPlatform(self.platform);
    }
};

const Ders = struct {
    root: []u8,
    inter: []u8,
    unrelated: []u8,

    fn load() !Ders {
        const root = try tls12.derOf(testing.allocator, root_pem);
        errdefer testing.allocator.free(root);
        const inter = try tls12.derOf(testing.allocator, inter_pem);
        errdefer testing.allocator.free(inter);
        return .{ .root = root, .inter = inter, .unrelated = try tls12.derOf(testing.allocator, unrelated_pem) };
    }

    fn deinit(self: *Ders) void {
        testing.allocator.free(self.root);
        testing.allocator.free(self.inter);
        testing.allocator.free(self.unrelated);
    }
};

const deny: []const platform.adapter.TrustSetting = &.{.{ .result = .deny }};

const Chain = enum { leaf, through_intermediate };

/// One GET of the loopback server presenting `chain`, by a Browser whose
/// fake trust store holds `entries`, with `extra` as its extra anchors.
fn load(entries: []const Entry, chain: Chain, extra: ?[]const u8) !tls12.Fetched {
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try tls12.Server.start(testing.allocator, switch (chain) {
        .leaf => .{ .chain_pem_paths = &.{leaf_pem}, .key_pem_path = leaf_key, .scheme = .rsa_pkcs1_sha256 },
        .through_intermediate => .{ .chain_pem_paths = &.{ leaf2_pem, inter_pem }, .key_pem_path = leaf2_key, .scheme = .rsa_pkcs1_sha256 },
    });
    defer server.deinit();
    var browser = try Browser.init(entries);
    defer browser.deinit();
    return tls12.get(server.port, &browser.store, extra);
}

fn expectLoads(fetched: tls12.Fetched) !void {
    if (fetched.code != curl.CURLE_OK) std.debug.print("curl {d}: {s}\n", .{ fetched.code, fetched.errorText() });
    try testing.expectEqual(@as(curl.CURLcode, curl.CURLE_OK), fetched.code);
    try testing.expectEqual(@as(c_long, 200), fetched.status);
    try testing.expectEqualStrings("tls1 ok", fetched.text());
}

fn expectUntrusted(fetched: tls12.Fetched) !void {
    if (fetched.code != curl.CURLE_PEER_FAILED_VERIFICATION) std.debug.print("curl {d}: {s}\n", .{ fetched.code, fetched.errorText() });
    // CURLE_PEER_FAILED_VERIFICATION: net::ERR_CERT_AUTHORITY_INVALID.
    try testing.expectEqual(@as(curl.CURLcode, curl.CURLE_PEER_FAILED_VERIFICATION), fetched.code);
}

test "a root installed in the platform's trust store (user domain, Always Trust) is trusted, with verification on" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try expectLoads(try load(&.{ .{ .der = ders.unrelated }, .{ .der = ders.root } }, .leaf, null));
}

test "without the root in the platform's trust store, the same server is refused" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try expectUntrusted(try load(&.{.{ .der = ders.unrelated }}, .leaf, null));
}

test "a root installed by an administrator (admin domain) is trusted too" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try expectLoads(try load(&.{ .{ .der = ders.unrelated }, .{ .der = ders.root, .domain = .admin } }, .leaf, null));
}

test "a root the platform's trust store denies is refused, even as the Browser's extra anchor" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    // The control: the extra anchor alone is trusted.
    try expectLoads(try load(&.{.{ .der = ders.unrelated }}, .leaf, root_pem));
    // "Never Trust" in the user domain wins over it (Chrome's
    // TrustStoreCollection: a certificate any store distrusts is distrusted).
    try expectUntrusted(try load(&.{ .{ .der = ders.unrelated }, .{ .der = ders.root, .settings = deny } }, .leaf, root_pem));
}

test "a public root (system domain) the user marks Never Trust is refused" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    // The control: a root macOS ships (the system domain) is trusted.
    try expectLoads(try load(&.{ .{ .der = ders.unrelated }, .{ .der = ders.root, .domain = .system } }, .leaf, null));
    // The user's settings override the system's (SecTrustSettings.h).
    try expectUntrusted(try load(&.{ .{ .der = ders.unrelated }, .{ .der = ders.root, .domain = .system }, .{ .der = ders.root, .settings = deny } }, .leaf, null));
}

test "an intermediate the platform's trust store denies refuses the chain through it" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    // The control: leaf2 -> intermediate -> trusted root loads.
    try expectLoads(try load(&.{.{ .der = ders.root }}, .through_intermediate, null));
    // "Never Trust" on the intermediate the server sends: refused wherever it
    // is on the path, as Chrome refuses a path with a distrusted certificate
    // (bssl::CertificateTrust::ForDistrusted; ruling tls1-3).
    try expectUntrusted(try load(&.{ .{ .der = ders.root }, .{ .der = ders.inter, .settings = deny } }, .through_intermediate, null));
}

test "a Browser asks its platform once and parses its anchors once, however many connections" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try tls12.Server.start(testing.allocator, .{ .chain_pem_paths = &.{leaf_pem}, .key_pem_path = leaf_key, .scheme = .rsa_pkcs1_sha256 });
    defer server.deinit();
    var browser = try Browser.init(&.{.{ .der = ders.root }});
    defer browser.deinit();
    for (0..20) |_| try expectLoads(try tls12.get(server.port, &browser.store, null));
    try testing.expectEqual(@as(u32, 1), platform.adapter.trustAnchorCalls(browser.platform));
    try testing.expectEqual(@as(u32, 1), browser.store.parseCount());
}

test "a Browser whose connections are not TLS never reads its platform's trust store" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    var browser = try Browser.init(&.{.{ .der = ders.root }});
    defer browser.deinit();
    // A handle made with the Browser's trust store and verification on, for
    // http: (port 1 refuses): no handshake, so no parse - macOS's trust
    // settings walk costs tens of milliseconds a Browser that speaks only
    // HTTP never pays.
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    try kit.options.apply(handle, testing.allocator, .{ .trust = &browser.store });
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, @as([*:0]const u8, "http://127.0.0.1:1/"));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_TIMEOUT_MS, @as(c_long, 10_000));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_NOSIGNAL, @as(c_long, 1));
    try testing.expect(curl.easy_perform(handle) != curl.CURLE_OK);
    try testing.expectEqual(@as(u32, 0), platform.adapter.trustAnchorCalls(browser.platform));
    try testing.expectEqual(@as(u32, 0), browser.store.parseCount());
}

test "a Browser's network context reads its platform's trust store for its connections" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try tls12.Server.start(testing.allocator, .{ .chain_pem_paths = &.{leaf_pem}, .key_pem_path = leaf_key, .scheme = .rsa_pkcs1_sha256 });
    defer server.deinit();
    const browser_platform = try platform.createBrowserPlatform(testing.allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser_platform);
    try platform.adapter.setTrustStore(browser_platform, &.{.{ .der = ders.root }});
    // As Browser.init configures it: the Browser's platform state.
    var network = fetch.network.NetworkContext.init(testing.allocator);
    defer network.deinit();
    try network.configure(.{ .platform = browser_platform });
    const store = network.certOptions().trust orelse return error.NoTrustStore;
    try expectLoads(try tls12.get(server.port, store, null));
    try testing.expectEqual(@as(u32, 1), platform.adapter.trustAnchorCalls(browser_platform));
}
