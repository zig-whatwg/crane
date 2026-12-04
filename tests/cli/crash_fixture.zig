//! Subprocess fixture for tests/cli/crash_handler_test.zig: exercises the real
//! panic handler and fatal signal handler in a standalone binary built with
//! `strip = false`.

const std = @import("std");
const crash_handler = @import("crash_handler");

pub const build_info: crash_handler.BuildInfo = .{
    .version = "0.1.0-test",
    .git_sha = "deadbeef0",
};

pub const panic = crash_handler.PanicHandler(build_info);

pub const debug = struct {
    pub const handleSegfault = crash_handler.handleSegfault;
};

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

/// `--crash-log=<path>` anywhere after the mode: the crash log, as both
/// front ends set it up at start (tools/browser_cli.zig setUpCrashLog).
fn crashLogArgument(args: []const []const u8) ?[]const u8 {
    for (args) |arg| {
        if (std.mem.startsWith(u8, arg, "--crash-log=")) return arg["--crash-log=".len..];
    }
    return null;
}

pub fn main(init: std.process.Init) !void {
    crash_handler.installSignalHandlers(build_info);
    const args = try init.minimal.args.toSlice(init.arena.allocator());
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
    } else if (std.mem.eql(u8, args[1], "abort")) {
        triggerAbort();
    } else if (std.mem.eql(u8, args[1], "trap")) {
        triggerTrap();
    } else if (std.mem.eql(u8, args[1], "ill")) {
        triggerIll();
    }
}
