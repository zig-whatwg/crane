//! A page that navigates away takes its frames with it (lane unload1, GitHub
//! #121): every frame of the old document - in its document tree, in a shadow
//! tree, inside another frame, of another origin, in the middle of its own
//! navigation - is unloaded (its pagehide and unload fire) and destroyed, and
//! runs nothing afterwards: no timer, no fetch, no navigation of its own.
//!
//! HTML "unload a document and its descendants" unloads the old document's
//! descendant navigables' documents ("descendant navigables": the content
//! navigables of navigable containers among the document's SHADOW-INCLUDING
//! descendants), and "destroy a document" removes their tasks and ends their
//! timers (the unloading document cleanup steps clear the map of active
//! timers). Blink detaches every child frame of the old document on commit
//! (FrameLoader::DetachDocument -> LocalFrame::DetachChildren), whatever tree
//! of the document its owner element is in: a frame owner in a shadow tree is
//! a child frame like any other.
//!
//! Each frame here fetches a path of its own every few milliseconds; the
//! server counts the requests, so a frame still running after the navigation
//! shows as a count that keeps rising. Each frame's unload handler sends a
//! keepalive fetch of its own, so the test sees that it was unloaded.
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy. tests/html is one executable: the engine may already
//! be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const browser_mod = @import("browser");
const clock = @import("clock");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const host_url = "http://unload1.test/host.html";

/// A frame document that fetches `tick` every 5 ms and, at its unload, sends
/// a keepalive fetch of `bye`.
fn framePage(comptime tick: []const u8, comptime bye: []const u8) []const u8 {
    return "<!doctype html><title>frame</title><script>" ++
        "setInterval(() => fetch('" ++ tick ++ "').catch(() => {}), 5);" ++
        "addEventListener('unload', () => fetch('" ++ bye ++ "', {keepalive: true}).catch(() => {}));" ++
        "</script>";
}

/// The page that navigates away: a frame in its document tree, a frame in a
/// shadow tree, a frame with a frame inside it, a cross-origin frame, and a
/// frame that navigates itself over and over.
const top_page = "<!doctype html><title>top</title>" ++
    "<iframe src=/light.html></iframe>" ++
    "<div id=shadowhost></div>" ++
    "<iframe src=/outer.html></iframe>" ++
    "<iframe src=http://other.unload1.test/xo.html></iframe>" ++
    "<iframe src=/hop-a.html></iframe>" ++
    "<script>" ++
    "const root = document.getElementById('shadowhost').attachShadow({mode: 'open'});" ++
    "const f = document.createElement('iframe'); f.src = '/shadow.html'; root.append(f);" ++
    "</script>";

/// A frame whose own frame runs the inner page.
const outer_page = "<!doctype html><title>outer</title><iframe src=/inner.html></iframe>" ++
    "<script>setInterval(() => fetch('/tick-outer').catch(() => {}), 5);</script>";

/// Two pages that navigate to each other 5 ms after each load.
const hop_a = "<!doctype html><title>hop</title><script>setTimeout(() => location.href = '/hop-b.html', 5);</script>";
const hop_b = "<!doctype html><title>hop</title><script>setTimeout(() => location.href = '/hop-a.html', 5);</script>";

const routes = [_]http.Route{
    .{ .path = "/top.html", .content_type = "text/html", .body = top_page },
    .{ .path = "/b.html", .content_type = "text/html", .body = "<!doctype html><title>b</title><p>b" },
    .{ .path = "/light.html", .content_type = "text/html", .body = framePage("/tick-light", "/bye-light") },
    .{ .path = "/shadow.html", .content_type = "text/html", .body = framePage("/tick-shadow", "/bye-shadow") },
    .{ .path = "/outer.html", .content_type = "text/html", .body = outer_page },
    .{ .path = "/inner.html", .content_type = "text/html", .body = framePage("/tick-inner", "/bye-inner") },
    .{ .path = "/xo.html", .content_type = "text/html", .body = framePage("/tick-xo", "/bye-xo") },
    .{ .path = "/hop-a.html", .content_type = "text/html", .body = hop_a },
    .{ .path = "/hop-b.html", .content_type = "text/html", .body = hop_b },
    .{ .path = "/tick-light", .content_type = "text/plain", .body = "t" },
    .{ .path = "/tick-shadow", .content_type = "text/plain", .body = "t" },
    .{ .path = "/tick-outer", .content_type = "text/plain", .body = "t" },
    .{ .path = "/tick-inner", .content_type = "text/plain", .body = "t" },
    .{ .path = "/tick-xo", .content_type = "text/plain", .body = "t" },
    .{ .path = "/bye-light", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-shadow", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-inner", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-xo", .content_type = "text/plain", .body = "b" },
};

/// The paths whose request counts must stop rising once the page is gone.
const activity = [_][]const u8{ "/tick-light", "/tick-shadow", "/tick-outer", "/tick-inner", "/tick-xo", "/hop-a.html", "/hop-b.html" };
/// The frames whose unload must have run.
const goodbyes = [_][]const u8{ "/bye-light", "/bye-shadow", "/bye-inner", "/bye-xo" };

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(host_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML("<!doctype html><p>host", .{ .base_url = host_url });
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn turn(self: *Fixture, ms: u64) !void {
        _ = try self.browser.runEventLoopBlocking(ms);
    }

    /// Turn the event loop for `ms` milliseconds of real time, whether or
    /// not the loop has work (runEventLoopBlocking returns early when it has
    /// none).
    fn turnFor(self: *Fixture, ms: i64) !void {
        const end = clock.monotonicMillis() + ms;
        while (clock.monotonicMillis() < end) try self.turn(5);
    }

    /// Wait until every frame of /top.html runs: each activity path has
    /// been requested at least twice.
    fn waitForFrames(self: *Fixture) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            var all = true;
            for (activity) |path| {
                if (self.server.count(path) < 2) all = false;
            }
            if (all) return;
            try self.turn(10);
        }
        for (activity) |path| std.debug.print("unload1: {s} requested {d} times\n", .{ path, self.server.count(path) });
        return error.FramesNeverRan;
    }

    /// Turn the event loop until `realm` answers true for `source`.
    fn waitIn(self: *Fixture, bc: *html.BrowsingContext, comptime source: []const u8) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            if (activeRealm(bc)) |realm| {
                if (try isTrue(realm, source)) return;
            }
            try self.turn(10);
        }
        return error.TimedOut;
    }

    /// The counts of every activity path now.
    fn counts(self: *Fixture) [activity.len]u32 {
        var out: [activity.len]u32 = undefined;
        for (activity, &out) |path, *n| n.* = self.server.count(path);
        return out;
    }

    /// Every activity count stays where it is for `ms` of event-loop turns,
    /// and every frame's unload ran.
    fn expectFramesGone(self: *Fixture, ms: i64) !void {
        // Requests already on their way when the frames went may still
        // arrive: let them, then take the counts.
        try self.turnFor(50);
        const before = self.counts();
        try self.turnFor(ms);
        const after = self.counts();
        var moved = false;
        for (activity, before, after) |path, b, a| {
            if (a != b) {
                std.debug.print("unload1: {s} still requested after the page left: {d} -> {d}\n", .{ path, b, a });
                moved = true;
            }
        }
        var missed = false;
        for (goodbyes) |path| {
            if (self.server.count(path) == 0) {
                std.debug.print("unload1: no unload request {s}\n", .{path});
                missed = true;
            }
        }
        try testing.expect(!moved);
        try testing.expect(!missed);
    }

    /// The Browser's live Document and Window instances.
    fn live(self: *Fixture, name: []const u8) !usize {
        var report = try browser_mod.memory_map.collect(self.browser.scope, testing.allocator);
        defer report.deinit(testing.allocator);
        return if (report.rowNamed(name)) |row| row.count else 0;
    }
};

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

fn isTrue(realm: runtime.Context, source: []const u8) !bool {
    const answer = try evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    return std.mem.eql(u8, answer, "true");
}

fn hostBrowsingContext(browser: *Browser) ?*html.BrowsingContext {
    const context = browser.current_context orelse return null;
    return context.browsing_context;
}

test "the tab's page navigates away: its frames - document tree, shadow tree, nested, cross-origin, self-navigating - unload and stop" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    const tab = bc.id;

    // The browser's UI navigates the tab, as the console and the CDP host do.
    try fixture.browser.navigateTraversable(tab, "http://unload1.test/top.html");
    try fixture.waitIn(bc, "location.pathname === '/top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames();

    try fixture.browser.navigateTraversable(tab, "http://unload1.test/b.html");
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    try testing.expectEqual(@as(usize, 0), bc.children.items.len);
    try fixture.expectFramesGone(300);
}

test "a popup that may not be kept navigates away: its frames unload and stop" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    // A popup with its opener is not kept by the back/forward cache.
    const opened = try fixture.browser.evaluateScript("var w = window.open('http://unload1.test/top.html'); 1");
    opened.release();
    try fixture.waitForFrames();
    const navigated = try fixture.browser.evaluateScript("w.location.href = 'http://unload1.test/b.html'; 1");
    navigated.release();
    const host = fixture.browser.getRealm() orelse return error.NoRealm;
    var turns: usize = 0;
    while (turns < 1000) : (turns += 1) {
        if (try isTrue(host, "(() => { try { return w.location.pathname === '/b.html' && w.document.readyState === 'complete'; } catch (e) { return false; } })()")) break;
        try fixture.turn(10);
    }
    try testing.expect(turns < 1000);
    try fixture.expectFramesGone(300);
}

test "the tab's page navigates away: its frames' documents and windows are freed" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    const tab = bc.id;
    try fixture.browser.navigateTraversable(tab, "http://unload1.test/b.html");
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    const agent = fixture.browser.getAgent() orelse return error.NoAgent;
    engine.requestGarbageCollection(agent);
    try fixture.turnFor(100);
    engine.requestGarbageCollection(agent);
    try fixture.turnFor(100);
    const documents_before = try fixture.live("Document");
    const windows_before = try fixture.live("Window");

    try fixture.browser.navigateTraversable(tab, "http://unload1.test/top.html");
    try fixture.waitIn(bc, "location.pathname === '/top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames();
    try fixture.browser.navigateTraversable(tab, "http://unload1.test/b.html");
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    var round: usize = 0;
    while (round < 4) : (round += 1) {
        engine.requestGarbageCollection(agent);
        try fixture.turnFor(100);
    }
    const documents_after = try fixture.live("Document");
    const windows_after = try fixture.live("Window");
    if (documents_after > documents_before or windows_after > windows_before) {
        std.debug.print("unload1: live Documents {d} -> {d}, Windows {d} -> {d}\n", .{ documents_before, documents_after, windows_before, windows_after });
    }
    try testing.expect(documents_after <= documents_before);
    try testing.expect(windows_after <= windows_before);
}
