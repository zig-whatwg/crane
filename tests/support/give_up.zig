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
const builtin = @import("builtin");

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

/// A test's limit on one BrowserHost call - `evaluate`'s `timeout_ms`, a
/// navigation's `NavigateOptions.timeout_ms` - when the limit only gives up
/// (GH #625): at least `floor_ms`, checked when the test compiles, as
/// `Deadline.start`. The product applies the limit on the host's clock, so a
/// 5 s limit is a 5 s give-up a stalled host reaches with no clock read in
/// the test at all. A host whose test set `BrowserHost.test_give_up` (GH
/// #616) gives up on a stopped Browser instead and ignores it. `zig build
/// lint-test-clocks` (host-limit) fails on a host call's limit in test code
/// that is neither this nor `assertedTimeout`, written as the limit itself.
pub fn hostCall(comptime limit_ms: u64) u64 {
    comptime if (limit_ms < floor_ms) @compileError(std.fmt.comptimePrint(
        "a host call's give-up of {d} ms is under give_up.floor_ms ({d} ms): a stalled host reaches it - use give_up.hostCall(give_up.default_ms), or give_up.assertedTimeout when the test asserts the product's timeout",
        .{ limit_ms, floor_ms },
    ));
    return limit_ms;
}

/// A BrowserHost call's limit that is a PRODUCT TIMEOUT THE TEST ASSERTS
/// (GH #625): the call is expected to time out, or the timeout is what the
/// test is about - any length. `asserts` says what the test asserts of it
/// (lint-test-clocks requires it, and the limit written as this call
/// itself, never through a variable): `grep -rn assertedTimeout tests/`
/// lists every one.
pub fn assertedTimeout(ms: u64, comptime asserts: []const u8) u64 {
    comptime if (asserts.len == 0) @compileError("give_up.assertedTimeout: say what the test asserts of the timeout");
    return ms;
}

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

/// The longest a test's host call waits in all once its give-up watches the
/// Browser's thread (BrowserHost.test_give_up, GH #616): a Browser that keeps
/// working without answering - a livelock, a script that never returns, a
/// host too slow for the test - fails by name here, before the launcher's
/// per-test timeout (300 s) ends the test unnamed. Lane flk605's ruled limit
/// on a busy page's wait, for the same reason.
pub const host_call_limit_ms: u64 = 180_000;

/// What a thread of this process is doing, read from outside it by its id
/// (std.Thread.getCurrentId on it): its CPU time so far, in nanoseconds (in
/// the OS's own steps: 10 ms on Linux, finer on macOS), and whether it is
/// running or ready to run - not waiting. A host call's give-up asks it of the Browser's thread
/// (GH #616): a starved thread is runnable and slow, a stopped one waits and
/// uses nothing.
pub const ThreadState = struct {
    cpu_ns: u64,
    runnable: bool,
};

/// `ThreadState` of thread `tid`, or null where it cannot be read (another
/// OS, a thread that ended). Linux: /proc/self/task/<tid>/stat - its state
/// (R) and utime + stime (proc(5)). macOS: proc_pidinfo
/// PROC_PIDTHREADID64INFO, which takes the 64-bit thread id
/// pthread_threadid_np gives: pth_run_state (TH_STATE_RUNNING) and
/// pth_user_time + pth_system_time (<sys/proc_info.h>; perf_bench reads the
/// process's own the same way, tools/perf_bench/proc_linux.zig, proc_darwin.zig).
pub fn threadState(tid: u64) ?ThreadState {
    return switch (builtin.os.tag) {
        .linux => linuxThreadState(tid),
        .macos => darwinThreadState(tid),
        else => null,
    };
}

fn linuxThreadState(tid: u64) ?ThreadState {
    const linux = std.os.linux;
    var path_buf: [64]u8 = undefined;
    const path = std.fmt.bufPrintSentinel(&path_buf, "/proc/self/task/{d}/stat", .{tid}, 0) catch return null;
    const rc = linux.open(path, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
    if (linux.errno(rc) != .SUCCESS) return null;
    const fd: linux.fd_t = @intCast(rc);
    defer _ = linux.close(fd);
    var buf: [1024]u8 = undefined;
    var n: usize = 0;
    while (n < buf.len) {
        const got = linux.read(fd, buf[n..].ptr, buf.len - n);
        switch (linux.errno(got)) {
            .SUCCESS => {},
            .INTR => continue,
            else => return null,
        }
        if (got == 0) break;
        n += got;
    }
    return parseLinuxStat(buf[0..n]);
}

/// /proc's utime and stime count clock ticks of USER_HZ, which the kernel
/// fixes at 100 for user space on every architecture (proc(5):
/// sysconf(_SC_CLK_TCK); include/asm-generic/param.h).
const ns_per_clock_tick: u64 = std.time.ns_per_s / 100;

/// One /proc/<pid>/task/<tid>/stat line: the name (field 2) is in
/// parentheses and may hold spaces and parentheses itself, so the fields are
/// counted from the LAST `)` (proc(5)).
pub fn parseLinuxStat(text: []const u8) ?ThreadState {
    const close = std.mem.lastIndexOfScalar(u8, text, ')') orelse return null;
    var it = std.mem.tokenizeAny(u8, text[close + 1 ..], " \n");
    // Field 3, the state, then on: utime and stime are fields 14 and 15.
    var fields: [13][]const u8 = undefined;
    for (&fields) |*field| field.* = it.next() orelse return null;
    if (fields[0].len != 1) return null;
    const utime = std.fmt.parseInt(u64, fields[11], 10) catch return null;
    const stime = std.fmt.parseInt(u64, fields[12], 10) catch return null;
    return .{ .cpu_ns = (utime + stime) *| ns_per_clock_tick, .runnable = fields[0][0] == 'R' };
}

/// <sys/proc_info.h> struct proc_threadinfo.
const ProcThreadInfo = extern struct {
    pth_user_time: u64,
    pth_system_time: u64,
    pth_cpu_usage: i32,
    pth_policy: i32,
    pth_run_state: i32,
    pth_flags: i32,
    pth_sleep_time: i32,
    pth_curpri: i32,
    pth_priority: i32,
    pth_maxpriority: i32,
    pth_name: [64]u8,
};
const PROC_PIDTHREADID64INFO: c_int = 15;
/// <mach/thread_info.h>: "thread is running normally" - on a core or ready
/// for one.
const TH_STATE_RUNNING: i32 = 1;

const darwin = if (builtin.os.tag == .macos) struct {
    extern "c" fn proc_pidinfo(pid: c_int, flavor: c_int, arg: u64, buffer: ?*anyopaque, buffersize: c_int) c_int;
} else struct {};

fn darwinThreadState(tid: u64) ?ThreadState {
    if (comptime builtin.os.tag != .macos) return null;
    var info: ProcThreadInfo = undefined;
    const size: c_int = @sizeOf(ProcThreadInfo);
    if (darwin.proc_pidinfo(std.c.getpid(), PROC_PIDTHREADID64INFO, tid, &info, size) != size) return null;
    return .{ .cpu_ns = info.pth_user_time +% info.pth_system_time, .runnable = info.pth_run_state == TH_STATE_RUNNING };
}
