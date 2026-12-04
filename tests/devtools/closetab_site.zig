//! The site closetab_fetch_test.zig closes tabs on (GH #111): a page, a
//! never-answering endpoint, a worker script whose fetch never ends, and a
//! keepalive pair that answers only once the test lets it. The shape of
//! f3_worker_site.zig, on tests/support/loopback_listener.zig. Every request's
//! target is kept (`countOf`).
//!
//! - `/page.html`: the page the tabs show.
//! - `/hang?<name>`: no answer at all - the connection stays open, the request
//!   in flight, until the site stops.
//! - `/worker.js?<name>`: a dedicated worker that fetches `/hang?worker-<name>`
//!   and says `started`.
//! - `/keepalive-start`: held until `release`, then a 302 to
//!   `/keepalive-end`: a request still going on after its tab closed reaches
//!   the second only if it was kept alive.
//! - `/stream`: a body that sends its first chunk and then nothing more.
//! - `/frame.html`: a document still loading - its first part (`frame_html`:
//!   a streaming fetch body read, an SVG <use> and a font load in flight,
//!   each saying on BroadcastChannel 'closetab' what of it ran), then
//!   nothing more.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const page_html = "<!doctype html><title>closetab</title><body><p>page";

pub const worker_js =
    \\fetch('/hang?worker-' + self.name).catch(() => {});
    \\postMessage('started');
;

/// What a page or frame of `/frame.html`'s kind starts: a fetch whose body's
/// first chunk comes and the rest never does, an SVG <use> and a font whose
/// loads never end, and a load handler - each saying on BroadcastChannel
/// 'closetab' that it ran. `<who>` names the sender.
pub fn inFlightScript(comptime who: []const u8) []const u8 {
    return "const bc = new BroadcastChannel('closetab');" ++
        "window.addEventListener('load', () => bc.postMessage('" ++ who ++ " load ran'));" ++
        "fetch('/stream').then(async (r) => { const reader = r.body.getReader(); await reader.read(); bc.postMessage('" ++ who ++ " first chunk');" ++
        " try { await reader.read(); bc.postMessage('" ++ who ++ " body settled ran'); } catch (e) { bc.postMessage('" ++ who ++ " body error ran'); } });" ++
        "new FontFace('f', 'url(/hang?font-" ++ who ++ ")').load().then(() => bc.postMessage('" ++ who ++ " font loaded ran'), () => bc.postMessage('" ++ who ++ " font failed ran'));" ++
        "document.body.insertAdjacentHTML('beforeend', '<svg><use href=\"/hang?use-" ++ who ++ "#x\"></use></svg>');";
}

/// Its first part runs before the rest is there: past the 1024 bytes the
/// encoding prescan may wait for (HTML 13.2.3.2), a comment pads it.
const frame_padding: [1100]u8 = @splat('x');
pub const frame_html = "<!doctype html><title>frame</title><!--" ++ frame_padding ++ "--><body><script>" ++ inFlightScript("frame") ++ "</script><p>still loading";

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// The site is stopping: every held answer ends.
    stopping: std.atomic.Value(bool) = .init(false),
    /// `/keepalive-start` may answer.
    released: std.atomic.Value(bool) = .init(false),
    /// Protects `targets`.
    mutex: std.Io.Mutex = .init,
    /// Each request's target. OWNED.
    targets: std.ArrayList([]u8) = .empty,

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
        for (self.targets.items) |t| self.allocator.free(t);
        self.targets.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, into `buffer`.
    pub fn url(self: *const Site, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    /// `/keepalive-start` answers from now on.
    pub fn release(self: *Site) void {
        self.released.store(true, .release);
    }

    /// How many requests for `target` came.
    pub fn countOf(self: *Site, target: []const u8) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var n: usize = 0;
        for (self.targets.items) |t| {
            if (std.mem.eql(u8, t, target)) n += 1;
        }
        return n;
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

    fn record(self: *Site, target: []const u8) void {
        const owned = self.allocator.dupe(u8, target) catch return;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.targets.append(self.allocator, owned) catch self.allocator.free(owned);
    }

    /// Hold until `flag` is set or the site stops; whether `flag` was set.
    fn holdUntil(self: *Site, flag: ?*std.atomic.Value(bool)) bool {
        while (!self.stopping.load(.acquire)) {
            if (flag) |f| if (f.load(.acquire)) return true;
            std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
        }
        return false;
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
        self.record(target);
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (std.mem.eql(u8, path, "/hang")) {
            _ = self.holdUntil(null);
            return;
        }
        if (std.mem.eql(u8, path, "/stream") or std.mem.eql(u8, path, "/frame.html")) {
            // No length: the body goes on until the connection closes, which
            // it does only when the site stops.
            const first = if (std.mem.eql(u8, path, "/stream")) "first chunk" else frame_html;
            const kind = if (std.mem.eql(u8, path, "/stream")) "text/plain" else "text/html";
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: {s}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{kind});
            try out.writeAll(first);
            try out.flush();
            _ = self.holdUntil(null);
            return;
        }
        if (std.mem.eql(u8, path, "/keepalive-start")) {
            if (!self.holdUntil(&self.released)) return;
            try out.writeAll("HTTP/1.1 302 Found\r\nLocation: /keepalive-end\r\nContent-Length: 0\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
            try out.flush();
            return;
        }
        const Page = struct { status: u16 = 200, reason: []const u8 = "OK", content_type: []const u8, body: []const u8 };
        const page: Page = if (std.mem.eql(u8, path, "/page.html"))
            .{ .content_type = "text/html", .body = page_html }
        else if (std.mem.eql(u8, path, "/worker.js"))
            .{ .content_type = "text/javascript", .body = worker_js }
        else if (std.mem.eql(u8, path, "/keepalive-end"))
            .{ .content_type = "text/plain", .body = "" }
        else
            .{ .status = 404, .reason = "Not Found", .content_type = "text/plain", .body = "not found" };
        try out.print("HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{
            page.status, page.reason, page.content_type, page.body.len,
        });
        try out.writeAll(page.body);
        try out.flush();
    }
};
