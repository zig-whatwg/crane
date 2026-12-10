//! A timer armed so far ahead that its deadline does not fit the event
//! loop's i64 nanoseconds (GitHub #175, lane leak1).
//!
//! AbortSignal.timeout() takes `[EnforceRange] unsigned long long`
//! milliseconds: up to 2^53 - 1, which is about 9.0e21 ns - past i64's
//! 9.2e18. The timer manager keeps the deadline in i128, and the loop read it
//! into i64 in three places:
//! - nextWakeUpNs (`@intCast` of the deadline): a virtual clock's loop going
//!   idle with such a timer armed panicked - the issue's crash;
//! - nextTimerDueNs (whole milliseconds times ns_per_ms in i64): every loop,
//!   on the REAL clock too, as soon as an idle period starts beside such a
//!   timer - `AbortSignal.timeout(Number.MAX_SAFE_INTEGER)` and a
//!   requestIdleCallback() were a page-triggerable panic;
//! - the testing platform's virtual clock, once a loop fast-forwarded it near
//!   i64's end: its wall clock (the start date plus the monotonic time)
//!   overflowed at the next Date.now().
//! Now both conversions saturate, as Chromium's TimeTicks arithmetic does
//! (base/test/task_environment.cc FastForwardUntilNoTasksRemain:
//! "TimeTicks::operator+(TimeDelta) uses saturated arithmetic"), and the
//! virtual clock moves only within its range: a wake-up past it is one it
//! never reaches, so the loop waits for it as a real clock's loop waits for a
//! timer centuries away.
//!
//! Each Browser runs on a thread of its own (a Browser's agent belongs to the
//! thread that made it) and on std.testing.allocator.
const std = @import("std");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const platform = @import("platform");

const is_testing = std.mem.eql(u8, platform.name, "testing");

fn onThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        fn run(result: *anyerror!void) void {
            result.* = body();
        }
    };
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&result});
    thread.join();
    try result;
}

/// A Browser with the testing platform's options `options` (no snapshot, no
/// storage), on about:blank.
fn open(options: platform.PlatformBrowserOptions) !*Browser {
    return Browser.init(std.testing.allocator, .{ .snapshot_path = "", .platform = options });
}

/// `script`'s completion value, ToString'd, must be `expected`.
fn expectPage(browser: *Browser, script: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(script, std.testing.allocator);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings(expected, got);
}

/// A page that arms AbortSignal.timeout(`ms`) and notes the clocks.
fn armTimeout(browser: *Browser, comptime ms: []const u8) !void {
    try expectPage(browser,
        \\globalThis.t0 = performance.now();
        \\globalThis.d0 = Date.now();
        \\globalThis.signal = AbortSignal.timeout(
    ++ ms ++
        \\);
        \\'armed';
    , "armed");
}

/// The loop with nothing to run but the far timer, turned for a short real
/// time: it must come back - neither panicking nor spinning on a clock that
/// cannot reach the timer - with the clock where it was and the timer
/// still armed.
fn expectIdlesUnmoved(browser: *Browser) !void {
    _ = try browser.runEventLoopBlocking(100);
    try expectPage(browser, "String(performance.now() - t0) + ' ' + String(Date.now() - d0) + ' ' + signal.aborted", "0 0 false");
}

fn pastI64() !void {
    const browser = try open(.{ .virtual_clock = true });
    defer browser.deinit();
    // 2^53 - 1 ms: about 9.0e21 ns, past i64's 9.2e18.
    try armTimeout(browser, "Number.MAX_SAFE_INTEGER");
    try expectIdlesUnmoved(browser);
}

test "leak1 RED (#175): a virtual clock's loop idles with a timer whose deadline is past i64 nanoseconds - no panic, the clock stays, the timer stays armed" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onThread(pastI64);
}

fn pastTheClocksRange() !void {
    const browser = try open(.{ .virtual_clock = true });
    defer browser.deinit();
    // 8e12 ms: 8.0e18 ns, inside i64 - but the clock's wall time there (the
    // 2026 start plus 8.0e18 ns) is past i64, and a loop adding a frame or
    // an idle period to that `now` is at the edge of it too.
    try armTimeout(browser, "8e12");
    try expectIdlesUnmoved(browser);
}

test "leak1 RED (#175): a virtual clock's loop idles with a timer inside i64 but past the clock's own range - Date.now() still reads, the clock stays" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onThread(pastTheClocksRange);
}

fn farButInRange() !void {
    const browser = try open(.{ .virtual_clock = true });
    defer browser.deinit();
    // 1e12 ms, about 31.7 years: far, and well inside the clock's range.
    try armTimeout(browser, "1e12");
    _ = try browser.runEventLoopBlocking(60_000);
    // The clock moved exactly to the timer, and the signal aborted with it.
    try expectPage(browser, "String(performance.now() - t0) + ' ' + String(Date.now() - d0) + ' ' + signal.aborted", "1000000000000 1000000000000 true");
}

test "leak1 GUARD (#175): a far timer inside the virtual clock's range is still fast-forwarded to and fires" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onThread(farButInRange);
}

fn idleBesideFarTimer() !void {
    // The platform's own clocks: what every page runs on.
    const browser = try open(.{});
    defer browser.deinit();
    try armTimeout(browser, "Number.MAX_SAFE_INTEGER");
    // An idle period's start bounds it by the next timer (HTML "start an idle
    // period" step 1): the far one.
    try expectPage(browser, "globalThis.ran = false; requestIdleCallback(() => ran = true); 'asked'", "asked");
    const deadline = platform.monotonicNow().ns + 30 * std.time.ns_per_s;
    while (platform.monotonicNow().ns < deadline) {
        _ = try browser.runEventLoopBlocking(50);
        const page = browser.current_context orelse return error.NoPage;
        const ran = try page.evaluateScriptToString("String(ran)", std.testing.allocator);
        defer std.testing.allocator.free(ran);
        if (std.mem.eql(u8, ran, "true")) break;
    }
    try expectPage(browser, "String(ran) + ' ' + signal.aborted", "true false");
}

test "leak1 RED (#175): on the real clock, an idle callback beside AbortSignal.timeout(Number.MAX_SAFE_INTEGER) runs - the idle period's bound saturates instead of panicking" {
    try onThread(idleBesideFarTimer);
}
