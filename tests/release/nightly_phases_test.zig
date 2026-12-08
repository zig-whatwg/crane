//! tools/release/phases.zig: the nightly's schedule (lane infra1, queue
//! 261). On 2026-12-06 the dry run held chat.local's window queue 157 min
//! (7:18-9:55 AM ET) for 80 min of Mac builds, and on 12-07 the published
//! nightly held it 142 min (2:00-4:22 AM ET) for 75: the Mac targets waited
//! for the whole Linux phase, and the macOS host was held from the unit's
//! first step. Now the Mac phase runs beside the Linux phase, and the macOS
//! host's queue is held from the Mac phase's start to its last build there.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const phases = @import("release_phases");
const nightly_hold = @import("release_nightly_hold");

const Event = union(enum) {
    hold: phases.Host,
    release: phases.Host,
    package_check,
    build_start: usize,
    build_end: usize,
};

/// A Runner that records what the schedule does. The package check waits
/// (at most `guard_ms`) for the first Mac build to start, and the first
/// Linux build for the Mac phase to finish: both happen when the two phases
/// run side by side, and never when the Mac targets wait for the Linux ones.
const Fake = struct {
    io: Io,
    builders: []const phases.Builder,
    fail: ?usize = null,
    guard_ms: i64 = 10_000,
    mutex: Io.Mutex = .init,
    events: std.ArrayList(Event) = .empty,
    mac_released: std.atomic.Value(bool) = .init(false),
    mac_started: std.atomic.Value(bool) = .init(false),
    first_linux_saw_mac_done: ?bool = null,

    fn record(f: *Fake, e: Event) void {
        f.mutex.lockUncancelable(f.io);
        defer f.mutex.unlock(f.io);
        f.events.append(testing.allocator, e) catch @panic("OOM");
    }

    fn runner(f: *Fake) phases.Runner {
        return .{ .ctx = f, .hold = hold, .release = release, .packageCheck = packageCheck, .build = build };
    }
    fn hold(ctx: *anyopaque, host: phases.Host) void {
        const f: *Fake = @ptrCast(@alignCast(ctx));
        f.record(.{ .hold = host });
    }
    fn release(ctx: *anyopaque, host: phases.Host) void {
        const f: *Fake = @ptrCast(@alignCast(ctx));
        f.record(.{ .release = host });
        if (host == .mac) f.mac_released.store(true, .release);
    }
    fn packageCheck(ctx: *anyopaque) bool {
        const f: *Fake = @ptrCast(@alignCast(ctx));
        f.waitFor(&f.mac_started);
        f.record(.package_check);
        return true;
    }
    fn waitFor(f: *Fake, flag: *const std.atomic.Value(bool)) void {
        var waited: i64 = 0;
        while (!flag.load(.acquire) and waited < f.guard_ms) : (waited += 10) {
            f.io.sleep(.fromMilliseconds(10), .awake) catch {};
        }
    }
    fn build(ctx: *anyopaque, index: usize) bool {
        const f: *Fake = @ptrCast(@alignCast(ctx));
        f.record(.{ .build_start = index });
        defer f.record(.{ .build_end = index });
        if (f.builders[index] == .macos) f.mac_started.store(true, .release);
        if (f.builders[index] == .linux and f.first_linux_saw_mac_done == null) {
            f.waitFor(&f.mac_released);
            f.first_linux_saw_mac_done = f.mac_released.load(.acquire);
        }
        return if (f.fail) |x| x != index else true;
    }

    fn deinit(f: *Fake) void {
        f.events.deinit(testing.allocator);
    }

    fn indexOf(f: *const Fake, e: Event) ?usize {
        for (f.events.items, 0..) |x, i| if (std.meta.eql(x, e)) return i;
        return null;
    }
};

/// The nightly's four targets, as tools/release/targets.zig lists them.
const four = [_]phases.Builder{ .linux, .linux, .macos, .macos };

test "the Mac phase runs while the Linux phase does, not after it" {
    var f: Fake = .{ .io = testing.io, .builders = &four };
    defer f.deinit();
    const failed = phases.run(f.runner(), &four);
    try testing.expectEqual(@as(usize, 0), failed);
    // The first Linux build was still running when the Mac phase ended.
    try testing.expectEqual(@as(?bool, true), f.first_linux_saw_mac_done);
    try testing.expect(f.indexOf(.{ .release = .mac }).? < f.indexOf(.{ .build_end = 0 }).?);
}

test "each host is held from its phase's start to its last build there" {
    var f: Fake = .{ .io = testing.io, .builders = &four };
    defer f.deinit();
    _ = phases.run(f.runner(), &four);
    // This host: held first, given back after its last Linux build.
    try testing.expect(std.meta.eql(f.events.items[0], Event{ .hold = .here }));
    try testing.expect(f.indexOf(.{ .release = .here }).? > f.indexOf(.{ .build_end = 1 }).?);
    // The macOS host: its hold comes right before its first build (nothing
    // of the Mac phase between), and goes back right after its last.
    const hold_mac = f.indexOf(.{ .hold = .mac }).?;
    const first_mac = f.indexOf(.{ .build_start = 2 }).?;
    const last_mac = f.indexOf(.{ .build_end = 3 }).?;
    const release_mac = f.indexOf(.{ .release = .mac }).?;
    try testing.expect(hold_mac < first_mac and last_mac < release_mac);
    // Between the hold and the first Mac build, no Linux-phase step: the
    // package check (which waits for the first Mac build to start) and the
    // Linux builds (which wait for the Mac phase to end) are not ahead of it.
    for (f.events.items[hold_mac..first_mac]) |e| switch (e) {
        .package_check => return error.MacHoldBeforeThePackageCheck,
        .build_end => |i| if (four[i] == .linux) return error.MacHoldWhileLinuxBuilt,
        else => {},
    };
    // The unit's first step holds this host only: the macOS host is held by
    // the Mac phase.
    try testing.expect(!nightly_hold.hold_mac_at_start);
}

test "a failed Mac build gives its host back and the Linux phase finishes" {
    var f: Fake = .{ .io = testing.io, .builders = &four, .fail = 2 };
    defer f.deinit();
    const failed = phases.run(f.runner(), &four);
    try testing.expectEqual(@as(usize, 1), failed);
    try testing.expect(f.indexOf(.{ .release = .mac }) != null);
    try testing.expect(f.indexOf(.{ .build_end = 3 }) != null);
    try testing.expect(f.indexOf(.{ .release = .here }) != null);
    try testing.expect(f.indexOf(.{ .build_end = 1 }) != null);
}

test "a failed Linux build gives its host back and the Mac phase finishes" {
    var f: Fake = .{ .io = testing.io, .builders = &four, .fail = 0 };
    defer f.deinit();
    const failed = phases.run(f.runner(), &four);
    try testing.expectEqual(@as(usize, 1), failed);
    try testing.expect(f.indexOf(.{ .release = .here }) != null);
    try testing.expect(f.indexOf(.{ .release = .mac }) != null);
    try testing.expect(f.indexOf(.{ .build_end = 3 }) != null);
}

test "no Mac targets: the macOS host is never held; no Linux targets: this host goes back after the package check" {
    const linux_only = [_]phases.Builder{ .linux, .linux };
    var f: Fake = .{ .io = testing.io, .builders = &linux_only, .guard_ms = 0 };
    defer f.deinit();
    _ = phases.run(f.runner(), &linux_only);
    try testing.expect(f.indexOf(.{ .hold = .mac }) == null);
    try testing.expect(f.indexOf(.{ .release = .mac }) == null);

    const mac_only = [_]phases.Builder{ .macos, .macos };
    var g: Fake = .{ .io = testing.io, .builders = &mac_only };
    defer g.deinit();
    _ = phases.run(g.runner(), &mac_only);
    try testing.expect(g.indexOf(.{ .release = .here }).? > g.indexOf(.package_check).?);
    try testing.expect(g.indexOf(.{ .release = .mac }).? > g.indexOf(.{ .build_end = 1 }).?);
}

test "--commit builds that commit, in a dry run only, named by its full SHA" {
    const sha = "6d5a675138ce1d57630ab53a534468f407d123ab";
    try testing.expectEqualStrings("main", try phases.sourceRef(false, null));
    try testing.expectEqualStrings("main", try phases.sourceRef(true, null));
    try testing.expectEqualStrings(sha, try phases.sourceRef(true, sha));
    try testing.expectError(error.CommitNeedsDryRun, phases.sourceRef(false, sha));
    try testing.expectError(error.NotACommit, phases.sourceRef(true, "6d5a67513"));
    try testing.expectError(error.NotACommit, phases.sourceRef(true, "6D5A675138CE1D57630AB53A534468F407D123AB"));
    try testing.expectError(error.NotACommit, phases.sourceRef(true, "main"));
}
