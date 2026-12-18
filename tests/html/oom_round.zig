//! One round of an out-of-memory sweep in a native test: allocation `index`
//! (counted by the Browser's FailingAllocator from now on) fails, and every
//! one after it, until the work the round is meant to fail has run.
//!
//! The sweeps used to end a round after `runEventLoopBlocking(50)`: 50 ms of
//! WALL time. On a loaded or starved host the work - a frame's navigation,
//! an observer's rendering update - need not even start within 50 ms, so a
//! round failed nothing, and "a round past the last allocation fails
//! nothing" ended the sweep after two rounds: bindfix2_observer_delivery_oom
//! _test "the sweep ended after 2 rounds" in lane flakes4's loaded macOS gate
//! (queue 92), the same shape as queue 85's navigable_failed_commit_oom_test.
//! So `run` turns the loop until it has nothing left to do (loop_settle's
//! bound as the net), and a sweep takes a round that failed nothing as its
//! end only after checking that the round's work ran (each sweep's own
//! check: error.RoundRanNothing).
//!
//! The round ends with the turn in which its failure was induced, as it did
//! when that turn was the whole round: what the loop still holds then runs
//! with memory again, after `disarm`. A loop whose work keeps failing would
//! otherwise never go idle while the failure is armed.
const std = @import("std");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");
const clock = @import("clock");

const FailingAllocator = std.testing.FailingAllocator;

/// Allocation `index` from now fails, and every one after it.
pub fn arm(failing: *FailingAllocator, index: usize) void {
    failing.has_induced_failure = false;
    failing.fail_index = failing.alloc_index + index;
}

/// Turn `browser`'s event loop until the round's work has run: until it
/// failed (the turn in which the round's failure was induced ends the
/// round, as the old 50 ms turn ended it then too - what the loop still
/// holds runs with memory again, after `disarm`), or the loop has nothing
/// left to do (every task, timer and frame the work queued has run).
/// `loop_settle.bound_ms` in all is the net for a loop that never goes idle.
pub fn run(browser: *browser_mod.Browser, failing: *const FailingAllocator) void {
    const event_loop = browser.event_loop orelse return;
    var turns: usize = 0;
    while (turns < loop_settle.bound_ms / turn_ms) : (turns += 1) {
        runFor(event_loop, failing, browser);
        if (failing.has_induced_failure) return;
        if (!event_loop.hasPendingWork()) return;
    }
}

/// `turn_ms` of the loop's turns, as Browser.runEventLoopBlocking(turn_ms)
/// runs them - at least one, then until the deadline or no pending work -
/// except that it also stops once the round is done (`roundDone`): a frame
/// clock that could not arm is pending work while memory stays out, and the
/// turns after the round's failure only tried to arm it again (GitHub #574;
/// the geo2 long-frame sweep spent 50 ms on each such round).
fn runFor(event_loop: anytype, failing: *const FailingAllocator, browser: *browser_mod.Browser) void {
    var now = clock.monotonicMillis();
    const deadline = now + @as(i64, @intCast(turn_ms));
    while (true) {
        if (event_loop.agentKilled()) return;
        const remaining: u64 = if (now >= deadline) 0 else @intCast(deadline - now);
        _ = event_loop.runOnceBlocking(remaining);
        if (roundDone(browser, failing)) return;
        now = clock.monotonicMillis();
        if (now >= deadline) return;
    }
}

/// Whether a round's loop has nothing left that it can do: no pending work -
/// or, while the round's failure is still armed and has been induced,
/// nothing pending but a frame clock waiting to arm (GitHub #574,
/// [ruling clk574-8]). Out of memory the clock cannot arm its timer or queue
/// its rendering task, and it is pending work so that the loop never idles
/// while a callback waits for a frame; it tries again once per refresh
/// interval. A failure that never ends - FailingAllocator fails every
/// allocation from its index on - never lets it arm, so a round that waits for
/// idle waited out its whole bound instead (iframe_policy_container_oom_test's
/// contentWindow sweep: 6.3 s at main 3c2311dd6, 136.5 s with the retry).
/// Once memory is back the clock arms on the next turn: what the round left
/// runs then (tests/html/clk574_frame_clock_oom_rearm_test.zig pins that).
pub fn roundDone(browser: *browser_mod.Browser, failing: *const FailingAllocator) bool {
    const event_loop = browser.event_loop orelse return true;
    if (!event_loop.hasPendingWork()) return true;
    if (failing.fail_index == std.math.maxInt(usize) or !failing.has_induced_failure) return false;
    return !event_loop.hasPendingWorkBesidesArming();
}

/// One turn of `run`: a round's failure ends the round within a turn of it.
const turn_ms: u64 = 50;

/// Memory again. Whether the round failed an allocation.
pub fn disarm(failing: *FailingAllocator) bool {
    failing.fail_index = std.math.maxInt(usize);
    return failing.has_induced_failure;
}
