//! Lane keepdrop1 (GitHub #136, [ruling keepdrop1-1]): what a Worker, a
//! SharedWorker or a MessagePort holds for its pending activity ends with its
//! document's destruction - not with a task that would have run later - so
//! the tasks other threads post to such an object's page (a port's
//! notification, a worker's error report or start) can be global tasks of its
//! Window: kept while the page is cached, dropped once it is gone, freeing
//! only their bytes.
//!
//! The browsers end the hold at the owner context's destruction, never by
//! running the tasks in flight: Blink's ActiveScriptWrappableManager ignores
//! HasPendingActivity() once IsContextDestroyed()
//! (active_script_wrappable_manager.cc ScriptWrappableIsActive), and
//! DedicatedWorker::ContextDestroyed terminates (asked_to_terminate_);
//! WebKit's generated isReachableFromOpaqueRoots asks
//! `!isContextStopped() && hasPendingActivity()`, and Worker::stop
//! terminates.
//!
//! What each test counts: live slab slots of the interface after gc, read
//! from the slab, so an object whose teardown never ran still counts (and a
//! release of a keep that no longer exists is an error log, decision D9,
//! fatal in a unit test). The REDs hold the removed frame's Window, so its
//! realm lives on: at main a keep that ended only after the frame's realm
//! was detached left its object retained from the detached global
//! (wrapper_cache syncEntry: a detached cache keeps what it held strongly,
//! and a later release does not let go) - live 1 where 0 is right:
//! - a Worker whose message was in flight (its keep waited for its worker's
//!   end and an outside queue no task would empty);
//! - a Worker whose start failure's task was dropped with the frame (that
//!   task's run was the only release);
//! - a SharedWorker whose start was reported while its frame went (released
//!   by that report, after the detach);
//! - a Worker whose error report reached a removed owner (released at its
//!   worker's end, after the detach).
//! The GUARDs pass at main and pin the conversion: a Worker of a removed
//! frame nobody holds (no unmatched release when its realm goes), a
//! SharedWorker removed before its connect ran, a port message to a removed
//! frame, and a worker posting while its frame goes (under
//! -Dsanitize-thread by the verify step).
//!
//! Each test runs on a thread of its own (a Browser's agent belongs to the
//! thread that made it) and on std.testing.allocator. tests/html is one
//! executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

fn openPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    try loop_settle.settle(browser);
    return browser;
}

/// Live slab slots of `browser` whose interface is `name`.
fn liveOf(browser: *browser_mod.Browser, name: []const u8) usize {
    var count: usize = 0;
    var live_slots = browser.scope.slab.iterateLive();
    while (live_slots.next()) |instance| {
        if (std.mem.eql(u8, instance.vtable.name, name)) count += 1;
    }
    return count;
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(source);
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source`, evaluated in the page, ToString'd, equals `expected`.
fn expectPage(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const text = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

/// Collect, and let what a collection queues (realm ends, teardowns) run,
/// a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..4) |_| {
        try run(browser, "TestUtils.gc(); TestUtils.gc();");
        try loop_settle.settle(browser);
    }
}

/// Wait - without turning the page's loop - until another thread has posted
/// a task to it: the condition, not a time (tests/AGENTS.md).
fn waitForPost(browser: *browser_mod.Browser) !void {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const sink = loop.taskSink();
    var waited_ms: u64 = 0;
    while (!sink.hasPosted()) : (waited_ms += 1) {
        if (waited_ms >= loop_settle.bound_ms) return error.TimedOut;
        std.Io.sleep(std.testing.io, .fromMilliseconds(1), .awake) catch {};
    }
}

/// A frame of the page, and its Window kept by the parent (`fw`) when
/// `hold_window`: the removed frame's realm then lives on, so what is
/// collected is the object alone, never its realm with it.
fn frameScript(comptime hold_window: bool) []const u8 {
    return "globalThis.heard = 0;" ++
        "globalThis.f = document.body.appendChild(document.createElement('iframe'));" ++
        (if (hold_window) "globalThis.fw = f.contentWindow;" else "") ++
        "globalThis.w0 = f.contentWindow;";
}

// ============================================================================
// REDs: a Worker's keep outlived its document
// ============================================================================

fn workerMessageInFlight(comptime hold_window: bool) !void {
    const browser = try openPage();
    defer browser.deinit();
    // The worker posts as soon as it runs: its notification goes to the
    // page's loop (the outside port is enabled in the constructor).
    try run(browser, comptime frameScript(hold_window) ++
        "{ const w = new w0.Worker('data:text/javascript,postMessage(1)'); w.onmessage = () => { heard++; }; }" ++
        "w0 = null;");
    try waitForPost(browser);
    // Removed while the message is in flight: the frame's document is
    // destroyed, its worker terminated.
    try run(browser, "f.remove(); f = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    // No message reached the removed frame's Worker, and the Worker - which
    // nothing references - was collected: its keep ended with its document.
    try expectPage(browser, "heard", "0");
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "Worker"));
}

test "kd1 RED: a removed frame's Worker whose message is in flight is collected - live Worker 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try workerMessageInFlight(true);
        }
    }.f);
}

test "kd1 GUARD: a removed frame's Worker whose message is in flight is collected with no unmatched release - live Worker 0 after gc" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try workerMessageInFlight(false);
        }
    }.f);
}

fn workerStartFailureDropped() !void {
    const browser = try openPage();
    defer browser.deinit();
    // A revoked blob URL: the script cannot be fetched, so the constructor
    // queues `error` as a global task of the frame's Window ("run a worker"
    // onComplete 1.1) - and the frame is removed in the same task: the task
    // is dropped with the document.
    try run(browser, comptime frameScript(true) ++
        "{ const u = w0.URL.createObjectURL(new w0.Blob(['postMessage(1)']));" ++
        "  w0.URL.revokeObjectURL(u);" ++
        "  const w = new w0.Worker(u); w.onerror = () => { heard++; }; }" ++
        "w0 = null; f.remove(); f = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    // No `error` was fired at the removed frame's Worker, and it was
    // collected: the dropped task was not what ended its keep.
    try expectPage(browser, "heard", "0");
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "Worker"));
}

test "kd1 RED: a removed frame's Worker whose start failure was dropped with the frame is collected - live Worker 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(workerStartFailureDropped);
}

// ============================================================================
// GUARDs: what the conversion keeps
// ============================================================================

/// A task queued behind the SharedWorker constructor's: the drain that runs
/// the manager's steps (which start the worker's thread) runs this next, and
/// it holds the turn - the condition, real time only as the guard - until
/// that thread has posted its start's outcome to the page's loop.
const HoldUntilReported = struct {
    browser: *browser_mod.Browser,
    reported: bool = false,

    fn queue(self: *HoldUntilReported) !void {
        const loop = self.browser.event_loop orelse return error.NoEventLoop;
        loop.eventLoop().queueTask(.{ .callback = runHold, .context = self, .source = .internal });
    }

    fn runHold(context: ?*anyopaque) void {
        const self: *HoldUntilReported = @ptrCast(@alignCast(context.?));
        const sink = (self.browser.event_loop orelse return).taskSink();
        var waited_ms: u64 = 0;
        while (!sink.hasPosted()) : (waited_ms += 1) {
            if (waited_ms >= loop_settle.bound_ms) return;
            std.Io.sleep(std.testing.io, .fromMilliseconds(1), .awake) catch {};
        }
        self.reported = true;
    }
};

fn sharedWorkerOfRemovedFrame(comptime started_in_flight: bool) !void {
    const browser = try openPage();
    defer browser.deinit();
    try run(browser, comptime frameScript(true) ++
        "{ const s = new w0.SharedWorker('data:text/javascript,onconnect = () => {};'); s.onerror = () => { heard++; }; }" ++
        "w0 = null;");
    if (started_in_flight) {
        // RED (GH #232): the interleaving a starved host makes - the turn
        // that runs the manager's steps is held until the worker's thread
        // has posted its start, so the turn's step 3b runs that report.
        var hold: HoldUntilReported = .{ .browser = browser };
        try hold.queue();
        // The manager's steps run (a task of the frame's Window); the
        // worker's start, or its failure, then comes back from its thread.
        _ = try browser.runEventLoopBlocking(1);
        if (!hold.reported) return error.StartNeverReported;
        try waitForPost(browser);
    }
    try run(browser, "f.remove(); f = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    try expectPage(browser, "heard", "0");
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "SharedWorker"));
    // Its outside port went with it.
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "MessagePort"));
}

test "kd1 GUARD: a SharedWorker of a frame removed before its connect ran is collected - live SharedWorker 0 after gc" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try sharedWorkerOfRemovedFrame(false);
        }
    }.f);
}

test "kd1 RED: a SharedWorker of a frame removed while its start is reported is collected - live SharedWorker 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try sharedWorkerOfRemovedFrame(true);
        }
    }.f);
}

fn portMessageToRemovedFrame() !void {
    const browser = try openPage();
    defer browser.deinit();
    // port1 listens in the frame; the parent keeps port2 and posts through
    // it - the notification is posted to the page's loop - then removes the
    // frame in the same task.
    try run(browser, comptime frameScript(true) ++
        "{ const ch = new w0.MessageChannel(); ch.port1.onmessage = () => { heard++; }; globalThis.p2 = ch.port2; }" ++
        "w0 = null; p2.postMessage(1); f.remove(); f = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    try expectPage(browser, "heard", "0");
    // port1 was collected; port2 is still the parent's.
    try testing.expectEqual(@as(usize, 1), liveOf(browser, "MessagePort"));
}

test "kd1 GUARD: a port message to a frame removed while it is in flight is not delivered, and the port is collected - live MessagePort 1 (the parent's) after gc" {
    try helpers.onFreshThread(portMessageToRemovedFrame);
}

fn errorReportToRemovedOwner() !void {
    const browser = try openPage();
    defer browser.deinit();
    try run(browser, "globalThis.pageErrors = 0; addEventListener('error', () => { pageErrors++; });" ++
        comptime frameScript(true) ++
            "{ const w = new w0.Worker('data:text/javascript,throw new Error(\"kd1\")'); w.onerror = () => { heard++; }; }" ++
            "w0 = null;");
    // The worker's unhandled error is reported to its Worker's loop.
    try waitForPost(browser);
    try run(browser, "f.remove(); f = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    try expectPage(browser, "heard + pageErrors", "0");
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "Worker"));
}

test "kd1 RED: a worker's error report to a removed owner fires nothing, and the Worker is collected - live Worker 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(errorReportToRemovedOwner);
}

fn workerPostingWhileFrameGoes() !void {
    const browser = try openPage();
    defer browser.deinit();
    for (0..3) |_| {
        // The worker posts as fast as it can while its frame is removed: the
        // poster copies the Window it was handed and never reads it.
        try run(browser, comptime frameScript(false) ++
            "{ const w = new w0.Worker('data:text/javascript,for (let i = 0; i < 2000; i++) postMessage(i); setInterval(() => postMessage(0), 0);');" ++
            "  w.onmessage = () => { heard++; }; }" ++
            "w0 = null;");
        try waitForPost(browser);
        _ = try browser.runEventLoopBlocking(1);
        try run(browser, "f.remove(); f = null;");
        try loop_settle.settle(browser);
    }
    try collect(browser);
    try testing.expectEqual(@as(usize, 0), liveOf(browser, "Worker"));
}

test "kd1 GUARD: a worker posting while its frame is removed - three frames - leaves no live Worker after gc" {
    try helpers.onFreshThread(workerPostingWhileFrameGoes);
}
