//! The WPT handle gate's settle clears an extended-lifetime shared worker's
//! suspension timer too (lane smallrt1, queue 55).
//!
//! A shared worker made with extendedLifetime is "in extended lifetime" for
//! the extended lifetime shared worker timeout after its last owner stopped
//! being fully active (HTML "run a worker", "in extended lifetime" step 5):
//! when the back/forward cache keeps its every owner, its suspension waits
//! for that timeout (worker_host.zig ExtendedInactive, 10 s on its Browser's
//! window loop). The bug-finding run's settle (tests/wpt_runner/
//! wpt_browser.zig settleForHandleGate) evicts the cached pages and closes
//! every orphaned shared worker with its orphan timer
//! (SharedWorkerManager.closeOrphansNow, lane hsettle1) - but the suspension
//! timer, which the manager never knew of, stayed armed for its 10 s: the
//! loop had pending work past the settle's bound (80 turns of 25 ms).
//!
//! Here the settle's steps run on a Browser whose noopener popup kept such a
//! page in the cache: every page evicted, the orphans closed, then the loop
//! must go quiet within the settle's bound.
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

const host_url = "http://swsettle.test/host.html";

const routes = [_]http.Route{
    .{ .path = "/ext.html", .content_type = "text/html", .body = "<!doctype html><title>ext</title><script>" ++
        "var answered = false;" ++
        "var s = new SharedWorker('/ext.js', { extendedLifetime: true });" ++
        "s.port.onmessage = () => { answered = true; };" ++
        "s.port.postMessage('ping');" ++
        "</script>" },
    .{ .path = "/ext.js", .content_type = "text/javascript", .body = "onconnect = e => { const p = e.ports[0]; p.onmessage = () => p.postMessage('pong'); };" },
    .{ .path = "/b.html", .content_type = "text/html", .body = "<!doctype html><title>b</title>" },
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

fn hostWindow(browser: *Browser) ?*runtime.Instance {
    const realm = browser.getRealm() orelse return null;
    const record = realm.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

/// The noopener popup, once it exists.
fn popup(browser: *Browser) ?*html.BrowsingContext {
    const realm = browser.getRealm() orelse return null;
    const navigables = dom.browser_state.navigablesOf(realm) orelse return null;
    const host_bc = if (hostWindow(browser)) |w| dom.browser_state.browsingContextOf(w) else null;
    for (navigables.contexts()) |bc| {
        if (bc.parent != null or bc.orphaned or bc.is_closed) continue;
        if (host_bc != null and bc == host_bc.?) continue;
        return bc;
    }
    return null;
}

/// Turn the loop until the popup's active document answers `source` true.
fn waitInPopup(browser: *Browser, source: []const u8) !*html.BrowsingContext {
    for (0..1000) |_| {
        if (popup(browser)) |bc| {
            if (activeRealm(bc)) |realm| {
                if (try isTrue(realm, source)) return bc;
            }
        }
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("timed out waiting in the popup for: {s}\n", .{source});
    return error.TimedOut;
}

fn cached(browser: *Browser) usize {
    const cache = browser.scope.existing(BackForwardCache) orelse return 0;
    return cache.count();
}

test "the settle's steps leave no extended-lifetime timer of a shared worker whose owner the cache kept" {
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } } });
    defer browser.deinit();
    try browser.navigateWithOptions(host_url, .window, .{ .skip_load = true });
    const host = browser.current_context orelse return error.NoPage;
    try host.loadHTML("<!doctype html><p>host", .{ .base_url = host_url });

    const opened = try browser.evaluateScript("window.open('http://swsettle.test/ext.html', '_blank', 'noopener')");
    opened.release();
    const bc = try waitInPopup(browser, "location.pathname === '/ext.html' && answered === true");
    // Its page is kept: the worker's only owner is not fully active, and its
    // suspension waits for the extended lifetime timeout.
    const left = try evaluateIn(activeRealm(bc).?, "location.href = '/b.html'");
    testing.allocator.free(left);
    _ = try waitInPopup(browser, "location.pathname === '/b.html' && document.readyState === 'complete'");
    for (0..20) |_| {
        if (cached(browser) == 1) break;
        _ = try browser.runEventLoopBlocking(10);
    }
    try testing.expectEqual(@as(usize, 1), cached(browser));

    // The settle's steps: every page evicted (its navigation does it), then
    // the orphans closed with their timers.
    browser_mod.back_forward_cache.evictAllIn(browser.scope);
    for (0..5) |_| _ = try browser.runEventLoopBlocking(10);
    const manager = browser.scope.existing(html.worker_host.SharedWorkerManager) orelse return error.NoManager;
    try testing.expectEqual(@as(usize, 1), manager.closeOrphansNow());

    // The loop goes quiet within the settle's bound.
    const loop = browser.event_loop orelse return error.NoLoop;
    var rounds: usize = 0;
    while (loop.hasPendingWork() and rounds < 80) : (rounds += 1) _ = try browser.runEventLoopBlocking(25);
    if (loop.hasPendingWork()) {
        std.debug.print("the loop still has pending work after {d} rounds\n", .{rounds});
        return error.Unsettled;
    }
}
