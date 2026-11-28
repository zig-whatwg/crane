//! The bug-finding WPT run's handle gate reads V8's live handles once a
//! file's page has closed (tests/wpt_runner/wpt_browser.zig
//! settleForHandleGate). A service worker the page used keeps running after
//! its page is gone, for its idle timeout (manager.zig idle_timeout_ms,
//! Chromium's 30 s), so the reading counted its agent as a leak and could not
//! settle - 549 files of the worklist (tools/wpt_handle_unsettled.txt).
//! Chromium's web-test harness ends a test's service workers before its leak
//! detector counts (content/web_test/browser/web_test_control_host.cc
//! OnTestFinished -> ServiceWorkerContext::ClearAllServiceWorkersForTest ->
//! service_worker_context_core.cc ClearAllServiceWorkersHelper::
//! DidGetAllRegistrations: StopWorker on every live version that is starting
//! or running). Crane's settle does the same through
//! dom.service_worker_clients.terminateRunning: "Terminate Service Worker" for
//! every service worker the Browser's manager runs (Service Workers 2.1.1: a
//! user agent may terminate a service worker at any time it has no event to
//! handle) - the step the idle timeout takes, taken now. It unregisters
//! nothing: the registration stays, and its worker starts again for its next
//! event (Run Service Worker).
//!
//! The script fetch is the test's (no network): the manager's host fetches
//! from a table, and starts and dispatches with the real host (run.zig), as
//! browser_end_test.zig does.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");
const sw = @import("service_worker");
const registry = sw.registry;

const origin = "https://sw-settle.test";
const script = "self.addEventListener('message', e => e.source.postMessage('pong:' + e.data));";

const test_host: sw.manager.Host = .{
    .fetch = tableFetch,
    .start = sw.run.host.start,
    .dispatch = sw.run.host.dispatch,
    .post_message = sw.run.host.post_message,
    .dispatch_fetch = sw.run.host.dispatch_fetch,
};

fn tableFetch(manager: *sw.Manager, plan: *const registry.FetchPlan) registry.FetchOutcome {
    var outcome: registry.FetchOutcome = .{ .has_updated_resources = true, .checked_network = true };
    const allocator = manager.allocator;
    const url = allocator.dupe(u8, plan.script_url) catch return .{ .failure = .network };
    const body = allocator.dupe(u8, script) catch return .{ .failure = .network };
    const content_type = allocator.dupe(u8, "text/javascript") catch return .{ .failure = .network };
    outcome.resources.append(allocator, .{ .url = url, .body = body, .content_type = content_type }) catch return .{ .failure = .network };
    return outcome;
}

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

/// Turn the loop until `source` is true: a condition, never wall time.
fn waitFor(browser: *browser_mod.Browser, source: []const u8) !void {
    var turns: usize = 0;
    while (turns < 3000) : (turns += 1) {
        if (try truthy(browser, source)) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

/// Turn the loop until the manager runs `want` service workers.
fn waitForRunning(browser: *browser_mod.Browser, manager: *sw.Manager, want: usize) !void {
    var turns: usize = 0;
    while (turns < 3000) : (turns += 1) {
        if (manager.runningCount() == want) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("timed out waiting for {d} running service worker(s); {d} run\n", .{ want, manager.runningCount() });
    return error.TimedOut;
}

/// A page of the test origin, loaded without a fetch.
fn openPage(browser: *browser_mod.Browser, comptime path: []const u8) !void {
    try browser.navigateWithOptions(origin ++ path, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><body></body>", .{ .base_url = origin ++ path });
    try waitFor(browser, "document.readyState === 'complete'");
}

/// What the settle does for the service workers (wpt_browser.zig): ended
/// once the page is closed. Absent before lane hsettle1.
fn terminateRunning(browser: *browser_mod.Browser) usize {
    if (comptime !@hasDecl(dom.service_worker_clients, "terminateRunning")) return 0;
    return dom.service_worker_clients.terminateRunning(browser.scope);
}

test "after its page closed, an idle service worker runs until terminateRunning ends it; its registration stays and it starts again for its next event" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try openPage(browser, "/page.html");
    const realm = browser.getRealm() orelse return error.NoRealm;
    const manager = sw.Manager.of(realm) orelse return error.NoManager;
    manager.host = &test_host;
    // The idle timeout cannot end the worker within this test: only
    // terminateRunning can.
    manager.idle_timeout_ms = 10 * 60_000;

    const started = try browser.evaluateScript(
        \\globalThis.state = "none";
        \\navigator.serviceWorker.register("/sw.js", { scope: "/" }).then(r => {
        \\  const w = r.installing || r.waiting || r.active;
        \\  if (w.state === "activated") { globalThis.state = "activated"; return; }
        \\  w.addEventListener("statechange", () => { if (w.state === "activated") globalThis.state = "activated"; });
        \\}, e => { globalThis.state = "rejected " + e.name; });
    );
    started.release();
    try waitFor(browser, "globalThis.state === 'activated'");
    try waitForRunning(browser, manager, 1);

    // The settle closes the file's page: a fresh top-level traversable on
    // about:blank replaces it. Its idle worker keeps running past the
    // settle's bound (80 turns of 25 ms).
    try browser.navigateWithOptions("about:blank", .window, .{ .skip_load = true });
    var round: usize = 0;
    while (round < 80) : (round += 1) _ = try browser.runEventLoopBlocking(25);
    try testing.expectEqual(@as(usize, 1), manager.runningCount());

    // Ended now, as Chromium's harness stops every running version; its end
    // comes back through the job thread.
    try testing.expectEqual(@as(usize, 1), terminateRunning(browser));
    try waitForRunning(browser, manager, 0);
    // Nothing was unregistered.
    try testing.expectEqual(@as(usize, 1), dom.service_worker_clients.registrationCount(browser.scope));
    // Nothing is left to end.
    try testing.expectEqual(@as(usize, 0), terminateRunning(browser));

    // The registration's next event starts its worker again (Run Service
    // Worker): a message from a new page is answered.
    try openPage(browser, "/again.html");
    const asked = try browser.evaluateScript(
        \\globalThis.reply = "none";
        \\navigator.serviceWorker.onmessage = e => { globalThis.reply = e.data; };
        \\navigator.serviceWorker.getRegistration("/").then(r => r.active.postMessage("again"));
    );
    asked.release();
    try waitFor(browser, "globalThis.reply === 'pong:again'");
    try testing.expectEqual(@as(usize, 1), manager.runningCount());
}
