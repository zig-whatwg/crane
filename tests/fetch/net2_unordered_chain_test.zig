//! GitHub #135: a server's certificate chain verifies whatever the order of
//! the certificates after its leaf.
//!
//! www.clarity.ms (embedded by many sites) sends its leaf, then the root it
//! chains to (DigiCert Global Root G2), then a cross-certificate (Microsoft
//! TLS RSA Root G2, issued by that root), then the leaf's issuer (Microsoft TLS
//! G2 RSA CA OCSP 10, issued by the cross-certificate). Chrome, Firefox and
//! Safari load it; Crane failed the handshake with curl 60, because mbedTLS
//! looks for a certificate's untrusted issuer only among the certificates
//! AFTER it in the list (library/x509_crt.c x509_crt_find_parent:
//! `child->next`), and the leaf's issuer is last.
//!
//! RFC 8446 4.4.2: "For maximum compatibility, all implementations SHOULD be
//! prepared to handle potentially extraneous certificates and arbitrary
//! orderings from any TLS version, with the exception of the end-entity
//! certificate which MUST be first." The browsers treat the certificates a
//! server sends as an unordered pool of candidate issuers, found by name:
//! Chrome net/cert/cert_verify_proc_builtin.cc AddIntermediatesToIssuerSource
//! and TryBuildPath over BoringSSL pki/cert_issuer_source_static.cc
//! CertIssuerSourceStatic::SyncGetIssuersOf; Firefox
//! security/certverifier/NSSCertDBTrustDomain.cpp FindIssuer
//! (mExtraCertificates, every handshake certificate whose subject matches);
//! Safari's trustd SecTrustServer.c SecPathBuilderInit over
//! SecCertificateSource.c SecMemoryCertificateSourceCopyParents.
//!
//! The first group asks mbedTLS's verifier directly - the chain building
//! every connection's handshake runs; the second makes a connection to a
//! loopback TLS server (tls1_tls12_server.zig) sending the chain in the
//! order a test picks, with Crane's handle options and a Browser's trust
//! store reading the testing platform's fake trust store. Fixtures:
//! tests/fetch/fixtures/net2/ (README there).

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;
const tls12 = @import("tls1_tls12_server.zig");
const c = kit.trust.mbedtls;

const root_pem = "tests/fetch/fixtures/net2/root.pem";
const cross_pem = "tests/fetch/fixtures/net2/cross.pem";
const cross_pathlen0_pem = "tests/fetch/fixtures/net2/cross-pathlen0.pem";
const issuing_pem = "tests/fetch/fixtures/net2/issuing.pem";
const leaf_pem = "tests/fetch/fixtures/net2/leaf.pem";
const leaf_key = "tests/fetch/fixtures/net2/leaf.key";
const loop_a_pem = "tests/fetch/fixtures/net2/loop-a.pem";
const loop_b_pem = "tests/fetch/fixtures/net2/loop-b.pem";
const loop_leaf_pem = "tests/fetch/fixtures/net2/loop-leaf.pem";
/// A root that issued nothing here (trust_store_test's).
const unrelated_pem = "tests/fetch/fixtures/trust_store/ca.pem";

/// clarity.ms's order: the leaf, the root, the cross-certificate, the leaf's issuer.
const clarity_order: []const []const u8 = &.{ leaf_pem, root_pem, cross_pem, issuing_pem };

const not_trusted: u32 = c.MBEDTLS_X509_BADCERT_NOT_TRUSTED;

/// What mbedTLS's verifier answered.
const Verdict = struct {
    result: c_int,
    flags: u32,
};

/// mbedTLS's verdict on the certificates at `presented` (PEM files, in the
/// order a server sends them, the leaf first), for the name "tls1.test",
/// against the trust anchor at `anchor_pem` - with the profile and the
/// verifier curl's handshakes use (lib/vtls/mbedtls.c mbed_connect_step1:
/// mbedtls_x509_crt_profile_next; ssl_tls.c mbedtls_ssl_verify_certificate:
/// mbedtls_x509_crt_verify_restartable).
fn verify(presented: []const []const u8, anchor_pem: []const u8) !Verdict {
    _ = c.psa_crypto_init();
    var chain: kit.trust.Chain = undefined;
    c.mbedtls_x509_crt_init(&chain);
    defer c.mbedtls_x509_crt_free(&chain);
    for (presented) |path| {
        const der = try tls12.derOf(testing.allocator, path);
        defer testing.allocator.free(der);
        try testing.expectEqual(@as(c_int, 0), c.mbedtls_x509_crt_parse_der(&chain, der.ptr, der.len));
    }
    var anchors: kit.trust.Chain = undefined;
    c.mbedtls_x509_crt_init(&anchors);
    defer c.mbedtls_x509_crt_free(&anchors);
    const anchor = try tls12.derOf(testing.allocator, anchor_pem);
    defer testing.allocator.free(anchor);
    try testing.expectEqual(@as(c_int, 0), c.mbedtls_x509_crt_parse_der(&anchors, anchor.ptr, anchor.len));
    var flags: u32 = 0;
    const result = c.mbedtls_x509_crt_verify_restartable(&chain, &anchors, null, &c.mbedtls_x509_crt_profile_next, "tls1.test", &flags, null, null, null);
    return .{ .result = result, .flags = flags };
}

fn expectVerifies(verdict: Verdict) !void {
    if (verdict.flags != 0 or verdict.result != 0) std.debug.print("mbedTLS: result -0x{x}, flags 0x{x}\n", .{ -verdict.result, verdict.flags });
    try testing.expectEqual(@as(u32, 0), verdict.flags);
    try testing.expectEqual(@as(c_int, 0), verdict.result);
}

/// Refused as an untrusted chain - MBEDTLS_ERR_X509_CERT_VERIFY_FAILED, the
/// answer curl reports as CURLE_PEER_FAILED_VERIFICATION - never a fatal
/// verifier error.
fn expectRefused(verdict: Verdict) !void {
    try testing.expect(verdict.flags & not_trusted != 0);
    try testing.expectEqual(@as(c_int, c.MBEDTLS_ERR_X509_CERT_VERIFY_FAILED), verdict.result);
}

test "a chain whose issuers come after the certificates they issued verifies (clarity.ms's order)" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectVerifies(try verify(clarity_order, root_pem));
}

test "the same certificates in issuing order verify, with or without the root (control)" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectVerifies(try verify(&.{ leaf_pem, issuing_pem, cross_pem }, root_pem));
    try expectVerifies(try verify(&.{ leaf_pem, issuing_pem, cross_pem, root_pem }, root_pem));
}

test "every order of the certificates after the leaf verifies" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectVerifies(try verify(&.{ leaf_pem, cross_pem, issuing_pem }, root_pem));
    try expectVerifies(try verify(&.{ leaf_pem, cross_pem, root_pem, issuing_pem }, root_pem));
    try expectVerifies(try verify(&.{ leaf_pem, root_pem, issuing_pem, cross_pem }, root_pem));
}

test "an extraneous certificate does not stop a chain out of order verifying" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    // In issuing order it never did (control).
    try expectVerifies(try verify(&.{ leaf_pem, issuing_pem, unrelated_pem, cross_pem }, root_pem));
    try expectVerifies(try verify(&.{ leaf_pem, cross_pem, unrelated_pem, issuing_pem }, root_pem));
}

test "a chain missing the leaf's issuer is refused, in any order" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectRefused(try verify(&.{ leaf_pem, cross_pem }, root_pem));
    try expectRefused(try verify(&.{ leaf_pem, root_pem, cross_pem }, root_pem));
}

test "a chain out of order whose root is not a trust anchor is refused" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectRefused(try verify(clarity_order, unrelated_pem));
}

test "a cross-certificate whose path length forbids the issuing CA below it refuses the chain, in any order" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectRefused(try verify(&.{ leaf_pem, issuing_pem, cross_pathlen0_pem }, root_pem));
    try expectRefused(try verify(&.{ leaf_pem, root_pem, cross_pathlen0_pem, issuing_pem }, root_pem));
}

test "two CAs that issued each other end the path untrusted, not in a loop" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try expectRefused(try verify(&.{ loop_leaf_pem, loop_a_pem, loop_b_pem }, root_pem));
    try expectRefused(try verify(&.{ loop_leaf_pem, loop_b_pem, loop_a_pem }, root_pem));
}

test "Crane's copy of mbedTLS's x509_crt.c is based on the commit build.zig.zon pins" {
    // src/platform/kit/curl/mbedtls/x509_crt.c (Mbed-TLS/mbedtls#11121) is
    // upstream's file at one revision with Crane's patch; compiled with
    // another revision's sources it would put that revision's x509_crt.c
    // back to the old one. Its own #error checks the release number; this
    // checks the commit. When the pin moves, re-base the file (or drop it).
    const source = try std.Io.Dir.cwd().readFileAlloc(testing.io, "src/platform/kit/curl/mbedtls/x509_crt.c", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(source);
    const zon = try std.Io.Dir.cwd().readFileAlloc(testing.io, "build.zig.zon", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(zon);
    const base_marker = "base revision ";
    const base_at = std.mem.indexOf(u8, source, base_marker) orelse return error.NoBaseRevision;
    const base = source[base_at + base_marker.len ..][0..40];
    const pin_marker = "codeload.github.com/Mbed-TLS/mbedtls/tar.gz/";
    const pin_at = std.mem.indexOf(u8, zon, pin_marker) orelse return error.NoMbedtlsPin;
    const pinned = zon[pin_at + pin_marker.len ..][0..40];
    try testing.expectEqualStrings(pinned, base);
}

// The connection: a Browser's trust store and a loopback server.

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

/// One GET of the loopback server presenting `chain` (PEM files, the leaf
/// first), by a Browser whose fake trust store holds `entries`.
fn load(entries: []const Entry, chain: []const []const u8) !tls12.Fetched {
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const server = try tls12.Server.start(testing.allocator, .{ .chain_pem_paths = chain, .key_pem_path = leaf_key, .scheme = .rsa_pkcs1_sha256 });
    defer server.deinit();
    var browser = try Browser.init(entries);
    defer browser.deinit();
    return tls12.get(server.port, &browser.store, null);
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

const Ders = struct {
    root: []u8,
    cross: []u8,
    unrelated: []u8,

    fn load() !Ders {
        const root = try tls12.derOf(testing.allocator, root_pem);
        errdefer testing.allocator.free(root);
        const cross = try tls12.derOf(testing.allocator, cross_pem);
        errdefer testing.allocator.free(cross);
        return .{ .root = root, .cross = cross, .unrelated = try tls12.derOf(testing.allocator, unrelated_pem) };
    }

    fn deinit(self: *Ders) void {
        testing.allocator.free(self.root);
        testing.allocator.free(self.cross);
        testing.allocator.free(self.unrelated);
    }
};

const deny: []const platform.adapter.TrustSetting = &.{.{ .result = .deny }};

test "a server that sends its chain out of order, as www.clarity.ms does, loads" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    // The control: the same certificates in issuing order.
    try expectLoads(try load(&.{.{ .der = ders.root }}, &.{ leaf_pem, issuing_pem, cross_pem }));
    try expectLoads(try load(&.{.{ .der = ders.root }}, clarity_order));
}

test "a server's chain out of order through a certificate the platform denies is refused" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    // "Never Trust" on the cross-certificate: refused wherever it is on the
    // path (ruling tls1-3; bssl::CertificateTrust::ForDistrusted).
    try expectUntrusted(try load(&.{ .{ .der = ders.root }, .{ .der = ders.cross, .settings = deny } }, clarity_order));
}

test "a server's chain out of order to a root the Browser does not trust is refused" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var ders = try Ders.load();
    defer ders.deinit();
    try expectUntrusted(try load(&.{.{ .der = ders.unrelated }}, clarity_order));
}
