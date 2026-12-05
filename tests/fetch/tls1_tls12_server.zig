//! A loopback TLS 1.2 server for the trust and handshake tests (lane tls1,
//! GitHub #122 and #132): one HTTP/1.1 answer per connection, over
//! TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 with an X25519 key exchange, its
//! ServerKeyExchange signed with the signature scheme a test picks - the
//! shape of the production servers #122 was measured against (TLS 1.2 only,
//! ECDHE-RSA, the ServerKeyExchange signed rsa_pss_rsae_sha256 (0x0804) out
//! of a ClientHello that offered it). Plain sockets and std.crypto for the
//! record layer and the key schedule (RFC 5246 5, 6.3, 7.4; RFC 8422 5.4 for
//! the ECDHE parameters; RFC 5288 for AES-GCM records); mbedTLS's pk only
//! for the RSA signature, which std.crypto cannot make. A test's own server,
//! never the platform's.
//!
//! What a client did is kept per connection (`Report`): whether it answered
//! the ServerKeyExchange with a ClientKeyExchange or with an alert (and
//! which), and whether the exchange reached the HTTP answer.

const std = @import("std");
const platform = @import("platform");
const kit = @import("kit_curl_share");
const mbedtls = kit.trust.mbedtls;
const curl = @import("fetch").network.curl_ffi;
const c = std.c;
const Sha256 = std.crypto.hash.sha2.Sha256;
const HmacSha256 = std.crypto.auth.hmac.sha2.HmacSha256;
const Aes128Gcm = std.crypto.aead.aes_gcm.Aes128Gcm;
const X25519 = std.crypto.dh.X25519;

/// The ServerKeyExchange's signature scheme (RFC 8446 4.2.3, which RFC 8446
/// 1.3 also gives TLS 1.2).
pub const Scheme = enum(u16) {
    rsa_pkcs1_sha256 = 0x0401,
    rsa_pss_rsae_sha256 = 0x0804,
};

/// How one connection ended.
pub const Outcome = enum(u8) {
    /// Nothing happened yet.
    none,
    /// The client answered the ServerKeyExchange with an alert.
    alert,
    /// The client sent its ClientKeyExchange, and the handshake went on.
    key_exchange,
    /// The whole exchange: the handshake, the request, the answer.
    answered,
    /// The connection ended some other way (a read failed, a record was
    /// malformed, the client closed).
    broken,
};

pub const Report = struct {
    outcome: Outcome = .none,
    /// The alert's description (RFC 5246 7.2), for `.alert`.
    alert: u8 = 0,
};

pub const max_connections = 32;

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: c.fd_t,
    port: u16,
    scheme: Scheme,
    /// The certificates sent, leaf first (DER, OWNED).
    chain: []const []u8,
    key: mbedtls.mbedtls_pk_context,
    random: std.Random.DefaultPrng,
    stop: std.atomic.Value(bool) = .init(false),
    /// Connections ended so far; `reports[0..connections]` is theirs.
    connections: std.atomic.Value(u32) = .init(0),
    reports: [max_connections]Report = @splat(.{}),
    thread: ?platform.Thread = null,

    pub const Options = struct {
        /// PEM certificates, leaf first, as the server sends them.
        chain_pem_paths: []const []const u8,
        /// The leaf's private key, PEM.
        key_pem_path: []const u8,
        scheme: Scheme,
    };

    pub fn start(allocator: std.mem.Allocator, options: Options) !*Server {
        _ = mbedtls.psa_crypto_init();
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{
            .allocator = allocator,
            .listener = -1,
            .port = 0,
            .scheme = options.scheme,
            .chain = &.{},
            .key = undefined,
            .random = .init(0x746c7331),
        };
        mbedtls.mbedtls_pk_init(&self.key);
        errdefer mbedtls.mbedtls_pk_free(&self.key);
        var key_path: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
        if (mbedtls.mbedtls_pk_parse_keyfile(&self.key, try terminated(&key_path, options.key_pem_path), null, rng, &self.random) != 0) return error.BadKey;

        const chain = try allocator.alloc([]u8, options.chain_pem_paths.len);
        var made: usize = 0;
        errdefer {
            for (chain[0..made]) |der| allocator.free(der);
            allocator.free(chain);
        }
        for (options.chain_pem_paths) |path| {
            chain[made] = try derOf(allocator, path);
            made += 1;
        }
        self.chain = chain;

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
        self.thread = try platform.spawnThread(.{ .name = .from("tls1-server") }, run, self);
        return self;
    }

    /// The `i`th connection's report, once `connections` counts it.
    pub fn report(self: *Server, i: usize) Report {
        std.debug.assert(i < self.connections.load(.acquire));
        return self.reports[i];
    }

    pub fn deinit(self: *Server) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        _ = c.close(self.listener);
        for (self.chain) |der| self.allocator.free(der);
        self.allocator.free(self.chain);
        mbedtls.mbedtls_pk_free(&self.key);
        self.allocator.destroy(self);
    }

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!readable(self.listener, 50)) continue;
            const conn = c.accept(self.listener, null, null);
            if (conn < 0) continue;
            const index = self.connections.load(.monotonic);
            var result: Report = .{};
            self.serve(conn, &result) catch {
                if (result.outcome == .none or result.outcome == .key_exchange) result.outcome = .broken;
            };
            _ = c.close(conn);
            if (index < max_connections) {
                self.reports[index] = result;
                self.connections.store(index + 1, .release);
            }
        }
    }

    fn serve(self: *Server, conn: c.fd_t, result: *Report) !void {
        var reader: RecordReader = .{ .fd = conn };
        var transcript = Sha256.init(.{});

        // ClientHello (RFC 5246 7.4.1.2): its random is all this server needs.
        const hello = try reader.handshake();
        if (hello.kind != 1 or hello.body.len < 34) return error.NoClientHello;
        const client_random: [32]u8 = hello.body[2..34].*;
        transcript.update(hello.raw);

        var server_random: [32]u8 = undefined;
        self.random.fill(&server_random);
        var secret: [32]u8 = undefined;
        self.random.fill(&secret);
        const public = X25519.recoverPublicKey(secret);

        var flight: std.ArrayList(u8) = .empty;
        defer flight.deinit(self.allocator);
        const a = self.allocator;

        // ServerHello: TLS 1.2, no session id, the cipher suite, no
        // compression; renegotiation_info empty (RFC 5746 3.6) and the
        // uncompressed point format (RFC 8422 5.2).
        var server_hello: std.ArrayList(u8) = .empty;
        defer server_hello.deinit(a);
        try server_hello.appendSlice(a, &.{ 0x03, 0x03 });
        try server_hello.appendSlice(a, &server_random);
        try server_hello.appendSlice(a, &.{ 0x00, 0xc0, 0x2f, 0x00 });
        try server_hello.appendSlice(a, &.{ 0x00, 0x0b, 0xff, 0x01, 0x00, 0x01, 0x00, 0x00, 0x0b, 0x00, 0x02, 0x01, 0x00 });
        try appendHandshake(a, &flight, &transcript, 2, server_hello.items);

        // Certificate (7.4.2).
        var certificates: std.ArrayList(u8) = .empty;
        defer certificates.deinit(a);
        var total: usize = 0;
        for (self.chain) |der| total += 3 + der.len;
        try appendU24(a, &certificates, total);
        for (self.chain) |der| {
            try appendU24(a, &certificates, der.len);
            try certificates.appendSlice(a, der);
        }
        try appendHandshake(a, &flight, &transcript, 11, certificates.items);

        // ServerKeyExchange (RFC 8422 5.4): named_curve x25519 and the
        // public key, signed over client_random + server_random + params.
        const params = [_]u8{ 0x03, 0x00, 0x1d, 0x20 } ++ public;
        var signed = Sha256.init(.{});
        signed.update(&client_random);
        signed.update(&server_random);
        signed.update(&params);
        var hash: [32]u8 = undefined;
        signed.final(&hash);
        var signature: [512]u8 = undefined;
        var signature_len: usize = 0;
        const sign_result = switch (self.scheme) {
            .rsa_pkcs1_sha256 => mbedtls.mbedtls_pk_sign(&self.key, mbedtls.MBEDTLS_MD_SHA256, &hash, hash.len, &signature, signature.len, &signature_len, rng, &self.random),
            .rsa_pss_rsae_sha256 => mbedtls.mbedtls_pk_sign_ext(mbedtls.MBEDTLS_PK_RSASSA_PSS, &self.key, mbedtls.MBEDTLS_MD_SHA256, &hash, hash.len, &signature, signature.len, &signature_len, rng, &self.random),
        };
        if (sign_result != 0) return error.SignFailed;
        var key_exchange: std.ArrayList(u8) = .empty;
        defer key_exchange.deinit(a);
        try key_exchange.appendSlice(a, &params);
        try appendU16(a, &key_exchange, @backingInt(self.scheme));
        try appendU16(a, &key_exchange, signature_len);
        try key_exchange.appendSlice(a, signature[0..signature_len]);
        try appendHandshake(a, &flight, &transcript, 12, key_exchange.items);

        // ServerHelloDone (7.4.5).
        try appendHandshake(a, &flight, &transcript, 14, &.{});
        try writeRecord(conn, 22, flight.items);

        // The client's answer: its ClientKeyExchange, or an alert.
        const answer = try reader.record();
        if (answer.kind == 21) {
            result.outcome = .alert;
            if (answer.payload.len >= 2) result.alert = answer.payload[1];
            return;
        }
        if (answer.kind != 22) return error.Unexpected;
        try reader.unread(answer);
        const client_key_exchange = try reader.handshake();
        if (client_key_exchange.kind != 16 or client_key_exchange.body.len != 33 or client_key_exchange.body[0] != 32) return error.BadKeyExchange;
        result.outcome = .key_exchange;
        transcript.update(client_key_exchange.raw);

        // The key schedule (RFC 5246 8.1, 6.3; RFC 5288 3): AES-128-GCM keys
        // and 4-byte implicit nonces, no MAC keys.
        const pre_master = try X25519.scalarmult(secret, client_key_exchange.body[1..33].*);
        var master: [48]u8 = undefined;
        prf(&master, &pre_master, "master secret", &client_random, &server_random);
        var key_block: [40]u8 = undefined;
        prf(&key_block, &master, "key expansion", &server_random, &client_random);
        const client_key = key_block[0..16].*;
        const server_key = key_block[16..32].*;
        const client_iv = key_block[32..36].*;
        const server_iv = key_block[36..40].*;

        // ChangeCipherSpec, then the client's Finished under its keys.
        const change = try reader.record();
        if (change.kind != 20) return error.NoChangeCipherSpec;
        var client_seq: u64 = 0;
        var plain: [16 * 1024]u8 = undefined;
        const finished_record = try reader.record();
        if (finished_record.kind != 22) return error.NoFinished;
        const finished = try open(&plain, finished_record, &client_seq, client_key, client_iv);
        if (finished.len != 16 or finished[0] != 20) return error.BadFinished;
        var expected_client: [12]u8 = undefined;
        {
            var copy = transcript;
            var digest: [32]u8 = undefined;
            copy.final(&digest);
            prf(&expected_client, &master, "client finished", &digest, "");
        }
        if (!std.mem.eql(u8, &expected_client, finished[4..16])) return error.BadClientFinished;
        transcript.update(finished);

        // Ours (7.4.9).
        try writeRecord(conn, 20, &.{1});
        var server_seq: u64 = 0;
        var verify_data: [12]u8 = undefined;
        {
            var digest: [32]u8 = undefined;
            transcript.final(&digest);
            prf(&verify_data, &master, "server finished", &digest, "");
        }
        const server_finished = [_]u8{ 20, 0, 0, 12 } ++ verify_data;
        try seal(conn, 22, &server_finished, &server_seq, server_key, server_iv);

        // The request, then one answer, then close_notify.
        var request: std.ArrayList(u8) = .empty;
        defer request.deinit(a);
        while (std.mem.indexOf(u8, request.items, "\r\n\r\n") == null) {
            const data = try reader.record();
            if (data.kind != 23) return error.NoRequest;
            try request.appendSlice(a, try open(&plain, data, &client_seq, client_key, client_iv));
        }
        const body = "tls1 ok";
        const response = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: " ++ std.fmt.comptimePrint("{d}", .{body.len}) ++ "\r\nConnection: close\r\n\r\n" ++ body;
        try seal(conn, 23, response, &server_seq, server_key, server_iv);
        try seal(conn, 21, &.{ 1, 0 }, &server_seq, server_key, server_iv);
        result.outcome = .answered;
    }
};

/// TLS 1.2's PRF with SHA-256 (RFC 5246 5): P_SHA256(secret, label + a + b).
fn prf(out: []u8, secret: []const u8, label: []const u8, a: []const u8, b: []const u8) void {
    // A(1) = HMAC(secret, seed)
    var chain: [32]u8 = undefined;
    {
        var h = HmacSha256.init(secret);
        h.update(label);
        h.update(a);
        h.update(b);
        h.final(&chain);
    }
    var at: usize = 0;
    while (at < out.len) {
        var block: [32]u8 = undefined;
        var h = HmacSha256.init(secret);
        h.update(&chain);
        h.update(label);
        h.update(a);
        h.update(b);
        h.final(&block);
        const n = @min(block.len, out.len - at);
        @memcpy(out[at..][0..n], block[0..n]);
        at += n;
        // A(i+1) = HMAC(secret, A(i))
        const previous = chain;
        HmacSha256.create(&chain, &previous, secret);
    }
}

/// An AES-128-GCM record's plaintext (RFC 5288 3): 8 bytes of explicit
/// nonce, the ciphertext, the 16-byte tag; the additional data is the
/// sequence number, the type, the version and the plaintext's length.
fn open(out: []u8, rec: Record, seq: *u64, key: [16]u8, iv: [4]u8) ![]u8 {
    if (rec.payload.len < 24) return error.ShortRecord;
    const n = rec.payload.len - 24;
    if (n > out.len) return error.LongRecord;
    const nonce = iv ++ rec.payload[0..8].*;
    var ad: [13]u8 = undefined;
    std.mem.writeInt(u64, ad[0..8], seq.*, .big);
    ad[8] = rec.kind;
    ad[9] = 3;
    ad[10] = 3;
    std.mem.writeInt(u16, ad[11..13], @intCast(n), .big);
    try Aes128Gcm.decrypt(out[0..n], rec.payload[8..][0..n], rec.payload[8 + n ..][0..16].*, &ad, nonce, key);
    seq.* += 1;
    return out[0..n];
}

fn seal(fd: c.fd_t, kind: u8, plaintext: []const u8, seq: *u64, key: [16]u8, iv: [4]u8) !void {
    var buffer: [16 * 1024 + 64]u8 = undefined;
    if (plaintext.len + 29 > buffer.len) return error.LongRecord;
    const payload_len = 8 + plaintext.len + 16;
    buffer[0] = kind;
    buffer[1] = 3;
    buffer[2] = 3;
    std.mem.writeInt(u16, buffer[3..5], @intCast(payload_len), .big);
    var explicit: [8]u8 = undefined;
    std.mem.writeInt(u64, &explicit, seq.*, .big);
    @memcpy(buffer[5..13], &explicit);
    var ad: [13]u8 = undefined;
    std.mem.writeInt(u64, ad[0..8], seq.*, .big);
    ad[8] = kind;
    ad[9] = 3;
    ad[10] = 3;
    std.mem.writeInt(u16, ad[11..13], @intCast(plaintext.len), .big);
    var tag: [16]u8 = undefined;
    Aes128Gcm.encrypt(buffer[13..][0..plaintext.len], &tag, plaintext, &ad, iv ++ explicit, key);
    @memcpy(buffer[13 + plaintext.len ..][0..16], &tag);
    seq.* += 1;
    try writeAll(fd, buffer[0 .. 5 + payload_len]);
}

const Record = struct {
    kind: u8,
    payload: []const u8,
};

const Handshake = struct {
    kind: u8,
    /// The message with its 4-byte header, as the transcript hashes it.
    raw: []const u8,
    body: []const u8,
};

/// Records off a connection, and handshake messages out of them (a message
/// may span records; several may share one).
const RecordReader = struct {
    fd: c.fd_t,
    buffer: [40 * 1024]u8 = undefined,
    len: usize = 0,
    /// The record `record` handed out last starts here; the next one after.
    consumed: usize = 0,
    pending: ?Record = null,
    handshake_buffer: [32 * 1024]u8 = undefined,
    handshake_len: usize = 0,
    handshake_consumed: usize = 0,

    fn record(self: *RecordReader) !Record {
        if (self.pending) |r| {
            self.pending = null;
            return r;
        }
        // Keep what was handed out last readable until now; drop it here.
        std.mem.copyForwards(u8, self.buffer[0 .. self.len - self.consumed], self.buffer[self.consumed..self.len]);
        self.len -= self.consumed;
        self.consumed = 0;
        while (true) {
            if (self.len >= 5) {
                const n = std.mem.readInt(u16, self.buffer[3..5], .big);
                if (5 + @as(usize, n) > self.buffer.len) return error.LongRecord;
                if (self.len >= 5 + @as(usize, n)) {
                    self.consumed = 5 + n;
                    return .{ .kind = self.buffer[0], .payload = self.buffer[5 .. 5 + n] };
                }
            }
            if (!readable(self.fd, 10_000)) return error.Timeout;
            const got = c.read(self.fd, self.buffer[self.len..].ptr, self.buffer.len - self.len);
            if (got <= 0) return error.Closed;
            self.len += @intCast(got);
        }
    }

    /// Hand `r` out again on the next `record`.
    fn unread(self: *RecordReader, r: Record) !void {
        self.pending = r;
    }

    fn handshake(self: *RecordReader) !Handshake {
        // Drop the message handed out last.
        std.mem.copyForwards(u8, self.handshake_buffer[0 .. self.handshake_len - self.handshake_consumed], self.handshake_buffer[self.handshake_consumed..self.handshake_len]);
        self.handshake_len -= self.handshake_consumed;
        self.handshake_consumed = 0;
        while (true) {
            if (self.handshake_len >= 4) {
                const n = std.mem.readInt(u24, self.handshake_buffer[1..4], .big);
                if (4 + @as(usize, n) > self.handshake_buffer.len) return error.LongHandshake;
                if (self.handshake_len >= 4 + @as(usize, n)) {
                    self.handshake_consumed = 4 + n;
                    const raw = self.handshake_buffer[0 .. 4 + n];
                    return .{ .kind = raw[0], .raw = raw, .body = raw[4..] };
                }
            }
            const r = try self.record();
            if (r.kind != 22) return error.NotHandshake;
            if (self.handshake_len + r.payload.len > self.handshake_buffer.len) return error.LongHandshake;
            @memcpy(self.handshake_buffer[self.handshake_len..][0..r.payload.len], r.payload);
            self.handshake_len += r.payload.len;
        }
    }
};

fn appendHandshake(a: std.mem.Allocator, flight: *std.ArrayList(u8), transcript: *Sha256, kind: u8, body: []const u8) !void {
    const start = flight.items.len;
    try flight.append(a, kind);
    try appendU24(a, flight, body.len);
    try flight.appendSlice(a, body);
    transcript.update(flight.items[start..]);
}

fn appendU24(a: std.mem.Allocator, list: *std.ArrayList(u8), value: usize) !void {
    try list.appendSlice(a, &.{ @intCast(value >> 16 & 0xff), @intCast(value >> 8 & 0xff), @intCast(value & 0xff) });
}

fn appendU16(a: std.mem.Allocator, list: *std.ArrayList(u8), value: usize) !void {
    try list.appendSlice(a, &.{ @intCast(value >> 8 & 0xff), @intCast(value & 0xff) });
}

/// A plaintext record, split at the 16 KiB record limit (RFC 5246 6.2.1).
fn writeRecord(fd: c.fd_t, kind: u8, payload: []const u8) !void {
    var rest = payload;
    while (true) {
        const n = @min(rest.len, 16 * 1024);
        const header = [_]u8{ kind, 3, 3, @intCast(n >> 8), @intCast(n & 0xff) };
        try writeAll(fd, &header);
        try writeAll(fd, rest[0..n]);
        rest = rest[n..];
        if (rest.len == 0) return;
    }
}

fn writeAll(fd: c.fd_t, bytes: []const u8) !void {
    var rest = bytes;
    while (rest.len > 0) {
        const n = c.write(fd, rest.ptr, rest.len);
        if (n <= 0) return error.WriteFailed;
        rest = rest[@intCast(n)..];
    }
}

fn readable(fd: c.fd_t, timeout_ms: c_int) bool {
    var fds = [_]c.pollfd{.{ .fd = fd, .events = c.POLL.IN, .revents = 0 }};
    return c.poll(&fds, 1, timeout_ms) > 0;
}

/// mbedTLS's random callback, from the server's seeded stream: a test's
/// signatures and keys need not be secret.
fn rng(context: ?*anyopaque, out: [*c]u8, len: usize) callconv(.c) c_int {
    const random: *std.Random.DefaultPrng = @ptrCast(@alignCast(context.?));
    random.fill(out[0..len]);
    return 0;
}

fn terminated(buffer: *[std.Io.Dir.max_path_bytes:0]u8, path: []const u8) ![*:0]const u8 {
    if (path.len >= buffer.len) return error.NameTooLong;
    @memcpy(buffer[0..path.len], path);
    buffer[path.len] = 0;
    return buffer[0..path.len :0];
}

/// The DER of the one certificate in the PEM file at `path`, OWNED.
pub fn derOf(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    var cert: mbedtls.mbedtls_x509_crt = undefined;
    mbedtls.mbedtls_x509_crt_init(&cert);
    defer mbedtls.mbedtls_x509_crt_free(&cert);
    var buffer: [std.Io.Dir.max_path_bytes:0]u8 = undefined;
    if (mbedtls.mbedtls_x509_crt_parse_file(&cert, try terminated(&buffer, path)) != 0) return error.BadCertificate;
    return allocator.dupe(u8, cert.raw.p[0..cert.raw.len]);
}

/// What `get` brought back.
pub const Fetched = struct {
    code: curl.CURLcode,
    status: c_long,
    body: [64]u8 = undefined,
    body_len: usize = 0,
    message: [curl.CURL_ERROR_SIZE]u8 = @splat(0),

    pub fn text(self: *const Fetched) []const u8 {
        return self.body[0..self.body_len];
    }

    pub fn errorText(self: *const Fetched) []const u8 {
        return std.mem.sliceTo(&self.message, 0);
    }
};

fn collect(data: [*c]u8, size: usize, count: usize, context: ?*anyopaque) callconv(.c) usize {
    const fetched: *Fetched = @ptrCast(@alignCast(context.?));
    const n = size * count;
    const room = fetched.body.len - fetched.body_len;
    const take = @min(n, room);
    @memcpy(fetched.body[fetched.body_len..][0..take], data[0..take]);
    fetched.body_len += take;
    return n;
}

/// GET https://tls1.test:<port>/ (resolved to the loopback server) with
/// Crane's handle options: verification on, the given trust store and extra
/// anchors.
pub fn get(port: u16, store: *kit.trust.Store, extra_anchors: ?[]const u8) !Fetched {
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    var fetched: Fetched = .{ .code = 0, .status = 0 };
    var url_buffer: [64]u8 = undefined;
    const url = try std.fmt.bufPrintSentinel(&url_buffer, "https://tls1.test:{d}/", .{port}, 0);
    var resolve_buffer: [64]u8 = undefined;
    const resolve = try std.fmt.bufPrintSentinel(&resolve_buffer, "tls1.test:{d}:127.0.0.1", .{port}, 0);
    const resolve_list = curl.slist_append(null, resolve.ptr) orelse return error.OutOfMemory;
    defer curl.slist_free_all(resolve_list);
    try kit.options.apply(handle, std.testing.allocator, .{ .ca_bundle_path = extra_anchors, .trust = store });
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, url.ptr);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_RESOLVE, resolve_list);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_TIMEOUT_MS, @as(c_long, 20_000));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_NOSIGNAL, @as(c_long, 1));
    _ = curl.easy_setopt(handle, curl.CURLOPT_ERRORBUFFER, &fetched.message);
    _ = curl.easy_setopt(handle, curl.CURLOPT_WRITEFUNCTION, collect);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_WRITEDATA, &fetched);
    fetched.code = curl.easy_perform(handle);
    _ = curl.easy_getinfo(handle, curl.c.CURLINFO_RESPONSE_CODE, &fetched.status);
    return fetched;
}
