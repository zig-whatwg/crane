//! HTML 8.1.7.3 steps 2.4 and 4.4 from the window event loop (lane loop1):
//! every task with a document records its start and end time (Long
//! Animation Frames §3.2.1 "record task start time" / "record task end
//! time"), so a frame's timing starts in production - lane rend1 called
//! "record task start time" only from its test, and steps 20 and 21 never
//! ran on a real page. A long frame (50 ms or more) is then completed by
//! step 21 ("mark paint timing") when a rendering update follows, or by the
//! task's end (§3.2.1 step 7) when none is coming.
//!
//! The completed frames are read from dom.frame_timing (the timeline entry
//! and its bindings are lane loaf1's).
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");
const platform = @import("platform");

const page_url = "http://loop1-loaf.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn documentOf(browser: *browser_mod.Browser) !*runtime.Instance {
    const held = try browser.evaluateScript("document");
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>globalThis.done = false; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };</script>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

test "a 60 ms task with no rendering update coming completes a long animation frame at its end" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    _ = try browser.evaluateScript("setTimeout(() => { busy(60); done = true; }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    try testing.expect(dom.frame_timing.completedFrames(document).len > before);
}

test "a short task completes no frame" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    _ = try browser.evaluateScript("setTimeout(() => { done = true; }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    // The loop times its tasks on the host's clock, so a loaded host may
    // stretch even this one past 50 ms: then, and only then, it completes a
    // frame. Each frame completed is one the threshold allows - its span
    // 50 ms or more, coarsened (49.875 on the 125 us grid) - never a bet that
    // the host ran the task fast (lane count1; the threshold's both sides
    // are pinned with chosen times below).
    for (dom.frame_timing.completedFrames(document)[before..]) |frame| {
        if (spanMs(frame) < 49.875) std.debug.print("a frame of {d} ms completed\n", .{spanMs(frame)});
        try testing.expect(spanMs(frame) >= 49.875);
    }
}

test "a 60 ms task followed by a rendering update completes its frame at the update (steps 20 and 21)" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    // The task asks for a frame, so a rendering update is coming when it
    // ends: the frame stays open until steps 20 and 21.
    _ = try browser.evaluateScript("setTimeout(() => { requestAnimationFrame(() => { done = true; }); busy(60); }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    const frames = dom.frame_timing.completedFrames(document);
    try testing.expect(frames.len > before);
    // Completed at the rendering update: it has the update's start.
    try testing.expect(frames[frames.len - 1].update_the_rendering_start_time_ns != 0);
}

/// The completed frames after `before`, as (start, end) in ms.
fn framesSince(document: *runtime.Instance, before: usize) []const dom.frame_timing.CompletedFrame {
    const frames = dom.frame_timing.completedFrames(document);
    return frames[@min(before, frames.len)..];
}

fn spanMs(frame: dom.frame_timing.CompletedFrame) f64 {
    return @as(f64, @floatFromInt(frame.end_time_ns - frame.start_time_ns)) / std.time.ns_per_ms;
}

test "a long frame after short frames starts at its own task: a root's frames share no start" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    // Five short frames 30 ms apart (each ends with its task, §3.2.1 step
    // 7), then a 60 ms one. Timer delays are minimums, so the long task
    // starts 150 ms or more after the script; a start left from the first
    // short frame would be within a few ms of it. No upper bound on the
    // span: a loaded host only lengthens it.
    // wall-clock: lower bound: the long task starts no sooner than its five 30 ms timers allow
    const scheduled_ns: i64 = @intCast(platform.monotonicNow().ns);
    _ = try browser.evaluateScript(
        \\let n = 0;
        \\const tick = () => { if (++n < 6) setTimeout(tick, 30); else { busy(60); done = true; } };
        \\setTimeout(tick, 0);
    );
    while (!try truthy(browser, "done")) try loop_settle.settle(browser);
    const frames = framesSince(document, before);
    try testing.expect(frames.len >= 1);
    const long = frames[frames.len - 1];
    try testing.expect(long.start_time_ns >= scheduled_ns + 150 * std.time.ns_per_ms);
    try testing.expect(spanMs(long) >= 59);
    // Ended by its task, not by a rendering update; no style periods.
    try testing.expectEqual(@as(i64, 0), long.update_the_rendering_start_time_ns);
    try testing.expectEqual(@as(f64, 0), long.style_duration_ms);
}

test "two long tasks 20 ms apart complete two frames, the second starting after the first ends" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    _ = try browser.evaluateScript(
        \\setTimeout(() => { busy(60); setTimeout(() => { busy(60); done = true; }, 20); }, 0);
    );
    while (!try truthy(browser, "done")) try loop_settle.settle(browser);
    const frames = framesSince(document, before);
    try testing.expect(frames.len >= 2);
    const first = frames[frames.len - 2];
    const second = frames[frames.len - 1];
    try testing.expect(spanMs(first) >= 59 and spanMs(second) >= 59);
    try testing.expect(second.start_time_ns >= first.end_time_ns);
}

test "a frame ended by its task is long from 50.0 ms of coarsened time: 49.9 ms is not, 50.0 and 50.1 are" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));

    // §3.2.1 record task end time step 7.3-7.4, with no rendering update
    // coming: the frame is long when the duration between the relative high
    // resolution times of its start and the task's end is 50 ms or more.
    // Times are coarsened onto a 125 us grid here (not cross-origin
    // isolated, src/hr_time/coarsen.zig), and the start is on it: 49.9 ms
    // reads 49.875, 50.0 reads 50.0, 50.1 reads 50.0. b31278d71 takes the
    // relative times only within 1 ms of the threshold; this pins both sides.
    const cases = [_]struct { span_ns: i64, long: bool }{
        .{ .span_ns = 48_900_000, .long = false },
        .{ .span_ns = 49_900_000, .long = false },
        .{ .span_ns = 50_000_000, .long = true },
        .{ .span_ns = 50_100_000, .long = true },
    };
    var start_ns: i64 = 1_000_000_000_000; // a multiple of 125 us
    for (cases) |case| {
        const before = dom.frame_timing.completedFrames(document).len;
        dom.frame_timing.recordTaskStartTime(document, start_ns);
        try testing.expect(dom.frame_timing.hasActiveFrameTimingInfo(document));
        dom.frame_timing.recordTaskEndTime(document, start_ns + case.span_ns, false);
        try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));
        const after = dom.frame_timing.completedFrames(document).len;
        try testing.expectEqual(@as(usize, if (case.long) 1 else 0), after - before);
        start_ns += 1_000_000_000;
    }
}
