//! A loopback HTTPS server for the HTTP/2 connection tests (queue 221, lane
//! net2): TLS by mbedTLS's server side (the kit's mbedTLS, the net2
//! fixtures' localhost certificate), ALPN "h2" with "http/1.1" beside it -
//! or "http/1.1" alone - and HTTP/2 by an nghttp2 server session per
//! connection. Every answer is empty (200, content-length 0) and waits while
//! the server is held (`hold` / `release`), so a test can have all its
//! requests in flight at once and count where they went.
//!
//! It counts what a browser's connection policy decides (`Counts`): the TCP
//! connections accepted, the TLS handshakes that finished, the connections
//! that carried at least one request, and the requests. A thread accepts;
//! each connection has a thread of its own, on a blocking socket. A test's
//! own server, never the platform's.

const std = @import("std");
const platform = @import("platform");
const clock = @import("clock");
const kit = @import("kit_curl_share");
const mbedtls = kit.trust.mbedtls;
const ng = kit.nghttp2;
const c = std.c;

pub const leaf_pem = "tests/fetch/fixtures/net2/h2-localhost.pem";
pub const leaf_key = "tests/fetch/fixtures/net2/h2-localhost.key";
pub const root_pem = "tests/fetch/fixtures/net2/h2-root.pem";

pub const Protocols = enum { h2, http1_only };

pub const Counts = struct {
    accepted: u32,
    handshakes: u32,
    used: u32,
    requests: u32,
    /// The last failed handshake's mbedTLS error, or 0.
    last_error: i32 = 0,
};

const max_connections = 128;

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: c.fd_t = -1,
    port: u16 = 0,
    conf: mbedtls.mbedtls_ssl_config = undefined,
    cert: mbedtls.mbedtls_x509_crt = undefined,
    key: mbedtls.mbedtls_pk_context = undefined,
    random: std.Random.DefaultPrng = .init(0x6e657432),
    random_lock: std.atomic.Value(bool) = .init(false),
    alpn: [3]?[*:0]const u8 = .{ null, null, null },
    connections: [max_connections]?*Connection = @splat(null),
    connection_count: usize = 0,
    /// The first accepted connection waits this long before its handshake
    /// starts (a slow first handshake).
    first_handshake_delay_ms: u32 = 0,
    held: std.atomic.Value(bool) = .init(false),
    /// Bumped by `dropConnections`: a connection made before the bump ends.
    generation: std.atomic.Value(u32) = .init(0),
    stop: std.atomic.Value(bool) = .init(false),
    accepted: std.atomic.Value(u32) = .init(0),
    handshakes: std.atomic.Value(u32) = .init(0),
    used: std.atomic.Value(u32) = .init(0),
    requests: std.atomic.Value(u32) = .init(0),
    live: std.atomic.Value(u32) = .init(0),
    /// The last failed handshake's mbedTLS error (0: none), for a test's
    /// message.
    last_error: std.atomic.Value(i32) = .init(0),
    /// The first request's header field names, in the order they arrived,
    /// one per line (queue 247: Chrome's wire order). Written by the
    /// connection that reads the first request before it counts it in
    /// `requests` (release), so a test that has seen `requests` > 0
    /// (acquire) reads it whole: `firstRequestNames`.
    first_names: [4096]u8 = undefined,
    first_names_len: usize = 0,
    first_taken: std.atomic.Value(bool) = .init(false),
    thread: ?platform.Thread = null,

    pub const Options = struct {
        protocols: Protocols = .h2,
        first_handshake_delay_ms: u32 = 0,
    };

    pub fn start(allocator: std.mem.Allocator, options: Options) !*Server {
        _ = mbedtls.psa_crypto_init();
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .first_handshake_delay_ms = options.first_handshake_delay_ms };
        mbedtls.mbedtls_ssl_config_init(&self.conf);
        mbedtls.mbedtls_x509_crt_init(&self.cert);
        mbedtls.mbedtls_pk_init(&self.key);
        errdefer self.freeTls();
        var path: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
        if (mbedtls.mbedtls_x509_crt_parse_file(&self.cert, try terminated(&path, leaf_pem)) != 0) return error.BadCertificate;
        if (mbedtls.mbedtls_pk_parse_keyfile(&self.key, try terminated(&path, leaf_key), null, rng, self) != 0) return error.BadKey;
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
        if (c.listen(fd, 128) != 0) return error.ListenFailed;
        var bound: c.sockaddr.in = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
        self.listener = fd;
        self.port = std.mem.bigToNative(u16, bound.port);
        self.thread = try platform.spawnThread(.{ .name = .from("net2-h2-accept") }, acceptLoop, self);
        return self;
    }

    /// The URL of `path` on this server, by the name its certificate holds.
    pub fn url(self: *const Server, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "https://localhost:{d}{s}", .{ self.port, path });
    }

    /// The first request's header field names in arrival order, one per
    /// line ("" before a request arrives). HTTP/2's pseudo-header fields
    /// are among them.
    pub fn firstRequestNames(self: *const Server) []const u8 {
        if (self.requests.load(.acquire) == 0) return "";
        return self.first_names[0..self.first_names_len];
    }

    pub fn counts(self: *const Server) Counts {
        return .{
            .accepted = self.accepted.load(.acquire),
            .handshakes = self.handshakes.load(.acquire),
            .used = self.used.load(.acquire),
            .requests = self.requests.load(.acquire),
            .last_error = self.last_error.load(.acquire),
        };
    }

    pub fn hold(self: *Server) void {
        self.held.store(true, .release);
    }

    pub fn release(self: *Server) void {
        self.held.store(false, .release);
    }

    /// Close every connection open now (the server going away): the next
    /// request needs a new one. Returns once they are closed.
    pub fn dropConnections(self: *Server) void {
        _ = self.generation.fetchAdd(1, .acq_rel);
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 10_000) : (waited += 1) clock.sleep(std.time.ns_per_ms);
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

    fn acceptLoop(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!readable(self.listener, 5)) continue;
            const fd = c.accept(self.listener, null, null);
            if (fd < 0) continue;
            const number = self.accepted.fetchAdd(1, .acq_rel);
            if (self.connection_count == max_connections) {
                _ = c.close(fd);
                continue;
            }
            const conn = self.allocator.create(Connection) catch {
                _ = c.close(fd);
                continue;
            };
            conn.* = .{
                .server = self,
                .fd = fd,
                .generation = self.generation.load(.acquire),
                .delay_ms = if (number == 0) self.first_handshake_delay_ms else 0,
            };
            self.connections[self.connection_count] = conn;
            self.connection_count += 1;
            _ = self.live.fetchAdd(1, .acq_rel);
            conn.thread = platform.spawnThread(.{ .name = .from("net2-h2-conn") }, Connection.run, conn) catch blk: {
                _ = c.close(fd);
                _ = self.live.fetchSub(1, .acq_rel);
                break :blk null;
            };
        }
    }
};

const Connection = struct {
    server: *Server,
    fd: c.fd_t,
    generation: u32,
    delay_ms: u32,
    thread: ?platform.Thread = null,
    ssl: mbedtls.mbedtls_ssl_context = undefined,
    session: ?*ng.Session = null,
    /// Requests read and not answered yet (stream ids; 0 for HTTP/1.1).
    pending: [256]i32 = undefined,
    pending_len: usize = 0,
    carried: bool = false,
    /// On HTTP/2, the stream whose header names this connection records as
    /// the server's first request (`Server.first_names`); 0 for none.
    first_stream: i32 = 0,

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        defer _ = self.server.live.fetchSub(1, .acq_rel);
        defer _ = c.close(self.fd);
        mbedtls.mbedtls_ssl_init(&self.ssl);
        defer mbedtls.mbedtls_ssl_free(&self.ssl);
        if (mbedtls.mbedtls_ssl_setup(&self.ssl, &self.server.conf) != 0) return;
        mbedtls.mbedtls_ssl_set_bio(&self.ssl, self, send, recv, null);
        if (self.delay_ms != 0) clock.sleep(@as(u64, self.delay_ms) * std.time.ns_per_ms);
        while (true) {
            const r = mbedtls.mbedtls_ssl_handshake(&self.ssl);
            if (r == 0) break;
            if (r != mbedtls.MBEDTLS_ERR_SSL_WANT_READ and r != mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) {
                self.server.last_error.store(r, .release);
                return;
            }
        }
        _ = self.server.handshakes.fetchAdd(1, .acq_rel);
        const alpn = mbedtls.mbedtls_ssl_get_alpn_protocol(&self.ssl);
        if (alpn != null and std.mem.eql(u8, std.mem.span(alpn), "h2")) self.serveH2() else self.serveH1();
    }

    fn over(self: *const Connection) bool {
        return self.server.stop.load(.acquire) or self.server.generation.load(.acquire) != self.generation;
    }

    fn serveH2(self: *Connection) void {
        var callbacks: ?*ng.Callbacks = null;
        if (ng.nghttp2_session_callbacks_new(&callbacks) != 0) return;
        ng.nghttp2_session_callbacks_set_on_frame_recv_callback(callbacks.?, onFrameRecv);
        ng.nghttp2_session_callbacks_set_on_header_callback(callbacks.?, onHeader);
        const made = ng.nghttp2_session_server_new(&self.session, callbacks.?, self);
        ng.nghttp2_session_callbacks_del(callbacks.?);
        if (made != 0) return;
        defer ng.nghttp2_session_del(self.session.?);
        const session = self.session.?;
        if (ng.nghttp2_submit_settings(session, ng.FLAG_NONE, &[_]ng.SettingsEntry{}, 0) != 0) return;
        var buffer: [16384]u8 = undefined;
        while (!self.over()) {
            if (readable(self.fd, 2) or mbedtls.mbedtls_ssl_get_bytes_avail(&self.ssl) > 0) {
                const r = mbedtls.mbedtls_ssl_read(&self.ssl, &buffer, buffer.len);
                if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
                if (r <= 0) return;
                if (ng.nghttp2_session_mem_recv2(session, &buffer, @intCast(r)) < 0) return;
            }
            if (!self.server.held.load(.acquire)) {
                const fields = [_]ng.Nv{ .of(":status", "200"), .of("content-length", "0") };
                for (self.pending[0..self.pending_len]) |stream_id| {
                    _ = ng.nghttp2_submit_response2(session, stream_id, &fields, fields.len, null);
                }
                self.pending_len = 0;
            }
            while (true) {
                var data: [*]const u8 = undefined;
                const n = ng.nghttp2_session_mem_send2(session, &data);
                if (n < 0) return;
                if (n == 0) break;
                if (!self.writeAll(data[0..@intCast(n)])) return;
            }
        }
    }

    fn serveH1(self: *Connection) void {
        var buffer: [8192]u8 = undefined;
        var len: usize = 0;
        while (!self.over()) {
            if (len < buffer.len and (readable(self.fd, 2) or mbedtls.mbedtls_ssl_get_bytes_avail(&self.ssl) > 0)) {
                const r = mbedtls.mbedtls_ssl_read(&self.ssl, buffer[len..].ptr, buffer.len - len);
                if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
                if (r <= 0) return;
                len += @intCast(r);
            }
            while (std.mem.indexOf(u8, buffer[0..len], "\r\n\r\n")) |end| {
                if (self.claimFirst()) {
                    // The request line, then one field per line: its name.
                    var lines = std.mem.splitSequence(u8, buffer[0..end], "\r\n");
                    _ = lines.next();
                    while (lines.next()) |line| if (std.mem.indexOfScalar(u8, line, ':')) |colon| self.recordName(line[0..colon]);
                }
                self.noteRequest(0);
                const rest = len - (end + 4);
                std.mem.copyForwards(u8, buffer[0..rest], buffer[end + 4 .. len]);
                len = rest;
            }
            if (!self.server.held.load(.acquire)) {
                for (0..self.pending_len) |_| {
                    if (!self.writeAll("HTTP/1.1 200 OK\r\ncontent-length: 0\r\n\r\n")) return;
                }
                self.pending_len = 0;
            }
        }
    }

    fn noteRequest(self: *Connection, stream_id: i32) void {
        _ = self.server.requests.fetchAdd(1, .acq_rel);
        if (!self.carried) {
            self.carried = true;
            _ = self.server.used.fetchAdd(1, .acq_rel);
        }
        if (self.pending_len < self.pending.len) {
            self.pending[self.pending_len] = stream_id;
            self.pending_len += 1;
        }
    }

    fn writeAll(self: *Connection, bytes: []const u8) bool {
        var at: usize = 0;
        while (at < bytes.len) {
            const r = mbedtls.mbedtls_ssl_write(&self.ssl, bytes[at..].ptr, bytes.len - at);
            if (r == mbedtls.MBEDTLS_ERR_SSL_WANT_READ or r == mbedtls.MBEDTLS_ERR_SSL_WANT_WRITE) continue;
            if (r <= 0) return false;
            at += @intCast(r);
        }
        return true;
    }

    /// Whether this request is the server's first (the first to ask wins).
    fn claimFirst(self: *Connection) bool {
        return self.server.first_taken.cmpxchgStrong(false, true, .acq_rel, .acquire) == null;
    }

    fn recordName(self: *Connection, name: []const u8) void {
        const server = self.server;
        if (server.first_names_len + name.len + 1 > server.first_names.len) return;
        @memcpy(server.first_names[server.first_names_len..][0..name.len], name);
        server.first_names[server.first_names_len + name.len] = '\n';
        server.first_names_len += name.len + 1;
    }

    fn onHeader(_: *ng.Session, frame: *const ng.FrameHd, name: [*]const u8, namelen: usize, _: [*]const u8, _: usize, _: u8, user_data: ?*anyopaque) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(user_data.?));
        // Only the first request's (its stream's HEADERS), as it arrives.
        if (self.first_stream == 0 and self.claimFirst()) self.first_stream = frame.stream_id;
        if (self.first_stream != 0 and frame.stream_id == self.first_stream) self.recordName(name[0..namelen]);
        return 0;
    }

    fn onFrameRecv(_: *ng.Session, frame: *const ng.FrameHd, user_data: ?*anyopaque) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(user_data.?));
        if (frame.type == ng.HEADERS and frame.flags & ng.FLAG_END_STREAM != 0) self.noteRequest(frame.stream_id);
        return 0;
    }

    /// mbedTLS's BIO over the blocking socket.
    fn send(context: ?*anyopaque, buf: [*c]const u8, len: usize) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        const n = c.write(self.fd, buf, len);
        if (n < 0) return mbedtls.MBEDTLS_ERR_SSL_INTERNAL_ERROR;
        return @intCast(n);
    }

    fn recv(context: ?*anyopaque, buf: [*c]u8, len: usize) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        const n = c.read(self.fd, buf, len);
        if (n < 0) return mbedtls.MBEDTLS_ERR_SSL_INTERNAL_ERROR;
        return @intCast(n);
    }
};

fn readable(fd: c.fd_t, timeout_ms: c_int) bool {
    var fds = [_]c.pollfd{.{ .fd = fd, .events = c.POLL.IN, .revents = 0 }};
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
