//! A service worker DevTools is attached to is not ended for being idle, and
//! a start DevTools held is timed again from its detach (lane cdpworker1
//! F3a, GH #87, ruling cdpworker1-6): Chromium's ServiceWorkerVersion::
//! SetDevToolsAttached(true) clears the start timer (ClearTick(&start_time_))
//! and the request expirations, and its OnRequestTermination refuses an idle
//! termination while DevTools is attached ("the service worker won't be
//! terminated if DevTools is attached"); SetDevToolsAttached(false) restarts
//! the start timer of a worker still starting (RestartTick(&start_time_))
//! and the request expirations (content/browser/service_worker/
//! service_worker_version.cc, Chromium 157.0.8103.78, BSD-3: the behaviour
//! reproduced, not the code). Crane's manager.zig has a 30 s idle timeout
//! and a 5 min start timeout (Chromium's): a worker held for the debugger,
//! or an attached one a client inspects, would otherwise be ended under it.
//!
//! The script fetch is the test's (no network), as
//! hsettle1_terminate_running_test.zig does; start and dispatch are the real
//! host's (run.zig). The flag is set as the worker's DevTools sessions set it
//! (Manager.setDevToolsAttached).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const sw = @import("service_worker");
const registry = sw.registry;

const origin = "https://sw-devtools.test";
/// Its registrations' storage key, serialized (storage.StorageKey.serialize:
/// origin, top-level site, no cross-site ancestor).
const storage_key = origin ++ " " ++ origin ++ " 0";

const idle_script = "self.addEventListener('message', e => e.source.postMessage('pong:' + e.data));";
/// A script whose evaluation never ends: its worker stays starting.
const endless_script = "for (;;) {}";

fn tableFetchOf(comptime body: []const u8) fn (*sw.Manager, *const registry.FetchPlan) registry.FetchOutcome {
    return struct {
        fn fetch(manager: *sw.Manager, plan: *const registry.FetchPlan) registry.FetchOutcome {
            var outcome: registry.FetchOutcome = .{ .has_updated_resources = true, .checked_network = true };
            const allocator = manager.allocator;
            const url = allocator.dupe(u8, plan.script_url) catch return .{ .failure = .network };
            const text = allocator.dupe(u8, body) catch return .{ .failure = .network };
            const content_type = allocator.dupe(u8, "text/javascript") catch return .{ .failure = .network };
            outcome.resources.append(allocator, .{ .url = url, .body = text, .content_type = content_type }) catch return .{ .failure = .network };
            return outcome;
        }
    }.fetch;
}

fn hostServing(comptime body: []const u8) sw.manager.Host {
    return .{
        .fetch = tableFetchOf(body),
        .start = sw.run.host.start,
        .dispatch = sw.run.host.dispatch,
        .post_message = sw.run.host.post_message,
        .dispatch_fetch = sw.run.host.dispatch_fetch,
    };
}

const idle_host = hostServing(idle_script);
const endless_host = hostServing(endless_script);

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

fn openPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(origin ++ "/page.html", .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><body></body>", .{ .base_url = origin ++ "/page.html" });
    try waitFor(browser, "document.readyState === 'complete'");
}

/// The id of the registration's worker in `slot` (its scope "/"), once it
/// has one.
fn workerIdIn(browser: *browser_mod.Browser, manager: *sw.Manager, comptime slot: enum { active }) !u64 {
    var turns: usize = 0;
    while (turns < 3000) : (turns += 1) {
        const infos = try manager.registrationsOf(testing.allocator, storage_key);
        defer {
            for (infos) |*info| info.deinit(testing.allocator);
            testing.allocator.free(infos);
        }
        for (infos) |info| {
            const worker = @field(info, @tagName(slot)) orelse continue;
            return worker.id;
        }
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

/// Turn the loop for `rounds` rounds of `ms`: long past a short timeout
/// that must NOT end the worker (each round is many of its periods).
fn turnFor(browser: *browser_mod.Browser, rounds: usize, ms: u32) !void {
    var round: usize = 0;
    while (round < rounds) : (round += 1) _ = try browser.runEventLoopBlocking(ms);
}

test "F3a 12: an idle service worker DevTools is attached to is not ended by its idle timeout; once detached, its idle timeout ends it" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try openPage(browser);
    const realm = browser.getRealm() orelse return error.NoRealm;
    const manager = sw.Manager.of(realm) orelse return error.NoManager;
    manager.host = &idle_host;
    // No idle end while the worker is installed and activated.
    manager.idle_timeout_ms = 10 * 60_000;

    const started = try browser.evaluateScript(
        \\globalThis.state = "none";
        \\globalThis.reply = "none";
        \\navigator.serviceWorker.onmessage = e => { globalThis.reply = e.data; };
        \\navigator.serviceWorker.register("/sw.js", { scope: "/" }).then(r => {
        \\  const w = r.installing || r.waiting || r.active;
        \\  if (w.state === "activated") { globalThis.state = "activated"; return; }
        \\  w.addEventListener("statechange", () => { if (w.state === "activated") globalThis.state = "activated"; });
        \\}, e => { globalThis.state = "rejected " + e.name; });
    );
    started.release();
    try waitFor(browser, "globalThis.state === 'activated'");
    try waitForRunning(browser, manager, 1);
    const worker_id = try workerIdIn(browser, manager, .active);

    // A session attaches; the idle timeout gets short; an event makes the
    // worker busy, then idle again - and its idle check comes and goes.
    manager.setDevToolsAttached(worker_id, true);
    manager.idle_timeout_ms = 20;
    const asked = try browser.evaluateScript("navigator.serviceWorker.getRegistration('/').then(r => r.active.postMessage('one'));");
    asked.release();
    try waitFor(browser, "globalThis.reply === 'pong:one'");
    try turnFor(browser, 40, 25);
    try testing.expectEqual(@as(usize, 1), manager.runningCount());

    // Detached: the idle timeout applies again (Chromium's renderer asks
    // again after another idle period), and ends it.
    manager.setDevToolsAttached(worker_id, false);
    try waitForRunning(browser, manager, 0);
}

test "F3a 12: a service worker still starting when DevTools detaches is timed from the detach: its start timeout then ends it" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try openPage(browser);
    const realm = browser.getRealm() orelse return error.NoRealm;
    const manager = sw.Manager.of(realm) orelse return error.NoManager;
    manager.host = &endless_host;
    // The first start timer cannot end it within the test.
    manager.start_timeout_ms = 10 * 60_000;

    const started = try browser.evaluateScript(
        \\globalThis.state = "none";
        \\navigator.serviceWorker.register("/sw.js", { scope: "/" }).then(() => { globalThis.state = "resolved"; }, e => { globalThis.state = "rejected " + e.name; });
    );
    started.release();
    try waitForRunning(browser, manager, 1);
    // Its script never finishes evaluating: it is in no registration slot
    // yet (Install sets installing). The manager's one running worker is
    // it - read after runningCount took the manager's lock, and nothing
    // starts or ends a worker meanwhile.
    const worker_id = manager.running.items[0].worker_id;

    // Attached while it starts (a session held it, or inspects it); the
    // timeout gets short; the detach restarts the start timer with it.
    manager.setDevToolsAttached(worker_id, true);
    manager.start_timeout_ms = 30;
    try turnFor(browser, 10, 10);
    try testing.expectEqual(@as(usize, 1), manager.runningCount());
    manager.setDevToolsAttached(worker_id, false);
    // Its evaluation never ends: the restarted timer terminates it, and the
    // registration's Update fails.
    try waitForRunning(browser, manager, 0);
    try waitFor(browser, "globalThis.state !== 'none'");
}
