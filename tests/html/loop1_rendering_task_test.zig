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
//! The order behind and ahead of the refresh moment runs on the testing
//! platform's virtual clock, which moves only when the loop is idle or the
//! test moves it: a native task moves it past the next refresh moment, as a
//! long task does in a page, and no further. On the real clock a busy-wait
//! of 25 ms stood for that task, and a loaded host stretched the time since
//! the last frame past the 100 ms starvation bound, which rightly raises the
//! frame ahead of everything (the next test): 'raf m n' (lane flakes10,
//! queue 253). The starved order runs on the real clock: a loaded host only
//! starves the frame more.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const loop_settle = @import("loop_settle.zig");

/// The window event loop (Browser.event_loop's type).
const EventLoop = std.meta.Child(std.meta.Child(@FieldType(browser_mod.Browser, "event_loop")));
/// The tab's frame clock (src/browser/rendering.zig Frames), borrowed.
const FramesPtr = std.meta.Child(@FieldType(@FieldType(EventLoop, "frame_clocks"), "items"));

const page_url = "http://loop1-rendering.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn loadPage(browser: *browser_mod.Browser, markup: []const u8) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(markup, .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

/// The page's `log`, joined with spaces. OWNED by testing.allocator.
fn logOf(browser: *browser_mod.Browser) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString("log.join(' ')", testing.allocator);
}

fn framesOf(browser: *browser_mod.Browser) !FramesPtr {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    if (loop.frame_clocks.items.len != 1) return error.NoFrameClock;
    return loop.frame_clocks.items[0];
}

/// The virtual clock's now (ns).
fn now(browser: *browser_mod.Browser) !i64 {
    const frames = try framesOf(browser);
    return @intCast(frames.clock.monotonicNow().ns);
}

/// Move the virtual clock to `at_ns` (the testing platform's advanceClock:
/// nothing runs until the loop turns).
fn moveClockTo(browser: *browser_mod.Browser, at_ns: i64) !void {
    const current = try now(browser);
    if (at_ns <= current) return error.ClockWouldGoBack;
    const state = browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
    const browser_platform = state.browser orelse return error.NoPlatformState;
    platform.adapter.advanceClock(browser_platform, @intCast(at_ns - current));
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

/// The ordering test's two tasks, queued together: `ask` asks for the next
/// frame and posts 'm' - queued before that frame's refresh moment; `pass`,
/// the long task, moves the virtual clock 5 ms past the moment and posts
/// 'n' - queued after it.
const Scenario = struct {
    browser: *browser_mod.Browser,
    loop: *EventLoop,
    failed: ?anyerror = null,

    fn start(self: *Scenario) void {
        self.loop.eventLoop().queueTask(.{ .callback = ask, .context = self, .source = .internal });
        self.loop.eventLoop().queueTask(.{ .callback = pass, .context = self, .source = .internal });
    }

    fn ask(context: ?*anyopaque) void {
        const self: *Scenario = @ptrCast(@alignCast(context.?));
        self.askSteps() catch |err| {
            self.failed = err;
        };
    }

    fn askSteps(self: *Scenario) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript("requestAnimationFrame(() => log.push('raf')); postMessage('m', '*');");
    }

    fn pass(context: ?*anyopaque) void {
        const self: *Scenario = @ptrCast(@alignCast(context.?));
        self.passSteps() catch |err| {
            self.failed = err;
        };
    }

    fn passSteps(self: *Scenario) !void {
        if (self.failed != null) return;
        const frames = try framesOf(self.browser);
        if (frames.timer_id == null) return error.NoFrameArmed;
        const passed = frames.timer_due_ns + 5 * std.time.ns_per_ms;
        // The scenario's premise: the last frame is recent, so this one is
        // not starved (the next test's order).
        if (passed - self.loop.last_frame_end_ns >= EventLoop.rendering_starvation_ns) return error.ScenarioPremise;
        try moveClockTo(self.browser, passed);
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript("postMessage('n', '*');");
    }
};

test "the rendering task runs behind the tasks queued before its refresh moment and ahead of those queued after it" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    defer browser.deinit();
    try loadPage(browser,
        \\<!doctype html><script>
        \\globalThis.log = [];
        \\globalThis.framed = false;
        \\addEventListener('message', (e) => log.push(e.data));
        \\</script>
    );
    const loop = browser.event_loop orelse return error.NoEventLoop;
    // A frame first, so the next is not starved (100 ms), one turn at a
    // time: once it has run, the clock stands at it.
    _ = try browser.evaluateScript("requestAnimationFrame(() => { framed = true; });");
    var turns: usize = 0;
    while (!try truthy(browser, "framed")) : (turns += 1) {
        if (turns == 2000) return error.TimedOut;
        _ = loop.runOnceBlocking(1);
    }
    var scenario: Scenario = .{ .browser = browser, .loop = loop };
    scenario.start();
    try runUntil(browser, "log.length === 3");
    if (scenario.failed) |err| return err;
    const log = try logOf(browser);
    defer testing.allocator.free(log);
    // Chromium's BeginMainFrame, posted at the vsync, runs behind 'm' (posted
    // before it) and ahead of 'n' (posted after).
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
