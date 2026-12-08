//! The nightly's schedule (lane infra1, queue 261): which build runs when,
//! and when each host's window queue is held and given back
//! (tools/release/nightly_hold.zig). `nightly` (tools/release/main.zig)
//! runs it through a `Runner` - the real one builds and holds; the tests'
//! records - so the order is pinned by tests/release/nightly_phases_test.zig.
//!
//! Until queue 261 the schedule was serial: both hosts' queues held from the
//! unit's first step, the package check, then every target in order - so
//! the macOS host was held through the whole Linux phase (12-06's dry run:
//! 157 min for 80 min of Mac builds). Now the two phases run side by side
//! and each host is held only around its own phase (`run`). std only.

const std = @import("std");

/// The window queue a hold is on: this host's (the Linux builds and the
/// package check) or the macOS build host's.
pub const Host = enum { here, mac };

/// Where a target is built.
pub const Builder = enum { linux, macos };

/// What the schedule does, implemented by the nightly (and by the tests).
/// Every function may be called from the Mac phase's thread while another
/// runs on the calling thread: the implementation keeps them apart.
pub const Runner = struct {
    ctx: *anyopaque,
    /// Hold `host`'s window queue (an ALERT, never an error, when it cannot).
    hold: *const fn (ctx: *anyopaque, host: Host) void,
    /// Give `host`'s window queue back.
    release: *const fn (ctx: *anyopaque, host: Host) void,
    /// The package check (this host): whether it passed.
    packageCheck: *const fn (ctx: *anyopaque) bool,
    /// Build target `index` of the run's list: whether it passed.
    build: *const fn (ctx: *anyopaque, index: usize) bool,
};

/// Run the schedule over `builders` (the run's targets, in order, by where
/// each is built). Answers how many of the package check and the builds
/// failed.
///
/// This host's queue is held first (the unit's first step held it already;
/// this renews it, and covers a run by hand). The Mac phase starts at once
/// on a thread of its own: it holds the macOS host's queue, builds the Mac
/// targets in order (one root build at a time on that host), and gives the
/// queue back after its last build - also when a build fails. Meanwhile the
/// package check and the Linux targets run here, and this host's queue goes
/// back after the last Linux build (or after the package check, with none).
/// A failure in one phase never stops the other. When no thread can be
/// started, the Mac phase runs after the Linux one, as before queue 261.
pub fn run(runner: Runner, builders: []const Builder) usize {
    var linux_left: usize = 0;
    var mac_count: usize = 0;
    for (builders) |b| switch (b) {
        .linux => linux_left += 1,
        .macos => mac_count += 1,
    };
    runner.hold(runner.ctx, .here);
    var mac_failed: usize = 0;
    var mac_thread: ?std.Thread = null;
    if (mac_count > 0) mac_thread = std.Thread.spawn(.{}, macPhase, .{ runner, builders, &mac_failed }) catch null;

    var failed: usize = 0;
    if (!runner.packageCheck(runner.ctx)) failed += 1;
    if (linux_left == 0) runner.release(runner.ctx, .here);
    for (builders, 0..) |b, i| {
        if (b != .linux) continue;
        if (!runner.build(runner.ctx, i)) failed += 1;
        linux_left -= 1;
        if (linux_left == 0) runner.release(runner.ctx, .here);
    }
    if (mac_count > 0) {
        if (mac_thread) |t| t.join() else macPhase(runner, builders, &mac_failed);
    }
    return failed + mac_failed;
}

/// The Mac phase: the macOS host's queue held from its first build to its
/// last, each Mac target built in order.
fn macPhase(runner: Runner, builders: []const Builder, failed: *usize) void {
    runner.hold(runner.ctx, .mac);
    defer runner.release(runner.ctx, .mac);
    for (builders, 0..) |b, i| {
        if (b != .macos) continue;
        if (!runner.build(runner.ctx, i)) failed.* += 1;
    }
}

/// What `nightly` fetches and builds: main, or with `--commit=<sha>` that
/// commit - a dry run only (a lane's branch proven before it merges; the
/// published nightly is always main). The commit is a full SHA, which the
/// macOS host fetches by name too.
pub fn sourceRef(dry_run: bool, commit: ?[]const u8) error{ CommitNeedsDryRun, NotACommit }![]const u8 {
    const sha = commit orelse return "main";
    if (!dry_run) return error.CommitNeedsDryRun;
    if (sha.len != 40) return error.NotACommit;
    for (sha) |ch| if (!std.ascii.isDigit(ch) and !(ch >= 'a' and ch <= 'f')) return error.NotACommit;
    return sha;
}
