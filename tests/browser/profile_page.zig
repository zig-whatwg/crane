//! The settle-wait of the tests that run a page on a profile directory
//! (tests/browser prof1_* and prof2_*): turn the Browser's event loop until
//! the page's promise has settled, with real time only as the guard against
//! a promise that never does.
//!
//! Waits for the condition, not for a count of turns: runEventLoopBlocking
//! returns once nothing is pending, so a turn spent waiting on another
//! thread is not the 10 ms it is given, and with a profile directory each
//! storage operation is a job on the Browser's storage sequence that
//! commits to disk (kit/sqlite, synchronous=FULL: an fsync each) - lane
//! flakes9, queue 188.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const platform = @import("platform");

/// The guard the tests wait with: a promise unsettled this long is a hang.
pub const guard_ns: u64 = 120 * std.time.ns_per_s;

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(source, testing.allocator);
}

/// Turn the Browser's loop until the page's `globalThis.answer` is no
/// longer 'pending', and answer it (the caller frees it). error.NeverSettled
/// once `guard` nanoseconds have passed.
pub fn awaitAnswer(browser: *Browser, guard: u64) ![]u8 {
    const end_ns = platform.monotonicNow().ns + guard;
    while (true) {
        const answer = try evaluate(browser, "globalThis.answer");
        if (!std.mem.eql(u8, answer, "pending")) return answer;
        testing.allocator.free(answer);
        if (platform.monotonicNow().ns > end_ns) return error.NeverSettled;
        _ = try browser.runEventLoopBlocking(10);
    }
}
