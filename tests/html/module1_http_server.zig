//! A loopback HTTP server for the module1 tests. A Browser's manual proxy
//! points at it, so the requested host stays the page's own
//! (http://module1.test/...) and no real network is involved.
//!
//! Each route answers one path with a fixed status, Content-Type and body,
//! and counts the requests it got - which is how a test tells a module map
//! hit (no request) from a refetch. A route can fail its first N requests
//! with a 404 (a failure the module map must not keep), or echo the request's
//! Accept header as its body.
const std = @import("std");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const Route = struct {
    path: []const u8,
    content_type: []const u8 = "text/javascript",
    body: []const u8 = "",
    /// The first `fail_first` requests answer 404.
    fail_first: u32 = 0,
    /// The body is the request's Accept header value.
    echo_accept: bool = false,
    /// The body is a JavaScript module whose default export is the
    /// request's Referer header value ("" with none).
    echo_referrer: bool = false,
    /// Milliseconds to wait before answering, so that requests overlap.
    delay_ms: u32 = 0,
    /// Count each request when it arrives, then answer it only once the
    /// test calls `Server.release` for the route - or `Server.stop`, which
    /// answers every held request, so that a test that never releases
    /// cannot keep a connection or the process waiting. For a test that
    /// needs a request to be at the server with its answer still to come,
    /// without betting on how long a `delay_ms` lasts on a loaded host.
    held: bool = false,
    /// The status it answers with (after `fail_first`'s 404s). A 204 or 205
    /// has no body and no Content-Length: a navigation to it makes no
    /// document, and the navigable keeps the one it has.
    status: u16 = 200,
};

pub const max_routes = 32;

pub const Server = struct {
    allocator: std.mem.Allocator,
    /// Stopped without a race (tests/support/loopback_listener.zig): an
    /// accept() can never run on a closed listener.
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    /// Connections being answered: stop() waits for them, since each reads
    /// the routes and counters.
    active: std.atomic.Value(u32) = .init(0),
    routes: []const Route,
    counts: [max_routes]std.atomic.Value(u32) = @splat(.init(0)),
    /// Per route: the requests it has answered, and whether a held route
    /// was released.
    answers: [max_routes]std.atomic.Value(u32) = @splat(.init(0)),
    released: [max_routes]std.atomic.Value(bool) = @splat(.init(false)),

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
    /// (LoopbackListener; closing the listener under accept() panicked on
    /// EBADF, FLAKY in lane tstate1's gates). Held requests are answered as
    /// it stops, and their connections are waited for.
    pub fn stop(self: *Server) void {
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

    /// How many requests the route for `path` has answered.
    pub fn count(self: *const Server, path: []const u8) u32 {
        for (self.routes, 0..) |route, i| {
            if (std.mem.eql(u8, route.path, path)) return self.counts[i].load(.acquire);
        }
        return 0;
    }

    /// How many requests the route for `path` has answered (written its
    /// response to, whether the client was still there or not).
    pub fn answered(self: *const Server, path: []const u8) u32 {
        for (self.routes, 0..) |route, i| {
            if (std.mem.eql(u8, route.path, path)) return self.answers[i].load(.acquire);
        }
        return 0;
    }

    /// A held route answers the requests it holds, and every later one at
    /// once.
    pub fn release(self: *Server, path: []const u8) void {
        for (self.routes, 0..) |route, i| {
            if (std.mem.eql(u8, route.path, path)) self.released[i].store(true, .release);
        }
    }

    fn serve(self: *Server) void {
        // Null once stop() began.
        while (self.listener.accept()) |stream| {
            // One thread per connection: a delayed answer must not hold the
            // requests behind it.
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
        // The request line and headers.
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            try reader.interface.fillMore();
        }
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        // Through a proxy the target is absolute: keep its path and query.
        const path = if (std.mem.indexOf(u8, target, "://")) |scheme_end| blk: {
            const after = target[scheme_end + 3 ..];
            const slash = std.mem.indexOfScalar(u8, after, '/') orelse break :blk "/";
            break :blk after[slash..];
        } else target;

        var output: [0]u8 = .{};
        var writer = stream.writer(std.testing.io, &output);
        for (self.routes, 0..) |route, i| {
            if (!std.mem.eql(u8, route.path, path)) continue;
            const n = self.counts[i].fetchAdd(1, .acq_rel);
            defer _ = self.answers[i].fetchAdd(1, .acq_rel);
            if (route.delay_ms > 0) std.Io.sleep(std.testing.io, .fromMilliseconds(route.delay_ms), .awake) catch {};
            if (route.held) {
                while (!self.released[i].load(.acquire) and !self.listener.isStopping()) {
                    std.Io.sleep(std.testing.io, .fromMilliseconds(1), .awake) catch {};
                }
            }
            if (n < route.fail_first) return reply(&writer.interface, 404, "text/plain", "not yet");
            if (route.echo_referrer) {
                var module_buf: [1024]u8 = undefined;
                const module = std.fmt.bufPrint(&module_buf, "export default \"{s}\";", .{header(head, "referer") orelse ""}) catch return;
                return reply(&writer.interface, 200, route.content_type, module);
            }
            const body = if (route.echo_accept) header(head, "accept") orelse "" else route.body;
            return reply(&writer.interface, route.status, route.content_type, body);
        }
        try reply(&writer.interface, 404, "text/plain", "no such route");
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

    fn reply(writer: *std.Io.Writer, status: u16, content_type: []const u8, body: []const u8) !void {
        const reason = switch (status) {
            200 => "OK",
            204 => "No Content",
            205 => "Reset Content",
            404 => "Not Found",
            else => "Status",
        };
        // RFC 9110 15.3.5: a 204 has no content, and no Content-Length.
        if (status == 204 or status == 205) {
            try writer.print("HTTP/1.1 {d} {s}\r\nAccess-Control-Allow-Origin: *\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{ status, reason });
            try writer.flush();
            return;
        }
        try writer.print("HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nAccess-Control-Allow-Origin: *\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{
            status,
            reason,
            content_type,
            body.len,
        });
        try writer.writeAll(body);
        try writer.flush();
    }
};
