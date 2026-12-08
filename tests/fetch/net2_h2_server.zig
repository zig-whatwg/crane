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

/// A frame a client sent on an HTTP/2 connection, read off the wire before
/// the server's nghttp2 session sees it (queue 248-H2: the fingerprint a
/// server reads - SETTINGS in order, the connection's WINDOW_UPDATE, each
/// HEADERS frame's priority).
pub const Frame = struct {
    /// The connection's number, in the order the server accepted them.
    connection: u32,
    kind: u8,
    flags: u8,
    stream: u32,
    /// SETTINGS: its entries, in order.
    settings: [8]Setting = undefined,
    settings_len: u8 = 0,
    /// WINDOW_UPDATE: its increment.
    increment: u32 = 0,
    /// HEADERS with the PRIORITY flag, and PRIORITY: the priority fields.
    priority: ?StreamPriority = null,

    pub fn settingsSlice(self: *const Frame) []const Setting {
        return self.settings[0..self.settings_len];
    }
};

pub const Setting = struct { id: u16, value: u32 };

/// RFC 9113 5.3.2's (RFC 7540's) priority fields; `weight` is 1..256.
pub const StreamPriority = struct { exclusive: bool, dependency: u32, weight: u16 };

pub const frame_settings: u8 = 0x4;
pub const frame_window_update: u8 = 0x8;
pub const frame_headers: u8 = 0x1;
pub const frame_priority: u8 = 0x2;
pub const flag_priority: u8 = 0x20;

/// One request as it arrived: its stream (0 on HTTP/1.1), its field names
/// one per line in arrival order, and its `priority` field's value.
pub const Record = struct {
    stream: i32 = 0,
    path_buf: [128]u8 = undefined,
    path_len: usize = 0,
    names_buf: [1024]u8 = undefined,
    names_len: usize = 0,
    priority_buf: [64]u8 = undefined,
    priority_len: usize = 0,
    priority_count: u8 = 0,

    pub fn path(self: *const Record) []const u8 {
        return self.path_buf[0..self.path_len];
    }

    pub fn names(self: *const Record) []const u8 {
        return self.names_buf[0..self.names_len];
    }

    /// The `priority` field's value, or null when the request had none.
    pub fn priority(self: *const Record) ?[]const u8 {
        if (self.priority_count == 0) return null;
        return self.priority_buf[0..self.priority_len];
    }

    fn add(self: *Record, name: []const u8, value: []const u8) void {
        if (std.mem.eql(u8, name, ":path")) {
            const n = @min(value.len, self.path_buf.len);
            @memcpy(self.path_buf[0..n], value[0..n]);
            self.path_len = n;
        }
        if (std.ascii.eqlIgnoreCase(name, "priority")) {
            self.priority_count +|= 1;
            const n = @min(value.len, self.priority_buf.len);
            @memcpy(self.priority_buf[0..n], value[0..n]);
            self.priority_len = n;
        }
        if (self.names_len + name.len + 1 > self.names_buf.len) return;
        @memcpy(self.names_buf[self.names_len..][0..name.len], name);
        self.names_buf[self.names_len + name.len] = '\n';
        self.names_len += name.len + 1;
    }
};

const max_frames = 128;
const max_records = 16;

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
    /// Every connection's frames (`Frame`) and every request (`Record`), in
    /// arrival order, behind `log_lock`: the connections' threads write,
    /// a test reads (`frames`, `records`).
    log_lock: std.atomic.Value(bool) = .init(false),
    frame_log: [max_frames]Frame = undefined,
    frame_log_len: usize = 0,
    record_log: [max_records]Record = undefined,
    record_log_len: usize = 0,
    /// Which connection each record's request came on.
    record_log_owner: [max_records]u32 = undefined,
    /// Each response's body (content-length set to match).
    body: []const u8 = "",
    table_update_before_ack: bool = false,
    thread: ?platform.Thread = null,

    pub const Options = struct {
        protocols: Protocols = .h2,
        first_handshake_delay_ms: u32 = 0,
        /// Each response's body; empty by default.
        body: []const u8 = "",
        /// Take the client's SETTINGS_HEADER_TABLE_SIZE for the HPACK
        /// encoder (up to 64 KiB, so a larger one makes the first header
        /// block carry a dynamic table size update), and send each
        /// connection's first response HEADERS before the SETTINGS ACK -
        /// as wptserve's HTTP/2 server can (queue 248-H2's A/B:
        /// resource-timing/interim-response-times.h2.html).
        table_update_before_ack: bool = false,
    };

    pub fn start(allocator: std.mem.Allocator, options: Options) !*Server {
        _ = mbedtls.psa_crypto_init();
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .first_handshake_delay_ms = options.first_handshake_delay_ms, .body = options.body, .table_update_before_ack = options.table_update_before_ack };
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

    /// A copy of the frames clients have sent so far, in arrival order (at
    /// most `out.len`).
    pub fn frames(self: *Server, out: []Frame) []Frame {
        self.lock();
        defer self.unlock();
        const n = @min(out.len, self.frame_log_len);
        @memcpy(out[0..n], self.frame_log[0..n]);
        return out[0..n];
    }

    /// A copy of the requests that have arrived so far, in arrival order
    /// (at most `out.len`).
    pub fn records(self: *Server, out: []Record) []Record {
        self.lock();
        defer self.unlock();
        const n = @min(out.len, self.record_log_len);
        @memcpy(out[0..n], self.record_log[0..n]);
        return out[0..n];
    }

    fn lock(self: *Server) void {
        while (self.log_lock.cmpxchgWeak(false, true, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
    }

    fn unlock(self: *Server) void {
        self.log_lock.store(false, .release);
    }

    fn logFrame(self: *Server, frame: Frame) void {
        self.lock();
        defer self.unlock();
        if (self.frame_log_len == max_frames) return;
        self.frame_log[self.frame_log_len] = frame;
        self.frame_log_len += 1;
    }

    /// Add a field to the record of the request on `stream` of connection
    /// `connection` - a new record when `fresh` (its first field); dropped
    /// once the log is full.
    fn recordField(self: *Server, connection: u32, stream: i32, fresh: bool, name: []const u8, value: []const u8) void {
        self.lock();
        defer self.unlock();
        if (fresh) {
            if (self.record_log_len == max_records) return;
            self.record_log[self.record_log_len] = .{ .stream = stream };
            self.record_log_owner[self.record_log_len] = connection;
            self.record_log_len += 1;
        }
        var i = self.record_log_len;
        while (i > 0) {
            i -= 1;
            if (self.record_log_owner[i] == connection and self.record_log[i].stream == stream) {
                self.record_log[i].add(name, value);
                return;
            }
        }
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
                .number = number,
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
    number: u32,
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
    /// On HTTP/2, the stream whose fields `onHeader` is recording.
    record_stream: i32 = 0,
    /// The bytes read and not yet parsed into frames (`logFrames`).
    raw: [20480]u8 = undefined,
    raw_len: usize = 0,
    preface_seen: bool = false,
    raw_overflow: bool = false,
    /// `table_update_before_ack`: the SETTINGS ACK held until a response
    /// HEADERS frame has gone out, and whether one has.
    held_ack: [9]u8 = undefined,
    held_ack_len: usize = 0,
    sent_headers: bool = false,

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
        var option: ?*ng.Option = null;
        if (ng.nghttp2_option_new(&option) != 0) {
            ng.nghttp2_session_callbacks_del(callbacks.?);
            return;
        }
        // nghttp2's encoder takes the client's table size up to this (4 KiB
        // by default, which emits no update for a larger one).
        if (self.server.table_update_before_ack) ng.nghttp2_option_set_max_deflate_dynamic_table_size(option.?, 65536);
        const made = ng.nghttp2_session_server_new2(&self.session, callbacks.?, self, option);
        ng.nghttp2_option_del(option.?);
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
                self.logFrames(buffer[0..@intCast(r)]);
                if (ng.nghttp2_session_mem_recv2(session, &buffer, @intCast(r)) < 0) return;
            }
            if (!self.server.held.load(.acquire)) {
                var length_buf: [16]u8 = undefined;
                const length = std.fmt.bufPrint(&length_buf, "{d}", .{self.server.body.len}) catch unreachable;
                const fields = [_]ng.Nv{ .of(":status", "200"), .of("content-length", length) };
                const provider: ng.DataProvider = .{ .source = .{ .ptr = self.server }, .read_callback = readBody };
                for (self.pending[0..self.pending_len]) |stream_id| {
                    _ = ng.nghttp2_submit_response2(session, stream_id, &fields, fields.len, if (self.server.body.len > 0) &provider else null);
                }
                self.pending_len = 0;
            }
            while (true) {
                var data: [*]const u8 = undefined;
                const n = ng.nghttp2_session_mem_send2(session, &data);
                if (n < 0) return;
                if (n == 0) break;
                if (!self.writeFrames(data[0..@intCast(n)])) return;
            }
        }
    }

    /// Write what the session gives, holding the SETTINGS ACK behind the
    /// first response HEADERS when `table_update_before_ack` (nghttp2's
    /// output comes a frame, or a frame's whole header, at a time).
    fn writeFrames(self: *Connection, bytes: []const u8) bool {
        if (!self.server.table_update_before_ack or self.sent_headers) return self.writeAll(bytes);
        var at: usize = 0;
        while (bytes.len - at >= 9) {
            const length = (@as(usize, bytes[at]) << 16) | (@as(usize, bytes[at + 1]) << 8) | bytes[at + 2];
            const end = @min(bytes.len, at + 9 + length);
            const kind = bytes[at + 3];
            const flags = bytes[at + 4];
            if (kind == frame_settings and flags & 0x1 != 0 and length == 0 and self.held_ack_len == 0) {
                @memcpy(self.held_ack[0..9], bytes[at..][0..9]);
                self.held_ack_len = 9;
            } else {
                if (!self.writeAll(bytes[at..end])) return false;
                if (kind == frame_headers) {
                    self.sent_headers = true;
                    if (self.held_ack_len != 0 and !self.writeAll(self.held_ack[0..self.held_ack_len])) return false;
                    self.held_ack_len = 0;
                    return self.writeAll(bytes[end..]);
                }
            }
            at = end;
        }
        return self.writeAll(bytes[at..]);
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
                const first = self.claimFirst();
                // The request line, then one field per line.
                var lines = std.mem.splitSequence(u8, buffer[0..end], "\r\n");
                var fresh = true;
                if (lines.next()) |request_line| {
                    var parts = std.mem.splitScalar(u8, request_line, ' ');
                    _ = parts.next();
                    self.server.recordField(self.number, 0, true, ":path", parts.next() orelse "");
                    fresh = false;
                }
                while (lines.next()) |line| if (std.mem.indexOfScalar(u8, line, ':')) |colon| {
                    if (first) self.recordName(line[0..colon]);
                    self.server.recordField(self.number, 0, fresh, line[0..colon], std.mem.trim(u8, line[colon + 1 ..], " \t"));
                    fresh = false;
                };
                self.noteRequest(0);
                const rest = len - (end + 4);
                std.mem.copyForwards(u8, buffer[0..rest], buffer[end + 4 .. len]);
                len = rest;
            }
            if (!self.server.held.load(.acquire)) {
                for (0..self.pending_len) |_| {
                    var head_buf: [64]u8 = undefined;
                    const head = std.fmt.bufPrint(&head_buf, "HTTP/1.1 200 OK\r\ncontent-length: {d}\r\n\r\n", .{self.server.body.len}) catch unreachable;
                    if (!self.writeAll(head) or !self.writeAll(self.server.body)) return;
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

    fn onHeader(_: *ng.Session, frame: *const ng.FrameHd, name: [*]const u8, namelen: usize, value: [*]const u8, valuelen: usize, _: u8, user_data: ?*anyopaque) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(user_data.?));
        // Only the first request's (its stream's HEADERS), as it arrives.
        if (self.first_stream == 0 and self.claimFirst()) self.first_stream = frame.stream_id;
        if (self.first_stream != 0 and frame.stream_id == self.first_stream) self.recordName(name[0..namelen]);
        // Every request's fields: a stream's HEADERS block arrives whole
        // (RFC 9113 6.10), so a new stream id starts a new record.
        const fresh = frame.stream_id != self.record_stream;
        self.record_stream = frame.stream_id;
        self.server.recordField(self.number, frame.stream_id, fresh, name[0..namelen], value[0..valuelen]);
        return 0;
    }

    /// Parse what arrived into frames for the server's log (RFC 9113 4.1
    /// framing after the 24-byte connection preface, 3.4).
    fn logFrames(self: *Connection, bytes: []const u8) void {
        if (self.raw_overflow) return;
        if (self.raw_len + bytes.len > self.raw.len) {
            self.raw_overflow = true;
            return;
        }
        @memcpy(self.raw[self.raw_len..][0..bytes.len], bytes);
        self.raw_len += bytes.len;
        var at: usize = 0;
        if (!self.preface_seen) {
            if (self.raw_len < 24) return;
            self.preface_seen = true;
            at = 24;
        }
        while (self.raw_len - at >= 9) {
            const head = self.raw[at..][0..9];
            const length = (@as(usize, head[0]) << 16) | (@as(usize, head[1]) << 8) | head[2];
            if (self.raw_len - at < 9 + length) break;
            const payload = self.raw[at + 9 ..][0..length];
            var frame: Frame = .{
                .connection = self.number,
                .kind = head[3],
                .flags = head[4],
                .stream = std.mem.readInt(u32, head[5..9], .big) & 0x7fff_ffff,
            };
            switch (frame.kind) {
                frame_settings => {
                    var i: usize = 0;
                    while (i + 6 <= payload.len and frame.settings_len < frame.settings.len) : (i += 6) {
                        frame.settings[frame.settings_len] = .{
                            .id = std.mem.readInt(u16, payload[i..][0..2], .big),
                            .value = std.mem.readInt(u32, payload[i + 2 ..][0..4], .big),
                        };
                        frame.settings_len += 1;
                    }
                },
                frame_window_update => if (payload.len >= 4) {
                    frame.increment = std.mem.readInt(u32, payload[0..4], .big) & 0x7fff_ffff;
                },
                frame_headers => if (frame.flags & flag_priority != 0) {
                    // A PADDED frame's pad length comes first (6.2).
                    const offset: usize = if (frame.flags & 0x08 != 0) 1 else 0;
                    if (payload.len >= offset + 5) frame.priority = priorityFields(payload[offset..][0..5]);
                },
                frame_priority => if (payload.len >= 5) {
                    frame.priority = priorityFields(payload[0..5]);
                },
                else => {},
            }
            self.server.logFrame(frame);
            at += 9 + length;
        }
        std.mem.copyForwards(u8, self.raw[0 .. self.raw_len - at], self.raw[at..self.raw_len]);
        self.raw_len -= at;
    }

    fn priorityFields(bytes: *const [5]u8) StreamPriority {
        const word = std.mem.readInt(u32, bytes[0..4], .big);
        return .{ .exclusive = word & 0x8000_0000 != 0, .dependency = word & 0x7fff_ffff, .weight = @as(u16, bytes[4]) + 1 };
    }

    /// The response body, whole, as one DATA frame (a test's bodies are
    /// small).
    fn readBody(_: *ng.Session, _: i32, buf: [*]u8, length: usize, flags: *u32, source: *ng.DataSource, _: ?*anyopaque) callconv(.c) isize {
        const server: *Server = @ptrCast(@alignCast(source.ptr.?));
        const n = @min(length, server.body.len);
        @memcpy(buf[0..n], server.body[0..n]);
        flags.* |= ng.DATA_FLAG_EOF;
        return @intCast(n);
    }

    fn onFrameRecv(_: *ng.Session, frame: *const ng.FrameHd, user_data: ?*anyopaque) callconv(.c) c_int {
        const self: *Connection = @ptrCast(@alignCast(user_data.?));
        // A request ends with its HEADERS, or with its body's last DATA.
        if ((frame.type == ng.HEADERS or frame.type == ng.DATA) and frame.flags & ng.FLAG_END_STREAM != 0) self.noteRequest(frame.stream_id);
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
