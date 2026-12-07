//! Closing an MCP session's tabs gives back what they held (GH #138, lane
//! tabclose1).
//!
//! The report: a `crane-nightly --mcp` session opened seven sites, each in an
//! isolated context of its own, and closed them all; the process kept 3.6 GB
//! and eight `crane-browser` threads. Measured on the release console (main
//! c34e17d7d, tmp/probe in the lane's worktree): a context is a Browser on a
//! thread of its own, which chrome-devtools-mcp never disposes ("Isolated
//! contexts are intentionally not closed here", McpContext.js), so its thread
//! stays - Chrome keeps the BrowserContext too, but no renderer for it. What
//! a closed page held came back only when V8's memory reducer collected, 30 s
//! after the page's context was disposed; Chrome frees a renderer whose last
//! frame went by ending its process (content/browser/renderer_host/
//! render_process_host_impl.cc RenderProcessHostImpl::Cleanup, Chromium
//! 157.0.8103.78; measured: back to baseline 5-25 s after the close).
//!
//! Each test drives Crane's MCP server as a client does (mcp1_harness.zig)
//! against pages of closetab_site.zig, and reads each context's Browser on
//! its own thread: its agent's heap (engine.heapStatistics) and its loop's
//! turn count.

const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const platform = @import("platform");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const Harness = @import("mcp1_harness.zig").Harness;
const site_mod = @import("closetab_site.zig");

/// How long a context's Browser has to give a closed page's heap back once
/// its last tab closed. Chrome's renderer stops running the page at the
/// close and its process has gone 5-25 s later (lane tabclose1's probe of
/// chrome-devtools-mcp 1.13.0 and Chrome for Testing 157); Crane's Browser
/// collects at its next engine step. The bound only ends a failing test: a
/// loaded host's full collection of the page below takes well under a second.
const collected_within_ms = 5_000;

/// What a page the tests load holds once `heavy` ran in it: 20,000 elements,
/// 300,000 objects, a frame with 50,000 more, a 10 ms timer, an animation
/// frame loop, a dedicated worker, and a 10 ms ticker that fetches
/// `/page.html?tick-<name>` - the request the site counts after the close.
fn heavy(arena: std.mem.Allocator, page: u32, name: []const u8) ![]const u8 {
    const function = try std.fmt.allocPrint(arena,
        \\() => {{
        \\  const root = document.body;
        \\  for (let i = 0; i < 20000; i++) root.appendChild(document.createElement('div')).textContent = 'item ' + i;
        \\  window.keep = []; for (let i = 0; i < 300000; i++) keep.push({{ i, s: 'str' + i }});
        \\  const frame = document.createElement('iframe');
        \\  frame.srcdoc = '<p>frame<script>window.keep = new Array(50000).fill(0).map((_, i) => ({{ i }}));<\/script>';
        \\  root.appendChild(frame);
        \\  setInterval(() => {{ root.firstChild.textContent = String(Date.now()); }}, 10);
        \\  (function frameLoop() {{ root.style.opacity = String(Math.random()); requestAnimationFrame(frameLoop); }})();
        \\  window.w = new Worker('/worker.js?{s}');
        \\  setInterval(() => fetch('/page.html?tick-{s}').catch(() => {{}}), 10);
        \\  return 'started';
        \\}}
    , .{ name, name });
    return std.fmt.allocPrint(arena, "{{\"pageId\":{d},\"function\":{f}}}", .{ page, std.json.fmt(function, .{}) });
}

const Stats = struct {
    used: usize = 0,
    realms: usize = 0,
    detached: usize = 0,
    turns: u64 = 0,
};

/// The heap of a context's Browser's agent, and its loop's turns, read on
/// the Browser's thread.
fn statsOf(host: *BrowserHost) !Stats {
    const Read = struct {
        stats: Stats = .{},
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const agent = b.agent orelse return;
            const heap = engine.heapStatistics(agent);
            self.stats = .{
                .used = heap.used,
                .realms = heap.realm_count,
                .detached = heap.detached_realm_count,
                .turns = if (b.event_loop) |loop| loop.turns else 0,
            };
        }
    };
    var read: Read = .{};
    try host.call(&read, Read.run);
    return read.stats;
}

/// The Browser of the isolated context new_page made for `name`.
fn hostOf(h: *Harness, name: []const u8) !*BrowserHost {
    const id = h.mcp_server.session.isolated_contexts.get(name) orelse return error.NoSuchContext;
    const context = h.server.findContext(id) orelse return error.NoSuchContext;
    return context.host;
}

/// The id of the page a pages list marks `[selected]`.
fn selectedPage(text: []const u8) !u32 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, "[selected]") == null) continue;
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        return std.fmt.parseInt(u32, line[0..colon], 10) catch continue;
    }
    return error.NoSelectedPage;
}

/// How many pages a pages list lists.
fn listedPages(text: []const u8) usize {
    var n: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        _ = std.fmt.parseInt(u32, line[0..colon], 10) catch continue;
        n += 1;
    }
    return n;
}

fn realMs() i64 {
    return @intCast(@divTrunc(platform.monotonicNow().ns, std.time.ns_per_ms));
}

/// Open `/page.html` in isolated context `name` and make it heavy; its page id.
fn openHeavy(h: *Harness, site: *site_mod.Site, name: []const u8) !u32 {
    const a = h.arena.allocator();
    var buffer: [96]u8 = undefined;
    const url = try site.url(&buffer, "/page.html");
    const opened = try h.tool("new_page", try std.fmt.allocPrint(a, "{{\"url\":{f},\"isolatedContext\":{f}}}", .{ std.json.fmt(url, .{}), std.json.fmt(name, .{}) }));
    if (opened.is_error) std.debug.print("new_page {s}: {s}\n", .{ name, opened.text });
    try testing.expect(!opened.is_error);
    const id = try selectedPage(opened.text);
    const started = try h.tool("evaluate_script", try heavy(a, id, name));
    if (started.is_error or std.mem.indexOf(u8, started.text, "started") == null) std.debug.print("evaluate_script {s}: {s}\n", .{ name, started.text });
    try testing.expect(!started.is_error);
    return id;
}

fn closePage(h: *Harness, id: u32) !void {
    const closed = try h.tool("close_page", try std.fmt.allocPrint(h.arena.allocator(), "{{\"pageId\":{d}}}", .{id}));
    try testing.expect(!closed.is_error);
}

/// Wait until `host`'s heap is down to `at_most_used` bytes with at most
/// `at_most_realms` realms and none detached; the stats then, or the last
/// read with error.NotCollected.
fn awaitCollected(host: *BrowserHost, at_most_used: usize, at_most_realms: usize) !Stats {
    const deadline = realMs() + collected_within_ms;
    while (true) {
        const s = try statsOf(host);
        if (s.used <= at_most_used and s.realms <= at_most_realms and s.detached == 0) return s;
        if (realMs() >= deadline) {
            std.debug.print("not collected in {d} ms: used {d} (at most {d}), realms {d} (at most {d}), detached {d}\n", .{ collected_within_ms, s.used, at_most_used, s.realms, at_most_realms, s.detached });
            return error.NotCollected;
        }
        std.Io.sleep(std.testing.io, .fromMilliseconds(50), .awake) catch {};
    }
}

const mib = 1024 * 1024;

test "the last tab of a context closed: its Browser gives the page's heap back at once, not 30 s later" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try site_mod.Site.start(h.gpa.allocator());
    defer site.stop();

    const a = h.arena.allocator();
    var buffer: [96]u8 = undefined;
    const url = try site.url(&buffer, "/page.html");
    const opened = try h.tool("new_page", try std.fmt.allocPrint(a, "{{\"url\":{f},\"isolatedContext\":\"a\"}}", .{std.json.fmt(url, .{})}));
    try testing.expect(!opened.is_error);
    const id = try selectedPage(opened.text);
    const host = try hostOf(&h, "a");
    const open = try statsOf(host);

    const started = try h.tool("evaluate_script", try heavy(a, id, "a"));
    try testing.expect(!started.is_error);
    const loaded = try statsOf(host);
    // The page holds what it made: its heap is well above the open page's.
    try testing.expect(loaded.used >= open.used + 10 * mib);

    try closePage(&h, id);
    // The page's realm is gone, and its heap with it: no more than the page
    // held before it ran anything.
    _ = try awaitCollected(host, open.used + 2 * mib, open.realms -| 1);
}

test "five cycles of three contexts' tabs opened and closed: the closed pages stop, and each cycle ends where the first did" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try site_mod.Site.start(h.gpa.allocator());
    defer site.stop();

    const names = [_][]const u8{ "a", "b", "c" };
    var first: [names.len]Stats = undefined;
    var cycle: usize = 0;
    while (cycle < 5) : (cycle += 1) {
        var ids: [names.len]u32 = undefined;
        var opened: [names.len]Stats = undefined;
        for (names, 0..) |name, i| {
            ids[i] = try openHeavy(&h, site, name);
            opened[i] = try statsOf(try hostOf(&h, name));
        }
        // The pages run: their tickers reach the site.
        h.settle(300) catch {};
        var tick_targets: [names.len][]const u8 = undefined;
        for (names, 0..) |name, i| {
            tick_targets[i] = try std.fmt.allocPrint(h.arena.allocator(), "/page.html?tick-{s}", .{name});
            try testing.expect(site.countOf(tick_targets[i]) > 0);
        }
        for (ids) |id| try closePage(&h, id);

        // A closed page runs nothing more: a tick in flight at the close may
        // still land, none starts after it (Chrome: a closed tab's renderer
        // stops at once - Blink's LocalFrame::DetachImpl ends the frame's
        // scheduler and its task queues).
        h.settle(200) catch {};
        var ticks: [names.len]usize = undefined;
        for (tick_targets, 0..) |target, i| ticks[i] = site.countOf(target);
        h.settle(500) catch {};
        for (tick_targets, 0..) |target, i| try testing.expectEqual(ticks[i], site.countOf(target));

        // Still the same three contexts: one Browser each, besides the
        // default one.
        var owned: usize = 0;
        for (h.server.contexts.items) |c| {
            if (c.owned and !c.disposed) owned += 1;
        }
        try testing.expectEqual(names.len, owned);

        for (names, 0..) |name, i| {
            const host = try hostOf(&h, name);
            // Each context ends its cycle where its first did: its realms
            // gone, its heap back.
            const after = if (cycle == 0)
                try awaitCollected(host, opened[i].used + 2 * mib, opened[i].realms -| 1)
            else
                try awaitCollected(host, first[i].used + 2 * mib, first[i].realms);
            if (cycle == 0) first[i] = after;
            // A context with no tab sleeps (tests/html/tabclose1_idle_loop_test.zig).
            const before = try statsOf(host);
            std.Io.sleep(std.testing.io, .fromMilliseconds(500), .awake) catch {};
            const later = try statsOf(host);
            const turns = later.turns - before.turns;
            if (turns > 10) std.debug.print("context {s}'s loop turned {d} times in 500 ms with no tab\n", .{ name, turns });
            try testing.expect(turns <= 10);
        }
    }
}

test "a new page whose tab never attached in time is closed, not left to appear later" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try site_mod.Site.start(h.gpa.allocator());
    defer site.stop();
    // Puppeteer's newPage waits 30 s for the target; this test, a second.
    h.mcp_server.session.new_page_attach_ms = 1_000;

    const a = h.arena.allocator();
    var buffer: [96]u8 = undefined;
    const url = try site.url(&buffer, "/page.html");
    const opened = try h.tool("new_page", try std.fmt.allocPrint(a, "{{\"url\":{f},\"isolatedContext\":\"x\"}}", .{std.json.fmt(url, .{})}));
    try testing.expect(!opened.is_error);
    // The context's thread is held for 4 s by its page's script, so the tab
    // Target.createTarget announces next is made only after the wait.
    const armed = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":{d},\"function\":\"() => {{ setTimeout(() => {{ const end = Date.now() + 4000; while (Date.now() < end) {{}} }}, 200); return 'armed'; }}\"}}", .{try selectedPage(opened.text)}));
    if (armed.is_error) std.debug.print("evaluate_script: {s}\n", .{armed.text});
    try testing.expect(!armed.is_error);
    h.settle(400) catch {};

    const late = try h.tool("new_page", "{\"url\":\"about:blank\",\"isolatedContext\":\"x\"}");
    try testing.expect(late.is_error);
    try testing.expect(std.mem.indexOf(u8, late.text, "Timed out waiting for the new page") != null);

    // The thread is free again, and has got to the tab: none appears.
    h.settle(5_000) catch {};
    const listed = try h.tool("list_pages", "{}");
    if (listedPages(listed.text) != 2) std.debug.print("pages after the timed-out new_page:\n{s}\n", .{listed.text});
    try testing.expectEqual(@as(usize, 2), listedPages(listed.text));
}
