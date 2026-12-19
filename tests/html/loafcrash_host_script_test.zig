//! Long Animation Frames (queue item 100): a trusted event that a host-run
//! script fires. Context.runScript, evaluateScript and evaluateScriptToString
//! go straight to the engine (engine.evaluateClassicScript): no script entry
//! point, so no frame timing info covers them. An event they fire
//! synchronously - DOM "fire an event" - begins a pseudo-task (Long Animation
//! Frames 3.2.1 "start recording task time if needed", from
//! EventTarget.dispatchEventWithTrust), and its listener's script entry point
//! pushes "script" onto the frame's style and layout stack (3.2.2). That
//! script is finished - "script" popped - only at a microtask checkpoint,
//! which cannot run while the host script is still on the stack. So the
//! pseudo-task ends (fire an event step 7.2) with "script" still on the
//! stack, and when no rendering update is expected the frame ends there. A
//! frame of 50 ms or more reaches queueLongAnimationFrameEntry, whose first
//! step asserts that the stack is empty (src/dom/frame_timing.zig): a panic,
//! Debug and ReleaseSafe alike.
//!
//! Found by lane icon2 (2026-11-30): gs2_history_nesting_per_history_test
//! crashed there once on a loaded server1 - its 16 nested navigate events
//! took 50 ms - and passed alone twice. A listener that runs 60 ms makes the
//! frame long every time.
const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn expectEval(page: *browser_mod.Context, source: []const u8, expected: []const u8) !void {
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    try testing.expectEqualStrings(expected, got);
}

fn runUntil(browser: *browser_mod.Browser, page: *browser_mod.Context, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const value = try page.evaluateScriptToString(condition, testing.allocator);
        defer testing.allocator.free(value);
        if (std.mem.eql(u8, value, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// Loads `html` at `base_url` and runs the loop until the load is complete
/// and the rendering update it asked for has run: no rendering update is
/// expected when the host script below starts.
fn loadAndSettle(browser: *browser_mod.Browser, html: []const u8, base_url: []const u8) !*browser_mod.Context {
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(html, .{ .base_url = base_url });
    try runUntil(browser, page, "String(document.readyState === 'complete')");
    for (0..20) |_| _ = try browser.runEventLoopBlocking(10);
    return page;
}

fn navigateFromHostScript() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const page = try loadAndSettle(browser, "<!doctype html><p>loaf</p>", "http://example.test/loaf");
    // The navigate event history.replaceState fires (HTML "shared history
    // push/replace state steps", the Navigation API's "inner navigate event
    // firing algorithm"), from a host-run script, with a listener that runs
    // 60 ms.
    try page.runScript(
        \\globalThis.spun = 0;
        \\navigation.onnavigate = () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 60) {}
        \\  spun += 1;
        \\};
        \\history.replaceState(null, '');
    );
    try expectEval(page, "String(spun)", "1");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    try expectEval(page, "String(spun)", "1");
}

test "a host-run script's history.replaceState fires navigate: a listener that runs 60 ms ends its frame without a frame-timing panic" {
    try onFreshThread(navigateFromHostScript);
}

fn resetFromHostScript() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const page = try loadAndSettle(browser, "<!doctype html><form id=f></form>", "http://example.test/loaf-reset");
    // The reset event form.reset() fires (HTML "reset" a form element,
    // step 1) - any trusted event the host script fires, not only navigate.
    try page.runScript(
        \\globalThis.spun = 0;
        \\f.addEventListener('reset', () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 60) {}
        \\  spun += 1;
        \\});
        \\f.reset();
    );
    try expectEval(page, "String(spun)", "1");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    try expectEval(page, "String(spun)", "1");
}

test "a host-run script's form.reset() fires reset: a listener that runs 60 ms ends its frame without a frame-timing panic" {
    try onFreshThread(resetFromHostScript);
}

// ============================================================================
// Lane loafcrash1: the same shape from page script, and from the other host
// entry points.
// ============================================================================

/// The page-reachable shape (lane loafcrash1): an opener's own script - a
/// timer task of the opener's document, no host code - resets a form in a
/// same-origin popup whose 'reset' listener is the popup realm's. The popup's
/// document is a nearest same-origin root of its own (Long Animation Frames
/// §3.2.1: no ancestor navigables), with no frame timing info, so the event
/// begins a pseudo-task (DOM "fire an event" step 1). The listener's entry
/// point is the popup realm's, not nested in the opener's pending script,
/// and pushes "script" onto the popup's frame; the opener's script holds off
/// the microtask checkpoint that would finish it, so "fire an event" step 7
/// would end the popup's frame with "script" still on its stack.
fn resetInPopupFromOpenerTask() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const page = try loadAndSettle(browser,
        \\<!doctype html><p>opener</p><script>
        \\globalThis.spun = 0;
        \\globalThis.done = false;
        \\globalThis.popup = window.open('');
        \\</script>
    , "http://example.test/loaf-opener");
    // The popup's first document has settled too (loadAndSettle ran the
    // loop): no rendering update is expected for it when the timer runs.
    try expectEval(page, "String(popup !== null && popup.document.visibilityState)", "visible");
    try page.runScript(
        \\setTimeout(() => {
        \\  const doc = popup.document;
        \\  const form = (doc.body || doc.documentElement).appendChild(doc.createElement('form'));
        \\  // A function of the popup's realm: its listener's entry point is
        \\  // the popup's (create script entry point given its settings).
        \\  const listener = new popup.Function(
        \\    "const start = performance.now();" +
        \\    "while (performance.now() - start < 60) {}" +
        \\    "opener.spun += 1;");
        \\  form.addEventListener('reset', listener);
        \\  form.reset();
        \\  done = true;
        \\}, 0);
    );
    try runUntil(browser, page, "String(done)");
    try expectEval(page, "String(spun)", "1");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    // The popup's frame was long, and is reported once the opener's script
    // has finished the listener's script: its entry lists the listener.
    try expectEval(page,
        \\(() => {
        \\  const frames = popup.performance.getEntriesByType('long-animation-frame');
        \\  return String(frames.length >= 1 && frames.some((f) => f.scripts.some((s) => s.invokerType === 'event-listener')));
        \\})()
    , "true");
}

test "an opener's timer resets a form in a same-origin popup: the popup's 60 ms listener ends its frame without a frame-timing panic" {
    try onFreshThread(resetInPopupFromOpenerTask);
}

/// The same reset, from the popup's opener's classic script while the page
/// is parsed: the parser's task, not a timer's.
fn resetInPopupFromOpenerParse() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(
        \\<!doctype html><p>opener</p><script>
        \\globalThis.spun = 0;
        \\const popup = window.open('');
        \\const doc = popup.document;
        \\const form = (doc.body || doc.documentElement).appendChild(doc.createElement('form'));
        \\form.addEventListener('reset', new popup.Function(
        \\  "const start = performance.now();" +
        \\  "while (performance.now() - start < 60) {}" +
        \\  "opener.spun += 1;"));
        \\form.reset();
        \\</script>
    , .{ .base_url = "http://example.test/loaf-opener-parse" });
    try runUntil(browser, page, "String(document.readyState === 'complete')");
    try expectEval(page, "String(spun)", "1");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    try expectEval(page, "String(spun)", "1");
}

test "an opener's parser-run script resets a form in a same-origin popup: the popup's 60 ms listener ends its frame without a frame-timing panic" {
    try onFreshThread(resetInPopupFromOpenerParse);
}

/// Browser.evaluateInTab (BiDi script.evaluate, the host API's `evaluate`)
/// through a BrowserHost: a command posted to the Browser's thread, run
/// between tasks with no document - no task time is recorded for it (HTML
/// 8.1.7.3 step 2.4), so the reset it fires begins a pseudo-task.
fn resetFromHostEvaluate() !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    const url = try host.navigate(allocator, tab, "data:text/html,<form id=f></form>", .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
    allocator.free(url);
    // Let the load's rendering update run: none is expected after it.
    const settled = try host.evaluate(allocator, tab, "new Promise((resolve) => setTimeout(() => resolve('settled'), 200))", .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    settled.deinit(allocator);
    const result = try host.evaluate(allocator, tab,
        \\globalThis.spun = 0;
        \\f.addEventListener('reset', () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 60) {}
        \\  spun += 1;
        \\});
        \\f.reset();
        \\spun
    , .{}, give_up.hostCall(give_up.default_ms));
    defer result.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"number\",\"value\":1}", result.json);
}

/// A poisoning leak-checker for the host's Browser (tests/AGENTS.md).
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

test "a host evaluation (BrowserHost.evaluate) fires reset: a listener that runs 60 ms ends its frame without a frame-timing panic" {
    try resetFromHostEvaluate();
}

/// A timer's string handler (HTML timer initialization steps 8.5: create
/// and run a classic script) fires the reset from inside its own task.
fn resetFromTimerString() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const page = try loadAndSettle(browser, "<!doctype html><form id=f></form>", "http://example.test/loaf-timer-string");
    try page.runScript(
        \\globalThis.spun = 0;
        \\f.addEventListener('reset', () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 60) {}
        \\  spun += 1;
        \\});
        \\setTimeout("f.reset()", 0);
    );
    try runUntil(browser, page, "String(spun === 1)");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    try expectEval(page, "String(spun)", "1");
}

test "a timer's string handler fires reset: a listener that runs 60 ms ends its frame without a frame-timing panic" {
    try onFreshThread(resetFromTimerString);
}
