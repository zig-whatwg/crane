//! GitHub #427 (part of #119), [ruling walk2-3]: while the top-level
//! document loads, a rendering update that overran its frame paces the next
//! rendering opportunity - no sooner than 3 times its cost after its start -
//! as Gecko's refresh driver lowers its rate during a page load
//! (layout/base/nsRefreshDriver.cpp, VsyncRefreshDriverTimer::
//! NotifyVsyncOnMainThread with layout.lower_priority_refresh_driver_during_load,
//! for page_load.deprioritization_period, 5000 ms; MPL, the idea only). HTML
//! leaves rendering opportunities to the user agent ("accounting for ...
//! user agent throttling for performance reasons"; a navigable that cannot
//! sustain 60 Hz "might drop to a more sustainable 30"). Chrome (one
//! BeginMainFrame in flight, cc SchedulerStateMachine::ShouldSendBeginMainFrame)
//! and WebKit (its throttling reasons only, Page::
//! preferredRenderingUpdateFramesPerSecond) ship no such pacing, so outside
//! the load nothing changes.
//!
//! On nytimes.com full-document style updates of 430-480 ms ran back to
//! back before DOMContentLoaded, 10-140 ms apart (the M5 census,
//! wpt-results/lanes/walk2/m5-before-4134da95e): every refresh moment after
//! one found the next trigger.
//!
//! The cheap page runs on the testing platform's virtual clock (frames on
//! the grid, an update that costs nothing); the long update busy-waits
//! 50 ms of real time in its animation frame callback - three frames - and
//! its bound is a lower one, which a loaded host only lengthens; after the
//! load completes the same update paces nothing (the frame clock's recorded
//! paced cost stays 0).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
/// The window event loop (Browser.event_loop's type).
const EventLoop = std.meta.Child(std.meta.Child(@FieldType(Browser, "event_loop")));
/// The tab's frame clock (src/browser/rendering.zig Frames), borrowed.
const FramesPtr = std.meta.Child(@FieldType(@FieldType(EventLoop, "frame_clocks"), "items"));

fn framesOf(browser: *Browser) !FramesPtr {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    if (loop.frame_clocks.items.len != 1) return error.NoFrameClock;
    return loop.frame_clocks.items[0];
}

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const context = browser.current_context orelse return error.NoPage;
    return context.evaluateScriptToString(source, testing.allocator);
}

fn run(browser: *Browser, source: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    try context.runScript(source);
}

fn truthy(browser: *Browser, source: []const u8) !bool {
    const got = try evaluate(browser, source);
    defer testing.allocator.free(got);
    return std.mem.eql(u8, got, "true");
}

/// Turn the loop until `condition` holds (a net of about 20 s of turns).
fn runUntil(browser: *Browser, condition: []const u8) !void {
    var turns: usize = 0;
    while (!try truthy(browser, condition)) : (turns += 1) {
        if (turns == 2000) return error.TimedOut;
        _ = try browser.runEventLoopBlocking(10);
    }
}

/// The numbers a script left in `name` (a JSON array), OWNED by
/// testing.allocator.
fn numbers(browser: *Browser, name: []const u8) ![]f64 {
    var buffer: [64]u8 = undefined;
    const source = try std.fmt.bufPrint(&buffer, "JSON.stringify({s})", .{name});
    const text = try evaluate(browser, source);
    defer testing.allocator.free(text);
    const parsed = try std.json.parseFromSlice([]f64, testing.allocator, text, .{});
    defer parsed.deinit();
    return testing.allocator.dupe(f64, parsed.value);
}

/// A page whose top-level document is still loading: document.open()'s
/// parser stays open until document.close().
fn openLoading(virtual_clock: bool) !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = virtual_clock } });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://walk2-pacing.test/page.html" });
    try run(browser,
        \\document.open();
        \\document.write('<!doctype html><body><p>loading</p>');
    );
    if (!try truthy(browser, "document.readyState === 'loading'")) return error.NotLoading;
    return browser;
}

/// Five animation frames whose callbacks each busy-wait `cost` ms of real
/// time; their starts (performance.now()) in `starts`.
const long_frames =
    \\globalThis.starts = [];
    \\function frame() {
    \\  starts.push(performance.now());
    \\  const t = performance.now();
    \\  while (performance.now() - t < 50) {}
    \\  if (starts.length < 5) requestAnimationFrame(frame);
    \\}
    \\requestAnimationFrame(frame);
;

const cost_ms: f64 = 50;

/// Gecko's deprioritization period: a loading page's first 5 s (ms on its
/// own clock).
const deprioritization_ms: f64 = 5000;

fn cheapPageKeepsSixtyHertz() !void {
    const browser = try openLoading(true);
    defer browser.deinit();
    try run(browser,
        \\globalThis.stamps = [];
        \\function frame(t) { stamps.push(t); if (stamps.length < 8) requestAnimationFrame(frame); }
        \\requestAnimationFrame(frame);
    );
    try loop_settle.settle(browser);
    const stamps = try numbers(browser, "stamps");
    defer testing.allocator.free(stamps);
    try testing.expectEqual(@as(usize, 8), stamps.len);
    // Consecutive refresh moments: one 60 Hz interval apart, every time (the
    // timestamps are coarsened, HR Time's "coarsen time": 0.25 ms of slack).
    for (stamps[1..], stamps[0 .. stamps.len - 1]) |now, before| {
        try testing.expectApproxEqAbs(@as(f64, 1000.0 / 60.0), now - before, 0.25);
    }
}

test "a cheap page keeps one rendering opportunity per refresh while it loads" {
    try cheapPageKeepsSixtyHertz();
}

fn longUpdateWhileLoadingIsPaced() !void {
    const browser = try openLoading(false);
    defer browser.deinit();
    try run(browser, long_frames);
    try runUntil(browser, "starts.length === 5");
    if (!try truthy(browser, "document.readyState === 'loading'")) return error.NotLoading;
    const starts = try numbers(browser, "starts");
    defer testing.allocator.free(starts);
    // The pacing holds inside Gecko's deprioritization period - the page's
    // first 5 s, on its own clock. Every frame that starts inside it is held
    // to it; a loaded host that aged the page past it before its fifth frame
    // leaves fewer to check, never a failure (lane count1: was "the fifth
    // frame starts before 5 s", a bet on the host's speed).
    var checked: usize = 0;
    for (starts[1..], starts[0 .. starts.len - 1]) |now, before| {
        if (now >= deprioritization_ms) break;
        if (now - before < 2.9 * cost_ms) std.debug.print("frame starts {d:.1} ms apart (want at least {d:.1})\n", .{ now - before, 2.9 * cost_ms });
        // The update that started at `before` took at least `cost_ms`: the
        // next starts 3 times that after it (the update's own steps before
        // the callback take well under 0.1 of it).
        try testing.expect(now - before >= 2.9 * cost_ms);
        checked += 1;
    }
    if (checked == 0) {
        std.debug.print("the page was {d:.0} ms old at its second frame: past the deprioritization period, nothing to check\n", .{starts[1]});
        return error.SkipZigTest;
    }
    // The spacing above is the pacing, observed. The frame clock's own
    // record of it (`paced_cost_ns`) is not read: every later update resets
    // it, and whether the last one paced depends on its END against the
    // period's 5 s - a race a loaded host loses (macOS verify, batched: 4 of
    // 10 with the record checked).
}

test "a rendering update that overran its frame while the page loads paces the next opportunity to 3 times its cost" {
    try longUpdateWhileLoadingIsPaced();
}

fn longUpdateAfterLoadIsNotPaced() !void {
    const browser = try openLoading(false);
    defer browser.deinit();
    try run(browser, "document.close();");
    try runUntil(browser, "document.readyState === 'complete'");
    try run(browser, long_frames);
    try runUntil(browser, "starts.length === 5");
    // Each of those updates took at least `cost_ms`, more than a refresh
    // interval, and paces nothing: the next opportunity stays the refresh
    // moment after its end (read from the frame clock, which a loaded host's
    // timing cannot move).
    const frames = try framesOf(browser);
    try testing.expect(frames.interval_ns < @as(i64, @intFromFloat(cost_ms * std.time.ns_per_ms)));
    try testing.expectEqual(@as(i64, 0), frames.paced_cost_ns);
}

test "a rendering update that overran its frame after the load completed is not paced" {
    try longUpdateAfterLoadIsNotPaced();
}
