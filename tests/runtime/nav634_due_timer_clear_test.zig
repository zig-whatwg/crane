//! What a timer's owner may rely on when it cancels: no timer is ever "fired
//! but not yet run" (GH #634's survey; [ruling nav634-3]).
//!
//! The DevTools Accessibility domain arms a one-shot check that names its
//! page session and the Browser's record (devtools/domains/accessibility.zig
//! Ticket), and the session's end cancels it (`disarm`) and frees the ticket
//! only when clearTimeout says it removed the timer. That is safe only if a
//! timer whose deadline has passed but whose callback has not started is
//! still cancelled - clearTimeout true, the callback never run, the data
//! never dropped - and if, once its callback has started, clearTimeout is
//! false, so the owner leaves the data to the callback. NativeTimerManager
//! gives both: pollEach takes a due timer out of its map and heap and calls
//! it in one step, on the loop's own thread, which is the only thread that
//! clears its timers.

const std = @import("std");
const runtime = @import("runtime");
const NativeTimerManager = runtime.native_timer.NativeTimerManager;
const testing = std.testing;

const Payload = struct {
    fired: u32 = 0,
    dropped: u32 = 0,
    /// Set before the poll: the callback clears its own id and records what
    /// clearTimeout answered.
    timers: ?runtime.TimerInterface = null,
    id: runtime.TimerId = 0,
    cleared_inside: ?bool = null,

    fn fire(data: ?*anyopaque) void {
        const self: *Payload = @ptrCast(@alignCast(data.?));
        self.fired += 1;
        if (self.timers) |timers| self.cleared_inside = timers.clearTimeout(self.id);
    }

    fn drop(data: ?*anyopaque) void {
        const self: *Payload = @ptrCast(@alignCast(data.?));
        self.dropped += 1;
    }
};

test "a due owned timer that no poll has reached yet is cancelled: clearTimeout is true, and it neither runs nor is dropped" {
    var due: Payload = .{};
    const mgr = try NativeTimerManager.init(testing.allocator);
    const timers = mgr.timerInterface();
    // 0 ms: due at once, before any poll.
    const id = timers.setTimeoutOwned(0, Payload.fire, &due, Payload.drop);
    try testing.expect(id != 0);
    try testing.expect(timers.clearTimeout(id));
    // Nothing is left to fire, and a second clear finds nothing.
    try testing.expect(!mgr.poll());
    try testing.expect(!timers.clearTimeout(id));
    mgr.deinit();
    try testing.expectEqual(@as(u32, 0), due.fired);
    try testing.expectEqual(@as(u32, 0), due.dropped);
}

test "inside its own callback a timer is no longer armed: clearTimeout of its id is false, and its data is neither dropped nor fired again" {
    var running: Payload = .{};
    const mgr = try NativeTimerManager.init(testing.allocator);
    const timers = mgr.timerInterface();
    running.timers = timers;
    running.id = timers.setTimeoutOwned(0, Payload.fire, &running, Payload.drop);
    try testing.expect(running.id != 0);
    try testing.expect(mgr.poll());
    try testing.expectEqual(@as(?bool, false), running.cleared_inside);
    try testing.expect(!mgr.poll());
    mgr.deinit();
    try testing.expectEqual(@as(u32, 1), running.fired);
    try testing.expectEqual(@as(u32, 0), running.dropped);
}
