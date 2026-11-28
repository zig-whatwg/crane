//! HTML 8.1.7.3, the window event loop's in-parallel steps: at a rendering
//! opportunity, "queue a global task on the rendering task source given
//! navigable's active window to update the rendering" - a task in the queue,
//! ordered as the browsers order it (lane loop1; golden rule 2, the
//! integrator's ruling of 2026-11-27):
//!
//! - It takes its place at the refresh moment, at normal priority, behind
//!   the tasks queued before that moment and ahead of those queued after it:
//!   Chromium posts BeginMainFrame when the vsync arrives, on the compositor
//!   task queue at kNormalPriority (third_party/blink/renderer/platform/
//!   scheduler/main_thread/main_thread_scheduler_impl.cc,
//!   ComputeCompositorPriority), and its selector takes the oldest task of a
//!   priority (base/task/sequence_manager/task_queue_selector.cc
//!   SelectWorkQueueToService). WebKit's rendering update waits for the
//!   running task snapshot too (Source/WebCore/dom/WindowEventLoop.cpp
//!   didReachTimeToRun, breakToAllowRenderingUpdate); only Gecko's refresh
//!   tick has a priority of its own (Vsync).
//! - Once 100 ms have passed since the last frame, it runs ahead of the page's
//!   tasks: Chromium's kRenderingStarved gives the compositor queue
//!   kVeryHighPriority until the next frame
//!   (main_thread_scheduler_impl.h kDefaultRenderingStarvationThreshold;
//!   .cc UpdateRenderingPrioritizationStateOnTaskCompleted).
//!
//! Before lane loop1 the frame ran as a timer callback in the turn's poll,
//! ahead of every task the turn had queued, whenever it was queued.
//!
//! The scenarios run on the real clock: a message handler busy-waits past the
//! next refresh moment (a frame is at most 1000/60 ms away), as a long task
//! does in a page.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loop1-rendering.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn loadPage(browser: *browser_mod.Browser, html: []const u8) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(html, .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

/// The page's `log`, joined with spaces. OWNED by testing.allocator.
fn logOf(browser: *browser_mod.Browser) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString("log.join(' ')", testing.allocator);
}

/// Turn the loop until `condition` holds.
fn runUntil(browser: *browser_mod.Browser, condition: []const u8) !void {
    var turns: usize = 0;
    while (!try truthy(browser, condition)) : (turns += 1) {
        if (turns == 2000) return error.TimedOut;
        _ = try browser.runEventLoopBlocking(10);
    }
}

test "a rendering opportunity queues update the rendering as a task on the rendering task source" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<!doctype html><script>globalThis.ran = false;</script>");
    const loop = browser.event_loop orelse return error.NoEventLoop;

    _ = try browser.evaluateScript("requestAnimationFrame(() => { ran = true; });");
    // Each turn, before the queued tasks run: the rendering task is queued
    // before the frame's animation frame callbacks run.
    var queued_before_run = false;
    var turns: usize = 0;
    while (!try truthy(browser, "ran")) : (turns += 1) {
        if (turns == 2000) return error.TimedOut;
        for (loop.tasks.items[loop.waiting..]) |task| {
            if (std.mem.eql(u8, @tagName(task.source), "rendering")) queued_before_run = true;
        }
        // One turn at a time (see Seen in loop1_task_source_tags_test).
        _ = loop.runOnceBlocking(1);
    }
    try testing.expect(queued_before_run);
}

test "the rendering task runs behind the tasks queued before its refresh moment and ahead of those queued after it" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // A frame first, so the next is not starved (100 ms). In it, two
    // messages: 'a' asks for the next frame and posts 'm' - queued before
    // the next refresh moment; 'b' busy-waits past that moment, then posts
    // 'n' - queued after it.
    try loadPage(browser,
        \\<!doctype html><script>
        \\globalThis.log = [];
        \\addEventListener('message', (e) => {
        \\  if (e.data === 'a') { requestAnimationFrame(() => log.push('raf')); postMessage('m', '*'); }
        \\  else if (e.data === 'b') { const t = performance.now(); while (performance.now() - t < 25) {} postMessage('n', '*'); }
        \\  else log.push(e.data);
        \\});
        \\</script>
    );
    _ = try browser.evaluateScript("requestAnimationFrame(() => { postMessage('a', '*'); postMessage('b', '*'); });");
    try runUntil(browser, "log.length === 3");
    const log = try logOf(browser);
    defer testing.allocator.free(log);
    try testing.expectEqualStrings("m raf n", log);
}

test "a rendering task 100 ms after the last frame runs ahead of the tasks queued before it" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // No frame for 150 ms, then the same messages: the frame is starved, and
    // runs first (Chromium's kRenderingStarved).
    try loadPage(browser,
        \\<!doctype html><script>
        \\globalThis.log = [];
        \\addEventListener('message', (e) => {
        \\  if (e.data === 'a') { requestAnimationFrame(() => log.push('raf')); postMessage('m', '*'); }
        \\  else if (e.data === 'b') { const t = performance.now(); while (performance.now() - t < 25) {} postMessage('n', '*'); }
        \\  else log.push(e.data);
        \\});
        \\</script>
    );
    _ = try browser.evaluateScript("setTimeout(() => { postMessage('a', '*'); postMessage('b', '*'); }, 150);");
    try runUntil(browser, "log.length === 3");
    const log = try logOf(browser);
    defer testing.allocator.free(log);
    try testing.expectEqualStrings("raf m n", log);
}
