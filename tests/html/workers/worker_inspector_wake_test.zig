//! A worker's inspector channel wakes its loop wherever a DevTools post falls
//! in the loop's turn (lane cdpworker1, GH #87; html.WorkerEventLoop.turn).
//! DevTools posts a session's task to the worker's inspector channel, then a
//! wake to the worker's sink (devtools/worker_relay.zig, postToWorker).
//! Suppose a post lands after the turn's step 0 has taken the channel and
//! before step 1 takes the sink. Steps 1-2 then take the post's wake and run
//! it, so a step 5 that only looks at the sink waits with the task unrun.
//! That was a CDP command on a running worker's session never answered: Linux
//! test-verify timed out f3_worker_network_test's F3b 1 and F3b 2 at 300 s in
//! 3 of 10 alone runs, at lane tip ef64cc681. Here an inspector task makes
//! that post itself, from step 0, so every run lands in that window.
//!
//! No engine runs here: the loop turns on a thread of its own, with no agent,
//! and is joined before the test returns. tests/html is one executable:
//! nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const html = @import("html");
const WorkerLink = html.WorkerLink;
const WorkerEventLoop = html.WorkerEventLoop;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

const LoopThread = struct {
    loop: *WorkerEventLoop,

    fn main(self: *LoopThread) void {
        self.loop.run();
    }
};

/// DevTools' side, as WorkerRelay.postToWorker posts: the task into the
/// inspector channel, then the wake into the worker's sink.
const Inspector = struct {
    channel: *runtime.TaskSink,
    link: *WorkerLink,
    first_ran: std.atomic.Value(bool) = .init(false),
    second_ran: std.atomic.Value(bool) = .init(false),

    fn post(self: *Inspector, run: *const fn (?*anyopaque) void) bool {
        const posted = self.channel.post(.{ .run = run, .drop = noop, .data = self, .source = .internal });
        self.link.wake();
        return posted;
    }

    /// Runs in the turn's step 0, after the channel was taken: the post it
    /// makes is one that lands in the window.
    fn first(data: ?*anyopaque) void {
        const self: *Inspector = @ptrCast(@alignCast(data.?));
        self.first_ran.store(true, .release);
        _ = self.post(second);
    }

    fn second(data: ?*anyopaque) void {
        const self: *Inspector = @ptrCast(@alignCast(data.?));
        self.second_ran.store(true, .release);
    }

    fn noop(_: ?*anyopaque) void {}

    /// Wait, bounded, until the second task has run: the bound is only the
    /// failure's (a task never run), never a wait for work to happen.
    fn waitForSecond(self: *Inspector) !void {
        var waited: u32 = 0;
        while (!self.second_ran.load(.acquire)) : (waited += 1) {
            if (waited > 10_000) return error.TimedOut;
            sleepMs(1);
        }
    }
};

test "a DevTools task posted while the worker's turn runs its inspector tasks runs, and the loop does not sleep through it" {
    const owner_sink = try runtime.TaskSink.create(testing.allocator);
    defer owner_sink.release();
    const link = try WorkerLink.create(testing.allocator, owner_sink);
    defer link.release();
    const channel = try runtime.TaskSink.create(testing.allocator);
    defer channel.release();
    var loop = try WorkerEventLoop.init(testing.allocator, link);
    defer loop.deinit();
    loop.inspector = channel;
    var spinner: LoopThread = .{ .loop = &loop };
    const thread = try std.Thread.spawn(.{}, LoopThread.main, .{&spinner});
    defer {
        // The worker's end: its loop stops turning; the channel closes
        // after it, as WorkerRelay's ending closes it on the worker's
        // thread.
        _ = link.terminate();
        thread.join();
        loop.inspector = null;
        channel.close();
    }

    var inspector: Inspector = .{ .channel = channel, .link = link };
    try testing.expect(inspector.post(Inspector.first));
    try inspector.waitForSecond();
    try testing.expect(inspector.first_ran.load(.acquire));
}
