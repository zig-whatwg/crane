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
/// beforeunload sends one of `before`.
fn handlerFrame(comptime bye: []const u8, comptime before: []const u8, comptime body: []const u8) []const u8 {
    return "<!doctype html><title>frame</title>" ++ body ++ "<script>" ++
        "addEventListener('unload', () => fetch('" ++ bye ++ "', {keepalive: true}).catch(() => {}));" ++
        "addEventListener('beforeunload', () => fetch('" ++ before ++ "', {keepalive: true}).catch(() => {}));" ++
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
    .{ .path = "/before-light", .content_type = "text/plain", .body = "b" },
    .{ .path = "/before-shadow", .content_type = "text/plain", .body = "b" },
    .{ .path = "/before-holder", .content_type = "text/plain", .body = "b" },
    .{ .path = "/before-held", .content_type = "text/plain", .body = "b" },
};

/// The kept page's frames, by path.
const kept_frames = [_][]const u8{ "/kt-light.html", "/kt-holder.html", "/kt-held.html", "/kt-shadow.html" };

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
    /// once, or `ms` of turns have passed.
    fn waitForRequest(self: *Fixture, path: []const u8, ms: usize) !bool {
        var turned: usize = 0;
        while (turned < ms) : (turned += 10) {
            if (self.server.count(path) > 0) return true;
            try self.turn(10);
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
    try testing.expect(try fixture.waitForRequest("/bye-holder", 3000));
    const held_unloaded = try fixture.waitForRequest("/bye-held", 1000);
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
    const fixture = try Fixture.start();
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
    for ([_][]const u8{ "/before-light", "/before-holder", "/before-held", "/before-shadow", "/bye-light", "/bye-holder", "/bye-held", "/bye-shadow" }) |path| {
        if (!try fixture.waitForRequest(path, 1000)) {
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
