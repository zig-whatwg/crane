//! A loopback HTTP server for the crash-report tests (lane cli3): it keeps
//! every request it is sent and answers each as its `Mode` says. One
//! request per connection (the host's requests do not reuse connections).
//! Plain sockets: a test's own server, never the platform's.

const std = @import("std");
const platform = @import("platform");
const give_up = @import("give_up");
const c = std.c;

pub const Mode = enum(u8) {
    /// 200 with an empty JSON body, as Sentry answers an envelope.
    ok,
    /// 500.
    server_error,
    /// Closes the connection without an answer.
    close,
    /// Keeps the connection open and never answers (until `deinit`).
    stall,
    /// Answers 200, but only once the test calls `release` - or, with a
    /// `hold_ms`, after that many 10 ms sleeps (a pace: a loaded host only
    /// holds longer; no clock is read).
    hold,
};

/// The most requests one server keeps.
pub const max_requests = 64;

pub const Request = struct {
    head: []u8,
    body: []u8,
};

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: c.fd_t,
    port: u16,
    mode: std.atomic.Value(u8),
    /// For `.hold`; set before the server's thread starts. 0: until
    /// `release`.
    hold_ms: u64 = 0,
    stop: std.atomic.Value(bool) = .init(false),
    /// `.hold`'s answers go (`release`).
    released: std.atomic.Value(bool) = .init(false),
    /// Requests fully read so far.
    received: std.atomic.Value(u32) = .init(0),
    /// Answers sent so far.
    answered: std.atomic.Value(u32) = .init(0),
    /// Answers whose every byte was written.
    answered_whole: std.atomic.Value(u32) = .init(0),
    thread: ?platform.Thread = null,
    /// Written by the server's thread only, into capacity reserved before it
    /// starts (so its buffer never moves); read once `received` counts a
    /// request (the count is published after the write).
    requests: std.ArrayList(Request) = .empty,
    stalled: std.ArrayList(c.fd_t) = .empty,

    pub const Options = struct {
        mode: Mode,
        hold_ms: u64 = 0,
    };

    pub fn start(allocator: std.mem.Allocator, options: Options) !*Server {
        const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
        if (fd < 0) return error.SocketFailed;
        errdefer _ = c.close(fd);
        var address: c.sockaddr.in = .{ .port = 0, .addr = std.mem.nativeToBig(u32, 0x7f000001) };
        if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return error.BindFailed;
        if (c.listen(fd, 16) != 0) return error.ListenFailed;
        var bound: c.sockaddr.in = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = fd, .port = std.mem.bigToNative(u16, bound.port), .mode = .init(@backingInt(options.mode)), .hold_ms = options.hold_ms };
        try self.requests.ensureTotalCapacity(allocator, max_requests);
        errdefer self.requests.deinit(allocator);
        self.thread = try platform.spawnThread(.{ .name = .from("capture-server") }, run, self);
        return self;
    }

    pub fn setMode(self: *Server, mode: Mode) void {
        self.mode.store(@backingInt(mode), .release);
    }

    /// A DSN that sends to this server.
    pub fn dsn(self: *const Server, allocator: std.mem.Allocator) ![]u8 {
        return std.fmt.allocPrint(allocator, "http://testkey@127.0.0.1:{d}/7", .{self.port});
    }

    pub fn url(self: *const Server, allocator: std.mem.Allocator) ![]u8 {
        return std.fmt.allocPrint(allocator, "http://127.0.0.1:{d}/api/7/envelope/", .{self.port});
    }

    /// `.hold` answers what it holds, and every later request at once.
    pub fn release(self: *Server) void {
        self.released.store(true, .release);
    }

    /// Wait until `count` requests were read, or the give-up limit
    /// (give_up.default_ms) passed.
    pub fn waitReceived(self: *Server, count: u32) bool {
        const deadline = give_up.Deadline.default();
        while (self.received.load(.acquire) < count) {
            if (deadline.expired()) return false;
            platform.sleepThread(10 * std.time.ns_per_ms);
        }
        return true;
    }

    /// The `i`th request, once `received` counts it.
    pub fn request(self: *Server, i: usize) Request {
        std.debug.assert(i < self.received.load(.acquire));
        return self.requests.items.ptr[i];
    }

    pub fn deinit(self: *Server) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        for (self.stalled.items) |fd| _ = c.close(fd);
        self.stalled.deinit(self.allocator);
        for (self.requests.items) |r| {
            self.allocator.free(r.head);
            self.allocator.free(r.body);
        }
        self.requests.deinit(self.allocator);
        _ = c.close(self.listener);
        self.allocator.destroy(self);
    }

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            if (!readable(self.listener, 50)) continue;
            const conn = c.accept(self.listener, null, null);
            if (conn < 0) continue;
            self.serve(conn) catch {};
        }
    }

    fn serve(self: *Server, conn: c.fd_t) !void {
        var keep_open = false;
        defer if (!keep_open) {
            _ = c.close(conn);
        };
        var buffer: std.ArrayList(u8) = .empty;
        defer buffer.deinit(self.allocator);
        var chunk: [4096]u8 = undefined;
        // The head.
        const head_end = while (true) {
            if (std.mem.indexOf(u8, buffer.items, "\r\n\r\n")) |i| break i + 4;
            if (!readable(conn, 5000)) return error.Slow;
            const n = c.read(conn, &chunk, chunk.len);
            if (n <= 0) return error.Closed;
            try buffer.appendSlice(self.allocator, chunk[0..@intCast(n)]);
        };
        const head = buffer.items[0..head_end];
        if (std.ascii.findIgnoreCase(head, "expect: 100-continue") != null) {
            _ = writeAll(conn, "HTTP/1.1 100 Continue\r\n\r\n");
        }
        const length = contentLength(head) orelse 0;
        while (buffer.items.len < head_end + length) {
            if (!readable(conn, 5000)) return error.Slow;
            const n = c.read(conn, &chunk, chunk.len);
            if (n <= 0) return error.Closed;
            try buffer.appendSlice(self.allocator, chunk[0..@intCast(n)]);
        }
        const kept: Request = .{
            .head = try self.allocator.dupe(u8, buffer.items[0..head_end]),
            .body = try self.allocator.dupe(u8, buffer.items[head_end .. head_end + length]),
        };
        if (self.requests.items.len == max_requests) return error.TooManyRequests;
        self.requests.appendAssumeCapacity(kept);
        _ = self.received.fetchAdd(1, .release);
        switch (@as(Mode, @fromBackingInt(@intCast(self.mode.load(.acquire))))) {
            .ok => self.answer(conn, "200 OK"),
            .server_error => self.answer(conn, "500 Internal Server Error"),
            .close => {},
            .stall => {
                keep_open = true;
                try self.stalled.append(self.allocator, conn);
            },
            .hold => {
                // Until released (or the server stops) - or, with a
                // `hold_ms`, that many 10 ms sleeps: a pace, so a loaded host
                // (a pool Mac's utility QoS stretches sleeps) only holds longer.
                var sleeps: u64 = 0;
                while (!self.released.load(.acquire) and !self.stop.load(.acquire)) : (sleeps += 1) {
                    if (self.hold_ms != 0 and sleeps * 10 >= self.hold_ms) break;
                    platform.sleepThread(10 * std.time.ns_per_ms);
                }
                self.answer(conn, "200 OK");
            },
        }
    }

    fn answer(self: *Server, conn: c.fd_t, status: []const u8) void {
        var head: [256]u8 = undefined;
        const text = std.fmt.bufPrint(&head, "HTTP/1.1 {s}\r\nContent-Type: application/json\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{{}}", .{status}) catch return;
        if (writeAll(conn, text)) _ = self.answered_whole.fetchAdd(1, .release);
        _ = self.answered.fetchAdd(1, .release);
    }
};

fn contentLength(head: []const u8) ?usize {
    var lines = std.mem.splitSequence(u8, head, "\r\n");
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), "content-length")) continue;
        return std.fmt.parseUnsigned(usize, std.mem.trim(u8, line[colon + 1 ..], " "), 10) catch null;
    }
    return null;
}

fn readable(fd: c.fd_t, timeout_ms: c_int) bool {
    var fds = [_]c.pollfd{.{ .fd = fd, .events = c.POLL.IN, .revents = 0 }};
    return c.poll(&fds, 1, timeout_ms) > 0;
}

/// Whether every byte was written.
fn writeAll(fd: c.fd_t, bytes: []const u8) bool {
    var rest = bytes;
    while (rest.len > 0) {
        const n = c.write(fd, rest.ptr, rest.len);
        if (n <= 0) return false;
        rest = rest[@intCast(n)..];
    }
    return true;
}

/// A loopback port nothing listens on: bound, then closed.
pub fn closedPort() !u16 {
    const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
    if (fd < 0) return error.SocketFailed;
    defer _ = c.close(fd);
    var address: c.sockaddr.in = .{ .port = 0, .addr = std.mem.nativeToBig(u32, 0x7f000001) };
    if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return error.BindFailed;
    var bound: c.sockaddr.in = undefined;
    var length: c.socklen_t = @sizeOf(c.sockaddr.in);
    if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
    return std.mem.bigToNative(u16, bound.port);
}
