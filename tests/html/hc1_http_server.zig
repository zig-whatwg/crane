//! A loopback HTTP server for the httpcache1 Browser tests. A Browser's
//! manual proxy points at it, so the requested host stays the page's own
//! (http://hc1.test/...) and no real network is involved.
//!
//! Each route answers one path with a fixed body, `Cache-Control` and
//! `ETag`, answers 304 to a matching If-None-Match, and counts the requests
//! it got - which is how a test tells an HTTP cache hit (no request) from a
//! refetch. (module1_http_server.zig's answers say `no-store`.)
const std = @import("std");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const Route = struct {
    path: []const u8,
    body: []const u8 = "",
    content_type: []const u8 = "text/plain",
    /// Empty: no Cache-Control line at all (a response with no freshness).
    cache_control: []const u8 = "max-age=600",
    etag: ?[]const u8 = null,
    /// More header lines, each ending "\r\n" (a Clear-Site-Data, ...).
    headers: []const u8 = "",
    /// Held: the answer waits until the test lets it go (`Server.release`)
    /// - a synchronous request a page's or a worker's thread then waits in,
    /// holding its loop still while the test does something else (lane
    /// conc1 B6a-1).
    hold: bool = false,
    /// Trickled: the headers and the first half of the body go at once, the
    /// rest only once the test lets it go (`Server.release`) - a response
    /// whose body is still arriving while the test starts another request
    /// for the same URL (lane hc1, GitHub #570).
    trickle: bool = false,
};

pub const max_routes = 8;

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    routes: []const Route,
    counts: [max_routes]std.atomic.Value(u32) = @splat(.init(0)),
    not_modified: [max_routes]std.atomic.Value(u32) = @splat(.init(0)),
    /// Set by `release` (and `stop`): held routes answer from then on.
    released: std.atomic.Value(bool) = .init(false),

    pub fn start(allocator: std.mem.Allocator, routes: []const Route) !*Server {
        std.debug.assert(routes.len <= max_routes);
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}), .routes = routes };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    /// Stop the accept thread, then close the listener - in that order
    /// (tests/support/loopback_listener.zig): closing the listener to
    /// unblock accept(), as this did, raced the thread, and an accept()
    /// begun after the close panics on EBADF (lane fixes1).
    pub fn stop(self: *Server) void {
        // A held answer still waiting ends first.
        self.release();
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// "http://127.0.0.1:<port>", the Browser's proxy. Written into `buffer`.
    pub fn proxyUrl(self: *const Server, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}", .{self.listener.port()});
    }

    /// The held routes answer, now and from now on.
    pub fn release(self: *Server) void {
        self.released.store(true, .release);
    }

    /// The held routes hold again: the answers that come from now on wait
    /// for the next `release` (lane hc2: a second round of held requests).
    pub fn rehold(self: *Server) void {
        self.released.store(false, .release);
    }

    /// How many requests the route for `path` has answered.
    pub fn count(self: *const Server, path: []const u8) u32 {
        for (self.routes, 0..) |route, i| {
            if (std.mem.eql(u8, route.path, path)) return self.counts[i].load(.acquire);
        }
        return 0;
    }

    /// How many of them were answered 304.
    pub fn notModified(self: *const Server, path: []const u8) u32 {
        for (self.routes, 0..) |route, i| {
            if (std.mem.eql(u8, route.path, path)) return self.not_modified[i].load(.acquire);
        }
        return 0;
    }

    fn serve(self: *Server) void {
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

    fn answerAndClose(self: *Server, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn answer(self: *Server, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            try reader.interface.fillMore();
        }
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const path = if (std.mem.indexOf(u8, target, "://")) |scheme_end| blk: {
            const after = target[scheme_end + 3 ..];
            const slash = std.mem.indexOfScalar(u8, after, '/') orelse break :blk "/";
            break :blk after[slash..];
        } else target;

        var output: [0]u8 = .{};
        var writer = stream.writer(std.testing.io, &output);
        for (self.routes, 0..) |route, i| {
            if (!std.mem.eql(u8, route.path, path)) continue;
            _ = self.counts[i].fetchAdd(1, .acq_rel);
            if (route.hold) while (!self.released.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(2), .awake) catch {};
            if (route.etag) |etag| if (header(head, "if-none-match")) |inm| if (std.mem.eql(u8, inm, etag)) {
                _ = self.not_modified[i].fetchAdd(1, .acq_rel);
                return reply(&writer.interface, 304, route, "");
            };
            if (route.trickle) {
                const half = route.body.len / 2;
                try replyHead(&writer.interface, 200, route, route.body.len);
                try writer.interface.writeAll(route.body[0..half]);
                try writer.interface.flush();
                while (!self.released.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(2), .awake) catch {};
                try writer.interface.writeAll(route.body[half..]);
                return writer.interface.flush();
            }
            return reply(&writer.interface, 200, route, route.body);
        }
        try writer.interface.writeAll("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
        try writer.interface.flush();
    }

    fn header(head: []const u8, name: []const u8) ?[]const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (!std.ascii.eqlIgnoreCase(line[0..colon], name)) continue;
            return std.mem.trim(u8, line[colon + 1 ..], " \t");
        }
        return null;
    }

    fn reply(writer: *std.Io.Writer, status: u16, route: Route, body: []const u8) !void {
        try replyHead(writer, status, route, body.len);
        try writer.writeAll(body);
        try writer.flush();
    }

    fn replyHead(writer: *std.Io.Writer, status: u16, route: Route, length: usize) !void {
        try writer.print("HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nConnection: close\r\n", .{
            status,
            if (status == 200) "OK" else "Not Modified",
            route.content_type,
            length,
        });
        if (route.cache_control.len != 0) try writer.print("Cache-Control: {s}\r\n", .{route.cache_control});
        if (route.etag) |etag| try writer.print("ETag: {s}\r\n", .{etag});
        try writer.writeAll(route.headers);
        try writer.writeAll("\r\n");
    }
};
