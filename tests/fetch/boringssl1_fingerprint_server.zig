//! A loopback "server" that reads the TLS ClientHello of each connection it
//! accepts, records what a fingerprint is made of, and closes the
//! connection: the ClientHello half of lane net2's fingerprint echo
//! (wpt-results/lanes/net2/probes/fingerprint-248/fpserver.mjs, ja4.py),
//! which recorded Chrome 157's (out/chrome1.jsonl). Plain sockets; nothing
//! is answered, so every client handshake fails after its ClientHello.
//! RFC 8446 4.1.2 (ClientHello), 4.2 (extensions); FoxIO's JA4.

const std = @import("std");
const platform = @import("platform");
const c = std.c;

pub const max_connections = 8;
const max_items = 64;

/// A short list in a fixed buffer.
pub fn List(comptime T: type) type {
    return struct {
        items: [max_items]T = undefined,
        len: usize = 0,

        pub fn slice(self: *const @This()) []const T {
            return self.items[0..self.len];
        }

        fn append(self: *@This(), value: T) void {
            if (self.len < max_items) {
                self.items[self.len] = value;
                self.len += 1;
            }
        }
    };
}

/// A protocol name (ALPN, ALPS), up to 16 bytes.
pub const Name = struct {
    bytes: [16]u8 = undefined,
    len: usize = 0,

    pub fn text(self: *const Name) []const u8 {
        return self.bytes[0..self.len];
    }
};

/// `text` as a Name.
pub fn nameOf(text: []const u8) Name {
    var name: Name = .{};
    name.len = @min(text.len, name.bytes.len);
    @memcpy(name.bytes[0..name.len], text[0..name.len]);
    return name;
}

/// What one ClientHello held.
pub const Hello = struct {
    parsed: bool = false,
    legacy_version: u16 = 0,
    ciphers: List(u16) = .{},
    /// Extension types, in the order sent, and each one's length.
    extensions: List(u16) = .{},
    extension_lengths: List(u16) = .{},
    groups: List(u16) = .{},
    key_share_groups: List(u16) = .{},
    key_share_lengths: List(u16) = .{},
    signature_algorithms: List(u16) = .{},
    versions: List(u16) = .{},
    compress_certificate: List(u16) = .{},
    alpn: List(Name) = .{},
    /// application_settings, new codepoint (17613): the protocols offered.
    alps: List(Name) = .{},
    server_name: Name = .{},

    /// The length of extension `kind`, or null when it was not sent.
    pub fn extensionLength(self: *const Hello, kind: u16) ?u16 {
        for (self.extensions.slice(), self.extension_lengths.slice()) |k, len| if (k == kind) return len;
        return null;
    }
};

/// A GREASE value (RFC 8701 2): 0x?a?a with both bytes equal.
pub fn isGrease(value: u16) bool {
    return (value & 0x0f0f) == 0x0a0a and (value >> 8) == (value & 0xff);
}

pub const Server = struct {
    listener: c.fd_t,
    port: u16,
    stop: std.atomic.Value(bool) = .init(false),
    /// ClientHellos read so far; `hellos[0..count]` is theirs.
    count: std.atomic.Value(u32) = .init(0),
    hellos: [max_connections]Hello = @splat(.{}),
    thread: ?platform.Thread = null,

    pub fn start(allocator: std.mem.Allocator) !*Server {
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .listener = -1, .port = 0 };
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
        self.thread = try platform.spawnThread(.{ .name = .from("fp-server") }, run, self);
        return self;
    }

    pub fn deinit(self: *Server, allocator: std.mem.Allocator) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        _ = c.close(self.listener);
        allocator.destroy(self);
    }

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!readable(self.listener, 50)) continue;
            const conn = c.accept(self.listener, null, null);
            if (conn < 0) continue;
            const index = self.count.load(.monotonic);
            var hello: Hello = .{};
            readHello(conn, &hello) catch {};
            _ = c.close(conn);
            if (index < max_connections) {
                self.hellos[index] = hello;
                self.count.store(index + 1, .release);
            }
        }
    }
};

fn readable(fd: c.fd_t, timeout_ms: c_int) bool {
    var poll_fds = [_]c.pollfd{.{ .fd = fd, .events = c.POLL.IN, .revents = 0 }};
    return c.poll(&poll_fds, 1, timeout_ms) > 0;
}

/// Reads records until the first handshake message is whole, and parses it.
fn readHello(fd: c.fd_t, hello: *Hello) !void {
    var records: [32 * 1024]u8 = undefined;
    var have: usize = 0;
    var message: [32 * 1024]u8 = undefined;
    var message_len: usize = 0;
    var consumed: usize = 0;
    while (true) {
        // Complete records into the handshake buffer.
        while (have - consumed >= 5) {
            const record = records[consumed..have];
            const n = std.mem.readInt(u16, record[3..5], .big);
            if (record.len < 5 + @as(usize, n)) break;
            if (record[0] != 22) return error.NotHandshake;
            if (message_len + n > message.len) return error.LongHello;
            @memcpy(message[message_len..][0..n], record[5 .. 5 + n]);
            message_len += n;
            consumed += 5 + n;
        }
        if (message_len >= 4) {
            const n = std.mem.readInt(u24, message[1..4], .big);
            if (message_len >= 4 + @as(usize, n)) {
                if (message[0] != 1) return error.NotClientHello;
                return parse(message[4 .. 4 + n], hello);
            }
        }
        if (have == records.len) return error.LongHello;
        if (!readable(fd, 10_000)) return error.Timeout;
        const got = c.read(fd, records[have..].ptr, records.len - have);
        if (got <= 0) return error.Closed;
        have += @intCast(got);
    }
}

/// A cursor over a byte string, big-endian.
const Reader = struct {
    bytes: []const u8,
    at: usize = 0,

    fn left(self: *const Reader) usize {
        return self.bytes.len - self.at;
    }
    fn take(self: *Reader, n: usize) ![]const u8 {
        if (self.left() < n) return error.Truncated;
        defer self.at += n;
        return self.bytes[self.at..][0..n];
    }
    fn u8_(self: *Reader) !u8 {
        return (try self.take(1))[0];
    }
    fn u16_(self: *Reader) !u16 {
        return std.mem.readInt(u16, (try self.take(2))[0..2], .big);
    }
    fn vector8(self: *Reader) !Reader {
        return .{ .bytes = try self.take(try self.u8_()) };
    }
    fn vector16(self: *Reader) !Reader {
        return .{ .bytes = try self.take(try self.u16_()) };
    }
};

fn names(r: *Reader, out: *List(Name)) !void {
    var list = try r.vector16();
    while (list.left() > 0) {
        out.append(nameOf(try list.take(try list.u8_())));
    }
}

fn u16s(list: *Reader, out: *List(u16)) !void {
    while (list.left() >= 2) out.append(try list.u16_());
}

fn parse(body: []const u8, hello: *Hello) !void {
    var r: Reader = .{ .bytes = body };
    hello.legacy_version = try r.u16_();
    _ = try r.take(32); // random
    _ = try r.vector8(); // legacy_session_id
    var ciphers = try r.vector16();
    try u16s(&ciphers, &hello.ciphers);
    _ = try r.vector8(); // legacy_compression_methods
    var extensions = try r.vector16();
    while (extensions.left() > 0) {
        const kind = try extensions.u16_();
        var data = try extensions.vector16();
        hello.extensions.append(kind);
        hello.extension_lengths.append(@intCast(data.bytes.len));
        switch (kind) {
            0 => { // server_name (RFC 6066 3)
                var list = try data.vector16();
                if (list.left() > 0 and try list.u8_() == 0) {
                    hello.server_name = nameOf(try list.take(try list.u16_()));
                }
            },
            10 => { // supported_groups
                var list = try data.vector16();
                try u16s(&list, &hello.groups);
            },
            13 => { // signature_algorithms
                var list = try data.vector16();
                try u16s(&list, &hello.signature_algorithms);
            },
            16 => try names(&data, &hello.alpn),
            17613 => try names(&data, &hello.alps),
            27 => { // compress_certificate (RFC 8879 3)
                var list = try data.vector8();
                try u16s(&list, &hello.compress_certificate);
            },
            43 => { // supported_versions
                var list = try data.vector8();
                try u16s(&list, &hello.versions);
            },
            51 => { // key_share
                var list = try data.vector16();
                while (list.left() > 0) {
                    hello.key_share_groups.append(try list.u16_());
                    hello.key_share_lengths.append(@intCast((try list.vector16()).bytes.len));
                }
            },
            else => {},
        }
    }
    hello.parsed = true;
}

/// FoxIO's JA4 of `hello` (ja4.py's): "t" + version + SNI + cipher count +
/// extension count + ALPN's first and last character, "_" the first 12 hex
/// digits of the SHA-256 of the sorted ciphers, "_" those of the sorted
/// extensions but SNI and ALPN, "_", the signature algorithms in order -
/// GREASE left out everywhere. Written into `out`.
pub fn ja4(hello: *const Hello, out: *[36]u8) []const u8 {
    var top: u16 = hello.legacy_version;
    for (hello.versions.slice()) |v| {
        if (!isGrease(v) and v > top) top = v;
    }
    const version = switch (top) {
        0x0304 => "13",
        0x0303 => "12",
        0x0302 => "11",
        0x0301 => "10",
        else => "00",
    };
    var ciphers: [max_items]u16 = undefined;
    var cipher_count: usize = 0;
    for (hello.ciphers.slice()) |v| {
        if (isGrease(v)) continue;
        ciphers[cipher_count] = v;
        cipher_count += 1;
    }
    var extensions: [max_items]u16 = undefined;
    var extension_count: usize = 0;
    var hashed_count: usize = 0;
    for (hello.extensions.slice()) |v| {
        if (isGrease(v)) continue;
        extension_count += 1;
        if (v == 0 or v == 16) continue;
        extensions[hashed_count] = v;
        hashed_count += 1;
    }
    std.mem.sort(u16, ciphers[0..cipher_count], {}, std.sort.asc(u16));
    std.mem.sort(u16, extensions[0..hashed_count], {}, std.sort.asc(u16));
    const alpn: [2]u8 = if (hello.alpn.len > 0 and hello.alpn.items[0].len > 0) .{ hello.alpn.items[0].bytes[0], hello.alpn.items[0].bytes[hello.alpn.items[0].len - 1] } else "00".*;

    var text: [1024]u8 = undefined;
    var w: std.Io.Writer = .fixed(&text);
    for (ciphers[0..cipher_count], 0..) |v, i| w.print("{s}{x:0>4}", .{ if (i == 0) "" else ",", v }) catch unreachable;
    var cipher_hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(w.buffered(), &cipher_hash, .{});
    w = .fixed(&text);
    for (extensions[0..hashed_count], 0..) |v, i| w.print("{s}{x:0>4}", .{ if (i == 0) "" else ",", v }) catch unreachable;
    var first_signature = true;
    for (hello.signature_algorithms.slice()) |v| {
        if (isGrease(v)) continue;
        w.print("{s}{x:0>4}", .{ if (first_signature) "_" else ",", v }) catch unreachable;
        first_signature = false;
    }
    var extension_hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(w.buffered(), &extension_hash, .{});
    const hex = std.fmt.bytesToHex(cipher_hash[0..6].*, .lower);
    const hex2 = std.fmt.bytesToHex(extension_hash[0..6].*, .lower);
    return std.fmt.bufPrint(out, "t{s}{c}{d:0>2}{d:0>2}{c}{c}_{s}_{s}", .{
        version,
        @as(u8, if (hello.server_name.len > 0) 'd' else 'i'),
        @min(cipher_count, 99),
        @min(extension_count, 99),
        alpn[0],
        alpn[1],
        &hex,
        &hex2,
    }) catch unreachable;
}

test "JA4 of Chrome 157's recorded ClientHello is the one ja4.py computed" {
    // chrome1.jsonl's first connection (lane net2, fingerprint-248), its
    // fields as recorded: JA4 t13d1517h2_8daaf6152771_cb7bf5808d99.
    var hello: Hello = .{ .legacy_version = 0x0303 };
    for ([_]u16{ 0xcaca, 0x1301, 0x1302, 0x1303, 0xc02b, 0xc02f, 0xc02c, 0xc030, 0xcca9, 0xcca8, 0xc013, 0xc014, 0x009c, 0x009d, 0x002f, 0x0035 }) |v| hello.ciphers.append(v);
    for ([_]u16{ 31354, 10, 65037, 5, 17613, 23, 18, 27, 65281, 51764, 45, 35, 11, 16, 51, 13, 43, 0, 39578 }) |v| hello.extensions.append(v);
    for ([_]u16{ 0x5a5a, 0x0904, 0x0905, 0x0906, 0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601 }) |v| hello.signature_algorithms.append(v);
    for ([_]u16{ 0x7a7a, 0x0304, 0x0303 }) |v| hello.versions.append(v);
    hello.server_name = nameOf("localhost");
    hello.alpn.append(nameOf("h2"));
    var out: [36]u8 = undefined;
    try std.testing.expectEqualStrings("t13d1517h2_8daaf6152771_cb7bf5808d99", ja4(&hello, &out));
}
