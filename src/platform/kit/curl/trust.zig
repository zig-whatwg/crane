//! The certificates a TLS connection verifies its server against: the
//! platform's trust store (protocol systemTrustAnchors) with a Browser's
//! extra trust anchors (BrowserConfig.ca_bundle_path: the WPT runner's
//! cacert.pem), minus every certificate the platform denies, parsed once
//! per Browser - kit/curl's trust store, held by the Browser's network
//! context (fetch.network.NetworkContext) and handed to every connection it
//! makes.
//!
//! The platform's store is the OS's (GitHub #132): on macOS the trust
//! settings domains - so a root an administrator, a TLS-inspecting agent or a
//! developer proxy installed in the Keychain is trusted, and one marked
//! "Never Trust" refused (darwin/trust_anchors.zig) -, on Linux the
//! distribution's bundle (kit/curl/system_trust.zig). Chrome's shape: a
//! platform trust store beside its root store, whose distrust wins over
//! every other store (net/cert/internal/system_trust_store.cc; BoringSSL's
//! pki TrustStoreCollection: a certificate any store distrusts is
//! distrusted). A denied certificate is never an anchor - not even when the
//! Browser's extra anchors hold it - and no path may run through one: the
//! verifier's store holds it as distrusted (CertificateTrust::ForDistrusted),
//! as Chrome's path builder refuses any path with a distrusted certificate
//! on it and goes on looking for another.
//!
//! The TLS library is BoringSSL, Chrome's (queue 276; curl's OpenSSL
//! backend, kit/curl/boringssl_build.zig). curl is built with no CA file or
//! directory of its own (curl_build.zig, "ca-bundle" and "ca-path" "none":
//! with mbedTLS, which Crane's network spoke until queue 276, curl parsed
//! both again for every connection - ~100 ms of CPU per HTTPS connection on
//! server1, lane linux1), and every handle gets the Browser's anchors
//! through curl's SSL context callback (`attach`, which kit/curl's options
//! set; the parse waits for the Browser's first handshake). Chrome loads its
//! root store once and gives each network context its additional anchors
//! beside it (net/cert/internal/system_trust_store.cc; services/
//! cert_verifier's per-NetworkContext `additional_trust_anchors`); here the
//! platform's anchors are the Browser's own copy - one parse per Browser
//! instead of one per handshake, and no state outside an owner.
//!
//! The verifier is Chrome's (queue 276 step 4): BoringSSL's pki path builder
//! run as net/cert/cert_verify_proc_builtin.cc TryBuildPath runs it
//! (kit/curl/boringssl/verify.cc), from the TLS handshake's custom verify
//! callback (SSL_CTX_set_custom_verify, as Chrome's SSLClientSocketImpl
//! sets it), over the Browser's one in-memory trust store (`Anchors`),
//! which is only read once built and so serves every concurrent handshake
//! of the Browser, on any of its threads. The certificates a server sends
//! after its leaf are a pool of candidate issuers in any order (RFC 8446
//! 4.4.2; GitHub #135), and the builder backtracks past a candidate that
//! leads nowhere. Names are matched as Chrome matches them since Chrome 58:
//! the subjectAltName alone, never the common name, and no partial
//! wildcard (`verifyChain`).
//!
//! A system libcurl (-Dsystem-curl) keeps its own CA loading: there the
//! Browser's extra bundle goes to CURLOPT_CAINFO (options.zig), as before.

const std = @import("std");
const builtin = @import("builtin");

/// Whether this build's libcurl is the bundled one, over the BoringSSL this
/// module speaks (kit_build.zig, `bundled_tls`).
pub const enabled = @import("kit_curl_options").bundled_tls;

const c = if (enabled) @import("boringssl_c") else struct {};

/// BoringSSL as this module translates it (openssl/ssl.h, x509.h, pem.h,
/// err.h): the network's TLS library.
pub const boringssl = c;

/// mbedTLS - no longer the network's TLS library (queue 276) but
/// WebCrypto's and kit/posix's TLS server's - which the tests' TLS servers
/// (tests/fetch/tls1_tls12_server.zig, net2_h2_server.zig) speak through
/// this module.
pub const mbedtls = if (enabled) @import("mbedtls_c") else struct {};

/// Where a platform keeps its root certificates in a bundle file, first
/// match wins: the files of the Linux distributions (Debian and Ubuntu,
/// Fedora and RHEL, openSUSE, OpenELEC, CentOS, Alpine - Go's crypto/x509
/// root_linux.go names the same files), each the output of the
/// distribution's tool (update-ca-certificates, update-ca-trust), which adds
/// the roots an administrator places in /usr/local/share/ca-certificates or
/// /etc/pki/ca-trust/source/anchors and leaves out the blocklisted ones.
/// linux's platform trust store (kit/curl/system_trust.zig
/// bundleTrustAnchors). On macOS /etc/ssl/cert.pem, the static list a handle
/// made outside a Browser falls back to; a Browser's connections trust the
/// trust settings domains instead (darwin/trust_anchors.zig), which hold
/// roots the file misses. None on iOS, whose sandbox has no such file.
pub const system_bundles: []const []const u8 = switch (builtin.os.tag) {
    .linux => &.{
        "/etc/ssl/certs/ca-certificates.crt",
        "/etc/pki/tls/certs/ca-bundle.crt",
        "/etc/ssl/ca-bundle.pem",
        "/etc/pki/tls/cacert.pem",
        "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem",
        "/etc/ssl/cert.pem",
    },
    .macos => &.{"/etc/ssl/cert.pem"},
    else => &.{},
};

/// kit/curl's verifier's trust store (boringssl/verify.cc, a
/// bssl::TrustStoreInMemory), opaque here.
const PkiStore = opaque {};
extern fn crane_trust_store_new() ?*PkiStore;
extern fn crane_trust_store_free(store: ?*PkiStore) void;
extern fn crane_trust_store_add(store: *PkiStore, der: [*]const u8, len: usize, distrusted: c_int) c_int;
extern fn crane_verify_server_chain(store: *const PkiStore, ders: [*]const [*]const u8, lens: [*]const usize, count: usize, now: i64) c_int;

/// What a Browser's connections verify against: the trusted certificates,
/// and the certificates nothing may trust.
pub const Anchors = struct {
    allocator: std.mem.Allocator,
    /// The verifier's store: the platform's trusted certificates, then the
    /// Browser's extra anchors, none of them denied, as trust anchors; the
    /// denied as distrusted. OWNED.
    store: *PkiStore,
    /// How many certificates `store` trusts.
    trusted: usize,
    /// The SHA-256 of each denied certificate's DER, sorted.
    denied: []const [32]u8,
    /// The TLS trust anchor IDs of the trusted anchors the Chrome Root Store
    /// names (chrome_trust_anchor_ids.zig), in its order, in wire format (each
    /// one length-prefixed): what a ClientHello requests (chrome_tls.zig).
    /// Empty: none matched. OWNED.
    trust_anchor_ids: []const u8 = &.{},

    /// Whether the platform denies the certificate `der`.
    pub fn isDenied(self: *const Anchors, der: []const u8) bool {
        if (self.denied.len == 0) return false;
        return containsDigest(self.denied, digestOf(der));
    }

    /// Anchors made of the DER certificates `trusted`, less those in
    /// `denied` (each DER): what a Browser's parse makes from its platform
    /// and its extra anchors, for a caller that has the certificates in
    /// hand (a test's fixtures). Null when none of `trusted` is left, or out
    /// of memory. `destroy` ends it.
    pub fn fromDer(allocator: std.mem.Allocator, trusted: []const []const u8, denied: []const []const u8) ?*Anchors {
        if (!enabled) return null;
        var collected: Collector = .{ .allocator = allocator };
        defer collected.deinit();
        for (trusted) |der| collected.add(.trusted, der);
        for (denied) |der| collected.add(.denied, der);
        if (collected.out_of_memory) return null;
        return build(allocator, &collected, "");
    }

    pub fn destroy(self: *Anchors) void {
        if (enabled) crane_trust_store_free(self.store);
        self.allocator.free(self.denied);
        self.allocator.free(self.trust_anchor_ids);
        self.allocator.destroy(self);
    }
};

/// A Browser's trust: its anchors, parsed the first time a TLS handshake of
/// the Browser asks for them (`attach`, curl's SSL context callback) - not
/// when a handle is made, so a Browser that only ever speaks HTTP never reads
/// its platform's trust store (macOS's trust settings domains cost ~40-80 ms
/// to walk). OWNED by the Browser's network context, which ends it after the
/// last connection that could read them (its connection share and every
/// transfer have ended).
pub const Store = struct {
    allocator: std.mem.Allocator,
    /// Where the platform's trust anchors come from: the owner's reading of
    /// platform.systemTrustAnchors for its Browser (fetch.network's
    /// `platformTrustSource`), set before the Browser's first connection.
    /// Null: the system bundle file (`system_bundles`), as before the
    /// protocol had the operation - a store whose owner reads no platform.
    source: ?Source = null,
    /// Guards the parse and `extra`: the first handshake of the Browser to
    /// ask makes it, on whichever thread; every later one finds it.
    mutex: std.Io.Mutex = .init,
    /// The Browser's extra anchors' path (`prepare`), OWNED.
    extra: ?[]u8 = null,
    tried: bool = false,
    anchors: ?*Anchors = null,
    /// How many times the anchors were parsed: once, ever (for tests).
    parses: u32 = 0,

    pub fn init(allocator: std.mem.Allocator) Store {
        return .{ .allocator = allocator };
    }

    /// Record the Browser's extra trust anchors, the PEM bundle at
    /// `extra_bundle_path` (the same for every handle of the Browser), for
    /// the parse its first handshake makes (`preparedAnchors`). Copied: a
    /// handle's options may be gone by then (a WebSocket's are its own).
    pub fn prepare(self: *Store, extra_bundle_path: ?[]const u8) void {
        const path = extra_bundle_path orelse return;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.tried or self.extra != null) return;
        self.extra = self.allocator.dupe(u8, path) catch {
            log.warn("out of memory recording the extra trust anchors at {s}; trusting the system's alone", .{path});
            return;
        };
    }

    /// The anchors with the extra anchors `prepare` recorded: what a
    /// handshake verifies against (`attach`).
    pub fn preparedAnchors(self: *Store) ?*Anchors {
        if (!enabled) return null;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.parseOnce(self.extra);
    }

    /// The anchors for the Browser whose extra trust anchors are the PEM
    /// bundle at `extra_bundle_path` (null: none - the same on every call):
    /// the platform's trusted certificates and those, less the platform's
    /// denied ones. Parsed on the first call, the same after; live until
    /// `deinit`. Null when nothing at all is trusted - the connection then
    /// has no trusted certificate, and a verified handshake fails, as it
    /// would with no CA file.
    pub fn anchorsFor(self: *Store, extra_bundle_path: ?[]const u8) ?*Anchors {
        if (!enabled) return null;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.parseOnce(extra_bundle_path);
    }

    /// Under `mutex`.
    fn parseOnce(self: *Store, extra_bundle_path: ?[]const u8) ?*Anchors {
        if (self.tried) return self.anchors;
        self.tried = true;
        self.parses += 1;
        self.anchors = parse(self.allocator, self.source, extra_bundle_path orelse "");
        return self.anchors;
    }

    /// How many times the anchors were parsed (0 or 1).
    pub fn parseCount(self: *Store) u32 {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.parses;
    }

    pub fn deinit(self: *Store) void {
        if (self.anchors) |anchors| anchors.destroy();
        self.anchors = null;
        if (self.extra) |path| self.allocator.free(path);
        self.extra = null;
        self.tried = false;
    }
};

/// The first of `system_bundles` that exists, for a handle made without a
/// Browser's trust store (options.zig).
pub fn systemBundle() ?[]const u8 {
    // A plain system call on a path: the single-threaded Io (kit/curl
    // root.zig's futexIo, for the same reason).
    const io = std.Io.Threaded.global_single_threaded.io();
    for (system_bundles) |path| {
        std.Io.Dir.cwd().access(io, path, .{}) catch continue;
        return path;
    }
    return null;
}

const log = std.log.scoped(.trust_store);

/// How the platform holds a certificate: platform.TrustAnchorKind's values.
/// This module imports no facade (its owner reads the platform and hands the
/// anchors in, `Source`): it shares its compile with the transitional
/// platform root (tests/platform/retained_old_platform.zig), whose files the
/// facade re-exports.
pub const AnchorKind = enum(u8) { trusted = 0, denied = 1 };

/// What reads the platform's trust anchors into a Store's parse: `read`
/// hands each certificate to `collector.add`, on the calling thread, before
/// it returns.
pub const Source = struct {
    context: ?*anyopaque = null,
    read: *const fn (context: ?*anyopaque, allocator: std.mem.Allocator, collector: *Collector) void,
};

/// What the platform handed over: copies of the trusted certificates, and
/// of the denied with their digests.
pub const Collector = struct {
    allocator: std.mem.Allocator,
    trusted: std.ArrayList([]u8) = .empty,
    denied: std.ArrayList([32]u8) = .empty,
    denied_der: std.ArrayList([]u8) = .empty,
    out_of_memory: bool = false,

    /// One certificate of the platform's trust store, DER (BORROWED).
    pub fn add(self: *Collector, kind: AnchorKind, der: []const u8) void {
        self.take(kind, der) catch {
            self.out_of_memory = true;
        };
    }

    fn take(self: *Collector, kind: AnchorKind, der: []const u8) error{OutOfMemory}!void {
        switch (kind) {
            .trusted => {
                const copy = try self.allocator.dupe(u8, der);
                errdefer self.allocator.free(copy);
                try self.trusted.append(self.allocator, copy);
            },
            .denied => {
                try self.denied.ensureUnusedCapacity(self.allocator, 1);
                const copy = try self.allocator.dupe(u8, der);
                errdefer self.allocator.free(copy);
                try self.denied_der.append(self.allocator, copy);
                self.denied.appendAssumeCapacity(digestOf(der));
            },
        }
    }

    fn deinit(self: *Collector) void {
        for (self.trusted.items) |der| self.allocator.free(der);
        self.trusted.deinit(self.allocator);
        self.denied.deinit(self.allocator);
        for (self.denied_der.items) |der| self.allocator.free(der);
        self.denied_der.deinit(self.allocator);
    }
};

/// A BoringSSL certificate (X509), opaque here.
const Cert509 = if (enabled) c.X509 else anyopaque;

/// The certificate in `der`, parsed (d2i_X509), or null. The caller frees it
/// (X509_free).
fn parseDer(der: []const u8) ?*Cert509 {
    var at: [*c]const u8 = der.ptr;
    return c.d2i_X509(null, &at, @intCast(der.len));
}

/// A certificate's DER encoding, as BoringSSL allocated it (`free`).
const Der = struct {
    bytes: []u8,

    fn free(self: Der) void {
        c.OPENSSL_free(self.bytes.ptr);
    }
};

/// The DER encoding of `cert` (i2d_X509), or null.
fn derOf(cert: *const Cert509) ?Der {
    var der: [*c]u8 = null;
    const len = c.i2d_X509(cert, &der);
    if (len <= 0 or der == null) return null;
    return .{ .bytes = der[0..@intCast(len)] };
}

/// The PEM or DER certificates of the file at `path`, each handed to
/// `collector` as `kind`; how many. A bundle with some unparseable
/// certificates keeps the rest, as curl's OpenSSL backend reads a CA file
/// (X509_load_cert_crl_file: PEM_X509_INFO_read_bio skips no further than
/// the bad entry; here each entry is tried on its own).
fn collectFile(collector: *Collector, kind: AnchorKind, path: []const u8) ?usize {
    var buffer: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
    if (path.len >= buffer.len) return null;
    @memcpy(buffer[0..path.len], path);
    buffer[path.len] = 0;
    const bio = c.BIO_new_file(&buffer, "rb") orelse {
        c.ERR_clear_error();
        return null;
    };
    defer _ = c.BIO_free(bio);
    var added: usize = 0;
    while (c.PEM_read_bio_X509(bio, null, null, null)) |cert| {
        defer c.X509_free(cert);
        const der = derOf(cert) orelse continue;
        defer der.free();
        collector.add(kind, der.bytes);
        added += 1;
    }
    // The end of the file is a "no start line" error on the queue.
    c.ERR_clear_error();
    return added;
}

/// A store with no `Source`: the certificates of the first system bundle
/// file that has any, all trusted.
fn readSystemBundle(collector: *Collector) void {
    for (system_bundles) |path| {
        const added = collectFile(collector, .trusted, path) orelse continue;
        if (added != 0) return;
    }
}

fn parse(allocator: std.mem.Allocator, source: ?Source, extra: []const u8) ?*Anchors {
    var collected: Collector = .{ .allocator = allocator };
    defer collected.deinit();
    if (source) |from| from.read(from.context, allocator, &collected) else readSystemBundle(&collected);
    if (collected.out_of_memory) log.warn("out of memory reading the platform's trust store; trusting what was read", .{});
    return build(allocator, &collected, extra);
}

/// Anchors from what `collected` holds, with the extra anchors' file at
/// `extra` (empty: none); null when nothing is trusted.
fn build(allocator: std.mem.Allocator, collected: *Collector, extra: []const u8) ?*Anchors {
    // The denied, sorted, each once.
    std.mem.sort([32]u8, collected.denied.items, {}, digestLessThan);
    var unique: usize = 0;
    for (collected.denied.items) |digest| {
        if (unique != 0 and std.mem.eql(u8, &collected.denied.items[unique - 1], &digest)) continue;
        collected.denied.items[unique] = digest;
        unique += 1;
    }
    const denied = allocator.dupe([32]u8, collected.denied.items[0..unique]) catch return null;

    const store = crane_trust_store_new() orelse {
        allocator.free(denied);
        return null;
    };
    const anchors = allocator.create(Anchors) catch {
        crane_trust_store_free(store);
        allocator.free(denied);
        return null;
    };
    anchors.* = .{ .allocator = allocator, .store = store, .trusted = 0, .denied = denied };
    var refused: usize = 0;
    if (extra.len != 0) {
        if (collectFile(collected, .trusted, extra) == null)
            log.warn("the extra trust anchors at {s} could not be read; trusting the system's alone", .{extra});
    }
    for (collected.trusted.items) |der| {
        if (anchors.isDenied(der)) {
            refused += 1;
            continue;
        }
        // A certificate the verifier cannot parse is skipped, as a
        // bundle's unparseable entries are.
        if (crane_trust_store_add(store, der.ptr, der.len, 0) == 1) anchors.trusted += 1;
    }
    // The denied, as distrusted: no path may use one (Chrome's
    // TrustStoreCollection: a distrust anywhere wins).
    for (collected.denied_der.items) |der| _ = crane_trust_store_add(store, der.ptr, der.len, 1);
    anchors.trust_anchor_ids = trustAnchorIds(allocator, collected, anchors) catch &.{};
    if (refused != 0) log.info("{d} certificate(s) the platform's trust store denies are not trusted", .{refused});
    if (anchors.trusted == 0) {
        anchors.destroy();
        return null;
    }
    return anchors;
}

/// The wire-format list of the Chrome Root Store's trust anchor IDs whose
/// certificate is among `collected`'s trusted and not denied.
fn trustAnchorIds(allocator: std.mem.Allocator, collected: *const Collector, anchors: *const Anchors) error{OutOfMemory}![]const u8 {
    const table = @import("chrome_trust_anchor_ids.zig").entries;
    var trusted: std.ArrayList([32]u8) = .empty;
    defer trusted.deinit(allocator);
    for (collected.trusted.items) |der| {
        if (anchors.isDenied(der)) continue;
        try trusted.append(allocator, digestOf(der));
    }
    std.mem.sort([32]u8, trusted.items, {}, digestLessThan);
    var ids: std.ArrayList(u8) = .empty;
    errdefer ids.deinit(allocator);
    for (table) |entry| {
        if (!containsDigest(trusted.items, entry.sha256)) continue;
        try ids.append(allocator, @intCast(entry.id.len));
        try ids.appendSlice(allocator, entry.id);
    }
    return ids.toOwnedSlice(allocator);
}

fn digestOf(der: []const u8) [32]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(der, &digest, .{});
    return digest;
}

fn digestLessThan(_: void, a: [32]u8, b: [32]u8) bool {
    return std.mem.order(u8, &a, &b) == .lt;
}

fn containsDigest(sorted: []const [32]u8, digest: [32]u8) bool {
    var low: usize = 0;
    var high: usize = sorted.len;
    while (low < high) {
        const mid = low + (high - low) / 2;
        switch (std.mem.order(u8, &sorted[mid], &digest)) {
            .eq => return true,
            .lt => low = mid + 1,
            .gt => high = mid,
        }
    }
    return false;
}

/// What `verifyChain` answered.
pub const Verdict = enum {
    /// A path from the server's certificate to a trust anchor, valid for the
    /// name, with no denied certificate on it.
    trusted,
    /// No such path.
    untrusted,
    /// The path runs through a certificate the platform denies.
    denied,
    /// The server's certificate does not parse, or the verifier could not run.
    malformed,
};

/// The most certificates a server's chain is read with: more is refused, as
/// a chain no real server sends.
const max_presented = 64;

/// Whether the server certificates `presented` - DER, the server's own
/// first, the rest a pool of candidate issuers in any order (RFC 8446
/// 4.4.2) - are trusted for the name `host` against `anchors`, for TLS
/// server authentication, now: Chrome's path builder (boringssl/verify.cc),
/// then Chrome's name match (net/cert/x509_certificate.cc
/// X509Certificate::VerifyHostname): the subjectAltName's DNS names and IP
/// addresses only, never the common name (Chrome 58), a wildcard only as a
/// whole leftmost label (X509_check_host with
/// X509_CHECK_FLAG_NEVER_CHECK_SUBJECT and
/// X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS). Chrome also refuses a wildcard
/// over a registry-controlled domain ("*.co.uk"), which this does not. An
/// empty `host` skips the name: curl's own check (Curl_ossl_check_peer_cert)
/// matches it after the handshake. The verifier a Browser's handshakes use.
pub fn verifyChain(anchors: *const Anchors, presented: []const []const u8, host: []const u8) Verdict {
    if (comptime !enabled) return .malformed;
    if (presented.len == 0) return .malformed;
    if (presented.len > max_presented) return .untrusted;
    var pointers: [max_presented][*]const u8 = undefined;
    var lengths: [max_presented]usize = undefined;
    for (presented, 0..) |der, i| {
        pointers[i] = der.ptr;
        lengths[i] = der.len;
    }
    const verdict: Verdict = switch (crane_verify_server_chain(anchors.store, &pointers, &lengths, presented.len, -1)) {
        0 => .trusted,
        1 => .untrusted,
        2 => .denied,
        else => .malformed,
    };
    if (verdict != .trusted or host.len == 0) return verdict;
    const leaf = parseDer(presented[0]) orelse {
        c.ERR_clear_error();
        return .malformed;
    };
    defer c.X509_free(leaf);
    const flags = c.X509_CHECK_FLAG_NEVER_CHECK_SUBJECT | c.X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS;
    var matched = false;
    if (isIpLiteral(host)) {
        var address: [64:0]u8 = @splat(0);
        if (host.len >= address.len) return .untrusted;
        @memcpy(address[0..host.len], host);
        matched = c.X509_check_ip_asc(leaf, &address, flags) == 1;
    } else matched = c.X509_check_host(leaf, host.ptr, host.len, flags, null) == 1;
    c.ERR_clear_error();
    return if (matched) .trusted else .untrusted;
}

/// Whether `host` is an IPv4 or IPv6 address literal (no brackets).
fn isIpLiteral(host: []const u8) bool {
    if (std.mem.indexOfScalar(u8, host, ':') != null) return true;
    for (host) |byte| if (!std.ascii.isDigit(byte) and byte != '.') return false;
    return true;
}

/// curl's SSL context callback (CURLOPT_SSL_CTX_FUNCTION): `ssl_ctx` is the
/// connection's SSL_CTX, called after curl configured it and before the SSL
/// is made from it (lib/vtls/openssl.c ossl_init_ctx), and `data` the
/// CURLOPT_SSL_CTX_DATA, the Browser's Store. The connection's server is
/// verified by Chrome's verifier against the Browser's anchors, parsed now
/// if this is the Browser's first handshake (`Store.preparedAnchors`): the
/// context's custom verify callback, in SSL_VERIFY_PEER mode, so a refused
/// chain fails the handshake with an alert, as Chrome's
/// SSLClientSocketImpl sets it (SSL_CTX_set_custom_verify,
/// SSL_CTX_set_reverify_on_resume: a resumed session is verified again).
/// curl reports the failure as CURLE_PEER_FAILED_VERIFICATION (60), as
/// before (lib/vtls/openssl.c: SSL_R_CERTIFICATE_VERIFY_FAILED). The name
/// is left to curl's own check after the handshake (`verifyPeerAnyName`).
/// With no anchors at all, against nothing - curl's check after the
/// handshake fails it, as with no CA file.
pub fn attach(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    return attachWith(curl, ssl_ctx, data, &verifyPeerAnyName);
}

/// `attach`, for a handle that verifies the server's name too (curl's
/// VERIFYHOST on, as VERIFYPEER): the callback also matches the name the
/// connection sent in its server_name extension as Chrome matches names
/// (`verifyChain`); curl's own check, after the handshake, still runs.
pub fn attachVerifying(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    return attachWith(curl, ssl_ctx, data, &verifyPeerAndName);
}

const VerifyCallback = fn (ssl: ?*c.SSL, out_alert: [*c]u8) callconv(.c) c.enum_ssl_verify_result_t;

fn attachWith(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque, callback: *const VerifyCallback) c_uint {
    _ = curl;
    if (comptime !enabled) return 0;
    const ctx: *c.SSL_CTX = @ptrCast(ssl_ctx orelse return 0);
    const store: *Store = @ptrCast(@alignCast(data orelse return 0));
    const anchors = store.preparedAnchors() orelse return 0; // CURLE_OK
    // The context's app data (ex index 0, which curl does not use; curl's
    // own is the SSL's), where the callback finds the anchors: they outlive
    // every connection of the Browser (Store).
    _ = c.SSL_CTX_set_ex_data(ctx, 0, anchors);
    c.SSL_CTX_set_custom_verify(ctx, c.SSL_VERIFY_PEER, callback);
    c.SSL_CTX_set_reverify_on_resume(ctx, 1);
    return 0; // CURLE_OK
}

fn verifyPeerAnyName(ssl: ?*c.SSL, out_alert: [*c]u8) callconv(.c) c.enum_ssl_verify_result_t {
    return verifyPeer(ssl, out_alert, false);
}

fn verifyPeerAndName(ssl: ?*c.SSL, out_alert: [*c]u8) callconv(.c) c.enum_ssl_verify_result_t {
    return verifyPeer(ssl, out_alert, true);
}

/// BoringSSL's custom verify callback, once the server's Certificate
/// message is in: the server's certificates (SSL_get0_peer_certificates,
/// its own first) through `verifyChain`. A refusal leaves BoringSSL's alert
/// (certificate_unknown) and says why on the console.
fn verifyPeer(ssl: ?*c.SSL, out_alert: [*c]u8, with_name: bool) c.enum_ssl_verify_result_t {
    _ = out_alert;
    const connection = ssl orelse return c.ssl_verify_invalid;
    const ctx = c.SSL_get_SSL_CTX(connection) orelse return c.ssl_verify_invalid;
    const anchors: *const Anchors = @ptrCast(@alignCast(c.SSL_CTX_get_ex_data(ctx, 0) orelse return c.ssl_verify_invalid));
    const peer = c.SSL_get0_peer_certificates(connection) orelse return c.ssl_verify_invalid;
    const stack: *const c.OPENSSL_STACK = @ptrCast(peer);
    const count = c.OPENSSL_sk_num(stack);
    if (count == 0 or count > max_presented) return c.ssl_verify_invalid;
    var presented: [max_presented][]const u8 = undefined;
    for (0..count) |i| {
        const buffer: *const c.CRYPTO_BUFFER = @ptrCast(c.OPENSSL_sk_value(stack, i) orelse return c.ssl_verify_invalid);
        presented[i] = c.CRYPTO_BUFFER_data(buffer)[0..c.CRYPTO_BUFFER_len(buffer)];
    }
    // The name the connection asked for (server_name; none for an address,
    // which curl's own check matches against the iPAddress names).
    const name = c.SSL_get_servername(connection, c.TLSEXT_NAMETYPE_host_name);
    const host: []const u8 = if (with_name and name != null) std.mem.span(@as([*:0]const u8, @ptrCast(name))) else "";
    const verdict = verifyChain(anchors, presented[0..count], host);
    switch (verdict) {
        .trusted => return c.ssl_verify_ok,
        .denied => log.warn("the server's chain runs through a certificate the platform's trust store denies: not trusted", .{}),
        .untrusted, .malformed => {},
    }
    return c.ssl_verify_invalid;
}
