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
//! Browser's extra anchors hold it - and a server's chain through one fails
//! (`verifyDenied`), as Chrome's path builder refuses any path with a
//! distrusted certificate on it.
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
//! instead of one per handshake, and no state outside an owner. The anchors
//! are one X509_STORE, reference counted, which every connection's SSL_CTX
//! of the Browser holds (`SSL_CTX_set_cert_store`); BoringSSL only reads a
//! store while it verifies, under the store's own lock, so one serves every
//! concurrent handshake of the Browser, on any of its threads.
//!
//! These anchors are only the trusted end of a path. The certificates a
//! server sends after its leaf are a pool of candidate issuers in any order,
//! as every browser builds them (RFC 8446 4.4.2; GitHub #135): BoringSSL's
//! X509 verifier takes each issuer from the whole pool by name
//! (crypto/x509/x509_vfy.cc get_issuer over the untrusted stack).
//! (Queue 276 step 4 puts Chrome's own verifier, BoringSSL's pki path
//! builder, behind `verifyChain` and the handshake.)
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

/// BoringSSL's certificate store (X509_STORE), opaque here.
const Store509 = if (enabled) c.X509_STORE else anyopaque;

/// What a Browser's connections verify against: the trusted certificates,
/// and the certificates nothing may trust.
pub const Anchors = struct {
    allocator: std.mem.Allocator,
    /// The trust anchors, as BoringSSL verifies a server's chain against
    /// them: the platform's trusted certificates, then the Browser's extra
    /// anchors, none of them denied. Owned: one reference, which `destroy`
    /// drops; each connection's SSL_CTX holds its own (`attach`).
    store: *Store509,
    /// How many certificates `store` trusts.
    trusted: usize,
    /// The SHA-256 of each denied certificate's DER, sorted.
    denied: []const [32]u8,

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
        if (enabled) c.X509_STORE_free(self.store);
        self.allocator.free(self.denied);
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

/// What the platform handed over: copies of the trusted certificates, the
/// digests of the denied.
pub const Collector = struct {
    allocator: std.mem.Allocator,
    trusted: std.ArrayList([]u8) = .empty,
    denied: std.ArrayList([32]u8) = .empty,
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
            .denied => try self.denied.append(self.allocator, digestOf(der)),
        }
    }

    fn deinit(self: *Collector) void {
        for (self.trusted.items) |der| self.allocator.free(der);
        self.trusted.deinit(self.allocator);
        self.denied.deinit(self.allocator);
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

    const store = c.X509_STORE_new() orelse {
        allocator.free(denied);
        return null;
    };
    const anchors = allocator.create(Anchors) catch {
        c.X509_STORE_free(store);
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
        // A certificate BoringSSL cannot parse is skipped, as a bundle's
        // unparseable entries are.
        const cert = parseDer(der) orelse {
            c.ERR_clear_error();
            continue;
        };
        defer c.X509_free(cert);
        if (c.X509_STORE_add_cert(store, cert) == 1) anchors.trusted += 1 else c.ERR_clear_error();
    }
    if (refused != 0) log.info("{d} certificate(s) the platform's trust store denies are not trusted", .{refused});
    if (anchors.trusted == 0) {
        anchors.destroy();
        return null;
    }
    return anchors;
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

/// Whether the server certificates `presented` - DER, the server's own
/// first, the rest a pool of candidate issuers in any order (RFC 8446
/// 4.4.2) - are trusted for the name `host` against `anchors`, for a TLS
/// server (the "ssl_server" purpose: the extended key usage serverAuth),
/// at the current time. The verifier a Browser's handshakes use.
pub fn verifyChain(anchors: *const Anchors, presented: []const []const u8, host: []const u8) Verdict {
    if (!enabled or presented.len == 0) return .malformed;
    const leaf = parseDer(presented[0]) orelse {
        c.ERR_clear_error();
        return .malformed;
    };
    defer c.X509_free(leaf);
    const pool = c.OPENSSL_sk_new_null() orelse return .malformed;
    defer {
        var i: usize = 0;
        while (i < c.OPENSSL_sk_num(pool)) : (i += 1) c.X509_free(@ptrCast(c.OPENSSL_sk_value(pool, i)));
        c.OPENSSL_sk_free(pool);
    }
    for (presented[1..]) |der| {
        const cert = parseDer(der) orelse {
            c.ERR_clear_error();
            continue;
        };
        if (c.OPENSSL_sk_push(pool, cert) == 0) {
            c.X509_free(cert);
            return .malformed;
        }
    }
    const ctx = c.X509_STORE_CTX_new() orelse return .malformed;
    defer c.X509_STORE_CTX_free(ctx);
    if (c.X509_STORE_CTX_init(ctx, anchors.store, leaf, @ptrCast(pool)) != 1) return .malformed;
    _ = c.X509_STORE_CTX_set_default(ctx, "ssl_server");
    if (c.X509_VERIFY_PARAM_set1_host(c.X509_STORE_CTX_get0_param(ctx), host.ptr, host.len) != 1) return .malformed;
    const verified = c.X509_verify_cert(ctx) == 1;
    c.ERR_clear_error();
    // A denied certificate anywhere on the built path refuses it, as the
    // handshake's verify callback does (`verifyDenied`).
    if (c.X509_STORE_CTX_get0_chain(ctx)) |chain| {
        const stack: *c.OPENSSL_STACK = @ptrCast(chain);
        var i: usize = 0;
        while (i < c.OPENSSL_sk_num(stack)) : (i += 1) {
            const cert: *const Cert509 = @ptrCast(c.OPENSSL_sk_value(stack, i) orelse continue);
            if (deniedCert(anchors, cert)) return .denied;
        }
    }
    return if (verified) .trusted else .untrusted;
}

/// Whether the platform denies `cert`.
fn deniedCert(anchors: *const Anchors, cert: *const Cert509) bool {
    if (anchors.denied.len == 0) return false;
    const der = derOf(cert) orelse return false;
    defer der.free();
    return anchors.isDenied(der.bytes);
}

/// curl's SSL context callback (CURLOPT_SSL_CTX_FUNCTION): `ssl_ctx` is the
/// connection's SSL_CTX, called after curl configured it and before the SSL
/// is made from it (lib/vtls/openssl.c ossl_init_ctx), and `data` the
/// CURLOPT_SSL_CTX_DATA, the Browser's Store. The connection verifies
/// against its anchors, parsed now if this is the Browser's first handshake
/// (`Store.preparedAnchors`): the context takes a reference to the
/// Browser's X509_STORE in place of the empty one curl made
/// (SSL_CTX_set_cert_store frees the one it replaces). With none, against
/// nothing - curl's check after the handshake (Curl_ossl_check_peer_cert)
/// fails it, as with no CA file.
pub fn attach(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    _ = curl;
    if (!enabled) return 0;
    const ctx: *c.SSL_CTX = @ptrCast(ssl_ctx orelse return 0);
    const store: *Store = @ptrCast(@alignCast(data orelse return 0));
    const anchors = store.preparedAnchors() orelse return 0; // CURLE_OK
    if (c.X509_STORE_up_ref(anchors.store) != 1) return 0;
    c.SSL_CTX_set_cert_store(ctx, anchors.store);
    return 0; // CURLE_OK
}

/// `attach`, for a handle that verifies the server's name too (curl's
/// VERIFYHOST on, as VERIFYPEER): when the platform denies any certificate,
/// every certificate on the path BoringSSL builds is checked against them
/// (`verifyDenied`), the context keeping the anchors where the callback
/// finds them (its app data, ex index 0, which curl does not use; curl's
/// own is the SSL's). The handshake then fails as curl's verification
/// fails, with CURLE_PEER_FAILED_VERIFICATION (60). With nothing denied
/// nothing more is set.
pub fn attachVerifying(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    const result = attach(curl, ssl_ctx, data);
    if (!enabled) return result;
    const ctx: *c.SSL_CTX = @ptrCast(ssl_ctx orelse return result);
    const store: *Store = @ptrCast(@alignCast(data orelse return result));
    // Parsed by `attach` just now: the same anchors.
    const anchors = store.preparedAnchors() orelse return result;
    if (anchors.denied.len != 0) {
        _ = c.SSL_CTX_set_ex_data(ctx, 0, anchors);
        c.SSL_CTX_set_verify(ctx, c.SSL_CTX_get_verify_mode(ctx), verifyDenied);
    }
    return result;
}

/// BoringSSL's verify callback, once per certificate of the path it built
/// (crypto/x509/x509_vfy.cc, from the trust anchor down to the server's): a
/// certificate the platform denies is not trusted wherever it is on the
/// path - a server's leaf, an intermediate it sent, an anchor - as Chrome
/// refuses a path with a distrusted certificate
/// (bssl::CertificateTrust::ForDistrusted; ruling tls1-3). The console says
/// which.
fn verifyDenied(ok: c_int, store_ctx: ?*c.X509_STORE_CTX) callconv(.c) c_int {
    const verifying = store_ctx orelse return ok;
    const ssl: *c.SSL = @ptrCast(c.X509_STORE_CTX_get_ex_data(verifying, c.SSL_get_ex_data_X509_STORE_CTX_idx()) orelse return ok);
    const ctx = c.SSL_get_SSL_CTX(ssl) orelse return ok;
    const anchors: *const Anchors = @ptrCast(@alignCast(c.SSL_CTX_get_ex_data(ctx, 0) orelse return ok));
    const cert = c.X509_STORE_CTX_get_current_cert(verifying) orelse return ok;
    if (!deniedCert(anchors, cert)) return ok;
    c.X509_STORE_CTX_set_error(verifying, c.X509_V_ERR_CERT_REJECTED);
    var name: [256]u8 = @splat(0);
    _ = c.X509_NAME_oneline(c.X509_get_subject_name(cert), &name, name.len);
    const subject = std.mem.sliceTo(&name, 0);
    log.warn("the platform's trust store denies \"{s}\" (on the server's chain): not trusted", .{subject});
    return 0;
}
