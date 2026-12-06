//! The site mcp_navigation_timeout_test.zig navigates to (GH #120): pages
//! whose load never completes, one that also logs to the console at every
//! timer turn, one whose script never returns, and a plain one - the shape of
//! closetab_site.zig, on tests/support/loopback_listener.zig.
//!
//! - `/ok.html`: a plain page.
//! - `/held.html?<name>`: a page whose image `/hang?<name>` is never
//!   answered, so its load event never fires.
//! - `/stream.html?<name>`: the same, logging to the console every 1 ms - an
//!   event stream, as a busy page's network and console traffic is.
//! - `/loop.html`: a script that never returns.
//! - `/hang?<name>`: no answer at all - the connection stays open, the
//!   request in flight, until the site stops (a main resource held this way
//!   never commits).

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const ok_html = "<!doctype html><title>ok</title><p>ok";
pub const loop_html = "<!doctype html><title>loop</title><p>loop<script>while (true) {}</script>";

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// The site is stopping: every held answer ends.
    stopping: std.atomic.Value(bool) = .init(false),

    pub fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    pub fn stop(self: *Site) void {
        self.stopping.store(true, .release);
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, in `arena`.
    pub fn url(self: *const Site, arena: Allocator, path: []const u8) ![]const u8 {
        return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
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

    /// Hold until the site stops.
    fn hold(self: *Site) void {
        while (!self.stopping.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const query_at = std.mem.indexOfScalar(u8, target, '?');
        const path = if (query_at) |q| target[0..q] else target;
        const name = if (query_at) |q| target[q + 1 ..] else "";
        if (std.mem.eql(u8, path, "/hang")) return self.hold();
        var body_buffer: [512]u8 = undefined;
        const body: ?[]const u8 = if (std.mem.eql(u8, path, "/ok.html"))
            ok_html
        else if (std.mem.eql(u8, path, "/loop.html"))
            loop_html
        else if (std.mem.eql(u8, path, "/held.html"))
            try std.fmt.bufPrint(&body_buffer, "<!doctype html><title>held</title><p>held<img src=\"/hang?{s}\">", .{name})
        else if (std.mem.eql(u8, path, "/stream.html"))
            try std.fmt.bufPrint(&body_buffer, "<!doctype html><title>stream</title><p>stream<img src=\"/hang?{s}\"><script>let n = 0; setInterval(() => console.log('tick', ++n), 1);</script>", .{name})
        else
            null;
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (body) |b| {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{b.len});
            try out.writeAll(b);
        } else {
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nnot found");
        }
        try out.flush();
    }
};
