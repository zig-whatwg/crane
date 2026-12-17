//! Lane md1 batch 3 (GitHub #465): a loopback HTTP site for the dump
//! tests - each test names its routes (status, type, body, extra headers, or
//! a response that never comes), and the site counts each route's requests
//! and keeps the Accept header its last request sent. Each request is
//! answered on a thread of its own with `Connection: close`
//! (tests/browser/site.zig's shape).
const std = @import("std");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const Route = struct {
    path: []const u8,
    status: u16 = 200,
    content_type: []const u8 = "text/html; charset=utf-8",
    body: []const u8 = "",
    /// Extra response headers, each `.{ name, value }`, in order.
    headers: []const [2][]const u8 = &.{},
    /// Content negotiation: a request whose Accept header names
    /// text/markdown is answered with this body as text/markdown instead.
    markdown_body: ?[]const u8 = null,
    /// The response never comes: the connection is held open, unanswered,
    /// until the site stops - a subresource that delays its document's load
    /// event for as long as a test runs.
    hang: bool = false,
};

pub const max_routes = 16;

pub const Site = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    routes: []const Route,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// Requests per route (by index in `routes`), and for paths no route names.
    counts: [max_routes]std.atomic.Value(u32) = @splat(.init(0)),
    unrouted: std.atomic.Value(u32) = .init(0),
    /// The Accept header of each route's latest request, OWNED (under `lock`).
    accepts: [max_routes]?[]u8 = @splat(null),
    lock: std.Io.Mutex = .init,

    pub fn start(allocator: std.mem.Allocator, routes: []const Route) !*Site {
        std.debug.assert(routes.len <= max_routes);
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}), .routes = routes };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    /// Stop accepting, join, close, then wait out the requests being
    /// answered - a held one ends as the site stops.
    pub fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        for (self.accepts) |accept| if (accept) |a| self.allocator.free(a);
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, OWNED by `allocator`.
    pub fn url(self: *const Site, allocator: std.mem.Allocator, path: []const u8) ![]u8 {
        return std.fmt.allocPrint(allocator, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    /// How many requests the route for `path` has had.
    pub fn count(self: *Site, path: []const u8) u32 {
        const index = self.routeIndex(path) orelse return self.unrouted.load(.acquire);
        return self.counts[index].load(.acquire);
    }

    /// The Accept header of the latest request for `path`, OWNED by
    /// `allocator`; null when none came or it sent none.
    pub fn lastAccept(self: *Site, allocator: std.mem.Allocator, path: []const u8) !?[]u8 {
        const index = self.routeIndex(path) orelse return null;
        std.Io.Threaded.mutexLockUncancelable(&self.lock);
        defer std.Io.Threaded.mutexUnlock(&self.lock);
        const accept = self.accepts[index] orelse return null;
        return try allocator.dupe(u8, accept);
    }

    fn routeIndex(self: *const Site, path: []const u8) ?usize {
        for (self.routes, 0..) |route, i| if (std.mem.eql(u8, route.path, path)) return i;
        return null;
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Site, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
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

        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        const index = self.routeIndex(path) orelse {
            _ = self.unrouted.fetchAdd(1, .acq_rel);
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
            return out.flush();
        };
        {
            std.Io.Threaded.mutexLockUncancelable(&self.lock);
            defer std.Io.Threaded.mutexUnlock(&self.lock);
            if (self.accepts[index]) |old| self.allocator.free(old);
            self.accepts[index] = if (headerValue(head, "accept")) |value| try self.allocator.dupe(u8, value) else null;
        }
        _ = self.counts[index].fetchAdd(1, .acq_rel);
        var route = self.routes[index];
        if (route.markdown_body) |markdown| if (headerValue(head, "accept")) |accept| if (std.mem.indexOf(u8, accept, "text/markdown") != null) {
            route.content_type = "text/markdown; charset=utf-8";
            route.body = markdown;
        };
        if (route.hang) {
            while (!self.listener.isStopping()) std.Io.sleep(std.testing.io, .fromMilliseconds(20), .awake) catch {};
            return;
        }
        try out.print("HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n", .{ route.status, reason(route.status), route.content_type, route.body.len });
        for (route.headers) |header| try out.print("{s}: {s}\r\n", .{ header[0], header[1] });
        try out.writeAll("\r\n");
        try out.writeAll(route.body);
        try out.flush();
    }

    fn headerValue(head: []const u8, name: []const u8) ?[]const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) continue;
            return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return null;
    }

    fn reason(status: u16) []const u8 {
        return switch (status) {
            200 => "OK",
            404 => "Not Found",
            500 => "Internal Server Error",
            else => "Status",
        };
    }
};
