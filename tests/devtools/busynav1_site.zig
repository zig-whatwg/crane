//! The site busynav1_busy_page_navigation_test.zig navigates from and to
//! (GH #220): pages that keep their agent's thread busy with work that
//! always returns - tasks posted back to back, fetches back to back, an
//! infinite scroll whose sentinel always intersects (GH #217's reddit.com
//! feed) - and the plain page a navigation goes to. The shape of
//! mcp_timeout_site.zig, on tests/support/loopback_listener.zig: one request
//! per connection (`Connection: close`), each answered on a thread of its
//! own.
//!
//! - `/other.html`: a plain page, where every navigation away goes.
//! - `/timers.html`: 32 setTimeout(0) chains.
//! - `/messages.html`: 32 window.postMessage loops, each message posting the
//!   next.
//! - `/channel.html`: 32 MessageChannel ping-pongs.
//! - `/fetches.html`: 32 fetch loops, each fetch starting the next - more
//!   than the six connections a browser opens to one host.
//! - `/fanout.html`: fetches of `/slow` started at every interval turn,
//!   never waited for: more requests than the host's connections finish.
//! - `/feed.html`: an IntersectionObserver infinite scroll - each new
//!   sentinel intersects at once, so the page fetches the next page of 25
//!   posts (each with an image) back to back, its document growing.
//! - `/mixed.html`: all of the above at once.
//! - `/heavy.html`: `heavy_chains` setTimeout(0) chains whose every task runs
//!   500 ms - a page whose tasks each return, but whose queue always holds
//!   one task of each chain. Each task logs its chain to the console as it
//!   starts (`console.log("busynav1-task", chain)`), so a DevTools session
//!   with Runtime enabled sees every task's start in the order the Browser
//!   ran it, among the navigation's events (GH #453).
//! - `/heavy-log.html`: 4 such chains whose every task, and its pagehide,
//!   notes in sessionStorage's `log` what it sees - location.pathname,
//!   document.title, whether `document` is still the Document it loaded
//!   with, its readiness - for the next page of the tab to read; each task
//!   logs its start to the console as /heavy.html's do.
//! - `/hang.html`: a page whose script, 50 ms after its load, never returns;
//!   that task logs its start as /heavy.html's tasks do (chain 0).
//! - `/hang-once.html`: the same the first time the tab loads it (its
//!   sessionStorage remembers), a plain page after.
//! - `/data?..`: a short text; `/slow?..`: the same after 100 ms;
//!   `/img?..`: a 1x1 GIF.
//!
//! Every busy page counts its work in `window.n`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const other_html = "<!doctype html><title>other</title><p>other";

const timers_js =
    \\for (let i = 0; i < 32; i++) { (function f() { window.n = (window.n || 0) + 1; setTimeout(f, 0); })(); }
;

const messages_js =
    \\addEventListener('message', (e) => { if (typeof e.data !== 'number') return; window.n = (window.n || 0) + 1; postMessage(e.data, '*'); });
    \\for (let i = 0; i < 32; i++) postMessage(i, '*');
;

const channel_js =
    \\window.channels = [];
    \\for (let i = 0; i < 32; i++) {
    \\  const c = new MessageChannel();
    \\  c.port1.onmessage = () => { window.n = (window.n || 0) + 1; c.port1.postMessage(0); };
    \\  c.port2.onmessage = () => { window.n = (window.n || 0) + 1; c.port2.postMessage(0); };
    \\  c.port1.postMessage(0);
    \\  window.channels.push(c);
    \\}
;

const fetches_js =
    \\for (let i = 0; i < 32; i++) {
    \\  (async () => { for (;;) { try { await (await fetch('/data?loop' + i + '-' + (window.n || 0))).text(); } catch (x) {} window.n = (window.n || 0) + 1; } })();
    \\}
;

const fanout_js =
    \\window.started = 0;
    \\setInterval(() => { for (let i = 0; i < 4; i++) fetch('/slow?' + (window.started++)).then(() => { window.n = (window.n || 0) + 1; }, () => {}); }, 0);
;

/// An infinite scroll: each time its sentinel is in view, 25 more articles
/// and a new sentinel. The articles are positioned out of flow so the
/// sentinel stays in the viewport and the feed keeps growing without a
/// scroll - with boxes laid out (#511) an in-flow page of articles pushes
/// the sentinel below the viewport, as in Chrome, and the page would stop
/// being busy; the test is about navigating away from a busy page, not
/// about scrolling (which is approximate geometry's phase 4).
const feed_js =
    \\(() => {
    \\  const feed = document.getElementById('feed');
    \\  let sentinel = null;
    \\  let page = 0;
    \\  const io = new IntersectionObserver(async (entries) => {
    \\    if (!entries.some((e) => e.isIntersecting)) return;
    \\    io.unobserve(sentinel);
    \\    let text = '';
    \\    try { text = await (await fetch('/data?page' + page)).text(); } catch (x) {}
    \\    for (let i = 0; i < 25; i++) {
    \\      const a = document.createElement('article');
    \\      a.style.position = 'absolute';
    \\      a.innerHTML = '<h3>post ' + (page * 25 + i) + '</h3><p>' + text + '</p><img src="/img?' + (page * 25 + i) + '">';
    \\      feed.appendChild(a);
    \\    }
    \\    page++;
    \\    window.n = (window.n || 0) + 1;
    \\    next();
    \\  });
    \\  function next() { sentinel = document.createElement('div'); feed.appendChild(sentinel); io.observe(sentinel); }
    \\  next();
    \\})();
;

/// How many chains /heavy.html runs: its queue always holds one task of
/// each, so a step that waits for the page's queued tasks waits for this
/// many of them.
pub const heavy_chains = 12;

/// The console message each task of /heavy.html and /heavy-log.html logs as
/// it starts, before its chain's index.
pub const task_log = "busynav1-task";

/// Each chain is started by a task of its own, so the page's script returns
/// at once; chain 0 is the first task of every round of them.
const heavy_js = std.fmt.comptimePrint(
    \\for (let i = 0; i < {d}; i++) setTimeout(function f() {{ console.log('{s}', i); const end = performance.now() + 500; while (performance.now() < end) {{}} window.n = (window.n || 0) + 1; setTimeout(f, 0); }}, 0);
, .{ heavy_chains, task_log });

fn page(comptime title: []const u8, comptime body: []const u8, comptime script: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title>" ++ body ++ "<script>window.n = 0;\n" ++ script ++ "</script>";
}

pub const timers_html = page("timers", "<p>timers", timers_js);
pub const messages_html = page("messages", "<p>messages", messages_js);
pub const channel_html = page("channel", "<p>channel", channel_js);
pub const fetches_html = page("fetches", "<p>fetches", fetches_js);
pub const fanout_html = page("fanout", "<p>fanout", fanout_js);
pub const feed_html = page("feed", "<div id=feed></div>", feed_js);
pub const heavy_html = page("heavy", "<p>heavy", heavy_js);

const heavy_log_js =
    \\const loaded = document;
    \\function note(kind) {
    \\  const log = JSON.parse(sessionStorage.log || '[]');
    \\  log.push({ kind, path: location.pathname, title: document.title, same: document === loaded, ready: document.readyState });
    \\  sessionStorage.log = JSON.stringify(log);
    \\}
    \\addEventListener('pagehide', () => note('pagehide'));
    \\
++ std.fmt.comptimePrint(
    \\for (let i = 0; i < 4; i++) setTimeout(function f() {{ console.log('{s}', i); const end = performance.now() + 500; while (performance.now() < end) {{}} note('task'); setTimeout(f, 0); }}, 0);
, .{task_log});
pub const heavy_log_html = page("heavy-log", "<p>heavy-log", heavy_log_js);
/// The task that never returns logs its start as a busy page's task does
/// (chain 0), so a test can start its navigation once it runs.
const hang_task = std.fmt.comptimePrint("setTimeout(() => {{ console.log('{s}', 0); for (;;) {{}} }}, 50)", .{task_log});
pub const hang_html = page("hang", "<p>hang", "onload = () => " ++ hang_task ++ ";");
pub const hang_once_html = page("hang-once", "<p>hang-once", "if (!sessionStorage.looped) { sessionStorage.looped = '1'; onload = () => " ++ hang_task ++ "; }");
pub const mixed_html = page("mixed", "<div id=feed></div>", timers_js ++ messages_js ++ channel_js ++ fetches_js ++ fanout_js ++ feed_js);

/// A 1x1 transparent GIF.
const gif = "GIF89a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff\x21\xf9\x04\x01\x00\x00\x00\x00\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02\x44\x01\x00\x3b";

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// How many requests for `/other.html` came.
    other_requests: std.atomic.Value(u32) = .init(0),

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

    /// `http://127.0.0.1:<port><path>`, into `buffer`.
    pub fn url(self: *const Site, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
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
        const Body = struct { content_type: []const u8 = "text/html", body: []const u8 };
        const body: ?Body = if (std.mem.eql(u8, path, "/other.html")) blk: {
            _ = self.other_requests.fetchAdd(1, .acq_rel);
            break :blk .{ .body = other_html };
        } else if (std.mem.eql(u8, path, "/timers.html"))
            .{ .body = timers_html }
        else if (std.mem.eql(u8, path, "/messages.html"))
            .{ .body = messages_html }
        else if (std.mem.eql(u8, path, "/channel.html"))
            .{ .body = channel_html }
        else if (std.mem.eql(u8, path, "/fetches.html"))
            .{ .body = fetches_html }
        else if (std.mem.eql(u8, path, "/fanout.html"))
            .{ .body = fanout_html }
        else if (std.mem.eql(u8, path, "/feed.html"))
            .{ .body = feed_html }
        else if (std.mem.eql(u8, path, "/heavy.html"))
            .{ .body = heavy_html }
        else if (std.mem.eql(u8, path, "/heavy-log.html"))
            .{ .body = heavy_log_html }
        else if (std.mem.eql(u8, path, "/hang.html"))
            .{ .body = hang_html }
        else if (std.mem.eql(u8, path, "/hang-once.html"))
            .{ .body = hang_once_html }
        else if (std.mem.eql(u8, path, "/mixed.html"))
            .{ .body = mixed_html }
        else if (std.mem.eql(u8, path, "/data"))
            .{ .content_type = "text/plain", .body = "data" }
        else if (std.mem.eql(u8, path, "/slow")) blk: {
            std.Io.sleep(std.testing.io, .fromMilliseconds(100), .awake) catch {};
            break :blk .{ .content_type = "text/plain", .body = "slow" };
        } else if (std.mem.eql(u8, path, "/img"))
            .{ .content_type = "image/gif", .body = gif }
        else
            null;
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (body) |b| {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{ b.content_type, b.body.len });
            try out.writeAll(b.body);
        } else {
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nnot found");
        }
        try out.flush();
    }
};
