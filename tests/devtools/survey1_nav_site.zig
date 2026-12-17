//! The site survey1_mcp_network_navigation_test.zig navigates (GH #306 item
//! 8): a page that keeps starting requests after its load, and a page whose
//! response comes late - so the first page is still the active document, and
//! still starting requests, while the navigation to the second waits for its
//! response. The shape of mcp_timeout_site.zig, on
//! tests/support/loopback_listener.zig.
//!
//! - `/a.html`: from its load event on, an image every 20 ms from the site's
//!   second origin (`images`): `/hang?a<n>`, and `/hang?w<n>` once its
//!   beforeunload has fired - the navigation has begun (HTML navigate step
//!   25.1 fires it before the navigation's fetch), so a `w` request is one
//!   the old document started while the navigation waited.
//! - `/b.html`: answered once `b_after_hangs` `w` requests have come -
//!   counted, never timed - a plain page.
//! - `/hang?<name>`: no answer - the connection stays open, the request in
//!   flight, until the client closes it or the site stops.
//! - `/favicon.ico`: 204, the default icon a page asks for after its load.
//!
//! WHY TWO ORIGINS (GH #507): a held `/hang` keeps one of its origin's six
//! HTTP/1.1 connection slots (network_context.max_connections_per_host). On
//! one origin the pages' requests and the images shared the six, and B's
//! request waited for one like any other, as Chromium's does (its six per
//! socket group; navigation_url_loader_impl.cc never sets
//! LOAD_IGNORE_LIMITS): Crane aborts the old document's fetches when the
//! navigation starts (navigate step 25.3, "abort a document and its
//! descendants"), but the old document's timer goes on, and every image it
//! started before B's request reached the site left one slot fewer for the
//! five B waited for - one was enough to hold B forever. Since GH #523 a
//! top-level navigation's request takes one of three spare connections past
//! the six (network_context.urgent_spare_connections_per_host), so B's no
//! longer waits for an image's; the images keep an origin of their own all
//! the same, so that the `w` images have six of their own, more than the
//! five B waits for, however late B's request comes.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// `/a.html`, given the images' origin's port.
const a_html = "<!doctype html><title>a</title><p>a<script>let label = 'a'; addEventListener('beforeunload', () => {{ label = 'w'; }}); onload = () => {{ let n = 0; setInterval(() => {{ const i = new Image(); i.src = 'http://127.0.0.1:{d}/hang?' + label + (++n); document.body.append(i); }}, 20); }};</script>";
pub const b_html = "<!doctype html><title>b</title><p>b";

/// How many `w` images `/b.html` waits for: the old document, still the
/// active one, starts them while the navigation waits. At most six can be
/// in flight at once (their origin's slots), so five always come.
pub const b_after_hangs = 5;

pub const Options = struct {
    /// The navigation's request is taken only after one more of `/a.html`'s
    /// images has come: what a loaded host does when the old document's
    /// timer runs before the navigation's request is sent (GH #507).
    /// `/b.html`'s answer then waits as it always does.
    late_navigation: bool = false,
};

pub const Site = struct {
    allocator: Allocator,
    options: Options = .{},
    /// The pages' origin.
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    /// The images' origin: a held `/hang` keeps one of its connection
    /// slots, never one of the pages'.
    images: LoopbackListener,
    images_thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// The site is stopping: every held answer ends.
    stopping: std.atomic.Value(bool) = .init(false),
    /// The `/hang` requests that came so far, and those of them the old
    /// document started once the navigation had begun (`w`).
    hangs: std.atomic.Value(u32) = .init(0),
    waited: std.atomic.Value(u32) = .init(0),

    pub fn start(allocator: Allocator, options: Options) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .options = options, .listener = try LoopbackListener.open(.{}), .images = undefined };
        errdefer self.listener.close();
        self.images = try LoopbackListener.open(.{});
        errdefer self.images.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{ self, &self.listener });
        errdefer {
            self.listener.stop();
            self.thread.?.join();
        }
        self.images_thread = try std.Thread.spawn(.{}, serve, .{ self, &self.images });
        return self;
    }

    pub fn stop(self: *Site) void {
        self.stopping.store(true, .release);
        self.listener.stop();
        self.images.stop();
        self.thread.?.join();
        self.images_thread.?.join();
        self.listener.close();
        self.images.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, in `arena`.
    pub fn url(self: *const Site, arena: Allocator, path: []const u8) ![]const u8 {
        return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn serve(self: *Site, listener: *LoopbackListener) void {
        while (listener.accept()) |stream| {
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

    /// Hold until `counter` reaches `count`, or the site stops. Each look is
    /// 5 ms apart: a pace, never a bound.
    fn holdUntil(self: *Site, counter: *const std.atomic.Value(u32), count: u32) void {
        while (counter.load(.acquire) < count and !self.stopping.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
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
            if (std.mem.startsWith(u8, target, "/hang?w")) _ = self.waited.fetchAdd(1, .acq_rel);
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
        var a_buf: [a_html.len + 8]u8 = undefined;
        const body: ?[]const u8 = if (std.mem.eql(u8, path, "/a.html"))
            try std.fmt.bufPrint(&a_buf, a_html, .{self.images.port()})
        else if (std.mem.eql(u8, path, "/b.html")) blk: {
            if (self.options.late_navigation) self.holdUntil(&self.hangs, self.hangs.load(.acquire) + 1);
            self.holdUntil(&self.waited, b_after_hangs);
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
