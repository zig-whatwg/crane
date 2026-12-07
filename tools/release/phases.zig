//! The nightly's schedule (lane infra1, queue 261): which build runs when,
//! and when each host's window queue is held and given back
//! (tools/release/nightly_hold.zig). `nightly` (tools/release/main.zig)
//! runs it through a `Runner` - the real one builds and holds; the tests'
//! records - so the order is pinned by tests/release/nightly_phases_test.zig.
//!
//! Today's schedule, serial: this host's queue and the macOS host's are held
//! at the start; the package check, then every target in the given order;
//! each host's hold is given back after its last build there. std only.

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
pub fn run(runner: Runner, builders: []const Builder) usize {
    var linux_left: usize = 0;
    var mac_left: usize = 0;
    for (builders) |b| switch (b) {
        .linux => linux_left += 1,
        .macos => mac_left += 1,
    };
    var failed: usize = 0;
    runner.hold(runner.ctx, .here);
    if (mac_left > 0) runner.hold(runner.ctx, .mac);
    if (!runner.packageCheck(runner.ctx)) failed += 1;
    if (linux_left == 0) runner.release(runner.ctx, .here);
    for (builders, 0..) |b, i| {
        if (!runner.build(runner.ctx, i)) failed += 1;
        switch (b) {
            .linux => {
                linux_left -= 1;
                if (linux_left == 0) runner.release(runner.ctx, .here);
            },
            .macos => {
                mac_left -= 1;
                if (mac_left == 0) runner.release(runner.ctx, .mac);
            },
        }
    }
    return failed;
}
