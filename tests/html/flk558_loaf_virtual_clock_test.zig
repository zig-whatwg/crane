//! Long Animation Frames times a frame on its Browser's clock - the one its
//! window realm's HR-Time reads - never on the process clock (GitHub #573).
//!
//! A window realm's performance.now() and timeOrigin, and its event loop's
//! frame clock, read the Browser's clock (html.platform_state.clockOf; the
//! testing platform's opt-in virtual clock). Long Animation Frames took
//! every moment from the process clock instead: the task's start and end,
//! the rendering task's start, "record rendering time", "mark paint timing"
//! and every script timing moment. On a virtual clock an entry's startTime
//! was then a process-clock moment made relative to a virtual time origin,
//! and a frame was long only when it spent real time: a test could not make
//! one with the clock it controls (GitHub #558's sweep needs exactly that).
//! On darwin and linux the Browser's clock is the process clock, so nothing
//! a page sees there changes.
//!
//! Here an animation frame callback moves the virtual clock (the testing
//! platform's advanceClock, through a built-in the test defines on the
//! page's global): 10 ms makes a frame that is not long, 60 ms one that is,
//! with its callback a listed script, on the clock the page's HR-Time reads.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const loop_settle = @import("loop_settle.zig");

const is_testing = std.mem.eql(u8, platform.name, "testing");

const page_url = "https://flk558-loaf.test/page.html";

/// `advanceClock(ms)`: the testing platform's advanceClock for the Browser
/// whose platform state is `data`, called from inside a script - the clock
/// moves while the script runs, as real time moves under a long script.
fn advanceSteps(data: ?*anyopaque, args: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    const browser_platform: *platform.BrowserPlatform = @ptrCast(@alignCast(data.?));
    if (args.len == 0) return runtime.EngineError.TypeError;
    const ms = switch (args[0]) {
        .number => |n| n,
        else => return runtime.EngineError.TypeError,
    };
    if (!(ms > 0) or ms > 1_000) return runtime.EngineError.TypeError;
    platform.adapter.advanceClock(browser_platform, @intFromFloat(ms * std.time.ns_per_ms));
    return .undefined;
}

fn ignoreReport(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn expectAnswer(realm: runtime.Context, source: []const u8, want: []const u8) !void {
    const got = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
    try testing.expectEqualStrings(want, got);
}

test "Long Animation Frames: a frame is long on the Browser's virtual clock, its entry on the page's HR-Time clock" {
    if (comptime !is_testing) return error.SkipZigTest;
    // Outlives the realm it is defined on: the Browser ends first.
    var advance: runtime.BuiltinFunction = .{ .steps = advanceSteps, .data = null };
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    defer browser.deinit();
    const state = browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
    advance.data = state.browser orelse return error.NoPlatformState;

    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><body>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
    const realm = browser.getRealm() orelse return error.NoRealm;
    try engine.defineBuiltinFunction(realm, "advanceClock", 1, &advance);

    try expectAnswer(realm,
        \\globalThis.entries = [];
        \\new PerformanceObserver(list => { for (const e of list.getEntries()) entries.push(e); }).observe({ type: 'long-animation-frame' });
        \\requestAnimationFrame(() => advanceClock(10));
        \\'ok'
    , "ok");
    try loop_settle.settle(browser);
    // A frame of 10 ms and a little: not long.
    try expectAnswer(realm, "String(entries.length)", "0");

    try expectAnswer(realm, "requestAnimationFrame(t => { globalThis.stamp = t; advanceClock(60); }); 'ok'", "ok");
    try loop_settle.settle(browser);
    // One long frame: 60 ms and more, its callback a listed script of 60 ms
    // and more, and every moment on the clock the page's HR-Time reads - the
    // rendering update starts at the frame's own timestamp (the refresh
    // moment the virtual clock moved to; a process-clock moment made
    // relative to the virtual time origin is far from it), the frame starts
    // before it and ends 60 ms after it or later.
    try expectAnswer(realm,
        \\entries.length === 0 ? 'none' : [
        \\  entries.length,
        \\  entries[0].duration >= 60,
        \\  Math.abs(entries[0].renderStart - stamp) <= 1,
        \\  entries[0].startTime <= entries[0].renderStart,
        \\  entries[0].startTime + entries[0].duration >= stamp + 60,
        \\  entries[0].scripts.length,
        \\  entries[0].scripts[0].invokerType,
        \\  entries[0].scripts[0].duration >= 60,
        \\  entries[0].scripts[0].startTime >= entries[0].renderStart,
        \\].join(' ')
    , "1 true true true true 1 user-callback true true");
}
