//! An engine's process set and what it uses: CPU time, instructions retired
//! and cycles where the host counts them, the memory it holds and its resident size,
//! read per process and summed over the set. The reading itself is the
//! operating system's:
//! - macOS (proc_darwin.zig): proc_pid_rusage (RUSAGE_INFO_V4), the method
//!   of lane chromeref1's sampler. The footprint is phys_footprint, what
//!   Activity Monitor calls Memory: a process's own dirty pages, anonymous
//!   and compressed. The kernel charges a shared page to one owner, so a
//!   sum over processes counts it once - unlike resident size, which counts
//!   a shared page in every process that maps it (kept for reference only);
//! - Linux (proc_linux.zig, lane tl2): /proc/<pid>/stat and
//!   /proc/<pid>/status. The footprint is RssAnon + VmSwap, the process's
//!   own anonymous memory, resident or swapped; CPU moves in clock ticks
//!   (10 ms); no process's own instructions or cycles (0). They are the
//!   launch's instead (`LaunchCounts`, perf_event_linux.zig, lane icount1):
//!   user-space counters opened before the engine starts and inherited by
//!   every process and thread it starts, where the host lets the user count
//!   (kernel.perf_event_paranoid 2 or less); where it does not, none (the
//!   collector writes "not measured"). Every published figure is macOS's: a
//!   Linux row is compared only with a Linux row.
//!
//! The set is the launched process and all its descendants, plus - for an
//! engine whose processes launchd starts, Safari's WebKit processes - every
//! process with one of the given names. CPU is summed per pid between two
//! readings, so a process that starts between them counts from zero; one
//! that ends between them loses what it used since the first reading (the
//! sampler's 50 ms readings keep that loss small; the report says so).
//!
//! A start time (`Usage.start_abs`, `absoluteNow`) is in the host's own
//! unit and compared only with another of the same host: mach absolute time
//! on macOS, clock ticks since boot on Linux - where a process started in
//! the same 10 ms tick as a reading of `absoluteNow` counts as started
//! after it.

const std = @import("std");
const builtin = @import("builtin");

/// The Linux reader's parsers are text in, figures out: tested on every OS.
pub const linux = @import("proc_linux.zig");

const os = switch (builtin.os.tag) {
    .macos => @import("proc_darwin.zig"),
    .linux => linux,
    else => struct {},
};

pub const supported = switch (builtin.os.tag) {
    .macos, .linux => true,
    else => false,
};

/// Whether the host counts the instructions each process retires
/// (`Usage.instructions`); where it does not, they read 0. Linux counts a
/// launch's instead, where the host allows it (`LaunchCounts`).
pub const counts_instructions = builtin.os.tag == .macos;

/// Now, in the clock a process's start time uses.
pub fn absoluteNow() u64 {
    if (!supported) return 0;
    return os.absoluteNow();
}

/// One process's figures at one moment.
pub const Usage = struct {
    pid: i32,
    /// User + system CPU, nanoseconds.
    cpu_ns: u64,
    instructions: u64,
    /// CPU cycles the process ran, where the host counts them (macOS:
    /// `ri_cycles`); 0 where it does not (Linux), as `instructions`.
    cycles: u64,
    footprint: u64,
    resident: u64,
    /// When the process started (the host's unit: `absoluteNow`).
    start_abs: u64 = 0,
    /// macOS: the kernel's high-water mark of `footprint` since the
    /// process's interval was last started (`resetPeak`) - every transient
    /// peak between two samples included - and since the process started;
    /// 0 where the host keeps none ([ruling tools3-2], queue 81).
    peak_interval: u64 = 0,
    peak_lifetime: u64 = 0,
};

pub fn usageOf(pid: i32) ?Usage {
    if (!supported) return null;
    return os.usageOf(pid);
}

/// Whether the host keeps a footprint high-water mark per process
/// (`Usage.peak_interval`, `Usage.peak_lifetime`): macOS's ledger. Linux's
/// VmHWM is the resident size's, not the footprint this tool reads there.
pub const tracks_peak = builtin.os.tag == .macos;

/// Starts `pid`'s high-water interval again (macOS); false where it cannot.
pub fn resetPeak(pid: i32) bool {
    if (!tracks_peak) return false;
    return os.resetPeak(pid);
}

/// The most processes one set holds; more are ignored (and the count says
/// so).
pub const max_processes = 256;

/// What a launch's own counters have read since the launch: the
/// instructions and cycles every process and thread of its engine retired,
/// each counted from its first instruction, and the first process's main
/// thread's instructions alone. Linux's (perf_event_linux.zig, lane icount1):
/// counters the runner opened before the engine started, inherited by every
/// process and thread it starts; user space only. 0 where none was opened
/// (macOS, whose per-process figures are `Usage.instructions`; a Linux host
/// that refuses the counters).
pub const LaunchCounts = struct {
    instructions: u64 = 0,
    cycles: u64 = 0,
    main_instructions: u64 = 0,

    pub fn add(a: LaunchCounts, b: LaunchCounts) LaunchCounts {
        return .{
            .instructions = a.instructions + b.instructions,
            .cycles = a.cycles + b.cycles,
            .main_instructions = a.main_instructions + b.main_instructions,
        };
    }
};

/// Where a selector's launch counts are read: a launch's counters, or a
/// test's figures.
pub const CounterSource = struct {
    ctx: *const anyopaque,
    readFn: *const fn (ctx: *const anyopaque) LaunchCounts,

    pub fn read(s: CounterSource) LaunchCounts {
        return s.readFn(s.ctx);
    }
};

/// Which processes belong to an engine.
pub const Selector = struct {
    /// The launched process: it and its descendants.
    root: i32,
    /// Processes outside the tree that belong to the engine, by exact
    /// process name (Safari's: launchd starts them) - and only those started
    /// at or after `started_after` (`absoluteNow`'s clock): another app's
    /// WebKit processes, there before the launch, are not the engine's.
    names: []const []const u8 = &.{},
    started_after: u64 = 0,
    /// The launch's counters, read with the set (Linux); null where the
    /// launch has none, and for a reading that wants memory alone (the
    /// sampler's: a read of an inherited counter reaches every thread).
    counters: ?CounterSource = null,
};

/// The pids of the set, into `out`; how many.
pub fn members(sel: Selector, out: []i32) usize {
    if (!supported) return 0;
    var n: usize = 0;
    if (sel.root > 0 and usageOf(sel.root) != null) {
        out[0] = sel.root;
        n = 1;
    }
    // Breadth-first over the tree: out[0..n] grows as children are found.
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var kids: [max_processes]i32 = undefined;
        const count = os.children(out[i], &kids);
        for (kids[0..count]) |k| {
            if (k <= 0 or n >= out.len) continue;
            if (std.mem.indexOfScalar(i32, out[0..n], k) != null) continue;
            out[n] = k;
            n += 1;
        }
    }
    if (sel.names.len > 0) {
        var by_name: [max_processes]i32 = undefined;
        const got = named(sel.names, sel.started_after, &by_name);
        for (by_name[0..got]) |p| {
            if (n >= out.len) break;
            if (std.mem.indexOfScalar(i32, out[0..n], p) != null) continue;
            out[n] = p;
            n += 1;
        }
    }
    return n;
}

/// A process's name: its executable's (macOS: at most 2 * MAXCOMLEN
/// characters; Linux: the kernel's 15).
pub fn nameOf(pid: i32, buf: []u8) error{NoSuchProcess}![]const u8 {
    if (!supported) return error.NoSuchProcess;
    return os.nameOf(pid, buf);
}

/// The pids of every process with one of `names` (exact process names)
/// started at or after `started_after` (`absoluteNow`'s clock; 0: any), into
/// `out`; how many.
pub fn named(names: []const []const u8, started_after: u64, out: []i32) usize {
    if (!supported or names.len == 0) return 0;
    var all: [4096]i32 = undefined;
    const count = os.allPids(&all);
    var n: usize = 0;
    for (all[0..count]) |p| {
        if (p <= 0 or n >= out.len) continue;
        var name_buf: [256]u8 = undefined;
        const name = nameOf(p, &name_buf) catch continue;
        for (names) |want| if (std.mem.eql(u8, name, want)) {
            const u = usageOf(p) orelse break;
            if (u.start_abs < started_after) break;
            out[n] = p;
            n += 1;
            break;
        };
    }
    return n;
}

/// The set at one moment: each member's figures.
pub const Reading = struct {
    count: usize = 0,
    usages: [max_processes]Usage = undefined,
    /// The launch's counters at the reading (`Selector.counters`).
    counted: LaunchCounts = .{},

    pub fn take(sel: Selector) Reading {
        var r: Reading = .{};
        var pids: [max_processes]i32 = undefined;
        const n = members(sel, &pids);
        for (pids[0..n]) |p| {
            if (usageOf(p)) |u| {
                r.usages[r.count] = u;
                r.count += 1;
            }
        }
        if (sel.counters) |c| r.counted = c.read();
        return r;
    }

    pub fn all(r: *const Reading) []const Usage {
        return r.usages[0..r.count];
    }

    pub fn footprint(r: *const Reading) u64 {
        var t: u64 = 0;
        for (r.all()) |u| t += u.footprint;
        return t;
    }

    pub fn resident(r: *const Reading) u64 {
        var t: u64 = 0;
        for (r.all()) |u| t += u.resident;
        return t;
    }

    /// The set's high-water marks: each process's summed - exact for one
    /// process (Crane's console), an upper bound for several, whose peaks
    /// need not coincide. Null when a member has none.
    pub fn peakInterval(r: *const Reading) ?u64 {
        return r.sumPeak(.peak_interval);
    }

    pub fn peakLifetime(r: *const Reading) ?u64 {
        return r.sumPeak(.peak_lifetime);
    }

    fn sumPeak(r: *const Reading, comptime field: std.meta.FieldEnum(Usage)) ?u64 {
        if (r.count == 0) return null;
        var t: u64 = 0;
        for (r.all()) |u| {
            const v = @field(u, @tagName(field));
            if (v == 0) return null;
            t += v;
        }
        return t;
    }

    /// CPU, instructions and cycles used from `before` to `r`: per pid, a
    /// process new since `before` counting from zero.
    pub fn since(r: *const Reading, before: *const Reading) Delta {
        var d: Delta = .{};
        for (r.all()) |u| {
            var cpu0: u64 = 0;
            var ins0: u64 = 0;
            var cyc0: u64 = 0;
            for (before.all()) |b| if (b.pid == u.pid) {
                cpu0 = b.cpu_ns;
                ins0 = b.instructions;
                cyc0 = b.cycles;
                break;
            };
            d.cpu_ns += u.cpu_ns -| cpu0;
            d.instructions += u.instructions -| ins0;
            d.cycles += u.cycles -| cyc0;
        }
        // The launch's own counters (Linux): every process and thread of the
        // engine from its first instruction, so nothing is lost to a process
        // that started or ended between the readings.
        d.instructions += r.counted.instructions -| before.counted.instructions;
        d.cycles += r.counted.cycles -| before.counted.cycles;
        d.main_instructions = r.counted.main_instructions -| before.counted.main_instructions;
        return d;
    }
};

pub const Delta = struct {
    cpu_ns: u64 = 0,
    instructions: u64 = 0,
    cycles: u64 = 0,
    /// The launch's first process's main thread alone, where the launch
    /// counts it (`LaunchCounts.main_instructions`); 0 elsewhere.
    main_instructions: u64 = 0,

    pub fn cpuMs(d: Delta) f64 {
        return @as(f64, @floatFromInt(d.cpu_ns)) / 1e6;
    }
};

const testing = std.testing;

test {
    _ = linux;
}

/// This process's own start, once the clock has moved past it: Linux counts
/// a start in clock ticks, so a process younger than one tick has not
/// "started before now" yet.
fn startedBeforeNow(pid: i32) !void {
    const mine = usageOf(pid) orelse return error.TestUnexpectedResult;
    var spins: u64 = 0;
    while (absoluteNow() <= mine.start_abs) : (spins += 1) {
        if (spins > 2_000_000_000) return error.TestUnexpectedResult;
        std.atomic.spinLoopHint();
    }
}

/// This process's CPU time by its own CPU clock (the kernel's, nanoseconds
/// on every host).
fn processCpuNs(io: std.Io) u64 {
    return @intCast(std.Io.Clock.cpu_process.now(io).nanoseconds);
}

/// Spends `ns` of this process's CPU. The work is reading the process's CPU
/// clock until it has moved `ns`: an optimizer can drop none of it. An
/// arithmetic loop it can - this tool's tests build ReleaseSafe, and LLVM
/// computed the old burn's 20,000,000 iterations in closed form, 1-5 us of
/// CPU (lane flk2, 2026-11-20), so on Linux, whose reading moves in 10 ms
/// ticks, "burn until the reading moves" spent only its own /proc reads.
fn burnCpu(io: std.Io, ns: u64) void {
    const start = processCpuNs(io);
    while (processCpuNs(io) -| start < ns) {}
}

test "a CPU burn spends the CPU it is asked for, by the process's own clock" {
    if (!supported) return error.SkipZigTest;
    const io = testing.io;
    const before = processCpuNs(io);
    burnCpu(io, 20 * std.time.ns_per_ms);
    try testing.expect(processCpuNs(io) - before >= 20 * std.time.ns_per_ms);
}

fn isVirtualizedMacOS() bool {
    if (builtin.os.tag != .macos) return false;
    var val: c_int = 0;
    var len: usize = @sizeOf(c_int);
    if (std.c.sysctlbyname("kern.hv_vmm_present", &val, &len, null, 0) != 0) return false;
    return val != 0;
}

test "a launch's counters: the delta between two readings is theirs beside the per-process figures, and the main thread's apart" {
    var before: Reading = .{};
    before.usages[0] = .{ .pid = 10, .cpu_ns = 1_000, .instructions = 0, .cycles = 0, .footprint = 1, .resident = 1 };
    before.count = 1;
    before.counted = .{ .instructions = 5_000_000, .cycles = 9_000_000, .main_instructions = 2_000_000 };
    var after = before;
    after.usages[0].cpu_ns = 4_000;
    after.counted = .{ .instructions = 7_500_000, .cycles = 12_000_000, .main_instructions = 2_600_000 };
    const d = after.since(&before);
    try testing.expectEqual(@as(u64, 3_000), d.cpu_ns);
    try testing.expectEqual(@as(u64, 2_500_000), d.instructions);
    try testing.expectEqual(@as(u64, 3_000_000), d.cycles);
    try testing.expectEqual(@as(u64, 600_000), d.main_instructions);
    // macOS: the per-process figures alone, and no launch counter: as before.
    var mac0: Reading = .{};
    mac0.usages[0] = .{ .pid = 10, .cpu_ns = 0, .instructions = 100, .cycles = 200, .footprint = 1, .resident = 1 };
    mac0.count = 1;
    var mac1 = mac0;
    mac1.usages[0].instructions = 350;
    mac1.usages[0].cycles = 600;
    const dm = mac1.since(&mac0);
    try testing.expectEqual(@as(u64, 250), dm.instructions);
    try testing.expectEqual(@as(u64, 400), dm.cycles);
    try testing.expectEqual(@as(u64, 0), dm.main_instructions);
}

test "a selector's counters are read with its set, and a selector without them reads none" {
    if (!supported) return error.SkipZigTest;
    const Fake = struct {
        counts: LaunchCounts,
        fn read(ctx: *const anyopaque) LaunchCounts {
            const self: *const @This() = @ptrCast(@alignCast(ctx));
            return self.counts;
        }
    };
    const fake: Fake = .{ .counts = .{ .instructions = 42, .cycles = 84, .main_instructions = 21 } };
    const me: i32 = @intCast(std.c.getpid());
    const with = Reading.take(.{ .root = me, .counters = .{ .ctx = &fake, .readFn = Fake.read } });
    try testing.expect(with.count >= 1);
    try testing.expectEqual(@as(u64, 42), with.counted.instructions);
    try testing.expectEqual(@as(u64, 84), with.counted.cycles);
    try testing.expectEqual(@as(u64, 21), with.counted.main_instructions);
    const without = Reading.take(.{ .root = me });
    try testing.expectEqual(@as(u64, 0), without.counted.instructions);
}

test "this process reads: CPU and a footprint, and instructions where the host counts them" {
    if (!supported) return error.SkipZigTest;
    const me: i32 = @intCast(std.c.getpid());
    const a = usageOf(me) orelse return error.TestUnexpectedResult;
    try testing.expect(a.footprint > 0);
    try testing.expect(a.resident > 0);
    // Apple Virtualization macOS VMs (e.g. GitHub Actions macos-15 runners)
    // do not expose hardware PMU instruction counters to guest kernels, so
    // proc_pid_rusage reports ri_instructions == 0 there while bare-metal
    // Macs always report > 0.
    if (!isVirtualizedMacOS()) {
        try testing.expectEqual(counts_instructions, a.instructions > 0);
        // Cycles where instructions are counted, none where they are not
        // (GitHub #76: a row's clock is its cycles over its CPU time).
        try testing.expectEqual(counts_instructions, a.cycles > 0);
    }
    // Burn CPU, a millisecond at a time, until the reading moves forward: at
    // once on macOS, within a clock tick or two (10 ms each) on Linux. The
    // wait is on the reading; two seconds of CPU - 200 Linux ticks - with
    // it not moved is only the failure guard.
    const io = testing.io;
    var b = a;
    var burnt: u64 = 0;
    while (b.cpu_ns <= a.cpu_ns) : (burnt += std.time.ns_per_ms) {
        if (burnt >= 2 * std.time.ns_per_s) return error.TestUnexpectedResult;
        burnCpu(io, std.time.ns_per_ms);
        b = usageOf(me) orelse return error.TestUnexpectedResult;
    }
    try testing.expect(b.cpu_ns > a.cpu_ns);
}

test "the kernel's high-water mark of this process's footprint: a spike between two readings is in it, and a reset starts it at the footprint now ([ruling tools3-2])" {
    if (!tracks_peak) return error.SkipZigTest;
    const me: i32 = @intCast(std.c.getpid());
    // The reset is found at run time; a system without it reads no mark.
    if (!resetPeak(me)) return error.SkipZigTest;
    const before = usageOf(me) orelse return error.TestUnexpectedResult;
    try testing.expect(before.peak_interval > 0 and before.peak_lifetime >= before.peak_interval);
    // A 64 MiB spike, written (so it is in the footprint) and given back.
    const size = 64 << 20;
    // The page allocator maps it whole and unmaps it on free.
    const mem = try std.heap.page_allocator.alloc(u8, size);
    @memset(mem, 0xa5);
    std.mem.doNotOptimizeAway(mem[size - 1]);
    // The footprint the spike stands at, read while it is held: the level
    // the mark must keep. Not `before` - in a process the test shares, the
    // rest of the footprint can move between that reading and the spike. A
    // ThreadSanitizer build gave back 22-41 MiB that earlier tests of its
    // batch had left counted, during this very allocation: 54-73 MiB before
    // it, the spike on a 32 MiB base, so a mark measured from `before` came
    // up short (queue 286, lane flakes11). A reading never moves the
    // kernel's mark, so reading here proves the same thing.
    const held = usageOf(me) orelse return error.TestUnexpectedResult;
    std.heap.page_allocator.free(mem);
    const after = usageOf(me) orelse return error.TestUnexpectedResult;
    // The spike was in the footprint, and it is gone from it.
    try testing.expect(held.footprint >= after.footprint + (32 << 20));
    // The mark keeps the level the footprint stood at with the spike in it,
    // now that the footprint is back down. A `peak_interval` that read the
    // footprint now instead of the kernel's mark fails here: it is 32 MiB
    // or more under `held`.
    try testing.expect(after.peak_interval >= held.footprint);
    try testing.expect(after.peak_lifetime >= after.peak_interval);
    // Started again: the spike is behind it.
    try testing.expect(resetPeak(me));
    const again = usageOf(me) orelse return error.TestUnexpectedResult;
    try testing.expect(again.peak_interval < after.peak_interval - (32 << 20));
    try testing.expect(again.peak_lifetime >= after.peak_interval);
    // A set of one process: its mark is the set's.
    var r: Reading = .{};
    r.usages[0] = again;
    r.count = 1;
    try testing.expectEqual(@as(?u64, again.peak_interval), r.peakInterval());
    r.usages[0].peak_interval = 0;
    try testing.expectEqual(@as(?u64, null), r.peakInterval());
}

test "a set: the root and its descendants, with no pid twice" {
    if (!supported) return error.SkipZigTest;
    const me: i32 = @intCast(std.c.getpid());
    var pids: [max_processes]i32 = undefined;
    const n = members(.{ .root = me }, &pids);
    try testing.expect(n >= 1);
    try testing.expectEqual(me, pids[0]);
    for (pids[0..n], 0..) |p, i| try testing.expect(std.mem.indexOfScalar(i32, pids[0..i], p) == null);
}

test "a set holds a child the process started, and its child" {
    if (!supported) return error.SkipZigTest;
    const io = testing.io;
    // A shell that starts a sleep of its own and waits for it: a child and
    // a grandchild.
    var child = try std.process.spawn(io, .{ .argv = &.{ "/bin/sh", "-c", "sleep 30 & wait" }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    const child_pid: i32 = child.id.?;
    defer {
        var all: [max_processes]i32 = undefined;
        const n = members(.{ .root = child_pid }, &all);
        for (all[0..n]) |p| std.posix.kill(p, .KILL) catch {};
        _ = child.wait(io) catch {};
    }
    const me: i32 = @intCast(std.c.getpid());
    var pids: [max_processes]i32 = undefined;
    // Until the shell has started its sleep (bounded).
    var n: usize = 0;
    var tries: u32 = 0;
    while (tries < 500) : (tries += 1) {
        n = members(.{ .root = me }, &pids);
        var under_child: [max_processes]i32 = undefined;
        if (members(.{ .root = child_pid }, &under_child) >= 2) break;
        std.Io.sleep(io, .fromMilliseconds(10), .awake) catch {};
    }
    try testing.expect(std.mem.indexOfScalar(i32, pids[0..n], child_pid) != null);
    var under_child: [max_processes]i32 = undefined;
    const below = members(.{ .root = child_pid }, &under_child);
    try testing.expect(below >= 2);
    // The grandchild is in this process's set too.
    n = members(.{ .root = me }, &pids);
    for (under_child[0..below]) |p| try testing.expect(std.mem.indexOfScalar(i32, pids[0..n], p) != null);
    // And the set's figures are its members': a footprint for each.
    const reading = Reading.take(.{ .root = child_pid });
    try testing.expect(reading.count >= 2);
    try testing.expect(reading.footprint() > 0);
}

test "a process named but started before the launch is not the engine's" {
    if (!supported) return error.SkipZigTest;
    // This process's own name, with a launch time after it started: not in
    // the set; with a launch time of 0: in it.
    const me: i32 = @intCast(std.c.getpid());
    try startedBeforeNow(me);
    var name_buf: [256]u8 = undefined;
    const name = try nameOf(me, &name_buf);
    const names = [_][]const u8{name};
    var pids: [max_processes]i32 = undefined;
    const later = members(.{ .root = 0, .names = &names, .started_after = absoluteNow() }, &pids);
    for (pids[0..later]) |p| try testing.expect(p != me);
    const any = members(.{ .root = 0, .names = &names, .started_after = 0 }, &pids);
    try testing.expect(std.mem.indexOfScalar(i32, pids[0..any], me) != null);
}

test "the processes of a name: every one, or only those started after a time" {
    if (!supported) return error.SkipZigTest;
    // This process, by its own name: found with no start bound, not found
    // when only processes started from now on count.
    const me: i32 = @intCast(std.c.getpid());
    try startedBeforeNow(me);
    var name_buf: [256]u8 = undefined;
    const name = try nameOf(me, &name_buf);
    const names = [_][]const u8{name};
    var pids: [max_processes]i32 = undefined;
    const any = named(&names, 0, &pids);
    try testing.expect(std.mem.indexOfScalar(i32, pids[0..any], me) != null);
    const later = named(&names, absoluteNow(), &pids);
    for (pids[0..later]) |p| try testing.expect(p != me);
    // A name no process has.
    try testing.expectEqual(@as(usize, 0), named(&.{"no-such-process-perf0b"}, 0, &pids));
}

test "a pid that does not exist reads as nothing" {
    if (!supported) return error.SkipZigTest;
    try testing.expectEqual(@as(?Usage, null), usageOf(0x7fff_fff0));
    var pids: [4]i32 = undefined;
    try testing.expectEqual(@as(usize, 0), members(.{ .root = 0x7fff_fff0 }, &pids));
}

test "a delta counts a new process from zero and an old one from its first reading" {
    var before: Reading = .{};
    before.usages[0] = .{ .pid = 1, .cpu_ns = 100, .instructions = 10, .cycles = 40, .footprint = 0, .resident = 0 };
    before.count = 1;
    var after: Reading = .{};
    after.usages[0] = .{ .pid = 1, .cpu_ns = 150, .instructions = 15, .cycles = 60, .footprint = 5, .resident = 7 };
    after.usages[1] = .{ .pid = 2, .cpu_ns = 30, .instructions = 3, .cycles = 12, .footprint = 6, .resident = 8 };
    after.count = 2;
    const d = after.since(&before);
    try testing.expectEqual(@as(u64, 80), d.cpu_ns);
    try testing.expectEqual(@as(u64, 8), d.instructions);
    try testing.expectEqual(@as(u64, 32), d.cycles);
    try testing.expectEqual(@as(u64, 11), after.footprint());
    try testing.expectEqual(@as(u64, 15), after.resident());
}
