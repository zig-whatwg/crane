//! HTML "fully active": a Document is fully active when it is the active
//! document of a navigable that is a top-level traversable, or whose
//! container document is fully active. Crane's document activity
//! (dom.document_activity, Document's documentActivity) asks only the
//! document's own navigable - the container chain is implied, because each
//! way a container document stops being fully active also ends or keeps its
//! frames (lane shadowframe1, queue 226; [ruling shadowframe1-2]):
//!
//! - the back/forward cache keeps a page with every descendant navigable's
//!   document and Window (dom.bfcache KeptPage.frames), and the cache is
//!   asked first: inactive, then fully active again when it is restored;
//! - a navigation away unloads the leaving document and its descendants and
//!   destroys them before the new document becomes active ("unload a
//!   document and its descendants", then "activate history entry"): gone;
//! - removing a container discards its navigable and every one inside it
//!   (BrowsingContext.discard): gone.
//!
//! These tests pin that invariant for frames two levels down, in the
//! document tree and in shadow trees, documents and Windows alike: a frame
//! whose container document is not fully active is never called fully
//! active. Chrome 157, Firefox 161 and Safari 27 agree on the script-visible
//! side (crane/shadowframe1-frame-in-inactive-container.html).
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy, so a kept page's responses are HTTP 200. tests/html
//! is one executable: the engine may already be started.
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
const Activity = dom.document_activity.Activity;

const host_url = "http://shadowframe1.test/host.html";

/// A frame document that has loaded once `loaded` is true.
fn frame(comptime body: []const u8) []const u8 {
    return "<!doctype html><title>frame</title>" ++ body ++ "<script>var loaded = true;</script>";
}

/// A script that puts a frame of `src` in a new closed shadow tree of the
/// element with id `host`.
fn shadowFrame(comptime host: []const u8, comptime src: []const u8) []const u8 {
    return "<div id=" ++ host ++ "></div><script>" ++
        "document.getElementById('" ++ host ++ "').attachShadow({mode: 'closed'})" ++
        ".append(Object.assign(document.createElement('iframe'), {src: '" ++ src ++ "'}));" ++
        "</script>";
}

/// A frame holding a frame in its document tree and one in its shadow tree.
const holder = frame("<iframe src=/ca-light.html></iframe>" ++ shadowFrame("in", "/ca-shadow.html"));

/// A page the back/forward cache may keep (no unload handler): the holder
/// in its document tree, and a frame in its own shadow tree.
const kept_top = "<!doctype html><title>top</title>" ++
    "<iframe src=/ca-holder.html></iframe>" ++
    shadowFrame("one", "/ca-top-shadow.html");

const routes = [_]http.Route{
    .{ .path = "/ca-top.html", .content_type = "text/html", .body = kept_top },
    .{ .path = "/ca-holder.html", .content_type = "text/html", .body = holder },
    .{ .path = "/ca-light.html", .content_type = "text/html", .body = frame("") },
    .{ .path = "/ca-shadow.html", .content_type = "text/html", .body = frame("") },
    .{ .path = "/ca-top-shadow.html", .content_type = "text/html", .body = frame("") },
    .{ .path = "/b.html", .content_type = "text/html", .body = "<!doctype html><title>b</title><p>b" },
};

/// The kept page's frames, by path: one level down in the document tree and
/// in a shadow tree, and two levels down (in the holder's document tree and
/// its shadow tree).
const kept_frames = [_][]const u8{ "/ca-holder.html", "/ca-light.html", "/ca-shadow.html", "/ca-top-shadow.html" };

/// The holder's frames, two levels below the host page.
const held_frames = [_][]const u8{ "/ca-light.html", "/ca-shadow.html" };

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
    /// loaded.
    fn waitForFrames(self: *Fixture, bc: *html.BrowsingContext, paths: []const []const u8) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            var all = true;
            for (paths) |path| {
                const realm = frameRealm(bc, path) orelse {
                    all = false;
                    break;
                };
                if (!try isTrue(realm, "document.readyState === 'complete' && globalThis.loaded === true")) all = false;
            }
            if (all) return;
            try self.turn(10);
        }
        return error.FramesNeverLoaded;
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

/// The navigable under `bc` (at any depth) whose active document's path is
/// `path`.
fn frameNavigable(bc: *html.BrowsingContext, path: []const u8) ?*html.BrowsingContext {
    for (bc.children.items) |child| {
        if (activeRealm(child)) |realm| {
            if (realm.documentUrl()) |url| {
                if (std.mem.endsWith(u8, url, path)) return child;
            }
        }
        if (frameNavigable(child, path)) |found| return found;
    }
    return null;
}

fn frameRealm(bc: *html.BrowsingContext, path: []const u8) ?runtime.Context {
    return activeRealm(frameNavigable(bc, path) orelse return null);
}

/// A frame's active document and Window, each held with its slab
/// generation: script runs between the record and the reads, and a freed
/// object is gone.
const FrameObjects = struct {
    path: []const u8,
    document: *runtime.Instance,
    document_generation: u64,
    window: *runtime.Instance,
    window_generation: u64,

    fn of(bc: *html.BrowsingContext, path: []const u8) !FrameObjects {
        const navigable = frameNavigable(bc, path) orelse return error.NoFrame;
        const document: *runtime.Instance = @ptrCast(@alignCast(navigable.getActiveDocument() orelse return error.NoDocument));
        const window: *runtime.Instance = @ptrCast(@alignCast(navigable.getActiveWindow() orelse return error.NoWindow));
        return .{
            .path = path,
            .document = document,
            .document_generation = runtime.SlabAllocator.generationOf(document),
            .window = window,
            .window_generation = runtime.SlabAllocator.generationOf(window),
        };
    }

    /// Whether the document and the Window both read `expected`; prints the
    /// ones that do not.
    fn reads(self: FrameObjects, expected: Activity) bool {
        const document = dom.document_activity.activity(self.document, self.document_generation);
        const window = dom.document_activity.activity(self.window, self.window_generation);
        if (document == expected and window == expected) return true;
        std.debug.print("shadowframe1: {s} document {s}, window {s}, expected {s}\n", .{ self.path, @tagName(document), @tagName(window), @tagName(expected) });
        return false;
    }
};

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

fn isTrue(realm: runtime.Context, source: []const u8) !bool {
    const answer = try evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    return std.mem.eql(u8, answer, "true");
}

fn run(realm: runtime.Context, source: []const u8) !void {
    const answer = try evaluateIn(realm, source);
    testing.allocator.free(answer);
}

/// Every frame of `frames` reads `expected`, document and Window.
fn expectAll(frames: []const FrameObjects, expected: Activity) !void {
    var all = true;
    for (frames) |f| {
        if (!f.reads(expected)) all = false;
    }
    try testing.expect(all);
}

test "the frames of a page the back/forward cache keeps - in its document tree, its shadow tree and a frame's shadow tree - are inactive until it is restored" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    // A noopener popup: alone in its browsing context group, so its page may
    // be kept.
    try run(fixture.browser.getRealm() orelse return error.NoRealm, "window.open('http://shadowframe1.test/ca-top.html', '_blank', 'noopener'); 1");
    var turns: usize = 0;
    while (fixture.popup() == null and turns < 500) : (turns += 1) try fixture.turn(10);
    const bc = fixture.popup() orelse return error.NoPopup;
    try fixture.waitIn(bc, "location.pathname === '/ca-top.html' && document.readyState === 'complete'");
    try fixture.waitForFrames(bc, &kept_frames);
    var frames: [kept_frames.len]FrameObjects = undefined;
    for (kept_frames, &frames) |path, *f| f.* = try FrameObjects.of(bc, path);
    try expectAll(&frames, .fully_active);

    // Away: the page is kept, and so is every frame in it. Each frame's
    // document is still its own navigable's active document; only its
    // container chain says it is not shown.
    try run(activeRealm(bc).?, "location.href = '/b.html'; 1");
    try fixture.waitIn(bc, "location.pathname === '/b.html' && document.readyState === 'complete'");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try expectAll(&frames, .inactive);

    // Back: the page and its frames are fully active again.
    try run(activeRealm(bc).?, "history.back(); 1");
    try fixture.waitIn(bc, "location.pathname === '/ca-top.html' && document.readyState === 'complete'");
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/ca-top.html"));
    try expectAll(&frames, .fully_active);
}

test "a frame whose container's frame navigates away - in the document tree and in a shadow tree - is gone with the container's document" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    const realm = fixture.browser.getRealm() orelse return error.NoRealm;
    try run(realm, "document.body.append(Object.assign(document.createElement('iframe'), {id: 'outer', src: '/ca-holder.html'})); 1");
    try fixture.waitForFrames(bc, &.{ "/ca-holder.html", "/ca-light.html", "/ca-shadow.html" });
    const outer = try FrameObjects.of(bc, "/ca-holder.html");
    var frames: [held_frames.len]FrameObjects = undefined;
    for (held_frames, &frames) |path, *f| f.* = try FrameObjects.of(bc, path);
    try expectAll(&frames, .fully_active);

    // The holder's navigable navigates: its document is replaced, and the
    // frames inside it go with it.
    try run(realm, "document.getElementById('outer').src = '/b.html'; 1");
    try fixture.waitIn(bc, "document.getElementById('outer').contentDocument?.title === 'b' && document.getElementById('outer').contentDocument.readyState === 'complete'");
    try testing.expectEqual(Activity.gone, dom.document_activity.activity(outer.document, outer.document_generation));
    try expectAll(&frames, .gone);
}

test "a frame whose container's frame is removed - in the document tree and in a shadow tree - is gone with it" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const bc = hostBrowsingContext(fixture.browser) orelse return error.NoPage;
    const realm = fixture.browser.getRealm() orelse return error.NoRealm;
    try run(realm, "document.body.append(Object.assign(document.createElement('iframe'), {id: 'outer', src: '/ca-holder.html'})); 1");
    try fixture.waitForFrames(bc, &.{ "/ca-holder.html", "/ca-light.html", "/ca-shadow.html" });
    const outer = try FrameObjects.of(bc, "/ca-holder.html");
    var frames: [held_frames.len]FrameObjects = undefined;
    for (held_frames, &frames) |path, *f| f.* = try FrameObjects.of(bc, path);
    try expectAll(&frames, .fully_active);

    try run(realm, "document.getElementById('outer').remove(); 1");
    try testing.expect(outer.reads(.gone));
    try expectAll(&frames, .gone);
}
