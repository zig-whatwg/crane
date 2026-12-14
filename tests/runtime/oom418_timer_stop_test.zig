//! A poll stops where the event loop's hook says so (NativeTimerManager.
//! AfterEach.stop): the callback before it killed the loop's agent at its
//! memory limit, and nothing of the agent runs again (GH #418). The timers
//! still due stay armed, for the manager's end to drop - or for a later poll
//! of a loop that goes on.

const std = @import("std");
const runtime = @import("runtime");
const NativeTimerManager = runtime.native_timer.NativeTimerManager;
const testing = std.testing;

/// The event loop's side: its checkpoint after each callback, counted, and
/// its stop once `stop_after` checkpoints have run.
const Hook = struct {
    checkpoints: usize = 0,
    stop_after: usize,

    fn checkpoint(context: *anyopaque) void {
        const self: *Hook = @ptrCast(@alignCast(context));
        self.checkpoints += 1;
    }

    fn stop(context: *anyopaque) bool {
        const self: *Hook = @ptrCast(@alignCast(context));
        return self.checkpoints >= self.stop_after;
    }

    fn afterEach(self: *Hook) NativeTimerManager.AfterEach {
        return .{ .context = self, .run = checkpoint, .stop = stop };
    }
};

/// Counts its runs in the `usize` its data points at.
fn count(data: ?*anyopaque) void {
    const fired: *usize = @ptrCast(@alignCast(data.?));
    fired.* += 1;
}

test "a poll whose hook says stop after a callback fires no more timers: its checkpoint ran, the rest stay armed" {
    var fired: usize = 0;
    const mgr = try NativeTimerManager.init(testing.allocator);
    defer mgr.deinit();
    for (0..3) |_| try testing.expect(mgr.setTimeout(0, count, &fired) != 0);
    var hook: Hook = .{ .stop_after = 1 };
    try testing.expect(mgr.pollEach(hook.afterEach()));
    try testing.expectEqual(@as(usize, 1), fired);
    try testing.expectEqual(@as(usize, 1), hook.checkpoints);
    try testing.expectEqual(@as(usize, 2), mgr.getActiveTimerCount());
    // A loop that goes on fires them at its next poll.
    hook.stop_after = std.math.maxInt(usize);
    try testing.expect(mgr.pollEach(hook.afterEach()));
    try testing.expectEqual(@as(usize, 3), fired);
    try testing.expectEqual(@as(usize, 3), hook.checkpoints);
    try testing.expectEqual(@as(usize, 0), mgr.getActiveTimerCount());
}

test "a hook with no stop fires every due timer in one poll, as before" {
    var fired: usize = 0;
    const mgr = try NativeTimerManager.init(testing.allocator);
    defer mgr.deinit();
    for (0..3) |_| try testing.expect(mgr.setTimeout(0, count, &fired) != 0);
    var hook: Hook = .{ .stop_after = 1 };
    try testing.expect(mgr.pollEach(.{ .context = &hook, .run = Hook.checkpoint }));
    try testing.expectEqual(@as(usize, 3), fired);
    try testing.expectEqual(@as(usize, 3), hook.checkpoints);
}
