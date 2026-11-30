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
