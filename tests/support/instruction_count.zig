//! The instructions a piece of code retires, for a test's claim about how
//! much WORK it takes (module `instruction_count`, imported by every test
//! directory's root; build.zig makeTestExe).
//!
//! The user, 2026-12-14: "tests shouldn't be checking time, they should be
//! checking instruction count" (tests/AGENTS.md, "Tests come first"). A
//! claim about work ("a read is cheap", "the cost does not grow with N") is
//! asserted as retired instructions, which a loaded or stalled host does not
//! change; wall time it does. Where the counter is unavailable the test
//! SKIPS with the reason - it never falls back to time.
//!
//! What is counted (lane count1, [ruling count1-1]):
//! - Linux: perf_event_open(2) on the CALLING THREAD, `inherit` set,
//!   user-space instructions (`instructions:u`, what
//!   kernel.perf_event_paranoid = 2 lets a user count of their own threads):
//!   this thread and every thread it starts after the counter opened - the
//!   code under test, the threads its Browser starts included - and nothing
//!   of a thread already running (another test's leftovers, the
//!   many-Browsers variant's busy Browser). A read sums the inherited copies,
//!   exited ones folded in (tools/perf_bench/perf_event_linux.zig says how).
//! - macOS: proc_pid_rusage(RUSAGE_INFO_V4) `ri_instructions` of this
//!   process: SELF-scoped - every thread of the process, and the kernel's
//!   work for it. macOS's per-thread counts (thread_selfcounts,
//!   PROC_PIDTHREADCOUNTS) are private SPI, absent from the SDK's headers, so
//!   the process count is the one public counter. It reads 0 in a virtual
//!   machine. Under the many-Browsers variant the busy Browser runs on
//!   another thread of the process, so a count skips there.
//! The readers are perf_bench's own (module `perf_counters`,
//! tools/perf_bench/counters.zig), not a copy.
//!
//! A count does not carry between instruction sets, nor between a plain
//! build and a ThreadSanitizer one: a bound is per OS, or a RATIO between two
//! counts of the same build (the work at 1,000 items against 10), and an
//! absolute bound goes through `budget`, which scales it for TSan.
//!
//!     const n = try instruction_count.of(storeOne, .{&store});
//!     try testing.expect(n <= instruction_count.budget(if (linux) 40_000 else 60_000));
//!
//! A test that cannot count prints why and returns error.SkipZigTest.

const std = @import("std");
const builtin = @import("builtin");
const counters = @import("perf_counters");

const perf_event = counters.perf_event;
const proc = counters.proc;

/// How much more a ThreadSanitizer build may retire than a plain Debug one
/// for the same work: each load and store of Crane's own code is a call into
/// the TSan runtime. Measured on the pool (lane count1, 2026-12-14): the
/// memory storage backend 18x on Linux and 10x on macOS, the event loop's
/// idle wait 12x and 7x, a finalizer look 6x and 3x, a regular expression
/// in V8 (uninstrumented, a prebuilt) 1x. `budget` multiplies by it in a
/// -Dsanitize-thread build.
pub const tsan_factor: u64 = 25;

/// An absolute bound, written for the plain Debug build: the same bound in a
/// -Dsanitize-thread build, scaled by `tsan_factor`.
pub fn budget(plain: u64) u64 {
    return if (builtin.sanitize_thread) plain * tsan_factor else plain;
}

/// Why a count cannot be taken here.
pub const Refusal = enum {
    /// The OS is neither Linux nor macOS.
    unsupported_os,
    /// Linux: the kernel does not let this user count (perf_event_paranoid).
    not_permitted,
    /// No hardware instruction counter: a virtual machine without a PMU
    /// (Linux), or macOS's count reading 0.
    no_counter,
    /// macOS under the many-Browsers variant: the process count would hold
    /// the busy Browser's thread.
    many_browsers,
};

/// What a skip prints, naming what refused the count.
pub fn reason(refusal: Refusal) []const u8 {
    return switch (refusal) {
        .unsupported_os => "this OS has no instruction counter here (Linux perf_event_open and macOS proc_pid_rusage only)",
        .not_permitted => "kernel.perf_event_paranoid does not let this user count its own instructions (2 or less does)",
        .no_counter => "no hardware instruction counter: a virtual machine without a PMU, or macOS reading 0 instructions",
        .many_browsers => "the many-Browsers variant's busy Browser runs in this process, and macOS counts the whole process",
    };
}

/// Prints why and skips: the test's answer wherever the count is refused.
pub fn skip(refusal: Refusal) error{SkipZigTest} {
    std.debug.print("instruction_count: {s}: skipped\n", .{reason(refusal)});
    return error.SkipZigTest;
}

pub const Counter = struct {
    backend: Backend,
    /// The reading at `start`; `read` answers the instructions since.
    base: u64,

    const Backend = switch (builtin.os.tag) {
        .linux => perf_event.Counter,
        .macos => i32,
        else => void,
    };

    /// Starts counting the instructions this thread (Linux: and the threads
    /// it starts from now) or this process (macOS) retires. Skips, saying
    /// why, where they cannot be counted.
    pub fn start() error{SkipZigTest}!Counter {
        switch (builtin.os.tag) {
            .linux => {
                const counter = perf_event.Counter.open(.instructions, 0, true) catch |err| return skip(switch (err) {
                    error.NotPermitted => .not_permitted,
                    else => .no_counter,
                });
                errdefer counter.close();
                const first = counter.read() orelse return skip(.no_counter);
                return .{ .backend = counter, .base = first.estimate() };
            },
            .macos => {
                if (manyBrowsers()) return skip(.many_browsers);
                const me: i32 = @intCast(std.c.getpid());
                const first = proc.usageOf(me) orelse return skip(.no_counter);
                if (first.instructions == 0) return skip(.no_counter);
                return .{ .backend = me, .base = first.instructions };
            },
            else => return skip(.unsupported_os),
        }
    }

    /// The instructions retired since `start`.
    pub fn read(self: *const Counter) u64 {
        const now: u64 = switch (builtin.os.tag) {
            .linux => if (self.backend.read()) |v| v.estimate() else self.base,
            .macos => if (proc.usageOf(self.backend)) |u| u.instructions else self.base,
            else => self.base,
        };
        return now -| self.base;
    }

    pub fn deinit(self: *Counter) void {
        if (builtin.os.tag == .linux) self.backend.close();
        self.* = undefined;
    }

    /// Whether the launcher runs this process under the many-Browsers
    /// variant (tools/test_launcher child.zig `many_browsers_variable`).
    fn manyBrowsers() bool {
        const value = std.testing.environ.getPosix("CRANE_TEST_MANY_BROWSERS") orelse return false;
        return value.len > 0 and !std.mem.eql(u8, value, "0");
    }
};

/// The instructions `function(args...)` retires; its error, if it fails.
/// Skips, saying why, where they cannot be counted.
pub fn of(comptime function: anytype, args: anytype) !u64 {
    var counter = try Counter.start();
    defer counter.deinit();
    const result = @call(.never_inline, function, args);
    if (@typeInfo(@TypeOf(result)) == .error_union) _ = try result;
    return counter.read();
}

/// The instructions one call of `function(args...)` retires, for work too
/// small to count alone: `calls` calls counted together and divided, the
/// fewest of `runs` such counts (a count holds what else the process did
/// meanwhile on macOS, and a first call's page faults on both), after
/// `calls / 10` (at most 100) calls of warm-up. Skips where it cannot count.
pub fn perCall(calls: u64, runs: u64, comptime function: anytype, args: anytype) !u64 {
    std.debug.assert(calls > 0 and runs > 0);
    for (0..@min(calls / 10, 100)) |_| try callOnce(function, args);
    var fewest: u64 = std.math.maxInt(u64);
    for (0..runs) |_| {
        var counter = try Counter.start();
        defer counter.deinit();
        for (0..calls) |_| try callOnce(function, args);
        fewest = @min(fewest, counter.read() / calls);
    }
    return fewest;
}

fn callOnce(comptime function: anytype, args: anytype) !void {
    const result = @call(.never_inline, function, args);
    if (@typeInfo(@TypeOf(result)) == .error_union) _ = try result;
}
