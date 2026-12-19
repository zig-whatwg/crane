//! A suspended worker's loop, as GitHub #632 and #633 need it (lane bfw2,
//! [rulings bfw2-2, -3]):
//!
//! - it parks as soon as it is suspended, even while it waits for work
//!   (WorkerLink.suspendExecution wakes it), and reports so on its own
//!   thread (`SuspensionHooks.changed`) - and that it was resumed - which is
//!   how a shared worker's service worker client learns it is kept;
//! - its timers' clock stops at the suspension, so a timer fires no earlier
//!   than its delay of running time after the restore (an idle suspended
//!   worker used to keep its clock running until its next wake);
//! - what is posted to it while it is suspended is metered
//!   (runtime.task_sink `hold_budget_bytes`); past the budget its loop asks
//!   its host, once, to evict its pages (`SuspensionHooks.hold_limit`).
//!
//! No engine runs here; each test spins a WorkerEventLoop with no agent on a
//! thread of its own and joins it before it returns. tests/html is one
//! executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const html = @import("html");
const WorkerLink = html.WorkerLink;
const WorkerEventLoop = html.WorkerEventLoop;
const task_sink = runtime.task_sink;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

const LoopThread = struct {
    loop: *WorkerEventLoop,

    fn main(self: *LoopThread) void {
        self.loop.run();
    }
};

/// A loop on a thread of its own, ended by `stop`.
const Running = struct {
    owner_sink: *runtime.TaskSink,
    link: *WorkerLink,
    loop: WorkerEventLoop,
    spinner: LoopThread = undefined,
    thread: std.Thread = undefined,

    fn make(self: *Running) !void {
        self.owner_sink = try runtime.TaskSink.create(testing.allocator);
        errdefer self.owner_sink.release();
        self.link = try WorkerLink.create(testing.allocator, self.owner_sink);
        errdefer self.link.release();
        self.loop = try WorkerEventLoop.init(testing.allocator, self.link);
    }

    fn spin(self: *Running) !void {
        self.spinner = .{ .loop = &self.loop };
        self.thread = try std.Thread.spawn(.{}, LoopThread.main, .{&self.spinner});
    }

    fn stop(self: *Running) void {
        _ = self.link.terminate();
        self.thread.join();
        self.loop.deinit();
        self.link.release();
        self.owner_sink.release();
    }
};

/// What the hooks heard, on the loop's thread; read by the test's.
const Heard = struct {
    parked: std.atomic.Value(u32) = .init(0),
    resumed: std.atomic.Value(u32) = .init(0),
    limits: std.atomic.Value(u32) = .init(0),

    fn hooks(self: *Heard) WorkerEventLoop.SuspensionHooks {
        return .{ .context = self, .changed = changed, .hold_limit = holdLimit };
    }

    fn changed(context: *anyopaque, suspended: bool) void {
        const self: *Heard = @ptrCast(@alignCast(context));
        _ = (if (suspended) &self.parked else &self.resumed).fetchAdd(1, .acq_rel);
    }

    fn holdLimit(context: *anyopaque) void {
        const self: *Heard = @ptrCast(@alignCast(context));
        _ = self.limits.fetchAdd(1, .acq_rel);
    }

    fn waitFor(counter: *std.atomic.Value(u32), n: u32) !void {
        var waited: u64 = 0;
        while (counter.load(.acquire) < n) : (waited += 1) {
            if (waited > 5000) return error.TimedOut;
            sleepMs(1);
        }
    }
};

/// A timer armed on the loop's own thread, by a task.
const ArmTimer = struct {
    loop: *WorkerEventLoop,
    delay_ms: u32,
    fired: std.atomic.Value(bool) = .init(false),
    armed: std.atomic.Value(bool) = .init(false),

    fn run(data: ?*anyopaque) void {
        const self: *ArmTimer = @ptrCast(@alignCast(data.?));
        _ = self.loop.timers.setTimeout(self.delay_ms, fire, self);
        self.armed.store(true, .release);
    }

    fn fire(data: ?*anyopaque) void {
        const self: *ArmTimer = @ptrCast(@alignCast(data.?));
        self.fired.store(true, .release);
    }

    fn noop(_: ?*anyopaque) void {}
};

fn noop(_: ?*anyopaque) void {}

test "bfw2: an idle worker suspended before its timer is due fires it no earlier than its delay of running time after the restore" {
    var running: Running = undefined;
    try running.make();
    try running.spin();
    defer running.stop();

    // A delay no scheduling stall of the loop's thread reaches: the test
    // asserts what runs no earlier than it, never what runs within it.
    var arm: ArmTimer = .{ .loop = &running.loop, .delay_ms = 1000 };
    try testing.expect(running.link.worker_sink.post(.{ .run = ArmTimer.run, .drop = ArmTimer.noop, .data = &arm, .source = .internal }));
    var waited: u64 = 0;
    while (!arm.armed.load(.acquire)) : (waited += 1) {
        if (waited > 5000) return error.TimedOut;
        sleepMs(1);
    }
    // Suspended at once, with no post: the loop waits for its timer. For
    // longer than the timer's delay - it must not fire.
    _ = running.link.suspendExecution();
    sleepMs(1500);
    try testing.expect(!arm.fired.load(.acquire));
    // Resumed: about a second of running time is still owed.
    _ = running.link.resumeFromSuspension();
    sleepMs(500);
    try testing.expect(!arm.fired.load(.acquire));
    waited = 0;
    while (!arm.fired.load(.acquire)) : (waited += 1) {
        if (waited > 5000) return error.TimedOut;
        sleepMs(1);
    }
}

test "bfw2: a worker waiting for work parks as soon as it is suspended, and reports its park and its resumption on its own thread" {
    var heard: Heard = .{};
    var running: Running = undefined;
    try running.make();
    running.loop.suspension = heard.hooks();
    try running.spin();
    defer running.stop();

    // Let the loop reach its wait.
    sleepMs(20);
    _ = running.link.suspendExecution();
    try Heard.waitFor(&heard.parked, 1);
    try testing.expectEqual(@as(u32, 0), heard.resumed.load(.acquire));
    _ = running.link.resumeFromSuspension();
    try Heard.waitFor(&heard.resumed, 1);
    try testing.expectEqual(@as(u32, 1), heard.parked.load(.acquire));
}

test "bfw2: what is posted to a suspended worker past its budget asks its host, once, to evict its pages; nothing below it does" {
    var heard: Heard = .{};
    var running: Running = undefined;
    try running.make();
    running.loop.suspension = heard.hooks();
    try running.spin();
    defer running.stop();

    _ = running.link.suspendExecution();
    try Heard.waitFor(&heard.parked, 1);
    const sink = running.link.worker_sink;
    const half = task_sink.hold_budget_bytes / 2;
    try testing.expect(sink.post(.{ .run = noop, .drop = noop, .data = null, .source = .dom_manipulation, .size = half }));
    sleepMs(50);
    try testing.expectEqual(@as(u32, 0), heard.limits.load(.acquire));
    try testing.expect(sink.post(.{ .run = noop, .drop = noop, .data = null, .source = .dom_manipulation, .size = half }));
    try Heard.waitFor(&heard.limits, 1);
    // More, past it: the trip was answered already.
    try testing.expect(sink.post(.{ .run = noop, .drop = noop, .data = null, .source = .dom_manipulation, .size = half }));
    sleepMs(50);
    try testing.expectEqual(@as(u32, 1), heard.limits.load(.acquire));
    // Resumed, the meter starts again from nothing.
    _ = running.link.resumeFromSuspension();
    try Heard.waitFor(&heard.resumed, 1);
    try testing.expectEqual(@as(u64, 0), sink.heldBytes());
}

/// The trip a port message makes (port_channels End.post: a charge past the
/// budget and a bare notify, no task), landed once - at the moment the
/// parked loop has looked at its trip and is about to wait.
const LateTrip = struct {
    sink: *runtime.TaskSink,
    landed: std.atomic.Value(bool) = .init(false),

    fn hold(self: *LateTrip) runtime.task_sink.Hold {
        return .{ .context = self, .call = land };
    }

    fn land(context: *anyopaque) void {
        const self: *LateTrip = @ptrCast(@alignCast(context));
        if (self.landed.swap(true, .acq_rel)) return;
        if (self.sink.chargeHeld(task_sink.hold_budget_bytes + 1)) self.sink.notify();
    }
};

test "bfw2: a trip that lands as the parked loop is about to wait - a port message's bare notify - is answered, not slept through" {
    var heard: Heard = .{};
    var running: Running = undefined;
    try running.make();
    running.loop.suspension = heard.hooks();
    var late: LateTrip = .{ .sink = running.link.worker_sink };
    running.loop.probe.before_park_wait = late.hold();
    try running.spin();
    defer running.stop();

    _ = running.link.suspendExecution();
    try Heard.waitFor(&heard.parked, 1);
    try Heard.waitFor(&heard.limits, 1);
    try testing.expect(late.landed.load(.acquire));
}
