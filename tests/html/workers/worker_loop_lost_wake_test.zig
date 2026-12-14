//! A bare notify that lands after a worker loop's turn has looked at
//! everything it waits for, and before its wait, ends that wait (lane
//! oom422, [ruling oom422-9]; html.WorkerEventLoop.turn step 5).
//!
//! What notifies a worker's sink with no task: the Browser's network thread,
//! with news of the worker's fetches (WorkerEventLoop.wireFetches, wakeSink),
//! and the engine, with a task posted for the agent from another thread
//! (GH #469). Neither leaves anything in the sink for the wait to find: only
//! the wake word records it. A wait that reads the word itself, at the wait,
//! takes a notify that landed between the turn's look and the wait as
//! already seen, and sleeps until something else wakes it - the fetch's news
//! unread, the engine's task unrun. The window's loop reads its word before
//! its turn looks at anything (browser/event_loop.zig runOnceBlocking,
//! TaskSink.waitForWorkSince).
//!
//! The loop's test-build hold (`probe.before_wait`) lands the notify in that
//! window in every run. The event asserted is the loop's next turn coming to
//! its wait again, with only a give-up.
//!
//! No engine runs here: the loop turns on a thread of its own, with no
//! agent, no timer and no fetch - nothing else ends its wait - and is joined
//! before the test returns. tests/html is one executable: nothing here
//! assumes it runs first.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const html = @import("html");
const WorkerLink = html.WorkerLink;
const WorkerEventLoop = html.WorkerEventLoop;

/// How long the loop may take to turn again, at most: the give-up.
const give_up_ms: u32 = 10_000;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

const LoopThread = struct {
    loop: *WorkerEventLoop,

    fn main(self: *LoopThread) void {
        self.loop.run();
    }
};

/// The hold the loop calls on its thread as each turn is about to wait.
const Notifier = struct {
    sink: *runtime.TaskSink,
    /// How many times the loop came to its wait.
    reached: std.atomic.Value(u32) = .init(0),

    fn call(context: *anyopaque) void {
        const self: *Notifier = @ptrCast(@alignCast(context));
        // The first time only: a notify with no task, after the turn's look
        // and before its wait - as the network's news or the engine's wake
        // lands from another thread.
        if (self.reached.fetchAdd(1, .acq_rel) == 0) self.sink.notify();
    }
};

test "a bare notify that lands between a worker loop's look and its wait ends the wait: the loop turns again" {
    const owner_sink = try runtime.TaskSink.create(testing.allocator);
    defer owner_sink.release();
    const link = try WorkerLink.create(testing.allocator, owner_sink);
    defer link.release();
    var loop = try WorkerEventLoop.init(testing.allocator, link);
    defer loop.deinit();
    var notifier: Notifier = .{ .sink = loop.sink };
    loop.probe.before_wait = .{ .context = &notifier, .call = Notifier.call };
    var spinner: LoopThread = .{ .loop = &loop };
    const thread = try std.Thread.spawn(.{}, LoopThread.main, .{&spinner});
    defer {
        // The worker's end: its termination's post ends the loop's wait,
        // and the loop stops turning.
        _ = link.terminate();
        thread.join();
    }

    // The event: the loop comes to its wait again - the turn after the
    // notify's, which a wait that slept through the notify never begins.
    var waited: u32 = 0;
    while (notifier.reached.load(.acquire) < 2) : (waited += 1) {
        if (waited >= give_up_ms) {
            std.debug.print("the worker loop had not turned again {d} ms after a notify that landed before its wait\n", .{give_up_ms});
            return error.NotifyLost;
        }
        sleepMs(1);
    }
}
