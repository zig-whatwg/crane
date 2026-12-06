//! A loopback TLS server over BoringSSL (the library kit/curl's connections
//! speak, as kit.trust.boringssl translates it) that accepts what Chrome's
//! ClientHello offers and only Chrome's: the X25519MLKEM768 key agreement
//! alone, its certificate message compressed with Brotli (RFC 8879), and
//! ALPS for h2 on the new codepoint (17613) answered from its ALPN
//! callback. It records each handshake and closes the connection: the
//! handshake is the test (queue 276 step 6).
//!
//! The Brotli "compression" is a stream of stored meta-blocks (RFC 7932
//! 9.2, ISUNCOMPRESSED): a valid Brotli stream that any decoder - the
//! client's - must decode, made without an encoder.

const std = @import("std");
const platform = @import("platform");
const kit = @import("kit_curl_share");
const c = kit.trust.boringssl;
const libc = std.c;

pub const max_connections = 8;

/// What one connection's handshake did, as the server saw it.
pub const Report = struct {
    /// SSL_accept's answer: 1 completed.
    accepted: c_int = 0,
    /// The key agreement group the handshake used (SSL_get_group_id).
    group: u16 = 0,
    /// Whether ALPS was negotiated, and the length of the client's settings.
    alps: bool = false,
    client_alps_len: usize = 0,
    /// The ALPN protocol chosen.
    alpn: [8]u8 = @splat(0),
    alpn_len: usize = 0,
    /// How many times the certificate message was compressed.
    compressed: u32 = 0,

    pub fn protocol(self: *const Report) []const u8 {
        return self.alpn[0..self.alpn_len];
    }
};

pub const Server = struct {
    ctx: *c.SSL_CTX,
    listener: libc.fd_t,
    port: u16,
    stop: std.atomic.Value(bool) = .init(false),
    count: std.atomic.Value(u32) = .init(0),
    reports: [max_connections]Report = @splat(.{}),
    thread: ?platform.Thread = null,

    pub fn start(allocator: std.mem.Allocator, chain_pem: [:0]const u8, key_pem: [:0]const u8) !*Server {
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        const ctx = c.SSL_CTX_new(c.TLS_method()) orelse return error.NoContext;
        errdefer c.SSL_CTX_free(ctx);
        if (c.SSL_CTX_use_certificate_chain_file(ctx, chain_pem.ptr) != 1) return error.BadCertificate;
        if (c.SSL_CTX_use_PrivateKey_file(ctx, key_pem.ptr, c.SSL_FILETYPE_PEM) != 1) return error.BadKey;
        if (c.SSL_CTX_set_min_proto_version(ctx, c.TLS1_3_VERSION) != 1) return error.BadVersion;
        // X25519MLKEM768 alone: a client that does not offer it fails.
        const groups = [_]u16{c.SSL_GROUP_X25519_MLKEM768};
        if (c.SSL_CTX_set1_group_ids(ctx, &groups, groups.len) != 1) return error.BadGroups;
        if (c.SSL_CTX_add_cert_compression_alg(ctx, c.TLSEXT_cert_compression_brotli, compressStored, null) != 1) return error.BadCompression;
        c.SSL_CTX_set_alpn_select_cb(ctx, selectAlpn, self);
        self.* = .{ .ctx = ctx, .listener = -1, .port = 0 };

        const fd = libc.socket(libc.AF.INET, libc.SOCK.STREAM, 0);
        if (fd < 0) return error.SocketFailed;
        errdefer _ = libc.close(fd);
        var address: libc.sockaddr.in = .{ .port = 0, .addr = std.mem.nativeToBig(u32, 0x7f000001) };
        if (libc.bind(fd, @ptrCast(&address), @sizeOf(libc.sockaddr.in)) != 0) return error.BindFailed;
        if (libc.listen(fd, 16) != 0) return error.ListenFailed;
        var bound: libc.sockaddr.in = undefined;
        var length: libc.socklen_t = @sizeOf(libc.sockaddr.in);
        if (libc.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
        self.listener = fd;
        self.port = std.mem.bigToNative(u16, bound.port);
        self.thread = try platform.spawnThread(.{ .name = .from("bssl-server") }, run, self);
        return self;
    }

    pub fn deinit(self: *Server, allocator: std.mem.Allocator) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        _ = libc.close(self.listener);
        c.SSL_CTX_free(self.ctx);
        allocator.destroy(self);
    }

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!readable(self.listener, 50)) continue;
            const conn = libc.accept(self.listener, null, null);
            if (conn < 0) continue;
            const index = self.count.load(.monotonic);
            var report: Report = .{};
            self.serve(conn, &report);
            _ = libc.close(conn);
            if (index < max_connections) {
                self.reports[index] = report;
                self.count.store(index + 1, .release);
            }
        }
    }

    fn serve(self: *Server, conn: libc.fd_t, report: *Report) void {
        const ssl = c.SSL_new(self.ctx) orelse return;
        defer c.SSL_free(ssl);
        c.SSL_set_alps_use_new_codepoint(ssl, 1);
        // The report, where the compression callback counts (app data).
        _ = c.SSL_set_ex_data(ssl, 0, report);
        if (c.SSL_set_fd(ssl, conn) != 1) return;
        report.accepted = c.SSL_accept(ssl);
        c.ERR_clear_error();
        if (report.accepted != 1) return;
        report.group = c.SSL_get_group_id(ssl);
        report.alps = c.SSL_has_application_settings(ssl) == 1;
        var settings: [*c]const u8 = null;
        var settings_len: usize = 0;
        c.SSL_get0_peer_application_settings(ssl, &settings, &settings_len);
        report.client_alps_len = settings_len;
        var protocol: [*c]const u8 = null;
        var protocol_len: c_uint = 0;
        c.SSL_get0_alpn_selected(ssl, &protocol, &protocol_len);
        report.alpn_len = @min(protocol_len, report.alpn.len);
        if (protocol != null) @memcpy(report.alpn[0..report.alpn_len], protocol[0..report.alpn_len]);
    }
};

fn readable(fd: libc.fd_t, timeout_ms: c_int) bool {
    var fds = [_]libc.pollfd{.{ .fd = fd, .events = libc.POLL.IN, .revents = 0 }};
    return libc.poll(&fds, 1, timeout_ms) > 0;
}

/// Picks h2 when the client offers it, and answers ALPS for it with an
/// HTTP/2 SETTINGS payload of its own (one setting: no server push).
fn selectAlpn(ssl: ?*c.SSL, out: [*c][*c]const u8, out_len: [*c]u8, in: [*c]const u8, in_len: c_uint, arg: ?*anyopaque) callconv(.c) c_int {
    _ = arg;
    var at: usize = 0;
    while (at < in_len) {
        const len = in[at];
        const name = in[at + 1 .. at + 1 + len];
        if (std.mem.eql(u8, name, "h2")) {
            out.* = in + at + 1;
            out_len.* = len;
            const settings = [_]u8{ 0x00, 0x02, 0x00, 0x00, 0x00, 0x00 };
            if (c.SSL_add_application_settings(ssl, "h2", 2, &settings, settings.len) != 1) return c.SSL_TLSEXT_ERR_ALERT_FATAL;
            return c.SSL_TLSEXT_ERR_OK;
        }
        at += 1 + len;
    }
    return c.SSL_TLSEXT_ERR_NOACK;
}

/// RFC 8879 compression with Brotli, as stored meta-blocks (RFC 7932: the
/// stream's WBITS 16 as one 0 bit; each meta-block ISLAST 0, MNIBBLES 4,
/// MLEN-1 in 16 bits, ISUNCOMPRESSED 1, then the bytes from the next byte
/// boundary; then ISLAST 1, ISLASTEMPTY 1).
/// openssl/bytestring.h's, which the translated header set does not
/// include (CBB is opaque here).
extern fn CBB_add_bytes(cbb: ?*c.CBB, data: [*]const u8, len: usize) c_int;

fn compressStored(ssl: ?*c.SSL, out: ?*c.CBB, in: [*c]const u8, in_len: usize) callconv(.c) c_int {
    const report: *Report = @ptrCast(@alignCast(c.SSL_get_ex_data(ssl, 0) orelse return 0));
    report.compressed += 1;
    var bits: u64 = 0;
    var nbits: u6 = 0;
    var bytes: [4]u8 = undefined;
    var at: usize = 0;
    // WBITS = 16.
    nbits = 1;
    while (true) {
        const chunk = @min(in_len - at, 65536);
        if (chunk == 0) break;
        // ISLAST 0, MNIBBLES 4 (0), MLEN - 1, ISUNCOMPRESSED 1.
        bits |= @as(u64, 0) << nbits;
        nbits += 1;
        bits |= @as(u64, 0) << nbits;
        nbits += 2;
        bits |= @as(u64, chunk - 1) << nbits;
        nbits += 16;
        bits |= @as(u64, 1) << nbits;
        nbits += 1;
        // Flush to the byte boundary.
        const whole = (@as(usize, nbits) + 7) / 8;
        std.mem.writeInt(u32, &bytes, @truncate(bits), .little);
        if (CBB_add_bytes(out, &bytes, whole) != 1) return 0;
        bits = 0;
        nbits = 0;
        if (CBB_add_bytes(out, in + at, chunk) != 1) return 0;
        at += chunk;
    }
    // ISLAST 1, ISLASTEMPTY 1.
    bits |= @as(u64, 0b11) << nbits;
    nbits += 2;
    const whole = (@as(usize, nbits) + 7) / 8;
    std.mem.writeInt(u32, &bytes, @truncate(bits), .little);
    if (CBB_add_bytes(out, &bytes, whole) != 1) return 0;
    return 1;
}
