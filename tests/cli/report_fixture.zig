//! Subprocess fixture for tests/cli/cli3_crash_report_test.zig: a binary
//! with the crash handler, the crash log and the opt-in crash reporter wired
//! as the front ends wire them (browser_cli.setUpCrashLog: the log, then
//! crash_report.armAtStart; `--send-crash-report`: crash_report.runReporter),
//! on the testing platform, whose host requests reach loopback servers
//! only. Its DSN is a loopback one, so the test's
//! CRANE_TEST_CRASH_REPORT_DSN points it at the test's own server.
//!
//!   cli_report_fixture <mode>
//!     panic                  crash with a panic (armed when the setting is on)
//!     panic-atfork-blocked   the same, with a fork handler that never
//!                            returns - what libc's fork() would run (malloc
//!                            takes its locks in one) while another thread
//!                            holds them: the reporter must start without it
//!     panic-malloc-locked    macOS: the same, with every malloc zone locked
//!                            as fork() locks them (the default zone's
//!                            introspect->force_lock): the crash path and the
//!                            reporter's start must not allocate
//!     start                  a start: arm, start the reporter for what is
//!                            pending, exit 0
//!     --send-crash-report    the reporter (it first touches
//!                            <log dir>/reporter-ran, so a test sees it ran)

const std = @import("std");
const crash_handler = @import("crash_handler");
const crash_report = @import("crash_report");
const platform = @import("platform");

pub const build_info: crash_handler.BuildInfo = .{
    .name = "cli_report_fixture",
    .version = "0.1.0-test",
    .git_sha = "deadbeef0",
};

pub const panic = crash_handler.PanicHandler(build_info);

pub const debug = struct {
    pub const handleSegfault = crash_handler.handleSegfault;
};

/// A loopback DSN: crash_report.effectiveDsn lets the test's variable
/// replace it.
const dsn = "http://fixture@127.0.0.1:9/7";
const names: platform.DataDirectoryName = .{ .display = "Crane", .id = "crane" };

noinline fn triggerPanic() noreturn {
    @panic("could not load https://secret.example/?token=hunter2");
}

/// <malloc/malloc.h>: the fields up to `introspect` of malloc_zone_t and
/// up to `force_lock` of malloc_introspection_t (what fork() calls through
/// _malloc_fork_prepare).
const MallocZone = extern struct {
    reserved: [2]?*anyopaque,
    functions: [7]?*const anyopaque,
    zone_name: ?[*:0]const u8,
    batch: [2]?*const anyopaque,
    introspect: *const extern struct {
        before: [5]?*const anyopaque,
        force_lock: *const fn (zone: *MallocZone) callconv(.c) void,
    },
};
extern "c" fn malloc_default_zone() *MallocZone;

extern "c" fn pthread_atfork(prepare: ?*const fn () callconv(.c) void, parent: ?*const fn () callconv(.c) void, child: ?*const fn () callconv(.c) void) c_int;

/// A fork handler that never returns, as one waiting on a lock held by a
/// thread that will never release it.
fn blockForever() callconv(.c) void {
    while (true) platform.sleepThread(std.time.ns_per_s);
}

pub fn main(init: std.process.Init) !u8 {
    crash_handler.installSignalHandlers(build_info);
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    crash_handler.recordCommandLine(args);
    if (args.len < 2) return 2;
    const mode = args[1];

    const log_dir = (try platform.defaultLogDirectory(a, names)) orelse return error.NoHome;
    try platform.makeDirectoryPath(platform.Str.from(log_dir));
    const front: crash_report.Front = .{
        .dsn = dsn,
        .channel = "release",
        .client = "cli_report_fixture/0.1.0-test",
        .environ = init.environ_map,
        .io = init.io,
    };

    if (std.mem.eql(u8, mode, crash_report.reporter_switch)) {
        const marker = try std.fs.path.join(a, &.{ log_dir, "reporter-ran" });
        try platform.writeFilePrivate(platform.Str.from(marker), platform.Bytes.from("ran\n"));
        const started = platform.monotonicNow().ns;
        const code = crash_report.runReporter(a, log_dir, front);
        // What became of it, for a failing test's dump.
        const done = try std.fs.path.join(a, &.{ log_dir, "reporter-done" });
        const text = try std.fmt.allocPrint(a, "exit {d} after {d} ms\n", .{ code, (platform.monotonicNow().ns - started) / std.time.ns_per_ms });
        try platform.writeFilePrivate(platform.Str.from(done), platform.Bytes.from(text));
        return code;
    }

    const log_path = try std.fs.path.join(a, &.{ log_dir, "crashes.log" });
    if (!crash_handler.setCrashLog(log_path)) return error.CrashLogPathRefused;
    crash_report.armAtStart(a, log_dir, front);

    if (std.mem.eql(u8, mode, "panic")) triggerPanic();
    if (std.mem.eql(u8, mode, "panic-atfork-blocked")) {
        if (pthread_atfork(blockForever, null, null) != 0) return error.AtforkFailed;
        triggerPanic();
    }
    if (std.mem.eql(u8, mode, "panic-malloc-locked")) {
        if (comptime !@import("builtin").os.tag.isDarwin()) return 3;
        const zone = malloc_default_zone();
        zone.introspect.force_lock(zone);
        triggerPanic();
    }
    if (std.mem.eql(u8, mode, "start")) return 0;
    return 2;
}
