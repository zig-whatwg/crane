//! Unreferenced timers (lane idle3, GitHub #529, [ruling idle3-2]): the
//! engine's network idleness check - a document's "network idle" milestone,
//! 500 ms after its fetches went quiet (html.navigation.idleness) - is armed
//! for every document, whoever listens, so it must not hold an event loop
//! run "until idle" (EventLoop.hasPendingWork, which the WPT runner and the
//! tests use) for up to 500 ms a page. But a loop that waits anyway - a host
//! waiting for that milestone (the CLI's --wait-until=networkidle, DevTools,
//! a C host) - must wake for it when it is due.
//!
//! That is libuv's unreferenced handle (uv_unref) and Node's
//! `timeout.unref()` exactly: it keeps no loop alive, but a loop that polls
//! for other reasons still waits for it (uv_backend_timeout reads every
//! armed timer). A BACKGROUND timer (tests/runtime/background_timer_test.zig)
//! is not that: no loop waits for it or moves a clock to it. So an
//! unreferenced timer is read by what a loop's wait reads
//! (`getNextTimerDeadline`, `nextDeadlineNs`: it wakes a loop blocked in its
//! wait and moves a virtual clock, and fires in firing order with every
//! other timer), and left out by `getActiveTimerCount` - what an event loop
//! asks to decide that it is idle - and by `nextReferencedDeadlineNs`, how
//! far a turn that worked lets a virtual clock move. Blink's IdlenessDetector timer
//! (network_quiet_timer_, a delayed task of the frame's loading task runner)
//! keeps nothing alive either: a browser's loop never ends for being idle.

const std = @import("std");
const runtime = @import("runtime");
const NativeTimerManager = runtime.native_timer.NativeTimerManager;
const testing = std.testing;

/// A clock that moves only when the test moves it.
const ManualClock = struct {
    ns: u64 = 5 * std.time.ns_per_s,

    fn now(context: ?*anyopaque) callconv(.c) u64 {
        const self: *ManualClock = @ptrCast(@alignCast(context.?));
        return self.ns;
    }

    fn timerClock(self: *ManualClock) runtime.native_timer.Clock {
        return .{ .context = self, .monotonic_now = now };
    }

    fn advance(self: *ManualClock, ms: u64) void {
        self.ns += ms * std.time.ns_per_ms;
    }
};

/// What a test's timers did, in order.
const Log = struct {
    order: [16]u8 = undefined,
    count: usize = 0,
    dropped: [16]u8 = undefined,
    drops: usize = 0,

    fn fired(self: *const Log) []const u8 {
        return self.order[0..self.count];
    }

    fn droppedTags(self: *const Log) []const u8 {
        return self.dropped[0..self.drops];
    }
};

const Mark = struct {
    log: *Log,
    tag: u8,

    fn fire(data: ?*anyopaque) void {
        const self: *Mark = @ptrCast(@alignCast(data.?));
        self.log.order[self.log.count] = self.tag;
        self.log.count += 1;
    }

    fn drop(data: ?*anyopaque) void {
        const self: *Mark = @ptrCast(@alignCast(data.?));
        self.log.dropped[self.log.drops] = self.tag;
        self.log.drops += 1;
    }
};

test "an armed unreferenced timer is no pending work, yet it is the deadline a waiting loop wakes at and a virtual clock moves to" {
    var log: Log = .{};
    var manual: ManualClock = .{};
    var mgr = try NativeTimerManager.initWithClock(testing.allocator, manual.timerClock());
    defer mgr.deinit();
    const timers = mgr.timerInterface();

    var check: Mark = .{ .log = &log, .tag = 'u' };
    const id = timers.setUnreferencedTimeout(500, Mark.fire, &check, Mark.drop);
    try testing.expect(id != 0);

    // What an event loop asks to decide that it is idle: nothing is pending.
    try testing.expectEqual(@as(usize, 0), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(usize, 0), mgr.getPendingCount());
    // What a loop that waits anyway waits until, and where a virtual clock
    // moves (EventLoop.runOnceBlocking steps 3 and 3a): this timer.
    try testing.expectEqual(@as(?u64, 500), mgr.getNextTimerDeadline());
    try testing.expectEqual(@as(?i128, manual.ns + 500 * std.time.ns_per_ms), mgr.nextDeadlineNs());
    try testing.expectEqual(@as(c_int, 500), mgr.getBackendTimeout());
    // A loop busy only for pending work waits for no unreferenced timer
    // (EventLoop.runOnceBlocking step 3a, in a turn that worked).
    try testing.expectEqual(@as(?i128, null), mgr.nextReferencedDeadlineNs());
    try testing.expectEqual(@as(usize, 1), mgr.getUnreferencedTimerCount());
    try testing.expectEqual(@as(usize, 0), mgr.getBackgroundTimerCount());
    try testing.expectEqual(@as(?u64, 500), timers.remainingMs(id));
    try testing.expect(mgr.isConsistent());

    // A page's timer later than it: pending work, but the loop still wakes
    // at the unreferenced timer first.
    var page: Mark = .{ .log = &log, .tag = 'p' };
    try testing.expect(timers.setTimeout(30_000, Mark.fire, &page) != 0);
    try testing.expectEqual(@as(usize, 1), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(?u64, 500), mgr.getNextTimerDeadline());
    try testing.expectEqual(@as(?i128, manual.ns + 30_000 * std.time.ns_per_ms), mgr.nextReferencedDeadlineNs());

    // Not due: nothing fires. Due: it fires, and only the page's is left.
    manual.advance(499);
    try testing.expect(!mgr.poll());
    manual.advance(1);
    try testing.expect(mgr.poll());
    try testing.expectEqualSlices(u8, "u", log.fired());
    try testing.expectEqual(@as(usize, 0), mgr.getUnreferencedTimerCount());
    try testing.expectEqual(@as(usize, 1), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(?u64, 29_500), mgr.getNextTimerDeadline());
    try testing.expectEqual(@as(?u64, null), timers.remainingMs(id));
    try testing.expect(mgr.isConsistent());
    try testing.expectEqual(@as(usize, 0), log.drops);
}

test "one poll fires unreferenced, ordinary and background timers in one firing order" {
    var log: Log = .{};
    var manual: ManualClock = .{};
    var mgr = try NativeTimerManager.initWithClock(testing.allocator, manual.timerClock());
    defer mgr.deinit();
    const timers = mgr.timerInterface();

    var marks: [6]Mark = undefined;
    for (&marks, "abcdef") |*mark, tag| mark.* = .{ .log = &log, .tag = tag };
    // Deadlines 30, 10, 20, 10, 40 and 20 ms; b and d tie (arming order), as
    // do c and f.
    _ = timers.setUnreferencedTimeout(30, Mark.fire, &marks[0], Mark.drop); // a
    _ = timers.setTimeout(10, Mark.fire, &marks[1]); // b
    _ = timers.setBackgroundTimeout(20, Mark.fire, &marks[2], Mark.drop); // c
    _ = timers.setUnreferencedTimeout(10, Mark.fire, &marks[3], Mark.drop); // d
    _ = timers.setTimeout(40, Mark.fire, &marks[4]); // e
    _ = timers.setUnreferencedTimeout(20, Mark.fire, &marks[5], Mark.drop); // f
    try testing.expectEqual(@as(usize, 2), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(usize, 3), mgr.getUnreferencedTimerCount());
    try testing.expectEqual(@as(usize, 1), mgr.getBackgroundTimerCount());
    try testing.expect(mgr.isConsistent());

    manual.advance(35);
    try testing.expect(mgr.poll());
    try testing.expectEqualSlices(u8, "bdcfa", log.fired());
    try testing.expect(mgr.isConsistent());
    try testing.expectEqual(@as(usize, 1), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(usize, 0), mgr.getUnreferencedTimerCount());
    manual.advance(5);
    try testing.expect(mgr.poll());
    try testing.expectEqualSlices(u8, "bdcfae", log.fired());
    try testing.expectEqual(@as(usize, 0), mgr.getActiveTimerCount() + mgr.getUnreferencedTimerCount() + mgr.getBackgroundTimerCount());
}

test "an unreferenced timer due before a referenced one fires first when one poll finds both due: the heaps merge by deadline" {
    var log: Log = .{};
    var manual: ManualClock = .{};
    var mgr = try NativeTimerManager.initWithClock(testing.allocator, manual.timerClock());
    defer mgr.deinit();
    const timers = mgr.timerInterface();

    var page: Mark = .{ .log = &log, .tag = 'p' };
    var check: Mark = .{ .log = &log, .tag = 'u' };
    // The referenced timer armed first, due later; the unreferenced one
    // armed second, due sooner.
    _ = timers.setTimeout(450, Mark.fire, &page);
    _ = timers.setUnreferencedTimeout(400, Mark.fire, &check, Mark.drop);
    // The clock reaches 500 with both due (a virtual clock moved past both,
    // a turn that slept long): one poll fires them by deadline.
    manual.advance(500);
    try testing.expect(mgr.poll());
    try testing.expectEqualSlices(u8, "up", log.fired());
    try testing.expectEqual(@as(usize, 0), mgr.getActiveTimerCount() + mgr.getUnreferencedTimerCount());
    try testing.expect(mgr.isConsistent());
}

test "a cleared unreferenced timer never fires and hands its data back; the manager's end drops one still armed" {
    var log: Log = .{};
    var manual: ManualClock = .{};
    const mgr = try NativeTimerManager.initWithClock(testing.allocator, manual.timerClock());
    const timers = mgr.timerInterface();

    var cleared: Mark = .{ .log = &log, .tag = 'c' };
    var left: Mark = .{ .log = &log, .tag = 'l' };
    var page: Mark = .{ .log = &log, .tag = 'p' };
    const first = timers.setUnreferencedTimeout(500, Mark.fire, &cleared, Mark.drop);
    _ = timers.setUnreferencedTimeout(20_000, Mark.fire, &left, Mark.drop);
    _ = timers.setTimeout(1_000, Mark.fire, &page);
    try testing.expect(first != 0);

    // A confirmed clear: the data is the caller's again, its count goes, and
    // the loop's next wake-up is the next timer's.
    try testing.expect(timers.clearTimeout(first));
    try testing.expect(!timers.clearTimeout(first));
    try testing.expectEqual(@as(usize, 1), mgr.getUnreferencedTimerCount());
    try testing.expectEqual(@as(usize, 1), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(?u64, 1_000), mgr.getNextTimerDeadline());
    try testing.expect(mgr.isConsistent());
    manual.advance(1_000);
    try testing.expect(mgr.poll());
    try testing.expectEqualSlices(u8, "p", log.fired());
    // Only the unreferenced one is armed: the loop is idle, and still has a
    // wake-up to wait for.
    try testing.expectEqual(@as(usize, 0), mgr.getActiveTimerCount());
    try testing.expectEqual(@as(?u64, 19_000), mgr.getNextTimerDeadline());

    mgr.deinit();
    // The one still armed is dropped at the manager's end; the cleared one
    // never is.
    try testing.expectEqualSlices(u8, "l", log.droppedTags());
}

/// A TimerVTable that names no unreferenced kind.
const NoUnreferenced = struct {
    fn setTimeout(ctx: *anyopaque, ms: u64, callback: runtime.TimerCallback, user_data: ?*anyopaque) runtime.TimerId {
        _ = .{ ctx, ms, callback, user_data };
        return 7;
    }
    fn clearTimeout(ctx: *anyopaque, id: runtime.TimerId) bool {
        _ = .{ ctx, id };
        return false;
    }
};

test "an implementation with no unreferenced kind arms nothing: 0, and the caller keeps its data" {
    var context: u8 = 0;
    const vtable: runtime.TimerVTable = .{ .setTimeout = NoUnreferenced.setTimeout, .clearTimeout = NoUnreferenced.clearTimeout };
    const timers: runtime.TimerInterface = .{ .ctx = &context, .vtable = &vtable };
    var log: Log = .{};
    var mark: Mark = .{ .log = &log, .tag = 'x' };
    try testing.expectEqual(@as(runtime.TimerId, 0), timers.setUnreferencedTimeout(10, Mark.fire, &mark, Mark.drop));
    try testing.expectEqual(@as(usize, 0), log.drops);
}
