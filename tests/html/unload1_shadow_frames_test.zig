//! A frame in a shadow tree is one of its document's descendant navigables
//! (lane unload1, GitHub #121). HTML "descendant navigables" collects "all
//! shadow-including descendants of document that are navigable containers, in
//! shadow-including tree order" - unlike "document-tree child navigables"
//! (window.length, window[i]), which leave shadow trees out. So every walk over
//! a document's descendant navigables reaches a frame in a shadow tree, and
//! every frame inside one:
//!
//! - the back/forward cache keeps it with its page ("unload" step 5: the page
//!   is kept with all of its frames or not at all) and shows it again running,
//!   persisted, when the page is restored;
//! - removing its ancestor iframe unloads it (pagehide, unload) and destroys
//!   its document;
//! - a navigation checks whether its unload is canceled - its beforeunload
//!   fires ("checking if unloading is canceled" for the inclusive descendant
//!   navigables, navigate step 24.1);
//! - a navigation away destroys its document ("destroy a document and its
//!   descendants").
//!
//! It is a child navigable of its container document's navigable like any
//! other, too: when that document's script-blocking style sheet loads, its
//! parser, which waited on it (HTML 4.2.7), goes on; and an object element in
//! a shadow tree that shows its content navigable is not showing its
//! fallback content (4.8.7), so an embed inside it stays inactive (4.8.6).
//! Only window.length and window[i] - "document-tree child navigables" -
//! still leave shadow trees out.
//!
//! Blink's frame tree holds every subframe whatever tree its owner element is
//! in, and its walks over a frame's children reach them all
//! (ChildFrameDisconnector::CollectFrameOwners recurses into each element's
//! shadow root, third_party/blink/renderer/core/dom/child_frame_disconnector.cc);
//! Gecko's docshell tree holds every child docshell (nsDocShell::DestroyChildren
//! over mChildList).
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy. tests/html is one executable: the engine may already
//! be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const browser_mod = @import("browser");
const clock = @import("clock");
const give_up = @import("give_up");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;
const BackForwardCache = browser_mod.back_forward_cache.BackForwardCache;

const host_url = "http://unload1s.test/host.html";

/// A frame that logs its page transition events and runs a 10 ms timer chain
/// counting while it is shown - no unload handler, so its page may be kept.
fn keptFrame(comptime body: []const u8) []const u8 {
    return "<!doctype html><title>frame</title>" ++ body ++ "<script>" ++
        "var log = []; var ticks = 0;" ++
        "addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));" ++
        "addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));" ++
        "function tick() { ticks++; setTimeout(tick, 10); } tick();" ++
        "</script>";
}

/// A frame whose unload sends a keepalive fetch of `bye` and whose
/// beforeunload records `before` in localStorage, which the same-origin page
/// that replaces the frames' page reads. Not a fetch: a navigation's "abort a
/// document" (navigate step 24.3) runs right after the beforeunload walk, and
/// Crane cancels a fetch() call still on its way then, keepalive or not, so
/// a beforeunload keepalive request reached the server only when it had left
/// first (the walk's last frame lost the race twice in ~30 runs). That is a
/// question of keepalive's lifetime, not of who hears beforeunload; unload's
/// request is sent after the abort and never races.
fn handlerFrame(comptime bye: []const u8, comptime before: []const u8, comptime body: []const u8) []const u8 {
    return "<!doctype html><title>frame</title>" ++ body ++ "<script>" ++
        "addEventListener('unload', () => fetch('" ++ bye ++ "', {keepalive: true}).catch(() => {}));" ++
        "addEventListener('beforeunload', () => localStorage.setItem('" ++ before ++ "', '1'));" ++
        "</script>";
}

/// A script that puts a frame of `src` in a new closed shadow tree of the
/// element with id `host`.
fn shadowFrame(comptime host: []const u8, comptime src: []const u8) []const u8 {
    return "<div id=" ++ host ++ "></div><script>" ++
        "document.getElementById('" ++ host ++ "').attachShadow({mode: 'closed'})" ++
        ".append(Object.assign(document.createElement('iframe'), {src: '" ++ src ++ "'}));" ++
        "</script>";
}

/// A page the back/forward cache may keep: a frame in its document tree, a
/// frame in its shadow tree, and a frame whose own shadow tree holds a frame.
const kept_top = "<!doctype html><title>top</title><script>" ++
    "var log = [];" ++
    "addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));" ++
    "addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));" ++
    "</script>" ++
    "<iframe src=/kt-light.html></iframe>" ++
    "<iframe src=/kt-holder.html></iframe>" ++
    shadowFrame("one", "/kt-shadow.html");

/// The same shapes with unload and beforeunload handlers in every frame.
const handler_top = "<!doctype html><title>top</title>" ++
    "<iframe src=/hd-light.html></iframe>" ++
    "<iframe src=/hd-holder.html></iframe>" ++
    shadowFrame("one", "/hd-shadow.html");

/// A page whose style sheet - held by the server - is blocking scripts, with
/// a frame in its shadow tree (made before the sheet's link is parsed) and a
/// frame in its document tree.
const blocking_top = "<!doctype html><title>blocking</title>" ++
    shadowFrame("one", "/sb-shadow.html") ++
    "<link rel=stylesheet href=/sb-slow.css>" ++
    "<iframe src=/sb-light.html></iframe>";

/// A frame whose parser stops at its script while its container document has
/// a style sheet that is blocking scripts (HTML 4.2.7), and whose script asks
/// for `ran` once it runs.
fn blockedFrame(comptime ran: []const u8) []const u8 {
    return "<!doctype html><title>frame</title><p id=before>before</p>" ++
        "<script>fetch('" ++ ran ++ "').catch(() => {});</script><p id=after>after</p>";
}

/// A page with a frame in its document tree and one in its shadow tree.
const window_length_top = "<!doctype html><title>length</title>" ++
    "<iframe src=/kt-light.html></iframe>" ++
    shadowFrame("one", "/kt-shadow.html");

const routes = [_]http.Route{
    .{ .path = "/kt-top.html", .content_type = "text/html", .body = kept_top },
    .{ .path = "/kt-light.html", .content_type = "text/html", .body = keptFrame("") },
    .{ .path = "/kt-shadow.html", .content_type = "text/html", .body = keptFrame("") },
    .{ .path = "/kt-holder.html", .content_type = "text/html", .body = keptFrame(shadowFrame("in", "/kt-held.html")) },
    .{ .path = "/kt-held.html", .content_type = "text/html", .body = keptFrame("") },
    .{ .path = "/b.html", .content_type = "text/html", .body = "<!doctype html><title>b</title><p>b" },
    .{ .path = "/hd-top.html", .content_type = "text/html", .body = handler_top },
    .{ .path = "/hd-light.html", .content_type = "text/html", .body = handlerFrame("/bye-light", "/before-light", "") },
    .{ .path = "/hd-shadow.html", .content_type = "text/html", .body = handlerFrame("/bye-shadow", "/before-shadow", "") },
    .{ .path = "/hd-holder.html", .content_type = "text/html", .body = handlerFrame("/bye-holder", "/before-holder", shadowFrame("in", "/hd-held.html")) },
    .{ .path = "/hd-held.html", .content_type = "text/html", .body = handlerFrame("/bye-held", "/before-held", "") },
    .{ .path = "/bye-light", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-shadow", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-holder", .content_type = "text/plain", .body = "b" },
    .{ .path = "/bye-held", .content_type = "text/plain", .body = "b" },
    .{ .path = "/sb-top.html", .content_type = "text/html", .body = blocking_top },
    .{ .path = "/sb-slow.css", .content_type = "text/css", .body = "p { color: green }", .held = true },
    .{ .path = "/sb-light.html", .content_type = "text/html", .body = blockedFrame("/sb-ran-light") },
    .{ .path = "/sb-shadow.html", .content_type = "text/html", .body = blockedFrame("/sb-ran-shadow") },
    .{ .path = "/sb-ran-light", .content_type = "text/plain", .body = "r" },
    .{ .path = "/sb-ran-shadow", .content_type = "text/plain", .body = "r" },
    .{ .path = "/oc-frame.html", .content_type = "text/html", .body = "<!doctype html><title>object</title><p>object" },
    .{ .path = "/oc-nested-light.html", .content_type = "text/html", .body = "<!doctype html><p>nested" },
    .{ .path = "/oc-nested-shadow.html", .content_type = "text/html", .body = "<!doctype html><p>nested" },
    .{ .path = "/wl-top.html", .content_type = "text/html", .body = window_length_top },
};

/// The kept page's frames, by path.
const kept_frames = [_][]const u8{ "/kt-light.html", "/kt-holder.html", "/kt-held.html", "/kt-shadow.html" };

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        return startWith(.keeps_pages);
    }

    /// `start` with the back/forward cache on (`.keeps_pages`) or off
    /// (`.destroys_pages`): a test whose premise is a host page destroyed
    /// when it is navigated away from turns it off - since GitHub #534 a
    /// host page is kept as a popup's is ([ruling bfh1-16]).
    fn startWith(cache: enum { keeps_pages, destroys_pages }) !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        var config: browser_mod.BrowserConfig = .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        };
        if (cache == .destroys_pages) config.back_forward_cache_size = 0;
        self.browser = try Browser.init(testing.allocator, config);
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

    fn cached(self: *Fixture) usize {
        const c = self.browser.scope.existing(BackForwardCache) orelse return 0;
        return c.count();
    }

    /// Turn the event loop until `bc`'s active document answers true for
    /// `source`.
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

    /// Turn the event loop until every frame of `paths` under `bc` has
    /// loaded and answers true for `source`.
    fn waitForFrames(self: *Fixture, bc: *html.BrowsingContext, paths: []const []const u8, comptime source: []const u8) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            var all = true;
            for (paths) |path| {
                const realm = frameRealm(bc, path) orelse {
                    all = false;
                    break;
                };
                if (!try isTrue(realm, "document.readyState === 'complete' && " ++ source)) all = false;
            }
            if (all) return;
            try self.turn(10);
        }
        for (paths) |path| std.debug.print("unload1s: frame {s} {s}\n", .{ path, if (frameRealm(bc, path) == null) "not found" else "not ready" });
        return error.FramesNeverRan;
    }

    /// Turn the event loop until the server has answered `path` at least
    /// once, or the give-up limit has passed. Bounded by the
    /// clock, not by turns: runEventLoopBlocking returns at once when the
    /// loop is idle, so a count of turns can end in microseconds while a
    /// keepalive request is still on its way - under a loaded host's
    /// scheduling the beforeunload request of /hd-held.html arrived after
    /// such a wait gave up (FLAKY once in a full macOS suite run).
    fn waitForRequest(self: *Fixture, path: []const u8) !bool {
        const deadline = give_up.Deadline.default();
        while (!deadline.expired()) {
            if (self.server.count(path) > 0) return true;
            try self.turn(5);
        }
        return self.server.count(path) > 0;
    }

    /// The noopener popup's browsing context: the top-level one that is not
    /// the tab's.
    fn popup(self: *Fixture) ?*html.BrowsingContext {
        const realm = self.browser.getRealm() orelse return null;
        const navigables = dom.browser_state.navigablesOf(realm) orelse return null;
        const host_bc = hostBrowsingContext(self.browser);
        for (navigables.contexts()) |bc| {
            if (bc.parent != null or bc.orphaned or bc.is_closed) continue;
            if (host_bc != null and bc == host_bc.?) continue;
            return bc;
        }
        return null;
    }
};

fn hostBrowsingContext(browser: *Browser) ?*html.BrowsingContext {
    const context = browser.current_context orelse return null;
    return context.browsing_context;
}

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

/// The realm of the navigable under `bc` (at any depth) whose active
/// document's path is `path`.
fn frameRealm(bc: *html.BrowsingContext, path: []const u8) ?runtime.Context {
    for (bc.children.items) |child| {
        if (activeRealm(child)) |realm| {
            if (realm.documentUrl()) |url| {
                if (std.mem.endsWith(u8, url, path)) return realm;
            }
        }
        if (frameRealm(child, path)) |found| return found;
    }
    return null;
}

/// How many navigables under `bc` (at any depth) show a document at `path`
/// that has finished loading.
fn loadedFrames(bc: *html.BrowsingContext, path: []const u8) !usize {
    var n: usize = 0;
    for (bc.children.items) |child| {
        if (activeRealm(child)) |realm| {
            if (realm.documentUrl()) |url| {
                if (std.mem.endsWith(u8, url, path) and try isTrue(realm, "document.readyState === 'complete'")) n += 1;
            }
        }
        n += try loadedFrames(child, path);
    }
    return n;
}

/// A frame document, held with its generation, and its path.
const FrameDocument = struct {
    document: *runtime.Instance,
    generation: u64,
    url: []const u8,
};

/// Every navigable's active document under `bc`, at any depth.
fn collectFrameDocuments(bc: *html.BrowsingContext, out: *std.ArrayListUnmanaged(FrameDocument)) !void {
    for (bc.children.items) |child| {
        if (child.getActiveDocument()) |raw| {
            const document: *runtime.Instance = @ptrCast(@alignCast(raw));
            try out.append(testing.allocator, .{
                .document = document,
                .generation = runtime.SlabAllocator.generationOf(document),
                .url = document.ctx.documentUrl() orelse "",
            });
        }
        try collectFrameDocuments(child, out);
    }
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

test "the back/forward cache keeps a page with its shadow-tree frames and shows them again running, persisted" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    // A noopener popup: alone in its browsing context group, so its page may
    // be kept.
    const opened = try fixture.browser.evaluateScript("window.open('http://unload1s.test/kt-top.html', '_blank', 'noopener'); 1");
    opened.release();
    var turns: usize = 0;
    while (fixture.popup() == null and turns < 500) : (turns += 1) try fixture.turn(10);
    const bc = fixture.popup() orelse return error.NoPopup;
    try fixture.waitIn(bc, "location.pathname === '/kt-top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames(bc, &kept_frames, "ticks > 2");
    var realms: [kept_frames.len]runtime.Context = undefined;
    for (kept_frames, &realms) |path, *realm| realm.* = frameRealm(bc, path).?;

    const away = try evaluateIn(activeRealm(bc).?, "location.href = '/b.html'; 1");
    testing.allocator.free(away);
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    const back = try evaluateIn(activeRealm(bc).?, "history.back(); 1");
    testing.allocator.free(back);
    try fixture.waitIn(bc, "location.pathname === '/kt-top.html' && document.readyState === 'complete' && log.length === 3");
    // Shown again from the cache: nothing fetched again.
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/kt-top.html"));
    // Every frame - in the document tree, in a shadow tree, in a frame's
    // shadow tree - is its page's again, shown persisted, and runs again.
    var failed = false;
    for (kept_frames, realms) |path, realm| {
        const log = try evaluateIn(realm, "log.join()");
        defer testing.allocator.free(log);
        if (!std.mem.eql(u8, log, "pageshow:false,pagehide:true,pageshow:true")) {
            std.debug.print("unload1s: {s} page transitions: {s}\n", .{ path, log });
            failed = true;
        }
        const before = try evaluateIn(realm, "String(ticks)");
        defer testing.allocator.free(before);
        var waited: usize = 0;
        while (waited < 100) : (waited += 1) {
            const now = try evaluateIn(realm, "String(ticks)");
            defer testing.allocator.free(now);
            if (!std.mem.eql(u8, now, before)) break;
            try fixture.turn(10);
        }
        if (waited == 100) {
            std.debug.print("unload1s: {s} does not run after the restore (ticks {s})\n", .{ path, before });
            failed = true;
        }
    }
    try testing.expect(!failed);
}

test "removing an iframe unloads the frames in its shadow tree and destroys their documents" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    const added = try fixture.browser.evaluateScript("document.body.append(Object.assign(document.createElement('iframe'), {src: '/hd-holder.html'})); 1");
    added.release();
    try fixture.waitForFrames(bc, &.{ "/hd-holder.html", "/hd-held.html" }, "true");
    var documents: std.ArrayListUnmanaged(FrameDocument) = .empty;
    defer documents.deinit(testing.allocator);
    try collectFrameDocuments(bc, &documents);
    try testing.expectEqual(@as(usize, 2), documents.items.len);

    const removed = try fixture.browser.evaluateScript("document.querySelector('iframe').remove(); 1");
    removed.release();
    // The removed frame's unload ran, and so did the unload of the frame in
    // its shadow tree.
    try testing.expect(try fixture.waitForRequest("/bye-holder"));
    const held_unloaded = try fixture.waitForRequest("/bye-held");
    if (!held_unloaded) std.debug.print("unload1s: no unload request /bye-held\n", .{});
    var undestroyed = false;
    for (documents.items) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        if (!dom.document_lifecycle.isDestroyed(entry.document)) {
            std.debug.print("unload1s: frame document {s} not destroyed\n", .{entry.url});
            undestroyed = true;
        }
    }
    try testing.expect(held_unloaded);
    try testing.expect(!undestroyed);
}

test "a navigation fires beforeunload in the frames in shadow trees, and destroys their documents" {
    const fixture = try Fixture.startWith(.destroys_pages);
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    try fixture.browser.navigateTraversable(bc.id, "http://unload1s.test/hd-top.html");
    try fixture.waitIn(bc, "location.pathname === '/hd-top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames(bc, &.{ "/hd-light.html", "/hd-holder.html", "/hd-held.html", "/hd-shadow.html" }, "true");
    var documents: std.ArrayListUnmanaged(FrameDocument) = .empty;
    defer documents.deinit(testing.allocator);
    try collectFrameDocuments(bc, &documents);
    try testing.expectEqual(@as(usize, 4), documents.items.len);

    try fixture.browser.navigateTraversable(bc.id, "http://unload1s.test/b.html");
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    // Every frame heard beforeunload and unload: in the document tree, in a
    // shadow tree, in a frame's shadow tree.
    var missed = false;
    const page = activeRealm(bc) orelse return error.NoRealm;
    inline for ([_][]const u8{ "/before-light", "/before-holder", "/before-held", "/before-shadow" }) |key| {
        const answer = try evaluateIn(page, "String(localStorage.getItem('" ++ key ++ "'))");
        defer testing.allocator.free(answer);
        if (!std.mem.eql(u8, answer, "1")) {
            std.debug.print("unload1s: no beforeunload record {s}\n", .{key});
            missed = true;
        }
    }
    for ([_][]const u8{ "/bye-light", "/bye-holder", "/bye-held", "/bye-shadow" }) |path| {
        if (!try fixture.waitForRequest(path)) {
            std.debug.print("unload1s: no request {s}\n", .{path});
            missed = true;
        }
    }
    // Every frame's document was destroyed, and none of the frames' navigables
    // reads as a top-level traversable now.
    var undestroyed = false;
    for (documents.items) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        if (!dom.document_lifecycle.isDestroyed(entry.document)) {
            std.debug.print("unload1s: frame document {s} not destroyed\n", .{entry.url});
            undestroyed = true;
        }
    }
    try testing.expectEqual(@as(usize, 1), fixture.browser.traversableCount());
    try testing.expect(!missed);
    try testing.expect(!undestroyed);
}

test "a frame in a shadow tree whose parser waits on its container document's script-blocking style sheet runs once the sheet loads" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    try fixture.browser.navigateTraversable(bc.id, "http://unload1s.test/sb-top.html");
    // Each frame's parser stops at its script: its container document's
    // style sheet, which the server holds, is blocking scripts (HTML 4.2.7,
    // "has a style sheet that is blocking scripts" step 4: the container
    // document's set counts for a document whose node navigable has one).
    var turns: usize = 0;
    while (turns < 1000) : (turns += 1) {
        var both = true;
        for ([_][]const u8{ "/sb-light.html", "/sb-shadow.html" }) |path| {
            const realm = frameRealm(bc, path) orelse {
                both = false;
                break;
            };
            if (!try isTrue(realm, "document.getElementById('before') !== null")) both = false;
        }
        if (both) break;
        try fixture.turn(10);
    }
    try testing.expect(turns < 1000);
    try fixture.turn(50);
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/sb-ran-light"));
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/sb-ran-shadow"));
    try testing.expect(try isTrue(frameRealm(bc, "/sb-shadow.html").?, "document.getElementById('after') === null"));

    // The sheet loads: both frames' scripts run - the one in the shadow tree
    // as well as the one in the document tree.
    fixture.server.release("/sb-slow.css");
    try testing.expect(try fixture.waitForRequest("/sb-ran-light"));
    const shadow_ran = try fixture.waitForRequest("/sb-ran-shadow");
    if (!shadow_ran) std.debug.print("unload1s: the shadow-tree frame's script never ran after its container document's style sheet loaded\n", .{});
    try testing.expect(shadow_ran);
}

test "an object element in a shadow tree that shows its content navigable is not showing its fallback: an embed inside it stays inactive" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    // One object in the document tree, one in a shadow tree, each showing a
    // document in its content navigable.
    const made = try fixture.browser.evaluateScript(
        \\var light = Object.assign(document.createElement('object'), {data: '/oc-frame.html'});
        \\document.body.append(light);
        \\var host = document.body.appendChild(document.createElement('div'));
        \\var shadow = Object.assign(document.createElement('object'), {data: '/oc-frame.html'});
        \\host.attachShadow({mode: 'open'}).append(shadow);
        \\1
    );
    made.release();
    var turns: usize = 0;
    while (turns < 1000 and try loadedFrames(bc, "/oc-frame.html") < 2) : (turns += 1) try fixture.turn(10);
    try testing.expect(turns < 1000);

    // HTML 4.8.6: an embed element is potentially active only when it has no
    // ancestor object element that is not showing its fallback content - an
    // object showing its content navigable, in either tree.
    const nested = try fixture.browser.evaluateScript(
        \\light.append(Object.assign(document.createElement('embed'), {src: '/oc-nested-light.html'}));
        \\shadow.append(Object.assign(document.createElement('embed'), {src: '/oc-nested-shadow.html'}));
        \\1
    );
    nested.release();
    // Deliberately a fixed span of real time: nothing must be fetched.
    try fixture.turnFor(300);
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/oc-nested-light.html"));
    const shadow_fetched = fixture.server.count("/oc-nested-shadow.html");
    if (shadow_fetched != 0) std.debug.print("unload1s: the embed inside the shadow-tree object was fetched {d} time(s)\n", .{shadow_fetched});
    try testing.expectEqual(@as(u32, 0), shadow_fetched);
}

test "window.length and window[i] still count only document-tree frames, not the frames in shadow trees" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    try fixture.browser.navigateTraversable(bc.id, "http://unload1s.test/wl-top.html");
    try fixture.waitIn(bc, "location.pathname === '/wl-top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames(bc, &.{ "/kt-light.html", "/kt-shadow.html" }, "ticks > 0");
    // HTML "document-tree child navigables": the shadow tree's frame is the
    // tab's child navigable, but not one of its document-tree child
    // navigables. Chrome 158, Firefox 161 and Safari 27.2 count only
    // document-tree frames: shadow-dom/leaktests/window-frames.html passes
    // 1/1 in all three (wpt.fyi stable aligned runs at 76f161bdd1,
    // 2026-12-04).
    try testing.expectEqual(@as(usize, 2), bc.children.items.len);
    try testing.expect(try isTrue(activeRealm(bc).?, "window.length === 1 && frames.length === 1 && window[0].location.pathname === '/kt-light.html' && window[1] === undefined"));
}
