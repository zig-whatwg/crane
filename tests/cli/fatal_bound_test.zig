//! A bounded fatal path (lane infra1, queue 254, [ruling infra1-4]).
//!
//! On 2026-12-05 a gc_bench built for chat3's CPU (an M5 Pro) was run on
//! chat.local (an M4 Pro). It hit an illegal instruction at start, printed
//! one line and then spun at 100% CPU for 3 h 28 min, holding chat.local's
//! window queue. The reproduction found where: Zig std's unwinder, in the
//! fault handler, executes the same unsupported instruction (`umin`,
//! FEAT_CSSC). A caught signal is blocked while its handler runs (std and
//! Crane both install theirs without SA_NODEFER), and on macOS a
//! synchronous fault on a blocked signal stays pending: the thread returns
//! to the instruction and faults again, forever. Linux kills such a process.
//! Any fault inside a fault handler spins the same way: an unwinder reading
//! a corrupted frame, for instance.
//!
//! So every fatal path - the CLI's and the console's (tools/crash_handler.zig)
//! and the pool tools' (Zig std's handler, bounded) - first sets the fatal
//! signals back to their default action and unblocks them: a fault inside
//! the handler then ends the process with that signal. After the crash log
//! entry and the opt-in report, which come first, it arms a deadline: any
//! other hang (a lock another thread holds, a slow symbolization) ends with
//! SIGALRM. The deadline first writes the report's first line, which the path
//! kept before it armed it (GH #433), so a hang or stall before the report's
//! first write still leaves the cause on stderr - even when the kernel holds
//! that write past the deadline's one-second backstop (GH #457).
//!
//! Each test runs the fixture (tests/cli/crash_fixture.zig) as a child and
//! asserts the record of how it ended: the signal that ended it, what it
//! wrote, its crash log entry and, for a held write, the fixture's stamps of
//! which stage fired. No test asserts elapsed time ([ruling tests-1]: tests
//! check the record, not the clock). A child still alive at the give-up
//! limit is killed, and the test fails saying how long it ran and, on Linux,
//! its kernel state.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const cli_fixtures = @import("cli_fixtures");

/// When the test gives up on a child that has not ended: a limit that turns
/// a hang into a failure, not a claim about how fast a fatal path ends
/// ([ruling tests-1]). Far past the longest run of the loaded censuses (4.4 s
/// with the fixture's one-second deadline, GH #457).
const give_up_ms: u64 = 60_000;

const Ending = struct {
    /// The signal that ended it, or null when it exited.
    signal: ?u8,
    exit_code: ?u8,
    ran_ms: u64,
    /// The test killed it at `give_up_ms`.
    killed: bool,
    /// At the give-up, on Linux: the child's state and wchan from /proc. A
    /// child the kernel holds in an uninterruptible wait (state D: the ext4
    /// journal held the deadline's write for up to 3.2 s on a loaded host,
    /// GH #457) cannot end sooner, even by the test's SIGKILL; this names
    /// such a hold.
    at_give_up: KernelState = .{},
};

const KernelState = struct {
    bytes: [160]u8 = undefined,
    len: usize = 0,

    fn text(k: *const KernelState) []const u8 {
        return k.bytes[0..k.len];
    }

    /// `state <c>, wchan <symbol>` for `pid`, or nothing off Linux or when
    /// /proc cannot be read.
    fn of(pid: std.posix.pid_t) KernelState {
        var k: KernelState = .{};
        if (comptime builtin.os.tag != .linux) return k;
        var stat_bytes: [512]u8 = undefined;
        const stat = readProc(pid, "stat", &stat_bytes);
        // The state is the field after the command's closing parenthesis.
        const close = std.mem.lastIndexOfScalar(u8, stat, ')') orelse return k;
        if (close + 2 >= stat.len) return k;
        var wchan_bytes: [96]u8 = undefined;
        const wchan = readProc(pid, "wchan", &wchan_bytes);
        var w: std.Io.Writer = .fixed(&k.bytes);
        w.print("state {c}, wchan {s}", .{ stat[close + 2], if (wchan.len > 0) wchan else "?" }) catch {};
        k.len = w.end;
        return k;
    }

    fn readProc(pid: std.posix.pid_t, name: []const u8, out: []u8) []const u8 {
        var path_bytes: [64]u8 = undefined;
        const path = std.mem.printSentinel(&path_bytes, "/proc/{d}/{s}", .{ pid, name }, 0) catch return "";
        const fd = std.c.open(path, .{ .ACCMODE = .RDONLY });
        if (fd < 0) return "";
        defer _ = std.c.close(fd);
        const n = std.c.read(fd, out.ptr, out.len);
        return if (n > 0) out[0..@intCast(n)] else "";
    }
};

/// Runs the fixture in `mode` (stdout and stderr to `out_path`) and waits
/// at most `give_up_ms` for it to end.
fn runBounded(mode: []const u8, extra: []const []const u8, out_path: []const u8) !Ending {
    const out = try std.Io.Dir.cwd().createFile(testing.io, out_path, .{});
    defer out.close(testing.io);
    return runBoundedTo(mode, extra, .{ .file = out }, .{ .file = out });
}

/// Runs the fixture in `mode` with the given stdout and stderr and waits at
/// most `give_up_ms` for it to end.
fn runBoundedTo(mode: []const u8, extra: []const []const u8, stdout: std.process.SpawnOptions.StdIo, stderr: std.process.SpawnOptions.StdIo) !Ending {
    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(testing.allocator);
    try argv.appendSlice(testing.allocator, &.{ cli_fixtures.crash_fixture, mode });
    try argv.appendSlice(testing.allocator, extra);
    var child = try std.process.spawn(testing.io, .{
        .argv = argv.items,
        .stdin = .ignore,
        .stdout = stdout,
        .stderr = stderr,
    });
    const pid = child.id.?;
    const start = nowMs();
    while (true) {
        const ran_ms = nowMs() - start;
        var status: c_int = 0;
        if (std.c.waitpid(pid, &status, std.c.W.NOHANG) == pid) {
            child.id = null;
            const s: u32 = @bitCast(status);
            if (std.c.W.IFSIGNALED(s)) return .{ .signal = @truncate(@backingInt(std.c.W.TERMSIG(s))), .exit_code = null, .ran_ms = ran_ms, .killed = false };
            return .{ .signal = null, .exit_code = if (std.c.W.IFEXITED(s)) std.c.W.EXITSTATUS(s) else 255, .ran_ms = ran_ms, .killed = false };
        }
        if (ran_ms >= give_up_ms) {
            const at_give_up: KernelState = .of(pid);
            std.posix.kill(pid, .KILL) catch {};
            _ = child.wait(testing.io) catch {};
            return .{ .signal = null, .exit_code = null, .ran_ms = ran_ms, .killed = true, .at_give_up = at_give_up };
        }
        try testing.io.sleep(.fromMilliseconds(20), .awake);
    }
}

test "at the give-up the test reads a process's kernel state from /proc on Linux, and nothing elsewhere" {
    const k: KernelState = .of(std.c.getpid());
    if (comptime builtin.os.tag == .linux) {
        errdefer std.debug.print("\nread: '{s}'\n", .{k.text()});
        try testing.expect(std.mem.startsWith(u8, k.text(), "state "));
        try testing.expect(std.ascii.isUpper(k.text()["state ".len]));
        try testing.expect(std.mem.startsWith(u8, k.text()["state X".len..], ", wchan "));
    } else {
        try testing.expectEqual(@as(usize, 0), k.len);
    }
}

fn nowMs() u64 {
    return @intCast(@divFloor(std.Io.Clock.awake.now(testing.io).nanoseconds, std.time.ns_per_ms));
}

fn expectEnded(e: Ending, mode: []const u8, out_path: []const u8) !void {
    if (!e.killed) return;
    const text = std.Io.Dir.cwd().readFileAlloc(testing.io, out_path, testing.allocator, .limited(1 << 20)) catch "";
    defer if (text.len > 0) testing.allocator.free(text);
    std.debug.print("\n{s}: the fixture was still alive after {d} ms (the give-up limit) and was killed: its fatal path did not end. At the give-up: {s}. Its output:\n{s}\n", .{ mode, e.ran_ms, if (e.at_give_up.len > 0) e.at_give_up.text() else "(no /proc here)", text });
    return error.FatalPathDidNotEnd;
}

fn signalNumber(sig: std.posix.SIG) u8 {
    return @intCast(@backingInt(sig));
}

/// How the child ended, beside what it wrote: an empty output alone cannot
/// tell a handler that never ran from one that ran and died.
fn printEnding(e: Ending, out: []const u8) void {
    std.debug.print("\nthe fixture ended: signal {?d}, exit code {?d}, after {d} ms; its output:\n{s}\n", .{ e.signal, e.exit_code, e.ran_ms, out });
}

const Scratch = struct {
    tmp: testing.TmpDir,
    dir: [:0]u8,

    fn init() !Scratch {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        return .{ .tmp = tmp, .dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator) };
    }
    fn deinit(s: *Scratch) void {
        testing.allocator.free(s.dir);
        s.tmp.cleanup();
    }
    fn path(s: *Scratch, name: []const u8) ![]u8 {
        return std.fs.path.join(testing.allocator, &.{ s.dir, name });
    }
};

fn readFile(p: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, p, testing.allocator, .limited(1 << 22));
}

test "a fault inside the CLI's fatal path ends the process at once, and its crash log entry is written first" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("fault-bad-frame", &.{flag}, out_path);
    try expectEnded(e, "fault-bad-frame", out_path);
    // It ends with the fault's own signal (the unwinder's second fault),
    // never by the test.
    try testing.expect(e.signal != null);
    const sig = e.signal.?;
    try testing.expect(sig == signalNumber(.SEGV) or sig == signalNumber(.BUS));
    // The record came first: the entry's header line is there.
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIG") != null);
}

test "a fault inside the pool tools' fatal path (Zig std's handler) ends the process at once" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-fault-bad-frame", &.{}, out_path);
    try expectEnded(e, "tool-fault-bad-frame", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expect(e.signal != null);
    // The handler's first line was printed before the second fault.
    try testing.expect(std.mem.indexOf(u8, out, " at address 0x") != null);
}

test "a hang in the CLI's fatal path ends at its deadline, after the crash log entry" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("hang-stderr", &.{flag}, out_path);
    try expectEnded(e, "hang-stderr", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    // The deadline is armed only after the record: the entry is complete.
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIG") != null);
    try testing.expect(std.mem.endsWith(u8, log, "\n\n"));
    // The banner never got stderr's lock, so the deadline wrote the cause
    // (GH #433).
    try testing.expect(std.mem.indexOf(u8, out, "SIGSEGV (Segmentation fault) at address 0x10") != null);
}

test "a hang in the pool tools' fatal path ends at its deadline" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-hang-stderr", &.{}, out_path);
    try expectEnded(e, "tool-hang-stderr", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    // std's report never got stderr's lock, so the deadline wrote its first
    // line (GH #433).
    try testing.expect(std.mem.indexOf(u8, out, "Segmentation fault at address 0x10") != null);
}

// GH #433: a fatal path's deadline must not erase its report's first line.
// The first line of a fault's report was missing once, in a full Linux test
// run on a host that was swapping, with its disk saturated: the child ended
// by a signal within the bound and wrote nothing. Which stall took the
// window from the deadline's arming to the first write was never caught; the
// fault test above prints the child's signal, exit code and run time, so a
// recurrence names how it ended. These pin the defect it exposed: each fatal
// path armed its deadline before its report's first write, so a stall there
// longer than the deadline erased the whole report. The deadline now writes
// the first line, kept before it was armed. The fixture makes the stall
// (`*-stalled-report`: the debug Io's lockStderr sleeps past the deadline).

test "a pool tool's fault whose report stalls past its deadline before the first write still prints the fault's line" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-fault-stalled-report", &.{}, out_path);
    try expectEnded(e, "tool-fault-stalled-report", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    try testing.expect(std.mem.indexOf(u8, out, "Segmentation fault at address 0x10") != null);
}

test "a pool tool's panic whose report stalls past its deadline before the first write still prints the panic's line" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-panic-stalled-report", &.{}, out_path);
    try expectEnded(e, "tool-panic-stalled-report", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    try testing.expect(std.mem.indexOf(u8, out, "panic: intentional tool panic") != null);
}

test "a CLI fault whose banner stalls past its deadline before the first write still prints the cause, after the crash log entry" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("fault-stalled-report", &.{flag}, out_path);
    try expectEnded(e, "fault-stalled-report", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIGSEGV") != null);
    try testing.expect(std.mem.indexOf(u8, out, "SIGSEGV (Segmentation fault) at address 0x10") != null);
}

test "a CLI panic whose banner stalls past its deadline before the first write still prints the cause, after the crash log entry" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("panic-stalled-report", &.{flag}, out_path);
    try expectEnded(e, "panic-stalled-report", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "intentional crash fixture panic") != null);
    try testing.expect(std.mem.indexOf(u8, out, "panic: intentional crash fixture panic") != null);
}

// GH #457: the deadline's own write of that line must land even when the
// kernel holds it. In full Linux test runs on a loaded host the stall tests
// above sometimes printed nothing: the child ended by SIGALRM with an empty
// output. A traced census (131 of 4,820 runs under the host's own load)
// showed the deadline's handler armed its one-second backstop, poll said
// stderr took a write, and the write of the line then waited in the ext4
// journal (state D) for 1.0-3.2 s. The backstop's SIGALRM, at its default
// action, could not cut that wait; when the wait ended the kernel saw a
// fatal signal pending and copied nothing. The fixture's
// `*-deadline-write-held` modes hold that write as the kernel did (every
// signal pending until a backstop's signal is, or 1.5 s where none fires
// that soon; then, with a signal pending at a fatal default action, nothing
// is copied), and stamp each stage on stdout. The tests assert that record.

/// The record of a held deadline write (tests/cli/crash_fixture.zig
/// `heldWrite`): it was held, it landed, and which stage ended the process.
fn expectHeldWriteLanded(out: []const u8) !void {
    try testing.expect(std.mem.indexOf(u8, out, "fixture: the kernel holds the deadline's write of the line\n") != null);
    try testing.expect(std.mem.indexOf(u8, out, "fixture: the line's write copied ") != null);
    const marker = "fixture: pending when the hold ended:";
    const at = std.mem.indexOf(u8, out, marker) orelse return error.NoPendingRecord;
    const pending = out[at + marker.len .. std.mem.indexOfScalarPos(u8, out, at, '\n') orelse out.len];
    // No backstop's signal was pending at its default action: that would
    // have made the write copy nothing.
    try testing.expect(std.mem.indexOf(u8, pending, "(default)") == null);
    if (comptime builtin.os.tag == .linux) {
        // The soft backstop fired while the write was held - caught, so the
        // write landed - and its handler ended the process right after it:
        // the deadline's handler wrote nothing more.
        try testing.expect(std.mem.indexOf(u8, pending, "SIGVTALRM (caught)") != null);
        try testing.expect(std.mem.indexOf(u8, out, "fixture: the deadline's next write") == null);
    } else {
        // macOS has only the hard backstop, later: nothing was pending, and
        // the deadline's handler went on to its note and its closing raise.
        try testing.expectEqualStrings(" none", pending);
        try testing.expect(std.mem.indexOf(u8, out, "fixture: the deadline's next write") != null);
    }
}

test "a CLI fault whose deadline line's write the kernel holds past the backstop still prints the cause, and ends by SIGALRM" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("fault-deadline-write-held", &.{flag}, out_path);
    try expectEnded(e, "fault-deadline-write-held", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    try expectHeldWriteLanded(out);
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIGSEGV") != null);
    try testing.expect(std.mem.indexOf(u8, out, "SIGSEGV (Segmentation fault) at address 0x10") != null);
}

test "a CLI panic whose deadline line's write the kernel holds past the backstop still prints the cause, and ends by SIGALRM" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("panic-deadline-write-held", &.{flag}, out_path);
    try expectEnded(e, "panic-deadline-write-held", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    try expectHeldWriteLanded(out);
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "intentional crash fixture panic") != null);
    try testing.expect(std.mem.indexOf(u8, out, "panic: intentional crash fixture panic") != null);
}

test "a pool tool's fault whose deadline line's write the kernel holds past the backstop still prints the fault's line, and ends by SIGALRM" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-fault-deadline-write-held", &.{}, out_path);
    try expectEnded(e, "tool-fault-deadline-write-held", out_path);
    const out = try readFile(out_path);
    defer testing.allocator.free(out);
    errdefer printEnding(e, out);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    try expectHeldWriteLanded(out);
    try testing.expect(std.mem.indexOf(u8, out, "Segmentation fault at address 0x10") != null);
}

test "a pool tool whose stderr is a full pipe still ends at its deadline" {
    // A pipe nobody drains, filled before the crash: the report's writes
    // and the deadline's line all find it full. The line is lost, but
    // nothing may wait on the pipe past the deadline.
    const fds = try std.Io.Threaded.pipe2(.{ .CLOEXEC = true });
    defer _ = std.c.close(fds[0]);
    var write_end_open = true;
    defer if (write_end_open) {
        _ = std.c.close(fds[1]);
    };
    try fillPipe(fds[1]);
    const e = try runBoundedTo("tool-fault-bad-frame", &.{}, .ignore, .{ .file = .{ .handle = fds[1], .flags = .{ .nonblocking = false } } });
    _ = std.c.close(fds[1]);
    write_end_open = false;
    errdefer printEnding(e, "(a full pipe)");
    try testing.expect(!e.killed);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
}

/// Fills a pipe through its write end until a write would block, then
/// gives the end back its blocking mode (the open file description the
/// child's stderr will share).
fn fillPipe(fd: std.posix.fd_t) !void {
    const flags = std.c.fcntl(fd, std.c.F.GETFL);
    if (flags < 0) return error.FcntlFailed;
    const nonblock: c_int = @bitCast(@as(u32, @bitCast(std.c.O{ .NONBLOCK = true })));
    if (std.c.fcntl(fd, std.c.F.SETFL, flags | nonblock) < 0) return error.FcntlFailed;
    const page: [4096]u8 = @splat('x');
    // Whole pages first, then single bytes into whatever room the last
    // page left.
    for ([_]usize{ page.len, 1 }) |size| {
        while (std.c.write(fd, &page, size) > 0) {}
    }
    if (std.c.fcntl(fd, std.c.F.SETFL, flags) < 0) return error.FcntlFailed;
}

test "a real illegal instruction under the CLI's handler: its crash log entry, then the end, within the bound" {
    var s: Scratch = try .init();
    defer s.deinit();
    const log_path = try s.path("crashes.log");
    defer testing.allocator.free(log_path);
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const e = try runBounded("ill-instruction", &.{flag}, out_path);
    try expectEnded(e, "ill-instruction", out_path);
    try testing.expect(e.signal != null);
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIGILL (Illegal instruction)") != null);
}
