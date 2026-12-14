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
//! SIGALRM.
//!
//! Each test runs the fixture (tests/cli/crash_fixture.zig) as a child and
//! waits for it with a bound. A child still alive at the bound is killed,
//! and the test fails saying how long it ran.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const cli_fixtures = @import("cli_fixtures");

/// How long a child may take to end. A bounded fatal path ends a fault
/// inside the handler at once, and a hang at the fixture's one-second
/// deadline (two seconds for the tools' path).
const bound_ms: u64 = 3_500;

const Ending = struct {
    /// The signal that ended it, or null when it exited.
    signal: ?u8,
    exit_code: ?u8,
    ran_ms: u64,
    /// The test killed it at `bound_ms`.
    killed: bool,
};

/// Runs the fixture in `mode` (stdout and stderr to `out_path`) and waits
/// at most `bound_ms` for it to end.
fn runBounded(mode: []const u8, extra: []const []const u8, out_path: []const u8) !Ending {
    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(testing.allocator);
    try argv.appendSlice(testing.allocator, &.{ cli_fixtures.crash_fixture, mode });
    try argv.appendSlice(testing.allocator, extra);
    const out = try std.Io.Dir.cwd().createFile(testing.io, out_path, .{});
    defer out.close(testing.io);
    var child = try std.process.spawn(testing.io, .{
        .argv = argv.items,
        .stdin = .ignore,
        .stdout = .{ .file = out },
        .stderr = .{ .file = out },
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
        if (ran_ms >= bound_ms) {
            std.posix.kill(pid, .KILL) catch {};
            _ = child.wait(testing.io) catch {};
            return .{ .signal = null, .exit_code = null, .ran_ms = ran_ms, .killed = true };
        }
        try testing.io.sleep(.fromMilliseconds(20), .awake);
    }
}

fn nowMs() u64 {
    return @intCast(@divFloor(std.Io.Clock.awake.now(testing.io).nanoseconds, std.time.ns_per_ms));
}

fn expectEnded(e: Ending, mode: []const u8, out_path: []const u8) !void {
    if (!e.killed) return;
    const text = std.Io.Dir.cwd().readFileAlloc(testing.io, out_path, testing.allocator, .limited(1 << 20)) catch "";
    defer if (text.len > 0) testing.allocator.free(text);
    std.debug.print("\n{s}: the fixture was still alive after {d} ms and was killed: its fatal path did not end. Its output:\n{s}\n", .{ mode, e.ran_ms, text });
    return error.FatalPathDidNotEnd;
}

fn signalNumber(sig: std.posix.SIG) u8 {
    return @intCast(@backingInt(sig));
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
    // How the child ended, beside what it wrote: an empty output alone
    // cannot tell a handler that never ran from one that ran and died.
    errdefer std.debug.print("\nthe fixture ended: signal {?d}, exit code {?d}, after {d} ms; its output:\n{s}\n", .{ e.signal, e.exit_code, e.ran_ms, out });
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
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
    // The deadline is armed only after the record: the entry is complete.
    const log = try readFile(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    try testing.expect(std.mem.indexOf(u8, log, "signal: SIG") != null);
    try testing.expect(std.mem.endsWith(u8, log, "\n\n"));
}

test "a hang in the pool tools' fatal path ends at its deadline" {
    var s: Scratch = try .init();
    defer s.deinit();
    const out_path = try s.path("out.txt");
    defer testing.allocator.free(out_path);
    const e = try runBounded("tool-hang-stderr", &.{}, out_path);
    try expectEnded(e, "tool-hang-stderr", out_path);
    try testing.expectEqual(@as(?u8, signalNumber(.ALRM)), e.signal);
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
