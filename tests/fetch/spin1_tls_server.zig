//! A loopback HTTPS server that streams one long body per request, over
//! HTTP/1.1 or HTTP/2, for the paused-transfer tests (GitHub #203, lane
//! spin1): TLS by mbedTLS's server side with the net2 fixtures' localhost
//! certificate (tests/fetch/net2_h2_server.zig's, whose HTTP/2 bodies are
//! one DATA frame), ALPN "h2" with "http/1.1" beside it - or "http/1.1"
//! alone - and HTTP/2 by an nghttp2 server session per connection, which
//! keeps to the client's flow-control windows.
//!
//! Each response is 200 with a content-length of `body_len` bytes of 'b',
//! written as fast as the client takes them. The body stops at `hold_at`
//! bytes until the test lets it go on (`release`), so a test can have the
//! client take a known part, then act, then have the rest sent. It counts
//! the body bytes it has handed to TLS (`written`): bytes past what the
//! client has taken are on their way, in the sockets' buffers.
//!
//! A thread accepts; each connection has a thread of its own, on a blocking
//! socket that it waits on in short polls, so that `deinit` ends it - a
//! client that stopped reading never holds it. Writes never raise SIGPIPE.

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");
const kit = @import("kit_curl_share");
const mbedtls = kit.trust.mbedtls;
const ng = kit.nghttp2;
const net2 = @import("net2_h2_server.zig");
const c = std.c;

pub const root_pem = net2.root_pem;

pub const Protocols = enum { h2, http1_only };

const max_connections = 8;
const max_streams = 8;

/// Darwin's SO_NOSIGPIPE (<sys/socket.h>); Linux's MSG_NOSIGNAL, per send.
const darwin_so_nosigpipe: u32 = 0x1022;
const send_flags: u32 = if (builtin.os.tag == .linux) 0x4000 else 0;

/// How long a connection's thread waits on its socket at a time before it
/// looks whether the server is stopping or the test released the body.
const poll_slice_ms: c_int = 20;

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: c.fd_t = -1,
    port: u16 = 0,
    conf: mbedtls.mbedtls_ssl_config = undefined,
    cert: mbedtls.mbedtls_x509_crt = undefined,
    key: mbedtls.mbedtls_pk_context = undefined,
    random: std.Random.DefaultPrng = .init(0x7370696e31),
    random_lock: std.atomic.Value(bool) = .init(false),
    alpn: [3]?[*:0]const u8 = .{ null, null, null },
    connections: [max_connections]?*Connection = @splat(null),
    connection_count: usize = 0,
    body_len: u64,
    /// The body waits after this many bytes until `release` (0: never).
    hold_at: u64,
    released: std.atomic.Value(bool) = .init(false),
    stop: std.atomic.Value(bool) = .init(false),
    /// Body bytes handed to TLS, every response's together.
    written: std.atomic.Value(u64) = .init(0),
    requests: std.atomic.Value(u32) = .init(0),
    thread: ?platform.Thread = null,

    pub const Options = struct {
        protocols: Protocols = .h2,
        body_len: u64,
        hold_at: u64 = 0,
    };

    pub fn start(allocator: std.mem.Allocator, options: Options) !*Server {
        _ = mbedtls.psa_crypto_init();
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .body_len = options.body_len, .hold_at = options.hold_at };
        mbedtls.mbedtls_ssl_config_init(&self.conf);
        mbedtls.mbedtls_x509_crt_init(&self.cert);
        mbedtls.mbedtls_pk_init(&self.key);
        errdefer self.freeTls();
        var path: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
        if (mbedtls.mbedtls_x509_crt_parse_file(&self.cert, try terminated(&path, net2.leaf_pem)) != 0) return error.BadCertificate;
        if (mbedtls.mbedtls_pk_parse_keyfile(&self.key, try terminated(&path, net2.leaf_key), null, rng, self) != 0) return error.BadKey;
        if (mbedtls.mbedtls_ssl_config_defaults(&self.conf, mbedtls.MBEDTLS_SSL_IS_SERVER, mbedtls.MBEDTLS_SSL_TRANSPORT_STREAM, mbedtls.MBEDTLS_SSL_PRESET_DEFAULT) != 0) return error.TlsConfig;
        mbedtls.mbedtls_ssl_conf_rng(&self.conf, rng, self);
        if (mbedtls.mbedtls_ssl_conf_own_cert(&self.conf, &self.cert, &self.key) != 0) return error.TlsConfig;
        self.alpn = switch (options.protocols) {
            .h2 => .{ "h2", "http/1.1", null },
            .http1_only => .{ "http/1.1", null, null },
        };
        if (mbedtls.mbedtls_ssl_conf_alpn_protocols(&self.conf, @ptrCast(&self.alpn)) != 0) return error.TlsConfig;

        const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
        if (fd < 0) return error.SocketFailed;
        errdefer _ = c.close(fd);
        var address: c.sockaddr.in = .{ .port = 0, .addr = std.mem.nativeToBig(u32, 0x7f000001) };
        if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return error.BindFailed;
        if (c.listen(fd, 16) != 0) return error.ListenFailed;
        var bound: c.sockaddr.in = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
        self.listener = fd;
        self.port = std.mem.bigToNative(u16, bound.port);
        self.thread = try platform.spawnThread(.{ .name = .from("spin1-tls-accept") }, acceptLoop, self);
        return self;
    }

    /// The URL of `path` on this server, by the name its certificate holds.
    pub fn url(self: *const Server, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "https://localhost:{d}{s}", .{ self.port, path });
    }

    /// Let every body go on past `hold_at`.
    pub fn release(self: *Server) void {
        self.released.store(true, .release);
    }

    pub fn deinit(self: *Server) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        for (self.connections[0..self.connection_count]) |slot| if (slot) |conn| {
            if (conn.thread) |t| platform.joinThread(t);
            self.allocator.destroy(conn);
        };
        _ = c.close(self.listener);
        self.freeTls();
        self.allocator.destroy(self);
    }

    fn freeTls(self: *Server) void {
        mbedtls.mbedtls_ssl_config_free(&self.conf);
        mbedtls.mbedtls_x509_crt_free(&self.cert);
        mbedtls.mbedtls_pk_free(&self.key);
    }

    /// How far a body may go now: to `hold_at` until released.
    fn limit(self: *const Server) u64 {
        if (self.hold_at == 0 or self.released.load(.acquire)) return self.body_len;
        return @min(self.hold_at, self.body_len);
    }

    fn acceptLoop(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!ready(self.listener, c.POLL.IN, poll_slice_ms)) continue;
            const fd = c.accept(self.listener, null, null);
            if (fd < 0) continue;
            if (self.connection_count == max_connections) {
                _ = c.close(fd);
                continue;
            }
            if (builtin.os.tag.isDarwin()) {
                const one: c_int = 1;
                _ = c.setsockopt(fd, c.SOL.SOCKET, darwin_so_nosigpipe, &one, @sizeOf(c_int));
            }
            const conn = self.allocator.create(Connection) catch {
                _ = c.close(fd);
                continue;
            };
            conn.* = .{ .server = self, .fd = fd };
            self.connections[self.connection_count] = conn;
            self.connection_count += 1;
            conn.thread = platform.spawnThread(.{ .name = .from("spin1-tls-conn") }, Connection.run, conn) catch blk: {
                _ = c.close(fd);
                break :blk null;
            };
        }
    }
};

/// A response body of HTTP/2's: its stream and how far it has been sent.
const StreamBody = struct {
    connection: *Connection,
    stream_id: i32 = 0,
    sent: u64 = 0,
    /// nghttp2 holds it (ERR_DEFERRED) at the server's `hold_at`.
    deferred: bool = false,
};

const Connection = struct {
    server: *Server,
    fd: c.fd_t,
    thread: ?platform.Thread = null,
    ssl: mbedtls.mbedtls_ssl_context = undefined,
    session: ?*ng.Session = null,
    streams: [max_streams]StreamBody = undefined,
    stream_count: usize = 0,
    /// Requests read and not answered yet (stream ids).
    pending: [max_streams]i32 = undefined,
    pending_len: usize = 0,

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        defer _ = c.close(self.fd);
        mbedtls.mbedtls_ssl_init(&self.ssl);
        defer mbedtls.mbedtls_ssl_free(&self.ssl);
        if (mbedtls.mbedtls_ssl_setup(&self.ssl, &self.server.conf) != 0) return;
        mbedtls.mbedtls_ssl_set_bio(&self.ssl, self, send, recv, null);
        while (true) {
            const r = mbedtls.mbedtls_ssl_handshake(&self.ssl);
            if (r == 0) break;
            if (r != mbedtls.MBEDTLS_ERR_SSL_WANT_READ and r != mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) return;
            if (self.over()) return;
        }
        const alpn = mbedtls.mbedtls_ssl_get_alpn_protocol(&self.ssl);
        if (alpn != null and std.mem.eql(u8, std.mem.span(alpn), "h2")) self.serveH2() else self.serveH1();
    }

    fn over(self: *const Connection) bool {
        return self.server.stop.load(.acquire);
    }

    /// Whether TLS has bytes, or the socket becomes readable within a slice.
    fn readable(self: *Connection) bool {
        return mbedtls.mbedtls_ssl_get_bytes_avail(&self.ssl) > 0 or ready(self.fd, c.POLL.IN, poll_slice_ms);
    }

    fn serveH1(self: *Connection) void {
        var buffer: [8192]u8 = undefined;
        var len: usize = 0;
        // One request: its head, then the body.
        while (std.mem.indexOf(u8, buffer[0..len], "\r\n\r\n") == null) {
            if (self.over() or len == buffer.len) return;
            if (!self.readable()) continue;
            const r = mbedtls.mbedtls_ssl_read(&self.ssl, buffer[len..].ptr, buffer.len - len);
            if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
            if (r <= 0) return;
            len += @intCast(r);
        }
        _ = self.server.requests.fetchAdd(1, .acq_rel);
        var head_buf: [96]u8 = undefined;
        const head = std.fmt.bufPrint(&head_buf, "HTTP/1.1 200 OK\r\ncontent-length: {d}\r\n\r\n", .{self.server.body_len}) catch return;
        if (!self.writeAll(head)) return;
        var piece: [16 * 1024]u8 = undefined;
        @memset(&piece, 'b');
        var sent: u64 = 0;
        while (sent < self.server.body_len) {
            if (self.over()) return;
            const allowed = self.server.limit();
            if (sent >= allowed) {
                _ = ready(self.fd, c.POLL.IN, poll_slice_ms);
                continue;
            }
            const n: usize = @intCast(@min(allowed - sent, piece.len));
            if (!self.writeAll(piece[0..n])) return;
            sent += n;
            _ = self.server.written.fetchAdd(n, .acq_rel);
        }
        // The client ends the connection.
        while (!self.over()) {
            if (!self.readable()) continue;
            const r = mbedtls.mbedtls_ssl_read(&self.ssl, &buffer, buffer.len);
            if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
            if (r <= 0) return;
        }
    }

    fn serveH2(self: *Connection) void {
        var callbacks: ?*ng.Callbacks = null;
        if (ng.nghttp2_session_callbacks_new(&callbacks) != 0) return;
        ng.nghttp2_session_callbacks_set_on_frame_recv_callback(callbacks.?, onFrameRecv);
        const made = ng.nghttp2_session_server_new(&self.session, callbacks.?, self);
        ng.nghttp2_session_callbacks_del(callbacks.?);
        if (made != 0) return;
        defer ng.nghttp2_session_del(self.session.?);
        const session = self.session.?;
        if (ng.nghttp2_submit_settings(session, ng.FLAG_NONE, &[_]ng.SettingsEntry{}, 0) != 0) return;
        var buffer: [16384]u8 = undefined;
        var length_buf: [24]u8 = undefined;
        const length = std.fmt.bufPrint(&length_buf, "{d}", .{self.server.body_len}) catch return;
        while (!self.over()) {
            // A body held at `hold_at` goes on once released.
            if (self.server.released.load(.acquire)) {
                for (self.streams[0..self.stream_count]) |*body| if (body.deferred) {
                    body.deferred = false;
                    _ = ng.nghttp2_session_resume_data(session, body.stream_id);
                };
            }
            for (self.pending[0..self.pending_len]) |stream_id| {
                if (self.stream_count == max_streams) break;
                const body = &self.streams[self.stream_count];
                body.* = .{ .connection = self, .stream_id = stream_id };
                self.stream_count += 1;
                const fields = [_]ng.Nv{ .of(":status", "200"), .of("content-length", length) };
                const provider: ng.DataProvider = .{ .source = .{ .ptr = body }, .read_callback = readBody };
                _ = ng.nghttp2_submit_response2(session, stream_id, &fields, fields.len, &provider);
            }
            self.pending_len = 0;
            while (true) {
                var data: [*]const u8 = undefined;
                const n = ng.nghttp2_session_mem_send2(session, &data);
                if (n < 0) return;
                if (n == 0) break;
                if (!self.writeAll(data[0..@intCast(n)])) return;
            }
            if (self.readable()) {
                const r = mbedtls.mbedtls_ssl_read(&self.ssl, &buffer, buffer.len);
                if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
                if (r <= 0) return;
                if (ng.nghttp2_session_mem_recv2(session, &buffer, @intCast(r)) < 0) return;
            }
        }
    }

    /// The next piece of a stream's body: up to what nghttp2 may send now
    /// (the client's windows), held at the server's `hold_at`.
    fn readBody(_: *ng.Session, _: i32, buf: [*]u8, length: usize, flags: *u32, source: *ng.DataSource, _: ?*anyopaque) callconv(.c) isize {
        const body: *StreamBody = @ptrCast(@alignCast(source.ptr.?));
        const server = body.connection.server;
        const allowed = server.limit();
        if (body.sent >= allowed and body.sent < server.body_len) {
            body.deferred = true;
            return ng.ERR_DEFERRED;
        }
        const n: usize = @intCast(@min(@as(u64, length), allowed - body.sent));
        @memset(buf[0..n], 'b');
        body.sent += n;
        _ = server.written.fetchAdd(n, .acq_rel);
        if (body.sent == server.body_len) flags.* |= ng.DATA_FLAG_EOF;
        return @intCast(n);
    }

    fn onFrameRecv(_: *ng.Session, frame: *const ng.FrameHd, user_data: ?*anyopaque) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(user_data.?));
        // A request ends with its HEADERS, or with its body's last DATA.
        if ((frame.type == ng.HEADERS or frame.type == ng.DATA) and frame.flags & ng.FLAG_END_STREAM != 0) {
            _ = self.server.requests.fetchAdd(1, .acq_rel);
            if (self.pending_len < self.pending.len) {
                self.pending[self.pending_len] = frame.stream_id;
                self.pending_len += 1;
            }
        }
        return 0;
    }

    fn writeAll(self: *Connection, bytes: []const u8) bool {
        var at: usize = 0;
        while (at < bytes.len) {
            if (self.over()) return false;
            const r = mbedtls.mbedtls_ssl_write(&self.ssl, bytes[at..].ptr, bytes.len - at);
            if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
            if (r <= 0) return false;
            at += @intCast(r);
        }
        return true;
    }

    /// mbedTLS's BIO over the socket: a write waits for room a slice at a
    /// time (WANT_WRITE between slices, so the server's stop is seen).
    fn send(context: ?*anyopaque, buf: [*c]const u8, len: usize) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        if (!ready(self.fd, c.POLL.OUT, poll_slice_ms)) return mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE;
        const n = c.send(self.fd, buf, len, send_flags);
        if (n < 0) return mbedtls.MBEDTLS_ERR_SSL_INTERNAL_ERROR;
        return @intCast(n);
    }

    fn recv(context: ?*anyopaque, buf: [*c]u8, len: usize) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        if (!ready(self.fd, c.POLL.IN, poll_slice_ms)) return mbedtls.MBEDTLS_ERR_SSL_WANT_READ;
        const n = c.read(self.fd, buf, len);
        if (n < 0) return mbedtls.MBEDTLS_ERR_SSL_INTERNAL_ERROR;
        return @intCast(n);
    }
};

fn ready(fd: c.fd_t, events: i16, timeout_ms: c_int) bool {
    var fds = [_]c.pollfd{.{ .fd = fd, .events = events, .revents = 0 }};
    return c.poll(&fds, 1, timeout_ms) > 0;
}

/// mbedTLS's random callback, from the server's seeded stream (a test's keys
/// need not be secret), behind a spin lock: every connection's thread draws
/// from it.
fn rng(context: ?*anyopaque, out: [*c]u8, len: usize) callconv(.c) c_int {
    const self: *Server = @ptrCast(@alignCast(context.?));
    while (self.random_lock.cmpxchgWeak(false, true, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
    defer self.random_lock.store(false, .release);
    self.random.fill(out[0..len]);
    return 0;
}

fn terminated(buffer: *[std.Io.Dir.max_path_bytes:0]u8, path: []const u8) ![*:0]const u8 {
    if (path.len >= buffer.len) return error.NameTooLong;
    @memcpy(buffer[0..path.len], path);
    buffer[path.len] = 0;
    return buffer[0..path.len :0];
}
