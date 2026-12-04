//! HTML 8.1.7.2 "queue a global task" and "queue an element task"
//! (runtime.global_tasks, lane queuetask1): a task queued given a Window
//! global names the Window as its document (runtime.EventLoopTask.document),
//! so the window event loop
//!   - keeps it while the back/forward cache holds the page, and runs it at
//!     the restore ("a task is runnable if its document is either null or
//!     fully active", 8.1.7.1; the first runnable task is taken, 8.1.7.3
//!     step 2.3);
//!   - drops it when the page leaves the cache, and when its frame is
//!     removed ("destroy a document" step 5: "remove any tasks whose
//!     document is document from any task queue (without running those
//!     tasks)");
//!   - records its time for Long Animation Frames (8.1.7.3 step 2.4,
//!     "record task start time" given the task's document) - a long task
//!     that runs no script completes a frame only when its document is
//!     named.
//! An element task (dom.element_tasks) queues a global task given the
//! relevant global of the element's node document ([ruling queuetask1-3]).
//!
//! Pages come from a loopback HTTP server through the Browser's proxy: a
//! page the back/forward cache keeps needs an HTTP 200 response.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
const BackForwardCache = browser_mod.back_forward_cache.BackForwardCache;
const global_tasks = runtime.global_tasks;

const host_url = "http://qt1.test/host.html";

fn page(comptime name: []const u8) []const u8 {
    return "<!doctype html><title>" ++ name ++ "</title><p>" ++ name;
}

const routes = [_]http.Route{
    .{ .path = "/a.html", .content_type = "text/html", .body = page("a") },
    .{ .path = "/b.html", .content_type = "text/html", .body = page("b") },
    .{ .path = "/c.html", .content_type = "text/html", .body = page("c") },
};

/// A task that counts whether it ran or was dropped.
const Probe = struct {
    ran: u32 = 0,
    dropped: u32 = 0,
    /// Milliseconds the task sleeps when it runs: work that runs no script.
    sleep_ms: u32 = 0,

    fn run(data: ?*anyopaque) void {
        const self: *Probe = @ptrCast(@alignCast(data.?));
        self.ran += 1;
        if (self.sleep_ms != 0) testing.io.sleep(.fromMilliseconds(self.sleep_ms), .awake) catch {};
    }

    fn drop(data: ?*anyopaque) void {
        const self: *Probe = @ptrCast(@alignCast(data.?));
        self.dropped += 1;
    }

    fn queueGlobal(self: *Probe, global: *runtime.Instance) !void {
        try global_tasks.queueGlobalTask(global, .dom_manipulation, run, self, drop);
    }
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start(config: browser_mod.BrowserConfig) !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        var with_proxy = config;
        with_proxy.snapshot_path = "";
        with_proxy.proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } };
        self.browser = try Browser.init(testing.allocator, with_proxy);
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

    fn cached(self: *Fixture) usize {
        const cache = self.browser.scope.existing(BackForwardCache) orelse return 0;
        return cache.count();
    }

    fn turn(self: *Fixture, ms: u64) !void {
        _ = try self.browser.runEventLoopBlocking(ms);
    }

    /// Open `path` in a noopener popup (an opener would keep its pages out
    /// of the cache) and wait for it to load: the popup's browsing context.
    fn openPopup(self: *Fixture, comptime path: []const u8) !*html.BrowsingContext {
        const opened = try self.browser.evaluateScript("window.open('http://qt1.test" ++ path ++ "', '_blank', 'noopener')");
        opened.release();
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            if (self.popup()) |bc| {
                if (try shows(bc, path)) return bc;
            }
            try self.turn(10);
        }
        return error.TimedOut;
    }

    /// The Browser's one top-level browsing context besides the host page's.
    fn popup(self: *Fixture) ?*html.BrowsingContext {
        const realm = self.browser.getRealm() orelse return null;
        const navigables = dom.browser_state.navigablesOf(realm) orelse return null;
        const host_window = global_tasks.relevantGlobal(hostDocument(self.browser) orelse return null) orelse return null;
        const host_bc = dom.browser_state.browsingContextOf(host_window);
        for (navigables.contexts()) |bc| {
            if (bc.parent != null or bc.orphaned or bc.is_closed) continue;
            if (host_bc != null and bc == host_bc.?) continue;
            return bc;
        }
        return null;
    }

    /// Run `source` in `bc`'s active realm, then turn the loop until `bc`
    /// shows `path`.
    fn goTo(self: *Fixture, bc: *html.BrowsingContext, comptime source: []const u8, comptime path: []const u8) !void {
        const realm = activeRealm(bc) orelse return error.NoRealm;
        const ran = try evaluateIn(realm, source);
        testing.allocator.free(ran);
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            try self.turn(10);
            if (try shows(bc, path)) {
                // The commit's own tasks (pageshow and the like) run first.
                try self.turn(20);
                return;
            }
        }
        return error.TimedOut;
    }
};

fn hostDocument(browser: *Browser) ?*runtime.Instance {
    const held = browser.evaluateScript("document") catch return null;
    defer held.release();
    const realm = browser.getRealm() orelse return null;
    return engine.convertToPlatformObject(realm, held.borrow());
}

fn activeWindow(bc: *html.BrowsingContext) ?*runtime.Instance {
    return @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
}

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    return (activeWindow(bc) orelse return null).ctx;
}

/// Whether `bc` shows a loaded document at `path`.
fn shows(bc: *html.BrowsingContext, comptime path: []const u8) !bool {
    const realm = activeRealm(bc) orelse return false;
    const answer = try evaluateIn(realm, "document.readyState === 'complete' && location.pathname === '" ++ path ++ "'");
    defer testing.allocator.free(answer);
    return std.mem.eql(u8, answer, "true");
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

/// The platform object `source` evaluates to in the host page. Script must
/// keep it alive (a global names it): the instance is borrowed.
fn hostObject(browser: *Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

/// Turn `browser`'s loop until `source` answers true in the host page.
fn waitFor(browser: *Browser, source: []const u8) !void {
    var turns: usize = 0;
    while (turns < 1000) : (turns += 1) {
        const held = try browser.evaluateScript(source);
        defer held.release();
        const realm = browser.getRealm() orelse return error.NoRealm;
        if (engine.toBoolean(realm, held.borrow())) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

test "a global task of a cached page's Window waits while the page is cached, and runs at its restore" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const bc = try fixture.openPopup("/a.html");
    const window_a = activeWindow(bc).?;
    try fixture.goTo(bc, "location.href = '/b.html'", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    var probe: Probe = .{};
    try probe.queueGlobal(window_a);
    try fixture.turn(50);
    // Its document is not fully active: the task waits, neither run nor dropped.
    try testing.expectEqual(@as(u32, 0), probe.ran);
    try testing.expectEqual(@as(u32, 0), probe.dropped);

    try fixture.goTo(bc, "history.back()", "/a.html");
    try testing.expectEqual(window_a, activeWindow(bc).?);
    try testing.expectEqual(@as(u32, 1), probe.ran);
    try testing.expectEqual(@as(u32, 0), probe.dropped);
}

test "a global task of a page that leaves the cache is dropped, never run" {
    const fixture = try Fixture.start(.{ .back_forward_cache_size = 1 });
    defer fixture.stop();
    const bc = try fixture.openPopup("/a.html");
    const window_a = activeWindow(bc).?;
    try fixture.goTo(bc, "location.href = '/b.html'", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    var probe: Probe = .{};
    try probe.queueGlobal(window_a);
    try fixture.turn(20);
    try testing.expectEqual(@as(u32, 0), probe.ran);

    // The cache holds one page: B's arrival evicts A, and A is destroyed.
    try fixture.goTo(bc, "location.href = '/c.html'", "/c.html");
    try fixture.turn(20);
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try testing.expectEqual(@as(u32, 0), probe.ran);
    try testing.expectEqual(@as(u32, 1), probe.dropped);
}

test "an element task of a removed frame's element is dropped, never run" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const browser = fixture.browser;
    // The iframe's load event, as a page waits for its frame: until then its
    // contentDocument is the initial about:blank, which the srcdoc document
    // replaces (lane docclose1's finding). A srcdoc iframe fires no
    // synchronous load for its initial about:blank, so the listener added in
    // the same script cannot miss the first load.
    _ = try browser.evaluateScript("var frameLoaded = false; document.body.innerHTML = \"<iframe id=f srcdoc='<p>frame'></iframe>\"; document.getElementById('f').addEventListener('load', () => { frameLoaded = true; }, { once: true });");
    try waitFor(browser, "frameLoaded && document.getElementById('f').contentDocument.URL === 'about:srcdoc'");
    const element = try hostObject(browser, "globalThis.qt1Element = document.getElementById('f').contentDocument.body");

    var probe: Probe = .{};
    try dom.element_tasks.queueElementTask(element, .dom_manipulation, Probe.run, &probe, Probe.drop);
    // In the same task: the frame's navigable is destroyed, and its document.
    _ = try browser.evaluateScript("document.getElementById('f').remove()");
    try loop_settle.settle(browser);
    try testing.expectEqual(@as(u32, 0), probe.ran);
    try testing.expectEqual(@as(u32, 1), probe.dropped);
}

test "an element task of a fully active frame's element runs" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const browser = fixture.browser;
    // The iframe's load event, as a page waits for its frame: until then its
    // contentDocument is the initial about:blank, which the srcdoc document
    // replaces (lane docclose1's finding). A srcdoc iframe fires no
    // synchronous load for its initial about:blank, so the listener added in
    // the same script cannot miss the first load.
    _ = try browser.evaluateScript("var frameLoaded = false; document.body.innerHTML = \"<iframe id=f srcdoc='<p>frame'></iframe>\"; document.getElementById('f').addEventListener('load', () => { frameLoaded = true; }, { once: true });");
    try waitFor(browser, "frameLoaded && document.getElementById('f').contentDocument.URL === 'about:srcdoc'");
    const element = try hostObject(browser, "globalThis.qt1Element = document.getElementById('f').contentDocument.body");

    var probe: Probe = .{};
    try dom.element_tasks.queueElementTask(element, .dom_manipulation, Probe.run, &probe, Probe.drop);
    try loop_settle.settle(browser);
    try testing.expectEqual(@as(u32, 1), probe.ran);
    try testing.expectEqual(@as(u32, 0), probe.dropped);
}

test "a 60 ms global task that runs no script completes a long animation frame of its Window's document" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const browser = fixture.browser;
    try loop_settle.settle(browser);
    const document = hostDocument(browser).?;
    const window = global_tasks.relevantGlobal(document).?;
    const before = dom.frame_timing.completedFrames(document).len;

    var probe: Probe = .{ .sleep_ms = 60 };
    try probe.queueGlobal(window);
    try loop_settle.settle(browser);
    try testing.expectEqual(@as(u32, 1), probe.ran);
    // "Record task start time" given the task's document, and its end: a
    // frame of 50 ms or more, with no rendering update coming, completes at
    // the task's end (Long Animation Frames 3.2.1).
    try testing.expect(dom.frame_timing.completedFrames(document).len > before);
}

test "relevantGlobal: a frame's element and a frame's document have the frame's Window" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const browser = fixture.browser;
    // The iframe's load event, as a page waits for its frame: until then its
    // contentDocument is the initial about:blank, which the srcdoc document
    // replaces (lane docclose1's finding). A srcdoc iframe fires no
    // synchronous load for its initial about:blank, so the listener added in
    // the same script cannot miss the first load.
    _ = try browser.evaluateScript("var frameLoaded = false; document.body.innerHTML = \"<iframe id=f srcdoc='<p>frame'></iframe>\"; document.getElementById('f').addEventListener('load', () => { frameLoaded = true; }, { once: true });");
    try waitFor(browser, "frameLoaded && document.getElementById('f').contentDocument.URL === 'about:srcdoc'");
    const frame_window = try hostObject(browser, "globalThis.qt1Window = document.getElementById('f').contentWindow");
    const frame_document = try hostObject(browser, "globalThis.qt1Document = document.getElementById('f').contentDocument");
    const element = try hostObject(browser, "globalThis.qt1Element = qt1Document.body");
    try testing.expectEqual(frame_window, global_tasks.relevantGlobal(element).?);
    try testing.expectEqual(frame_window, global_tasks.relevantGlobal(frame_document).?);
    try testing.expectEqual(frame_window, global_tasks.relevantGlobal(frame_window).?);
    try testing.expect(hostDocument(browser).? != frame_document);
}
