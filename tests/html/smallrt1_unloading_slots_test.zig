//! The unloading document cleanup steps' list keeps room (lane smallrt1,
//! queue 40).
//!
//! dom.unloading_cleanup holds every owner's step in a fixed list filled at
//! the process start (src/process/hook.zig List); an install past its
//! capacity panics there, in every process. On main of 2026-11-30 the start
//! installed 24 steps into 24 slots, so the next owner to add one would
//! have stopped every binary. This runs the whole process start (a Browser:
//! every installHooks, the browser layer's included) and fails while fewer
//! than `room` slots are free - eight owners before any start panics -
//! naming the constant to raise. The other registration lists keep room
//! for one owner (hookfreeze2_registration_lists_fit_test.zig).
const std = @import("std");
const browser_mod = @import("browser");
const dom = @import("dom");
const testing = std.testing;

/// The free slots the list must keep after the process start's installs.
const room = 8;

fn checkRoom() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const installed = dom.unloading_cleanup.installedCount();
    const capacity = dom.unloading_cleanup.max_steps;
    try testing.expect(installed >= 1);
    if (installed + room > capacity) {
        std.debug.print("dom.unloading_cleanup: {d} steps installed of {d} slots - fewer than {d} free; raise max_steps (src/dom/unloading_cleanup.zig)\n", .{ installed, capacity, room });
        return error.UnloadingCleanupListNearlyFull;
    }
}

test "the process start leaves room for eight more unloading cleanup steps" {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            checkRoom() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}
