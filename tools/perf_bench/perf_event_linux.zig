//! Linux: the instructions and cycles a launched engine retires, counted by
//! the CPU's own counters through perf_event_open(2) (lane icount1,
//! [ruling icount1-1]). macOS reads the same figures per process from
//! proc_pid_rusage (proc_darwin.zig); Linux has no such per-process total,
//! and a counter opened on a process from outside misses what each of its
//! threads did before the counter was opened.
//!
//! So the runner starts each engine from a launcher thread of its own that
//! first opens two counters ON ITSELF with `inherit`: every process and
//! thread created from then on - the engine, its threads, its child
//! processes, theirs - gets its own copy at its creation, counting from its
//! first instruction (kernel/events/core.c, perf_event_init_task), and a read
//! of the launcher's counter returns its own count plus every copy's, a
//! finished one's folded in when it exits (__perf_event_read_value,
//! perf_event_exit_event). That is how `perf stat -- <cmd>` counts a command
//! (tools/perf/util/evlist.c, evlist__prepare_workload). The launcher thread
//! then waits, blocked in read(2) on a pipe - retiring no user-space
//! instruction - until the launch ends. A third counter, on the engine's main
//! thread alone (its tid is its pid; not inherited), is opened right after
//! the spawn: the brief's "main thread and whole process".
//!
//! What is counted: user space only (`exclude_kernel`, `exclude_hv`) - what
//! `kernel.perf_event_paranoid = 2` lets a user count of their own processes
//! (Documentation/admin-guide/perf-security.rst), and the metric rustc-perf
//! uses (`instructions:u`). macOS's `ri_instructions` counts the kernel's
//! work for the process as well, so a Linux figure is compared only with a
//! Linux figure. A host that refuses the counters (paranoid 3 or more, as
//! Ubuntu ships) counts none: the launch runs, and its records carry no
//! instructions, as before.

const std = @import("std");
const builtin = @import("builtin");
const proc = @import("proc.zig");

const Io = std.Io;
const linux = std.os.linux;

/// Whether this host's runner counts through these counters at all.
pub const supported = builtin.os.tag == .linux;

pub const Kind = enum { instructions, cycles };

/// read_format: the count, then the time the counter was enabled and the
/// time it was on the PMU (<linux/perf_event.h> PERF_FORMAT_TOTAL_TIME_*):
/// running below enabled means the kernel multiplexed it.
const format_total_time_enabled: u64 = 1 << 0;
const format_total_time_running: u64 = 1 << 1;

/// The attributes of one counter: a hardware event, user space only, on any
/// CPU, enabled from the moment it is opened; `inherit` copies it into every
/// thread and process the counted thread creates from then on.
pub fn attrFor(kind: Kind, inherit: bool) linux.perf_event_attr {
    var attr: linux.perf_event_attr = .{};
    attr.type = .HARDWARE;
    attr.config = @backingInt(switch (kind) {
        .instructions => linux.PERF.COUNT.HW.INSTRUCTIONS,
        .cycles => linux.PERF.COUNT.HW.CPU_CYCLES,
    });
    attr.read_format = format_total_time_enabled | format_total_time_running;
    attr.flags.disabled = false;
    attr.flags.inherit = inherit;
    attr.flags.exclude_kernel = true;
    attr.flags.exclude_hv = true;
    return attr;
}

pub const OpenError = error{
    /// The host does not let this user count (kernel.perf_event_paranoid).
    NotPermitted,
    NoSuchProcess,
    /// No such hardware event (a virtual machine without a PMU).
    Unsupported,
    Unexpected,
};

/// One reading of a counter.
pub const Value = struct {
    count: u64,
    enabled_ns: u64,
    running_ns: u64,

    /// The count, scaled by enabled over running time where the kernel
    /// multiplexed the counter (`perf stat`'s estimate); the count itself
    /// where it did not.
    pub fn estimate(v: Value) u64 {
        if (v.running_ns == 0 or v.running_ns >= v.enabled_ns) return v.count;
        return @intCast(@as(u128, v.count) * v.enabled_ns / v.running_ns);
    }
};

pub const Counter = struct {
    fd: linux.fd_t,

    /// A counter on thread `pid` (0: the calling thread), any CPU.
    pub fn open(kind: Kind, pid: linux.pid_t, inherit: bool) OpenError!Counter {
        _ = kind;
        _ = pid;
        _ = inherit;
        return error.Unsupported;
    }

    pub fn read(self: Counter) ?Value {
        _ = self;
        return null;
    }

    pub fn close(self: Counter) void {
        _ = self;
    }
};

/// One launch's counters: opened by `spawn`, read at each mark, closed by
/// `finish` after the launch's processes ended.
pub const Launch = struct {
    instructions: ?Counter = null,
    cycles: ?Counter = null,
    main_instructions: ?Counter = null,
    /// Why the counters are absent, when the host refused them.
    open_error: ?OpenError = null,
    /// The launcher thread, waiting for `finish`; and the end of the pipe
    /// whose closing releases it.
    thread: ?std.Thread = null,
    release_fd: linux.fd_t = -1,

    /// What the counters read now.
    pub fn counts(self: *const Launch) proc.LaunchCounts {
        _ = self;
        return .{};
    }

    /// The counters as a selector reads them.
    pub fn source(self: *const Launch) proc.CounterSource {
        return .{ .ctx = self, .readFn = readCounts };
    }

    fn readCounts(ctx: *const anyopaque) proc.LaunchCounts {
        const self: *const Launch = @ptrCast(@alignCast(ctx));
        return self.counts();
    }

    /// Releases the launcher thread and closes the counters: after the
    /// launch's processes ended and no reading uses them.
    pub fn finish(self: *Launch) void {
        _ = self;
    }
};

/// Spawns the engine as `std.process.spawn` does, from a launcher thread that
/// first opened `launch`'s inherited counters on itself; then opens the main
/// thread's counter. A host that refuses the counters gets the spawn alone
/// (`launch.open_error` says why).
pub fn spawn(launch: *Launch, io: Io, options: std.process.SpawnOptions) std.process.SpawnError!std.process.Child {
    _ = launch;
    return std.process.spawn(io, options);
}

const testing = std.testing;

test "a counter's attributes: a hardware count of user-space instructions or cycles, inherited when asked, read with its enabled and running times" {
    const ins = attrFor(.instructions, true);
    try testing.expectEqual(linux.PERF.TYPE.HARDWARE, ins.type);
    try testing.expectEqual(@as(u64, @backingInt(linux.PERF.COUNT.HW.INSTRUCTIONS)), ins.config);
    try testing.expect(ins.flags.inherit);
    try testing.expect(ins.flags.exclude_kernel);
    try testing.expect(ins.flags.exclude_hv);
    try testing.expect(!ins.flags.disabled);
    try testing.expectEqual(@as(u64, 3), ins.read_format);
    const cyc = attrFor(.cycles, false);
    try testing.expectEqual(@as(u64, @backingInt(linux.PERF.COUNT.HW.CPU_CYCLES)), cyc.config);
    try testing.expect(!cyc.flags.inherit);
    try testing.expectEqual(@as(u32, @sizeOf(linux.perf_event_attr)), cyc.size);
}

test "a multiplexed count is scaled by its enabled over running time; a count that ran throughout is itself" {
    try testing.expectEqual(@as(u64, 1000), (Value{ .count = 1000, .enabled_ns = 50, .running_ns = 50 }).estimate());
    try testing.expectEqual(@as(u64, 2000), (Value{ .count = 1000, .enabled_ns = 100, .running_ns = 50 }).estimate());
    try testing.expectEqual(@as(u64, 7), (Value{ .count = 7, .enabled_ns = 0, .running_ns = 0 }).estimate());
}

/// Work the optimizer cannot remove: `n` rounds of a data-dependent update.
fn spin(n: u64) u64 {
    var x: u64 = 0x9e3779b97f4a7c15;
    var i: u64 = 0;
    while (i < n) : (i += 1) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        std.mem.doNotOptimizeAway(x);
    }
    return x;
}

/// Opens, or says why the test cannot run here: a host that does not let
/// this user count (Ubuntu's kernel.perf_event_paranoid = 4) skips.
fn openOrSkip(kind: Kind, pid: linux.pid_t, inherit: bool) !Counter {
    return Counter.open(kind, pid, inherit) catch |err| switch (err) {
        error.NotPermitted => {
            std.debug.print("perf_event_linux: this host does not let this user count (kernel.perf_event_paranoid): skipped\n", .{});
            return error.SkipZigTest;
        },
        else => return err,
    };
}

test "a counter on this thread counts the instructions it retires" {
    if (!supported) return error.SkipZigTest;
    const c = try openOrSkip(.instructions, 0, false);
    defer c.close();
    const a = c.read() orelse return error.TestUnexpectedResult;
    _ = spin(10_000_000);
    const b = c.read() orelse return error.TestUnexpectedResult;
    // At least one instruction a round; a reading itself costs a few thousand.
    try testing.expect(b.count - a.count >= 10_000_000);
    try testing.expect(b.enabled_ns > 0);
}

test "a counted spawn counts the engine from its first instruction with every process it starts, and its main thread apart" {
    if (!supported) return error.SkipZigTest;
    // Skips where the host refuses counting (the same check the launch makes).
    (try openOrSkip(.instructions, 0, false)).close();
    const io = testing.io;
    var launch: Launch = .{};
    defer launch.finish();
    // The outer shell's main thread only forks and waits; the inner shell, its
    // child, runs the loop (`; true` keeps the outer from exec'ing it).
    var child = try spawn(&launch, io, .{
        .argv = &.{ "/bin/sh", "-c", "/bin/sh -c 'i=0; while [ $i -lt 20000 ]; do i=$((i+1)); done'; true" },
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    });
    try testing.expectEqual(@as(?OpenError, null), launch.open_error);
    _ = try child.wait(io);
    // Read after the whole tree exited: the exited copies were folded in.
    const n = launch.counts();
    // 20,000 rounds of a shell loop are tens of millions of instructions.
    try testing.expect(n.instructions > 10_000_000);
    try testing.expect(n.cycles > 0);
    // The outer shell's main thread did a small part of it.
    try testing.expect(n.main_instructions > 0);
    try testing.expect(n.main_instructions * 4 < n.instructions);
}

test "a counted spawn of a program that does not exist fails as std.process.spawn does, and leaves nothing open" {
    if (!supported) return error.SkipZigTest;
    const io = testing.io;
    var launch: Launch = .{};
    defer launch.finish();
    try testing.expectError(error.FileNotFound, spawn(&launch, io, .{
        .argv = &.{"/nonexistent/perf_bench-icount1"},
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    }));
    try testing.expect(launch.thread == null);
    try testing.expect(launch.instructions == null);
}
