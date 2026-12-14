//! A loopback HTTP site for lane crash420's tests (GH #420): /<name>.html is
//! a page titled <name>, and each request's User-Agent, X-Probe and Cookie
//! headers are kept, the last one readable (`last`). One request per
//! connection, each answered on a thread of its own, over
//! tests/support/loopback_listener.zig - cdpt2_site.zig's shape.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const Seen = struct {
    path: [64]u8 = undefined,
    path_len: usize = 0,
    user_agent: [128]u8 = undefined,
    user_agent_len: usize = 0,
    probe: [64]u8 = undefined,
    probe_len: usize = 0,
    cookie: [128]u8 = undefined,
    cookie_len: usize = 0,

    pub fn pathOf(self: *const Seen) []const u8 {
        return self.path[0..self.path_len];
    }
    pub fn userAgent(self: *const Seen) []const u8 {
        return self.user_agent[0..self.user_agent_len];
    }
    pub fn probeHeader(self: *const Seen) []const u8 {
        return self.probe[0..self.probe_len];
    }
    pub fn cookieHeader(self: *const Seen) []const u8 {
        return self.cookie[0..self.cookie_len];
    }
};

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    lock: std.Io.Mutex = .init,
    /// The last request for a page (/<name>.html).
    seen: Seen = .{},

    pub fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    pub fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port>/<name>.html`, into `buffer`.
    pub fn url(self: *const Site, buffer: []u8, name: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}/{s}.html", .{ self.listener.port(), name });
    }

    /// The last page request's headers.
    pub fn last(self: *Site) Seen {
        std.Io.Threaded.mutexLockUncancelable(&self.lock);
        defer std.Io.Threaded.mutexUnlock(&self.lock);
        return self.seen;
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ stream, self }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(stream: std.Io.net.Stream, self: *Site) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn headerValue(head: []const u8, name: []const u8) []const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return "";
    }

    fn keep(into: []u8, len: *usize, value: []const u8) void {
        const n = @min(value.len, into.len);
        @memcpy(into[0..n], value[0..n]);
        len.* = n;
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const buffered = reader.interface.buffered();
        const head = buffered[0 .. std.mem.indexOf(u8, buffered, "\r\n\r\n").? + 4];
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        var body_buffer: [512]u8 = undefined;
        var status: []const u8 = "404 Not Found";
        var body: []const u8 = "not found";
        if (std.mem.endsWith(u8, path, ".html") and path.len > 6) {
            const name = path[1 .. path.len - 5];
            status = "200 OK";
            body = try std.fmt.bufPrint(&body_buffer, "<!doctype html><title>{s}</title><p>{s}<script>console.log('{s} ran')</script>", .{ name, name, name });
            std.Io.Threaded.mutexLockUncancelable(&self.lock);
            defer std.Io.Threaded.mutexUnlock(&self.lock);
            var seen: Seen = .{};
            keep(&seen.path, &seen.path_len, path);
            keep(&seen.user_agent, &seen.user_agent_len, headerValue(head, "user-agent"));
            keep(&seen.probe, &seen.probe_len, headerValue(head, "x-probe"));
            keep(&seen.cookie, &seen.cookie_len, headerValue(head, "cookie"));
            self.seen = seen;
        }
        var output: [2048]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        try out.print("HTTP/1.1 {s}\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{ status, body.len });
        try out.writeAll(body);
        try out.flush();
    }
};
