//! Subprocess fixture for tests/cli/crash_handler_test.zig: exercises the real
//! panic handler and fatal signal handler in a standalone binary built with
//! `strip = false`.

const std = @import("std");
const builtin = @import("builtin");
const crash_handler = @import("crash_handler");

pub const build_info: crash_handler.BuildInfo = .{
    .version = "0.1.0-test",
    .git_sha = "deadbeef0",
};

pub const panic = crash_handler.PanicHandler(build_info);

pub const debug = struct {
    pub const handleSegfault = segfaultHandler;
};

/// The pool tools' fatal path (gc_bench, perf_bench, the WPT runners: Zig
/// std's segfault handler) instead of the CLI's: the `tool-*` modes, which
/// install no handler of Crane's own (queue 254).
// process-wide: set once by main before the mode's crash, read by the handler.
var tool_path = false;

/// A fatal path whose host stalls before its report's first write (GH #433):
/// the `*-stalled-report` modes make the debug Io's lockStderr - which Zig
/// std's segfault handler and panic and Crane's own banner each take before
/// they write anything - sleep three seconds first, past the fixture's
/// deadline (one second for the CLI's path, two for the tools'), as a loaded
/// host can stall that window (a page fault, a write waiting on the disk).
/// Only the stall is the fixture's: the handlers run unchanged.
/// `.report_and_deadline_write` (the `*-deadline-write-held` modes) also
/// holds the deadline's own write of the report's first line
/// (`crash_handler_deadline_write`, GH #457), and `.deadline_write_held`
/// follows it: the deadline's later writes are recorded.
const Stall = enum { none, report, report_and_deadline_write, deadline_write_held };
// process-wide: set once by main before the mode's crash, read by the debug Io's lockStderr and the deadline's write (one thread: the deadline's handler runs on the crashing thread, inside its stall).
var stall: Stall = .none;

const base_debug_io = std.Io.Threaded.global_single_threaded.io();
const stalling_debug_vtable: std.Io.VTable = vtable: {
    var vtable = base_debug_io.vtable.*;
    vtable.lockStderr = stallingLockStderr;
    break :vtable vtable;
};
/// std's debug Io (std.Options.debug_io: the one std.debug.lockStderr
/// takes), with the stall above in front of its lockStderr.
pub const std_options_debug_io: std.Io = .{ .userdata = base_debug_io.userdata, .vtable = &stalling_debug_vtable };

fn stallingLockStderr(userdata: ?*anyopaque, terminal_mode: ?std.Io.Terminal.Mode) std.Io.Cancelable!std.Io.LockedStderr {
    if (stall != .none) stallSeconds(3);
    return base_debug_io.vtable.lockStderr(userdata, terminal_mode);
}

/// The deadline's writes (tools/crash_handler.zig `deadlineWrite`: a root
/// seam, as `std_options_debug_io` above is). In the
/// `*-deadline-write-held` modes the first one - the report's first line -
/// is held as a loaded host's kernel held it, and each one after it is
/// recorded: whether the deadline's handler went on past the held write
/// says which stage ended the process.
pub fn crash_handler_deadline_write(fd: std.posix.fd_t, bytes: [*]const u8, len: usize) isize {
    switch (stall) {
        .report_and_deadline_write => {
            stall = .deadline_write_held;
            return heldWrite(fd, bytes, len);
        },
        .deadline_write_held => {
            record("fixture: the deadline's next write: {d} bytes\n", .{len});
            return std.c.write(fd, bytes, len);
        },
        .none, .report => return std.c.write(fd, bytes, len),
    }
}

/// A write the kernel holds past the deadline's one-second backstop (GH
/// #457). On a loaded Linux host the line's write to a regular file waited
/// in the ext4 journal (state D, wchan wait_transaction_locked or
/// do_get_write_access: the mtime update's journal handle) for 1.0-3.2 s.
/// Two of the kernel's rules, modelled here:
/// - the wait is uninterruptible: every signal stays pending until it ends.
///   The hold lasts until a backstop's signal is pending (SIGALRM, or
///   Linux's one-second SIGVTALRM) - the write held across a backstop - or,
///   where no backstop fires that soon (macOS has only the hard one), until
///   `held_write_cap_ms` have passed, past the one second that the deadline
///   allowed this write before GH #457.
/// - when it ends, a write that a signal with a fatal default action is
///   pending for copies nothing: generic_perform_write returns -EINTR on
///   fatal_signal_pending before it copies (Linux mm/filemap.c). The test
///   assumes it on macOS too, whose file systems' write paths are not public.
/// Every stage goes on stdout (the test's output file), with all signals
/// still blocked, so the record survives whatever ends the process.
fn heldWrite(fd: std.posix.fd_t, bytes: [*]const u8, len: usize) isize {
    const all = std.posix.sigfillset();
    var before: std.posix.sigset_t = undefined;
    std.posix.sigprocmask(std.posix.SIG.BLOCK, &all, &before);
    record("fixture: the kernel holds the deadline's write of the line\n", .{});
    // The cap is read on the monotonic clock: counted in sleeps, it ran
    // past the hard backstop on a loaded Mac, whose 10 ms sleeps took ~27 ms.
    const held_from = monotonicMs();
    while (monotonicMs() - held_from < held_write_cap_ms and !backstopPending()) stallMilliseconds(10);
    recordPending();
    const n: isize = if (fatalSignalPending()) -1 else std.c.write(fd, bytes, len);
    if (n < 0) {
        record("fixture: the line's write copied nothing: a signal at a fatal default action was pending\n", .{});
    } else {
        record("fixture: the line's write copied {d} bytes\n", .{n});
    }
    std.posix.sigprocmask(std.posix.SIG.SETMASK, &before, null);
    return n;
}

/// The longest hold when no backstop's signal comes first: past the one
/// second that the deadline allowed this write before GH #457.
const held_write_cap_ms: u64 = 1500;

/// CLOCK_MONOTONIC in milliseconds (clock_gettime: async-signal-safe).
fn monotonicMs() u64 {
    var now: std.c.timespec = undefined;
    _ = std.c.clock_gettime(.MONOTONIC, &now);
    return @as(u64, @intCast(now.sec)) * std.time.ms_per_s + @as(u64, @intCast(now.nsec)) / std.time.ns_per_ms;
}

/// The signals whose default action ends the process and that a timer or a
/// peer can send; one pending at its default action makes a held write copy
/// nothing.
const ending_by_default = [_]std.posix.SIG{ .ALRM, .VTALRM, .PROF, .HUP, .INT, .TERM, .USR1, .USR2, .PIPE, .XCPU, .XFSZ };

extern "c" fn sigpending(set: *std.posix.sigset_t) c_int;

fn pendingSignals() std.posix.sigset_t {
    var pending = std.posix.sigemptyset();
    _ = sigpending(&pending);
    return pending;
}

/// A deadline backstop's signal is pending: SIGALRM (the hard backstop, or
/// the one-second one before GH #457) or SIGVTALRM (Linux's soft one).
fn backstopPending() bool {
    const pending = pendingSignals();
    return std.posix.sigismember(&pending, .ALRM) or std.posix.sigismember(&pending, .VTALRM);
}

fn defaultAction(sig: std.posix.SIG) bool {
    var action: std.posix.Sigaction = undefined;
    std.posix.sigaction(sig, null, &action);
    return action.handler.handler == std.posix.SIG.DFL;
}

fn fatalSignalPending() bool {
    const pending = pendingSignals();
    for (ending_by_default) |sig| {
        if (std.posix.sigismember(&pending, sig) and defaultAction(sig)) return true;
    }
    return false;
}

/// `fixture: pending when the hold ended: SIGVTALRM (caught)`, each pending
/// ending signal with its disposition, or `none`.
fn recordPending() void {
    var bytes: [256]u8 = undefined;
    var w: std.Io.Writer = .fixed(&bytes);
    const pending = pendingSignals();
    w.writeAll("fixture: pending when the hold ended:") catch {};
    var any = false;
    for (ending_by_default) |sig| {
        if (!std.posix.sigismember(&pending, sig)) continue;
        any = true;
        w.print(" SIG{s} ({s})", .{ @tagName(sig), if (defaultAction(sig)) "default" else "caught" }) catch {};
    }
    if (!any) w.writeAll(" none") catch {};
    w.writeAll("\n") catch {};
    _ = std.c.write(1, &bytes, w.end);
}

/// One line on stdout, from a signal handler: a fixed buffer and write(2).
fn record(comptime fmt: []const u8, args: anytype) void {
    var bytes: [256]u8 = undefined;
    const line = std.fmt.bufPrint(&bytes, fmt, args) catch return;
    _ = std.c.write(1, line.ptr, line.len);
}

/// Sleeps `seconds` of wall time, through any signal that interrupts it
/// (nanosleep: async-signal-safe, as the fault handler it runs in needs).
fn stallSeconds(seconds: u32) void {
    stallMilliseconds(seconds * std.time.ms_per_s);
}

fn stallMilliseconds(ms: u32) void {
    var request: std.c.timespec = .{ .sec = @intCast(ms / std.time.ms_per_s), .nsec = @intCast((ms % std.time.ms_per_s) * std.time.ns_per_ms) };
    var remaining: std.c.timespec = undefined;
    while (std.c.nanosleep(&request, &remaining) != 0) request = remaining;
}

fn segfaultHandler(addr: ?usize, name: []const u8, opt_ctx: ?std.debug.CpuContextPtr) noreturn {
    if (tool_path) toolSegfault(addr, name, opt_ctx);
    crash_handler.handleSegfault(addr, name, opt_ctx);
}

/// The pool tools' handler: Zig std's own, bounded (queue 254), with a
/// two-second deadline here.
fn toolSegfault(addr: ?usize, name: []const u8, opt_ctx: ?std.debug.CpuContextPtr) noreturn {
    crash_handler.BoundedStdHandler(2).handleSegfault(addr, name, opt_ctx);
}

noinline fn triggerPanic() noreturn {
    @panic("intentional crash fixture panic");
}

noinline fn triggerAbort() noreturn {
    std.c.abort();
}

/// A hardware trap the way UBSan's traps arrive: SIGTRAP (arm64 `brk`,
/// x86 `int3`), SIGILL (x86 `ud2`).
noinline fn triggerTrap() noreturn {
    std.posix.raise(.TRAP) catch {};
    unreachable;
}

noinline fn triggerIll() noreturn {
    std.posix.raise(.ILL) catch {};
    unreachable;
}

/// A real illegal instruction, as a binary built for a newer CPU meets one:
/// a synchronous SIGILL at its own address (raise(SIGILL) is a signal sent,
/// not a fault).
noinline fn triggerIllegalInstruction() noreturn {
    switch (builtin.cpu.arch) {
        .aarch64 => asm volatile ("udf #0"),
        .x86_64 => asm volatile ("ud2"),
        else => @compileError("no illegal-instruction fixture for this architecture"),
    }
    unreachable;
}

/// A fault with a bad frame pointer, as a corrupted stack leaves it: the
/// handler's own unwinder reads the frame and faults again - inside the
/// fatal path, on the same signal, which is blocked while its handler runs.
/// On macOS that second fault stays pending and the thread re-executes the
/// load forever (queue 254: gc_bench spun 3 h 28 min so, at 100% CPU).
noinline fn triggerFaultWithBadFrame() noreturn {
    switch (builtin.cpu.arch) {
        // (xzr is no base register: the address goes through x16, a scratch
        // register no caller keeps a value in across this call.)
        .aarch64 => asm volatile ("mov x16, #0x10\nmov x29, #0x18\nldr x0, [x16]" ::: .{ .memory = true }),
        .x86_64 => asm volatile ("movq $0x18, %%rbp\nmovq 0x10, %%rax" ::: .{ .memory = true }),
        else => @compileError("no bad-frame fixture for this architecture"),
    }
    unreachable;
}

/// Another thread holds stderr's lock for good, then this one faults: the
/// fatal path waits for the lock forever unless it is bounded.
fn faultWhileStderrIsHeld() noreturn {
    var held = std.atomic.Value(bool).init(false);
    const holder = std.Thread.spawn(.{}, holdStderr, .{&held}) catch @panic("thread");
    holder.detach();
    while (!held.load(.acquire)) std.atomic.spinLoopHint();
    triggerNullRead();
}

fn holdStderr(held: *std.atomic.Value(bool)) void {
    _ = std.debug.lockStderr(&.{});
    held.store(true, .release);
    while (true) std.Options.debug_io.sleep(.fromSeconds(60), .awake) catch {};
}

/// Name the calling thread (what the platform's spawnThread does for a
/// thread of Crane's: crane-browser, crane-network, ...).
fn nameThisThread(name: [:0]const u8) void {
    if (comptime builtin.os.tag.isDarwin()) {
        _ = std.c.pthread_setname_np(name.ptr);
    } else {
        _ = std.c.pthread_setname_np(std.c.pthread_self(), name.ptr);
    }
}

/// A panic on a thread named as the network's scheduler names its own.
fn panicOnNetworkThread() void {
    nameThisThread("crane-network");
    triggerPanic();
}

noinline fn triggerNullRead() noreturn {
    const p: *allowzero volatile u8 = @ptrFromInt(0x10);
    _ = p.*;
    unreachable;
}

/// `--crash-log=<path>` anywhere after the mode: the crash log, as both
/// front ends set it up at start (tools/browser_cli.zig setUpCrashLog).
fn crashLogArgument(args: []const []const u8) ?[]const u8 {
    for (args) |arg| {
        if (std.mem.startsWith(u8, arg, "--crash-log=")) return arg["--crash-log=".len..];
    }
    return null;
}

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    tool_path = args.len >= 2 and std.mem.startsWith(u8, args[1], "tool-");
    if (!tool_path) {
        var info = build_info;
        // A fatal path that hangs ends at its deadline: one second here.
        info.fatal_deadline_s = 1;
        crash_handler.installSignalHandlers(info);
    }
    crash_handler.recordCommandLine(args);
    if (args.len < 2) return;
    if (crashLogArgument(args[2..])) |path| {
        if (!crash_handler.setCrashLog(path)) return error.CrashLogPathRefused;
    }
    if (std.mem.eql(u8, args[1], "panic-stderr-closed")) {
        // No stderr at all: descriptor 2 closed, as a client that went away
        // leaves it.
        _ = std.c.close(2);
        triggerPanic();
    } else if (std.mem.eql(u8, args[1], "panic-after-stdin")) {
        // Panics once a byte (or the end) arrives on stdin, so a test can
        // close the stderr pipe's reader first.
        var byte: [1]u8 = undefined;
        _ = std.c.read(0, &byte, 1);
        triggerPanic();
    } else if (std.mem.eql(u8, args[1], "panic")) {
        triggerPanic();
    } else if (std.mem.eql(u8, args[1], "image-table-cost")) {
        // Queue 268a's start cost: the module table installSignalHandlers
        // records, timed over many runs (not a test: a measurement's probe).
        const runs: u64 = 2000;
        var t0: std.c.timespec = undefined;
        var t1: std.c.timespec = undefined;
        _ = std.c.clock_gettime(.MONOTONIC, &t0);
        for (0..runs) |_| crash_handler.recordImages();
        _ = std.c.clock_gettime(.MONOTONIC, &t1);
        const ns: u64 = @intCast((t1.sec - t0.sec) * std.time.ns_per_s + (t1.nsec - t0.nsec));
        const images = crash_handler.loadedImages().len;
        var buf: [256]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "image table: {d} images, {d} ns per recording ({d} ns per image), {d} runs\n", .{ images, ns / runs, ns / runs / @max(images, 1), runs }) catch "";
        _ = std.c.write(1, line.ptr, line.len);
    } else if (std.mem.eql(u8, args[1], "panic-context")) {
        // The Context line (queue 270): the CLI, three tabs open.
        crash_handler.setEntry(.cli);
        for (0..3) |_| crash_handler.tabOpened();
        triggerPanic();
    } else if (std.mem.eql(u8, args[1], "panic-network-thread")) {
        crash_handler.setEntry(.cli);
        const thread = std.Thread.spawn(.{}, panicOnNetworkThread, .{}) catch @panic("thread");
        thread.join();
    } else if (std.mem.eql(u8, args[1], "abort")) {
        triggerAbort();
    } else if (std.mem.eql(u8, args[1], "trap")) {
        triggerTrap();
    } else if (std.mem.eql(u8, args[1], "ill")) {
        triggerIll();
    } else if (std.mem.eql(u8, args[1], "ill-instruction")) {
        triggerIllegalInstruction();
    } else if (std.mem.eql(u8, args[1], "fault-bad-frame") or std.mem.eql(u8, args[1], "tool-fault-bad-frame")) {
        triggerFaultWithBadFrame();
    } else if (std.mem.eql(u8, args[1], "hang-stderr") or std.mem.eql(u8, args[1], "tool-hang-stderr")) {
        faultWhileStderrIsHeld();
    } else if (std.mem.eql(u8, args[1], "fault-stalled-report") or std.mem.eql(u8, args[1], "tool-fault-stalled-report")) {
        stall = .report;
        triggerNullRead();
    } else if (std.mem.eql(u8, args[1], "fault-deadline-write-held") or std.mem.eql(u8, args[1], "tool-fault-deadline-write-held")) {
        stall = .report_and_deadline_write;
        triggerNullRead();
    } else if (std.mem.eql(u8, args[1], "panic-stalled-report")) {
        stall = .report;
        cliPanicAtShortDeadline();
    } else if (std.mem.eql(u8, args[1], "panic-deadline-write-held")) {
        stall = .report_and_deadline_write;
        cliPanicAtShortDeadline();
    } else if (std.mem.eql(u8, args[1], "tool-panic-stalled-report")) {
        // The pool tools' panic (their `pub const panic` is
        // FullPanic(BoundedStdHandler(n).panic)), called as FullPanic calls it.
        stall = .report;
        crash_handler.BoundedStdHandler(2).panic("intentional tool panic", null);
    }
}

/// The CLI's panic path at the fixture's one-second deadline: the root
/// panic's BuildInfo is comptime and keeps the default 30 s, which no stall
/// inside the test's bound outlasts.
fn cliPanicAtShortDeadline() noreturn {
    const short_deadline = comptime info: {
        var info = build_info;
        info.fatal_deadline_s = 1;
        break :info info;
    };
    crash_handler.PanicHandler(short_deadline).call("intentional crash fixture panic", null);
}
