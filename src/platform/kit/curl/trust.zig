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
//! curl's mbedTLS backend parses its CA file and CA directory again for every
//! connection (lib/vtls/mbedtls.c mbed_connect_step1:
//! mbedtls_x509_crt_parse_file and _parse_path), and a native Linux build of
//! the bundled curl compiled in both /etc/ssl/certs/ca-certificates.crt and
//! the 357 entries of /etc/ssl/certs: ~100 ms of CPU per HTTPS connection on
//! server1 (lane linux1). So curl is built with no CA file or directory of
//! its own (build.zig, "ca-bundle" and "ca-path" "none"), and every handle
//! gets the Browser's anchors through curl's SSL context callback (`attach`,
//! which kit/curl's options set; the parse waits for the Browser's first
//! handshake). Chrome loads its root store once and gives
//! each network context its additional anchors beside it
//! (net/cert/internal/system_trust_store.cc; services/cert_verifier's
//! per-NetworkContext `additional_trust_anchors`); here the platform's
//! anchors are the Browser's own copy - one parse per Browser instead of one
//! per handshake, and no state outside an owner. mbedTLS only reads a
//! trusted chain while it verifies (x509_crt_verify_chain), so one chain
//! serves every concurrent handshake of the Browser, on any of its threads.
//!
//! These anchors are only the trusted end of a path. The certificates a
//! server sends after its leaf are a pool of candidate issuers in any order,
//! as every browser builds them (RFC 8446 4.4.2; GitHub #135): mbedTLS's own
//! chain building looked only after each certificate in the server's list,
//! so the copy of library/x509_crt.c Crane compiles (kit/curl/mbedtls/
//! x509_crt.c, Mbed-TLS/mbedtls#11121) also searches the whole list.
//!
//! A system libcurl (-Dsystem-curl) keeps its own CA loading: there the
//! Browser's extra bundle goes to CURLOPT_CAINFO (options.zig), as before.

const std = @import("std");
const builtin = @import("builtin");

/// Whether this build's libcurl is the bundled one, over the mbedTLS this
/// module parses with (build.zig, platformBinding).
pub const enabled = @import("kit_curl_options").mbedtls_trust_store;

const c = if (enabled) @import("mbedtls_c") else struct {};

/// mbedTLS as this module translates it (x509_crt.h, ssl.h, psa/crypto.h),
/// for tests that verify a certificate against a chain.
pub const mbedtls = c;

/// A parsed chain of trusted certificates (mbedtls_x509_crt), as curl's SSL
/// context callback hands it to mbedTLS.
pub const Chain = if (enabled) c.mbedtls_x509_crt else struct {};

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

/// What a Browser's connections verify against: the trusted chain, and the
/// certificates nothing may trust.
pub const Anchors = struct {
    allocator: std.mem.Allocator,
    /// The trust anchors, as mbedTLS verifies a server's chain against them:
    /// the platform's trusted certificates, then the Browser's extra anchors,
    /// none of them denied.
    chain: Chain,
    /// The SHA-256 of each denied certificate's DER, sorted.
    denied: []const [32]u8,

    /// Whether the platform denies the certificate `der`.
    pub fn isDenied(self: *const Anchors, der: []const u8) bool {
        if (self.denied.len == 0) return false;
        return containsDigest(self.denied, digestOf(der));
    }

    fn destroy(self: *Anchors) void {
        if (enabled) c.mbedtls_x509_crt_free(&self.chain);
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

    /// The trusted chain of `anchorsFor`.
    pub fn chainFor(self: *Store, extra_bundle_path: ?[]const u8) ?*Chain {
        const anchors = self.anchorsFor(extra_bundle_path) orelse return null;
        return &anchors.chain;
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

/// A store with no `Source`: the certificates of the first system bundle
/// file that has any, all trusted.
fn readSystemBundle(collector: *Collector) void {
    for (system_bundles) |path| {
        var file: Chain = undefined;
        c.mbedtls_x509_crt_init(&file);
        defer c.mbedtls_x509_crt_free(&file);
        if (!parseFile(&file, path)) continue;
        var at: ?*const Chain = &file;
        while (at) |cert| : (at = cert.next) collector.add(.trusted, cert.raw.p[0..cert.raw.len]);
        return;
    }
}

/// Adds the PEM or DER certificates of the file at `path` to `chain`;
/// whether any was added. A bundle with some unparseable certificates keeps
/// the rest, as curl does (mbedtls_x509_crt_parse_file's positive answer).
fn parseFile(chain: *Chain, path: []const u8) bool {
    var buffer: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
    if (path.len >= buffer.len) return false;
    @memcpy(buffer[0..path.len], path);
    buffer[path.len] = 0;
    return c.mbedtls_x509_crt_parse_file(chain, &buffer) >= 0 and count(chain) != 0;
}

fn parse(allocator: std.mem.Allocator, source: ?Source, extra: []const u8) ?*Anchors {
    var collected: Collector = .{ .allocator = allocator };
    defer collected.deinit();
    if (source) |from| from.read(from.context, allocator, &collected) else readSystemBundle(&collected);
    if (collected.out_of_memory) log.warn("out of memory reading the platform's trust store; trusting what was read", .{});

    // The denied, sorted, each once.
    std.mem.sort([32]u8, collected.denied.items, {}, digestLessThan);
    var unique: usize = 0;
    for (collected.denied.items) |digest| {
        if (unique != 0 and std.mem.eql(u8, &collected.denied.items[unique - 1], &digest)) continue;
        collected.denied.items[unique] = digest;
        unique += 1;
    }
    const denied = allocator.dupe([32]u8, collected.denied.items[0..unique]) catch return null;

    const anchors = allocator.create(Anchors) catch {
        allocator.free(denied);
        return null;
    };
    anchors.* = .{ .allocator = allocator, .chain = undefined, .denied = denied };
    c.mbedtls_x509_crt_init(&anchors.chain);
    var trusted: usize = 0;
    var refused: usize = 0;
    for (collected.trusted.items) |der| {
        if (anchors.isDenied(der)) {
            refused += 1;
            continue;
        }
        // A certificate mbedTLS cannot parse is skipped, as a bundle's
        // unparseable entries are (mbedtls_x509_crt_parse_file).
        if (c.mbedtls_x509_crt_parse_der(&anchors.chain, der.ptr, der.len) == 0) trusted += 1;
    }
    if (extra.len != 0) {
        if (extraAnchors(anchors, extra, &refused)) |added| {
            trusted += added;
        } else log.warn("the extra trust anchors at {s} could not be read; trusting the system's alone", .{extra});
    }
    if (refused != 0) log.info("{d} certificate(s) the platform's trust store denies are not trusted", .{refused});
    if (trusted == 0) {
        anchors.destroy();
        return null;
    }
    return anchors;
}

/// Adds the PEM or DER certificates of the file at `path` to `anchors`'
/// chain, but those the platform denies (counted in `refused`); how many
/// were added, or null when the file gave none at all. A bundle with some
/// unparseable certificates keeps the rest, as curl does
/// (mbedtls_x509_crt_parse_file's positive answer).
fn extraAnchors(anchors: *Anchors, path: []const u8, refused: *usize) ?usize {
    var file: Chain = undefined;
    c.mbedtls_x509_crt_init(&file);
    defer c.mbedtls_x509_crt_free(&file);
    if (!parseFile(&file, path)) return null;
    var added: usize = 0;
    var at: ?*const Chain = &file;
    while (at) |cert| : (at = cert.next) {
        const der = cert.raw.p[0..cert.raw.len];
        if (anchors.isDenied(der)) {
            refused.* += 1;
            continue;
        }
        if (c.mbedtls_x509_crt_parse_der(&anchors.chain, der.ptr, der.len) == 0) added += 1;
    }
    return added;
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

/// How many certificates `chain` holds.
pub fn count(chain: *const Chain) usize {
    if (!enabled) return 0;
    // An initialized, empty chain is one zeroed record: no raw certificate.
    if (chain.raw.p == null) return 0;
    var n: usize = 0;
    var at: ?*const Chain = chain;
    while (at) |cert| : (at = cert.next) n += 1;
    return n;
}

/// curl's SSL context callback (CURLOPT_SSL_CTX_FUNCTION): `ssl_ctx` is the
/// connection's mbedtls_ssl_config, called before the handshake (lib/vtls/
/// mbedtls.c mbed_connect_step1), and `data` the CURLOPT_SSL_CTX_DATA, the
/// Browser's Store. The connection verifies against its anchors, parsed
/// now if this is the Browser's first handshake (`Store.preparedAnchors`);
/// with none, against nothing - the handshake fails verification, as with no
/// CA file.
pub fn attach(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    _ = curl;
    if (!enabled) return 0;
    const config: *c.mbedtls_ssl_config = @ptrCast(@alignCast(ssl_ctx orelse return 0));
    const store: *Store = @ptrCast(@alignCast(data orelse return 0));
    const anchors = store.preparedAnchors() orelse return 0; // CURLE_OK
    c.mbedtls_ssl_conf_ca_chain(config, &anchors.chain, null);
    return 0; // CURLE_OK
}

/// `attach`, for a handle that verifies the server's name too (curl's
/// VERIFYHOST on, as VERIFYPEER): when the platform denies any certificate,
/// every certificate on the path mbedTLS builds is checked against them
/// (`verifyDenied`). That callback takes the place of curl's own
/// (mbed_verify_cb), which with both checks on clears no flag and only
/// writes its message; the handshake still fails as curl's would, with
/// CURLE_PEER_FAILED_VERIFICATION (60). With nothing denied curl's stays.
pub fn attachVerifying(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    const result = attach(curl, ssl_ctx, data);
    if (!enabled) return result;
    const config: *c.mbedtls_ssl_config = @ptrCast(@alignCast(ssl_ctx orelse return result));
    const store: *Store = @ptrCast(@alignCast(data orelse return result));
    // Parsed by `attach` just now: the same anchors.
    const anchors = store.preparedAnchors() orelse return result;
    if (anchors.denied.len != 0) c.mbedtls_ssl_conf_verify(config, verifyDenied, anchors);
    return result;
}

/// mbedTLS's verify callback, once per certificate of the path it built
/// (x509_crt_merge_flags_with_cb, from the trust anchor down to the
/// server's): a certificate the platform denies is not trusted wherever it
/// is on the path - a server's leaf, an intermediate it sent, an anchor -
/// as Chrome refuses a path with a distrusted certificate
/// (bssl::CertificateTrust::ForDistrusted; ruling tls1-3). The console says
/// which.
fn verifyDenied(context: ?*anyopaque, certificate: [*c]Chain, depth: c_int, flags: [*c]u32) callconv(.c) c_int {
    const anchors: *const Anchors = @ptrCast(@alignCast(context orelse return 0));
    if (certificate == null) return 0;
    const cert: *const Chain = @ptrCast(certificate);
    if (cert.raw.p == null) return 0;
    if (!anchors.isDenied(cert.raw.p[0..cert.raw.len])) return 0;
    flags.* |= c.MBEDTLS_X509_BADCERT_NOT_TRUSTED;
    var name: [256]u8 = undefined;
    const written = c.mbedtls_x509_dn_gets(&name, name.len, &cert.subject);
    const subject: []const u8 = if (written > 0) name[0..@intCast(written)] else "(unnamed)";
    log.warn("the platform's trust store denies \"{s}\" (depth {d} of the server's chain): not trusted", .{ subject, depth });
    return 0;
}
