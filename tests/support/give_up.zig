//! The two places a test may still read the wall clock (module `give_up`,
//! imported by every test directory's root; build.zig makeTestExe; lane
//! count1, [ruling count1-1]).
//!
//! The user, 2026-12-14: "tests shouldn't be checking time, they should be
//! checking instruction count" (tests/AGENTS.md, "Tests come first"). A test
//! asserts work as retired instructions (module `instruction_count`), order
//! as counted events, and a product's own deadline on a controlled clock.
//! Wall time is left two jobs, both here:
//! - `Deadline`: a GIVE-UP limit that turns a hang into a failure. Never under
//!   `floor_ms` (checked when the test compiles): a loaded pool host stalls a
//!   test for seconds - paging, a starved thread, a disk held in fsync - and
//!   a give-up that a stall can reach is an upper bound by another name.
//!   It answers only "gave up", never how long anything took, so no test can
//!   bound a duration with it.
//! - `Elapsed`: a LOWER bound the product must honour (a timer never fires
//!   before its delay). Load only lengthens time, so it cannot break a lower
//!   bound; `Elapsed` has no way to assert an upper one.
//! `zig build lint-test-clocks` counts every other read of the host clock in
//! test code, and its baseline only goes down.

const std = @import("std");

/// The shortest give-up limit: far past a host stall (the slowest seen on
/// the pool, a test 36 times slower beside paging builds, took seconds).
pub const floor_ms: u64 = 30_000;

/// The give-up limit to use when the test has no reason for another.
pub const default_ms: u64 = 60_000;

fn now() std.Io.Timestamp {
    return std.Io.Timestamp.now(std.testing.io, .awake);
}

fn millisSince(start: std.Io.Timestamp) u64 {
    const ns = start.durationTo(now()).nanoseconds;
    return if (ns <= 0) 0 else @intCast(@divTrunc(ns, std.time.ns_per_ms));
}

/// A give-up limit: a wait that has not ended by it is a hang, and fails.
pub const Deadline = struct {
    started: std.Io.Timestamp,
    limit_ms: u64,

    /// Starts a give-up limit of `limit_ms`, at least `floor_ms`.
    pub fn start(comptime limit_ms: u64) Deadline {
        comptime if (limit_ms < floor_ms) @compileError(std.fmt.comptimePrint(
            "a give-up limit of {d} ms is under give_up.floor_ms ({d} ms): a stalled host reaches it - wait for the event, count it, or use a controlled clock",
            .{ limit_ms, floor_ms },
        ));
        return .{ .started = now(), .limit_ms = limit_ms };
    }

    /// `start(default_ms)`.
    pub fn default() Deadline {
        return start(default_ms);
    }

    /// Whether the limit has passed: the wait is a hang.
    pub fn expired(self: *const Deadline) bool {
        return millisSince(self.started) >= self.limit_ms;
    }

    /// error.GaveUp, saying what never came, once the limit has passed.
    pub fn check(self: *const Deadline, what: []const u8) error{GaveUp}!void {
        if (!self.expired()) return;
        std.debug.print("gave up after {d} ms (the give-up limit) waiting for {s}\n", .{ self.limit_ms, what });
        return error.GaveUp;
    }
};

/// Time since a moment, for a LOWER bound only.
pub const Elapsed = struct {
    started: std.Io.Timestamp,

    pub fn start() Elapsed {
        return .{ .started = now() };
    }

    /// Whether at least `ms` have passed.
    pub fn atLeast(self: *const Elapsed, ms: u64) bool {
        return millisSince(self.started) >= ms;
    }

    /// Fails unless at least `ms` have passed: the product waited what it
    /// must (`what`).
    pub fn expectAtLeast(self: *const Elapsed, ms: u64, what: []const u8) error{TestUnexpectedResult}!void {
        const passed = millisSince(self.started);
        if (passed >= ms) return;
        std.debug.print("{s}: {d} ms passed, at least {d} ms expected\n", .{ what, passed, ms });
        return error.TestUnexpectedResult;
    }
};
