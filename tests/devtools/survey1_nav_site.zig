//! The site survey1_mcp_network_navigation_test.zig navigates (GH #306 item
//! 8): a page that keeps starting requests after its load, and a page whose
//! response comes late - so the first page is still the active document, and
//! still starting requests, while the navigation to the second waits for its
//! response. The shape of mcp_timeout_site.zig, on
//! tests/support/loopback_listener.zig.
//!
//! - `/a.html`: from its load event on, an image `/hang?a<n>` every 20 ms.
//! - `/b.html`: answered once `/a.html` has asked for `b_after_hangs` more
//!   images after its request came - counted, never timed - a plain page.
//! - `/hang?<name>`: no answer - the connection stays open, the request in
//!   flight, until the client closes it or the site stops.
//! - `/favicon.ico`: 204, the default icon a page asks for after its load.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const a_html = "<!doctype html><title>a</title><p>a<script>onload = () => { let n = 0; setInterval(() => { const i = new Image(); i.src = '/hang?a' + (++n); document.body.append(i); }, 20); };</script>";
pub const b_html = "<!doctype html><title>b</title><p>b";

/// How many of `/a.html`'s images `/b.html` waits for after its request
/// came: the old document, still the active one, starts them while the
/// navigation waits.
pub const b_after_hangs = 5;

pub const Options = struct {
    /// The navigation's request reaches the site only after one more of
    /// `/a.html`'s images has: what a loaded host does when the old
    /// document's timer runs before the navigation's request is sent (GH
    /// #507). `/b.html`'s answer then waits as it always does.
    late_navigation: bool = false,
};

pub const Site = struct {
    allocator: Allocator,
    options: Options = .{},
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// The site is stopping: every held answer ends.
    stopping: std.atomic.Value(bool) = .init(false),
    /// The `/hang` requests that came so far.
    hangs: std.atomic.Value(u32) = .init(0),

    pub fn start(allocator: Allocator, options: Options) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .options = options, .listener = try LoopbackListener.open(.{}) };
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

    /// Hold until `/hang` has come `count` times, or the site stops. Each
    /// look is 5 ms apart: a pace, never a bound.
    fn holdUntilHangs(self: *Site, count: u32) void {
        while (self.hangs.load(.acquire) < count and !self.stopping.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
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
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        if (std.mem.eql(u8, path, "/hang")) {
            _ = self.hangs.fetchAdd(1, .acq_rel);
            return self.hold();
        }
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (std.mem.eql(u8, path, "/favicon.ico")) {
            try out.writeAll("HTTP/1.1 204 No Content\r\nContent-Type: image/x-icon\r\nContent-Length: 0\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
            return out.flush();
        }
        const body: ?[]const u8 = if (std.mem.eql(u8, path, "/a.html"))
            a_html
        else if (std.mem.eql(u8, path, "/b.html")) blk: {
            if (self.options.late_navigation) self.holdUntilHangs(self.hangs.load(.acquire) + 1);
            self.holdUntilHangs(self.hangs.load(.acquire) + b_after_hangs);
            break :blk b_html;
        } else null;
        if (body) |b| {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{b.len});
            try out.writeAll(b);
        } else {
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nnot found");
        }
        try out.flush();
    }
};
