//! A keep-alive loopback HTTP/1.1 server for lane opq1's Browser tests
//! (GitHub #627): it numbers each connection it accepts and answers every
//! request on it until the client closes it, so a page can ask which
//! connection its request went out on. A Browser reaches it through its
//! manual proxy (as tests/html/inst2_tabs_fixture.zig's server), so the
//! pages keep their own host (http://opq1.test).
//!
//! Routes:
//! - `/opaque.html`: a page served with `Content-Security-Policy: sandbox
//!   allow-scripts`, whose origin is therefore opaque (CSP 4.3.2 "sandbox";
//!   HTML "determining the origin" step 1) - a top-level page whose top-level
//!   origin is opaque when a popup shows it;
//! - `/conn`: the number of the connection the request came on (CORS `*`,
//!   never stored);
//! - `/cached`: how many times the server has answered it, fresh for ten
//!   minutes (CORS `*`): an answer that repeats an earlier number came from
//!   an HTTP cache.
//!
//! The counts are the server's own account of what reached it, never a
//! clock.
const std = @import("std");
const clock = @import("clock");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const host = "http://opq1.test";

pub const Server = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    /// Connection threads still running.
    live: std.atomic.Value(u32) = .init(0),
    /// The last connection's number (the first is 1).
    connections: std.atomic.Value(u32) = .init(0),
    /// How many times `/cached` was answered.
    cached: std.atomic.Value(u32) = .init(0),

    pub fn start(allocator: std.mem.Allocator) !*Server {
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
        return self;
    }

    /// After the Browser closed its connections (its end): stop accepting,
    /// then wait, bounded, for the connection threads.
    pub fn stop(self: *Server) void {
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 10_000) : (waited += 1) clock.sleep(std.time.ns_per_ms);
        self.allocator.destroy(self);
    }

    /// "http://127.0.0.1:<port>", the Browser's proxy, written into `buffer`.
    pub fn proxyUrl(self: *const Server, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}", .{self.listener.port()});
    }

    fn acceptLoop(self: *Server) void {
        while (self.listener.accept()) |stream| {
            const number = self.connections.fetchAdd(1, .acq_rel) + 1;
            _ = self.live.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, serve, .{ self, stream, number }) catch {
                _ = self.live.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    /// Answer each request on the connection, in order, until the client
    /// closes it.
    fn serve(self: *Server, stream: std.Io.net.Stream, number: u32) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [8192]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (true) {
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            var path_buf: [256]u8 = undefined;
            const path = pathOf(&path_buf, reader.interface.buffered()[0..end]);
            reader.interface.toss(end);
            self.answer(&writer.interface, path, number) catch return;
        }
    }

    fn answer(self: *Server, writer: *std.Io.Writer, path: []const u8, number: u32) !void {
        var body_buf: [32]u8 = undefined;
        if (std.mem.eql(u8, path, "/opaque.html")) {
            return reply(writer, "text/html", "no-store", "Content-Security-Policy: sandbox allow-scripts\r\n", "<!doctype html><title>opaque</title><p>opaque");
        }
        if (std.mem.eql(u8, path, "/conn")) {
            return reply(writer, "text/plain", "no-store", "Access-Control-Allow-Origin: *\r\n", try std.fmt.bufPrint(&body_buf, "{d}", .{number}));
        }
        if (std.mem.eql(u8, path, "/cached")) {
            const served = self.cached.fetchAdd(1, .acq_rel) + 1;
            return reply(writer, "text/plain", "max-age=600", "Access-Control-Allow-Origin: *\r\n", try std.fmt.bufPrint(&body_buf, "{d}", .{served}));
        }
        return reply(writer, "text/plain", "no-store", "", "not found");
    }

    fn reply(writer: *std.Io.Writer, content_type: []const u8, cache_control: []const u8, headers: []const u8, body: []const u8) !void {
        var head_buf: [512]u8 = undefined;
        const head = try std.fmt.bufPrint(&head_buf, "HTTP/1.1 200 OK\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: {s}\r\n{s}\r\n", .{ content_type, body.len, cache_control, headers });
        try writer.writeAll(head);
        try writer.writeAll(body);
        try writer.flush();
    }

    /// The request target's path, without its query: a proxy's request
    /// names the absolute URL.
    fn pathOf(buffer: *[256]u8, head: []const u8) []const u8 {
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return "";
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return "";
        var target = parts.next() orelse return "";
        if (std.mem.indexOf(u8, target, "://")) |scheme_end| {
            const after = target[scheme_end + 3 ..];
            target = if (std.mem.indexOfScalar(u8, after, '/')) |slash| after[slash..] else "/";
        }
        const path = target[0 .. std.mem.indexOfScalar(u8, target, '?') orelse target.len];
        const len = @min(path.len, buffer.len);
        @memcpy(buffer[0..len], path[0..len]);
        return buffer[0..len];
    }
};
