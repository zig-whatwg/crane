//! A rendering opportunity takes its place in the task queue at its refresh
//! moment, not when the frame clock's whole-millisecond timer gets to run -
//! and a document timeline never reads a time before its document's time
//! origin (lane timeline1, queue item 198).
//!
//! HTML 8.1.7.3, the window event loop's in-parallel steps: once a navigable
//! might have a rendering opportunity, "set eventLoop's last render
//! opportunity time to the unsafe shared current time" and "queue a global
//! task on the rendering task source ... to update the rendering" - at that
//! moment, whatever the loop is running. Chromium posts BeginMainFrame when
//! the vsync arrives, from the compositor thread, and the main thread's
//! selector orders it by that post among the page's tasks
//! (base/task/sequence_manager/task_queue_selector.cc
//! SelectWorkQueueToService); Gecko's vsync observer posts the refresh tick
//! at the vsync (layout/base/nsRefreshDriver.cpp, VsyncRefreshDriverTimer).
//! Crane's frame clock (src/browser/rendering.zig) arms a timer of whole
//! milliseconds for the refresh moment; the loop now gives the opportunity
//! at the first task boundary past that moment, where the drain marked it
//! (EventLoop.render_mark), instead of when that timer runs - up to a
//! millisecond and any number of turns later, behind every task queued in
//! between.
//!
//! The measured bug: web-animations/timing-model/timelines/
//! document-timelines.html "Document timeline current time remains valid for
//! a hidden iframe" read 0 in 28 of 100 runs (main 64576a980, chat.local):
//! the page's script armed a frame (requestAnimationFrame) just before a
//! refresh moment, passed it, and appended a srcdoc iframe; the iframe's
//! navigation and load ran before that frame's rendering task, so the test's
//! requestAnimationFrame after the load ran in the frame of the earlier
//! moment - a timestamp before the iframe's time origin - and the iframe's
//! timeline stayed at 0.
//!
//! The scenarios run on the testing platform's virtual clock, which moves
//! only when the loop is idle or the test moves it: a native task moves it
//! past the refresh moment, as a long task does in a page.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
/// The window event loop (Browser.event_loop's type).
const EventLoop = std.meta.Child(std.meta.Child(@FieldType(Browser, "event_loop")));

const page_url = "http://timeline1-frame.test/page.html";

/// A virtual-clock Browser on a page whose first frame has run, its loop
/// settled: no frame armed, none queued.
fn open() !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    errdefer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(
        \\<!doctype html><body><script>
        \\globalThis.log = [];
        \\requestAnimationFrame(() => { globalThis.firstFrame = true; });
        \\</script>
    , .{ .base_url = page_url });
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "globalThis.firstFrame === true"));
    const frames = try framesOf(browser);
    try testing.expect(frames.timer_id == null and frames.rendering_task == null);
    return browser;
}

/// The tab's frame clock (src/browser/rendering.zig Frames), borrowed.
const FramesPtr = std.meta.Child(@FieldType(@FieldType(EventLoop, "frame_clocks"), "items"));

fn framesOf(browser: *Browser) !FramesPtr {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    if (loop.frame_clocks.items.len != 1) return error.NoFrameClock;
    return loop.frame_clocks.items[0];
}

fn truthy(browser: *Browser, source: []const u8) !bool {
    const got = try evaluate(browser, source);
    defer testing.allocator.free(got);
    return std.mem.eql(u8, got, "true");
}

/// `source`'s completion value as a string, OWNED by testing.allocator.
fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const context = browser.current_context orelse return error.NoPage;
    return context.evaluateScriptToString(source, testing.allocator);
}

fn run(browser: *Browser, source: []const u8) void {
    const context = browser.current_context orelse return;
    context.runScript(source) catch {};
}

/// The virtual clock's now (ns).
fn now(browser: *Browser) !i64 {
    const frames = try framesOf(browser);
    return @intCast(frames.clock.monotonicNow().ns);
}

/// Move the virtual clock to `at_ns` (the testing platform's advanceClock:
/// nothing runs until the loop turns).
fn moveClockTo(browser: *Browser, at_ns: i64) !void {
    const current = try now(browser);
    if (at_ns <= current) return error.ClockWouldGoBack;
    const state = browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
    const browser_platform = state.browser orelse return error.NoPlatformState;
    platform.adapter.advanceClock(browser_platform, @intCast(at_ns - current));
}

/// Put the clock 5.3 ms after a refresh moment: a frame asked for then is
/// due 11.37 ms on (60 Hz), and its whole-millisecond timer 12 ms on - 0.63
/// ms after the refresh moment, the gap the long task ends in.
fn alignAfterRefresh(browser: *Browser) !void {
    const frames = try framesOf(browser);
    const current = try now(browser);
    var target = frames.latestRefreshAtOrBefore(current) + 5_300_000;
    if (target <= current) target += frames.interval_ns;
    try moveClockTo(browser, target);
}

/// The steps of the native tasks: `first` in a task that asks for a frame,
/// passes its refresh moment and runs `then` - the long task - and queues
/// `second`, which queues `third`.
const Scenario = struct {
    browser: *Browser,
    loop: *EventLoop,
    first: []const u8,
    then: []const u8,
    second: []const u8,
    third: []const u8,
    failed: ?anyerror = null,

    fn start(self: *Scenario) void {
        self.loop.eventLoop().queueTask(.{ .callback = longTask, .context = self, .source = .internal });
    }

    fn longTask(context: ?*anyopaque) void {
        const self: *Scenario = @ptrCast(@alignCast(context.?));
        self.longTaskSteps() catch |err| {
            self.failed = err;
        };
    }

    fn longTaskSteps(self: *Scenario) !void {
        const asked_at = try now(self.browser);
        run(self.browser, self.first);
        const frames = try framesOf(self.browser);
        if (frames.timer_id == null) return error.NoFrameArmed;
        // The scenario's premise: the frame clock's timer counts whole
        // milliseconds (rendering.zig `schedule`), so it is due after the
        // refresh moment; the task passes the moment and stays short of the
        // timer.
        const moment = frames.timer_due_ns;
        const timer_due = asked_at + (std.math.divCeil(i64, moment - asked_at, std.time.ns_per_ms) catch unreachable) * std.time.ns_per_ms;
        // Past it by more than two ticks of the coarsened clock (125 us), so
        // a document made now has a time origin after the frame's timestamp
        // whatever the moment's place in its tick.
        const passed = moment + 300_000;
        if (timer_due <= passed) return error.ScenarioPremise;
        // And no starved frame (100 ms since the last one): that runs ahead
        // of every task (EventLoop.renderingRaised), which is not the order
        // under test.
        if (passed - self.loop.last_frame_end_ns >= EventLoop.rendering_starvation_ns) return error.ScenarioPremise;
        try moveClockTo(self.browser, passed);
        run(self.browser, self.then);
        self.loop.eventLoop().queueTask(.{ .callback = secondTask, .context = self, .source = .internal });
    }

    fn secondTask(context: ?*anyopaque) void {
        const self: *Scenario = @ptrCast(@alignCast(context.?));
        run(self.browser, self.second);
        self.loop.eventLoop().queueTask(.{ .callback = thirdTask, .context = self, .source = .internal });
    }

    fn thirdTask(context: ?*anyopaque) void {
        const self: *Scenario = @ptrCast(@alignCast(context.?));
        run(self.browser, self.third);
    }
};

test "a frame whose refresh moment a task passed runs before the tasks queued after that task, though its timer is not yet due" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    try alignAfterRefresh(browser);
    var scenario: Scenario = .{
        .browser = browser,
        .loop = browser.event_loop.?,
        .first = "requestAnimationFrame(() => log.push('raf'));",
        .then = "",
        .second = "log.push('second');",
        .third = "log.push('third');",
    };
    scenario.start();
    try loop_settle.settle(browser);
    if (scenario.failed) |err| return err;
    const log = try evaluate(browser, "log.join(' ')");
    defer testing.allocator.free(log);
    // The frame was due before 'second' was queued (by the long task) and
    // long before 'third' was (by 'second'): Chromium's BeginMainFrame,
    // posted at the vsync, runs behind 'second' and ahead of 'third'.
    try testing.expectEqualStrings("second raf third", log);
}

test "an iframe shown after a frame's refresh moment passed reads a positive timeline time at its next animation frame" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    try alignAfterRefresh(browser);
    // document-timelines.html's hidden-iframe subtest, its long task made
    // explicit: a frame asked for, its moment passed, then the iframe.
    var scenario: Scenario = .{
        .browser = browser,
        .loop = browser.event_loop.?,
        .first = "requestAnimationFrame(() => {});",
        .then =
        \\globalThis.frame = document.createElement('iframe');
        \\frame.srcdoc = '<html style="display:none"><meta charset=utf-8></html>';
        \\frame.width = 10; frame.height = 10;
        \\frame.addEventListener('load', () => {
        \\  globalThis.afterLoad = frame.contentDocument.timeline.currentTime;
        \\  frame.style.display = 'block';
        \\  getComputedStyle(frame).display;
        \\  requestAnimationFrame(() => { globalThis.shown = frame.contentDocument.timeline.currentTime; });
        \\});
        \\document.body.appendChild(frame);
        ,
        .second = "",
        .third = "",
    };
    scenario.start();
    try loop_settle.settle(browser);
    if (scenario.failed) |err| return err;
    const read = try evaluate(browser, "JSON.stringify([afterLoad, shown])");
    defer testing.allocator.free(read);
    const values = try std.json.parseFromSlice([2]f64, testing.allocator, read, .{});
    defer values.deinit();
    try testing.expect(values.value[0] >= 0);
    // A whole frame after the iframe's time origin (the next refresh moment,
    // 16.6 ms on), never the frame whose moment came before the iframe.
    if (!(values.value[1] > 0)) std.debug.print("after the load {d}, shown {d}\n", .{ values.value[0], values.value[1] });
    try testing.expect(values.value[1] > 0);
}

test "a document created after a frame's refresh moment reads no negative timeline time in that frame" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    try alignAfterRefresh(browser);
    // The iframe's document (its initial about:blank) is made after the
    // frame's timestamp and before the frame runs; nothing reads its
    // timeline before the frame's update animations and send events step.
    // Blink clamps a document timeline to its zero time
    // (core/animation/document_timeline.cc CurrentAnimationTime), Gecko to
    // its navigation start (dom/animation/DocumentTimeline.cpp
    // EnsureValidTimestamp).
    var scenario: Scenario = .{
        .browser = browser,
        .loop = browser.event_loop.?,
        .first = "requestAnimationFrame(() => {});",
        .then =
        \\globalThis.blank = document.body.appendChild(document.createElement('iframe'));
        \\requestAnimationFrame(() => { globalThis.inFrame = blank.contentDocument.timeline.currentTime; });
        ,
        .second = "",
        .third = "",
    };
    scenario.start();
    try loop_settle.settle(browser);
    if (scenario.failed) |err| return err;
    const read = try evaluate(browser, "String(inFrame)");
    defer testing.allocator.free(read);
    const value = try std.fmt.parseFloat(f64, read);
    if (value < 0) std.debug.print("the iframe's timeline read {d} in the frame\n", .{value});
    try testing.expect(value >= 0);
}
