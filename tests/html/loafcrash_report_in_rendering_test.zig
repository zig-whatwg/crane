//! Long Animation Frames (queue item 269): an exception a callback throws
//! inside update the rendering, reported while a page listens for "error".
//!
//! WebIDL "invoke a callback function" reports an abrupt completion at step
//! 14.6.2, after step 14.2 "clean up after running script" (and "call a user
//! object's operation" at 15.4.2, after 15.2; DOM inner invoke reports after
//! the call). The "error" event's listeners then run with the invocation's
//! realm execution context gone, so each listener's own clean up finds the
//! JavaScript execution context stack empty and performs a microtask
//! checkpoint - the checkpoint whose "record timing info for microtask
//! checkpoint" finishes the listener's script entry point and pops "script"
//! off its frame's style and layout stack (Long Animation Frames ED,
//! index.bs b3beb0e056, "create script entry point" step 13 and "finish the
//! pending script" steps 4-5).
//!
//! Reported from inside the invocation's DOM-algorithm scope instead, the
//! listeners were counted as nested script: no checkpoint, and "script" stayed
//! on the stack. A ResizeObserver callback (update the rendering step 16)
//! that throws then left it there until steps 20-21, which nothing in between
//! finishes: a frame of 50 ms or more reached "queue a long animation frame
//! entry", whose step 1 asserts the stack is empty (src/dom/frame_timing.zig)
//! - a panic, Debug and ReleaseSafe alike. https://vercel.com/ did it in the
//! 2026-12-06 nightly, 4 runs of 4: a canvas call Crane does not implement
//! threw in a callback, and the page reports errors. (A leak from steps 6-10,
//! a pagereveal listener's, step 11's microtask checkpoint closed; from steps
//! 12-19 nothing did.)
//!
//! The same mistake moved microtasks: the error listener's ran only after the
//! next callback's clean up. Each invoke path is pinned by that order: a
//! ResizeObserver callback (invoke a callback function), a listener object
//! (call a user object's operation) and an event handler. Chrome for Testing
//! 157.0.8103.78 logs first,error,microtask,second for all three pages
//! (lane cdp2's CDP probe, 2026-12-06, tmp/probes/cdp2/probe269c.mjs);
//! Firefox and Safari were not probed.
//!
//! tests/html is one executable: the engine may already be started.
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

/// Runs the loop until `condition` evaluates to "true": the work it waits for
/// is the page's own (a rendering update, its callbacks), never a fixed time.
fn runUntil(browser: *browser_mod.Browser, page: *browser_mod.Context, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 10_000) : (waited += 10) {
        const value = try page.evaluateScriptToString(condition, testing.allocator);
        defer testing.allocator.free(value);
        if (std.mem.eql(u8, value, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// A page whose parser-run script listens for "error" (and cancels the
/// event, as an error reporter that has taken it does), with `script` after
/// it, at `base_url`.
fn loadPage(browser: *browser_mod.Browser, body: []const u8, script: []const u8, base_url: []const u8) !*browser_mod.Context {
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    const html = try std.mem.concat(testing.allocator, u8, &.{
        "<!doctype html>",
        body,
        "<script>globalThis.log = []; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };",
        "addEventListener('error', (e) => { log.push('error'); e.preventDefault(); });",
        script,
        "</script>",
    });
    defer testing.allocator.free(html);
    try page.loadHTML(html, .{ .base_url = base_url });
    return page;
}

fn resizeObserverThrows() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // The observer's first broadcast is in the first rendering update after
    // observe() (update the rendering step 16): its callback runs 60 ms -
    // the frame is long - and throws.
    const page = try loadPage(browser, "<div id=box></div>",
        \\new ResizeObserver(() => {
        \\  busy(60);
        \\  log.push('observed');
        \\  throw new Error('from a ResizeObserver callback');
        \\}).observe(document.getElementById('box'));
    , "http://example.test/loaf269-resize-observer");
    try runUntil(browser, page, "String(log.includes('observed') && log.length === 2)");
    for (0..10) |_| _ = try browser.runEventLoopBlocking(10);
    try expectEval(page, "log.join()", "observed,error");
}

test "a ResizeObserver callback throws in update the rendering while the page listens for error: its 60 ms frame ends without a frame-timing panic" {
    try onFreshThread(resizeObserverThrows);
}

fn listenerObjectReportedBeforeTheNextListener() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // A callback interface object - "call a user object's operation" gets its
    // handleEvent - throws from pagereveal (update the rendering step 6), a
    // listener the user agent invokes with no script on the stack. DOM inner
    // invoke reports after the call: the "error" listener's own clean up
    // runs its microtask before pagereveal's next listener. (Steps 6-10's
    // leak, unlike step 16's, step 11's checkpoint closed before steps
    // 20-21: the order is what shows it.)
    const page = try loadPage(browser, "<p>reveal</p>",
        \\addEventListener('error', () => queueMicrotask(() => log.push('microtask')));
        \\addEventListener('pagereveal', { handleEvent() { log.push('first'); throw new Error('first'); } });
        \\addEventListener('pagereveal', () => log.push('second'));
    , "http://example.test/loaf269-reveal-listener");
    try runUntil(browser, page, "String(log.includes('second') && log.includes('microtask'))");
    try expectEval(page, "log.join()", "first,error,microtask,second");
}

test "a pagereveal listener object's exception is reported after its call: the error listener's microtask runs before the next listener" {
    try onFreshThread(listenerObjectReportedBeforeTheNextListener);
}

fn handlerReportedBeforeTheNextListener() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // The event handler processing algorithm's invoke (onpagereveal), a
    // callback function.
    const page = try loadPage(browser, "<p>reveal</p>",
        \\addEventListener('error', () => queueMicrotask(() => log.push('microtask')));
        \\onpagereveal = () => { log.push('first'); throw new Error('first'); };
        \\addEventListener('pagereveal', () => log.push('second'));
    , "http://example.test/loaf269-reveal-handler");
    try runUntil(browser, page, "String(log.includes('second') && log.includes('microtask'))");
    try expectEval(page, "log.join()", "first,error,microtask,second");
}

test "an onpagereveal handler's exception is reported after its invocation: the error listener's microtask runs before the next listener" {
    try onFreshThread(handlerReportedBeforeTheNextListener);
}

fn reportedBeforeTheNextCallback() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // Two observers, one broadcast: the first callback throws, and the
    // "error" listener that hears of it queues a microtask. WebIDL reports
    // after the first invocation's clean up, so the listener's own clean up
    // performs the checkpoint that runs the microtask before the second
    // observer's callback.
    const page = try loadPage(browser, "<div id=a></div><div id=b></div>",
        \\addEventListener('error', () => queueMicrotask(() => log.push('microtask')));
        \\new ResizeObserver(() => { log.push('first'); throw new Error('first'); }).observe(document.getElementById('a'));
        \\new ResizeObserver(() => { log.push('second'); }).observe(document.getElementById('b'));
    , "http://example.test/loaf269-report-order");
    try runUntil(browser, page, "String(log.includes('second') && log.includes('microtask'))");
    try expectEval(page, "log.join()", "first,error,microtask,second");
}

test "a callback's exception is reported after its clean up: the error listener's microtask runs before the next observer's callback" {
    try onFreshThread(reportedBeforeTheNextCallback);
}
