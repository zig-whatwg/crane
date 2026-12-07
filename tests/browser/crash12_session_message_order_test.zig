//! A session message keeps its place among the Browser's other commands
//! once a pause has run an earlier one (GH #199, lane crash12).
//!
//! BrowserHost.postSessionMessage queues a page session's message on the
//! Browser's pause (runtime.BrowserPause) and posts a turn for it to the
//! loop: "an ordinary FIFO command, as `post`, while the Browser's thread
//! runs its loop". A pause - the CPU throttle's debt, a debugger pause - runs
//! the queued messages itself, ahead of every ordinary task, as Chrome's
//! inspector tasks interrupt a throttled or paused main thread. The turn of
//! a message a pause ran is still queued. It ran "the oldest queued message"
//! when it came, which was a message posted LATER, so that message ran
//! ahead of the ordinary commands posted before it, with no pause running.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;

fn nowMs() i64 {
    return platform.monotonicMillis();
}

fn waitFor(flag: *const std.atomic.Value(bool)) !void {
    const deadline = nowMs() + 20_000;
    while (!flag.load(.acquire)) {
        if (nowMs() >= deadline) return error.NeverSet;
        platform.sleepThread(std.time.ns_per_ms);
    }
}

/// Holds the Browser's thread until the test opens it (20 s at most).
const Gate = struct {
    entered: std.atomic.Value(bool) = .init(false),
    open: std.atomic.Value(bool) = .init(false),

    fn run(context: ?*anyopaque, _: *Browser) void {
        const self: *Gate = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
        const deadline = nowMs() + 20_000;
        while (!self.open.load(.acquire) and nowMs() < deadline) platform.sleepThread(std.time.ns_per_ms);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *Gate = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
    }
};

/// The order the Browser's thread ran the recorded commands in.
const Order = struct {
    tags: [8]u8 = undefined,
    len: usize = 0,

    const Entry = struct {
        order: *Order,
        tag: u8,
        ran: std.atomic.Value(bool) = .init(false),

        fn run(context: ?*anyopaque, _: *Browser) void {
            const self: *Entry = @ptrCast(@alignCast(context.?));
            if (self.order.len < self.order.tags.len) self.order.tags[self.order.len] = self.tag;
            self.order.len += 1;
            self.ran.store(true, .release);
        }

        fn drop(_: ?*anyopaque) void {}
    };
};

const SetRate = struct {
    fn run(_: ?*anyopaque, b: *Browser) void {
        if (b.event_loop) |loop| loop.setCpuThrottlingRate(1000.0);
    }
    fn drop(_: ?*anyopaque) void {}
};

/// 30 ms of work: at 1000x the loop then owes ~30 s, paid as a pause (capped
/// at 10 s), which the test ends.
const Busy = struct {
    done: std.atomic.Value(bool) = .init(false),
    fn run(context: ?*anyopaque, _: *Browser) void {
        const self: *Busy = @ptrCast(@alignCast(context.?));
        const until = nowMs() + 30;
        while (nowMs() < until) {}
        self.done.store(true, .release);
    }
    fn drop(context: ?*anyopaque) void {
        const self: *Busy = @ptrCast(@alignCast(context.?));
        self.done.store(true, .release);
    }
};

fn noop(_: ?*anyopaque, _: *Browser) void {}

test "a session message a pause ran leaves no turn behind that runs a later message ahead of the commands posted before it" {
    const host = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "" });
    defer host.stop();

    // The throttle, Busy and a gate go in one turn (posted while a first
    // gate holds the thread, which owes nothing itself): Busy's debt is paid
    // as a pause, then the gate holds the thread.
    var first: Gate = .{};
    var after_pause: Gate = .{};
    defer {
        first.open.store(true, .release);
        after_pause.open.store(true, .release);
    }
    try testing.expect(host.post(&first, Gate.run, Gate.drop));
    try waitFor(&first.entered);
    try testing.expect(host.post(null, SetRate.run, SetRate.drop));
    var busy: Busy = .{};
    try testing.expect(host.post(&busy, Busy.run, Busy.drop));
    try testing.expect(host.post(&after_pause, Gate.run, Gate.drop));
    first.open.store(true, .release);
    try waitFor(&busy.done);

    // A session message the pause runs; its turn stays queued.
    var order: Order = .{};
    var in_pause: Order.Entry = .{ .order = &order, .tag = 'p' };
    try testing.expect(host.postSessionMessage(&in_pause, Order.Entry.run, Order.Entry.drop));
    try waitFor(&in_pause.ran);

    // The debt ends (as the host's stop ends it); the gate holds the thread.
    host.pause.?.interruptThrottle();
    try waitFor(&after_pause.entered);

    // An ordinary command, then a session message: no pause runs now, so
    // they run in the order they were posted.
    var command: Order.Entry = .{ .order = &order, .tag = 'C' };
    var message: Order.Entry = .{ .order = &order, .tag = 'M' };
    try testing.expect(host.post(&command, Order.Entry.run, Order.Entry.drop));
    try testing.expect(host.postSessionMessage(&message, Order.Entry.run, Order.Entry.drop));
    after_pause.open.store(true, .release);
    try host.call(null, noop);
    try testing.expectEqualStrings("pCM", order.tags[0..order.len]);
}
