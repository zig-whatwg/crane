//! GH #430: a post touches its sink after the handoff only through a
//! reference of its own.
//!
//! A task posted to a loop's sink may carry the poster's only reference to
//! the sink - an image decode's answer does (dom.image_decodes.Job: the job
//! holds the asker's loop's sink and lets it go when its answer runs or is
//! dropped). Once `post` has put the task in the inbox and let go of the
//! lock, the loop may take the task, run it, end, and let go of its own
//! reference - all before the posting thread reaches the post's wake. A post
//! that then writes the sink's wake word writes freed memory: the flake was
//! `panic: write after free` at offset 100 of a freed TaskSink, its `wake`,
//! on Linux in a full test run (tests/html/imgdecode1_decode_order_test.zig).
//!
//! Each test holds the posting thread at that moment (`Probe.after_handoff`)
//! and makes the loop's side happen there, in the order that freed the sink:
//! on std.testing.allocator a write into the freed sink is a "write after
//! free" panic when the test's allocator is checked.

const std = @import("std");
const runtime = @import("runtime");
const TaskSink = runtime.TaskSink;
const CrossThreadTask = runtime.CrossThreadTask;
const testing = std.testing;

/// A posted task that carries its poster's only reference to the sink, as
/// an image decode's answer does: running it or dropping it gives that
/// reference back.
const Carrier = struct {
    sink: *TaskSink,
    ran: u32 = 0,
    dropped: u32 = 0,

    fn run(data: ?*anyopaque) void {
        const self: *Carrier = @ptrCast(@alignCast(data.?));
        self.ran += 1;
        self.sink.release();
    }

    fn drop(data: ?*anyopaque) void {
        const self: *Carrier = @ptrCast(@alignCast(data.?));
        self.dropped += 1;
        self.sink.release();
    }

    fn task(self: *Carrier) CrossThreadTask {
        return .{ .run = run, .drop = drop, .data = self, .source = .internal };
    }
};

/// The loop's side, at the moment the poster is held: what the loop does
/// with the task, then its end - its reference let go, as EventLoop.deinit
/// lets go of its sink.
const LoopSide = struct {
    sink: *TaskSink,
    how: How,

    const How = enum {
        /// A turn takes the plain posts and runs them.
        runs_posted,
        /// The between-task check takes the urgent posts and runs them.
        runs_urgent,
        /// The loop ends with the task still in the sink: `close` drops it.
        ends_first,
    };

    fn call(context: *anyopaque) void {
        const self: *LoopSide = @ptrCast(@alignCast(context));
        var taken: std.ArrayListUnmanaged(CrossThreadTask) = .empty;
        defer taken.deinit(testing.allocator);
        switch (self.how) {
            .runs_posted => self.sink.takeAll(&taken, testing.allocator) catch @panic("out of memory"),
            .runs_urgent => self.sink.takeUrgent(&taken, testing.allocator) catch @panic("out of memory"),
            .ends_first => self.sink.close(),
        }
        for (taken.items) |task| task.run(task.data);
        // The loop's end: its reference, the last one unless the post
        // holds one of its own.
        self.sink.release();
    }
};

/// Post `carrier`'s task (plain or urgent) to a new sink whose only other
/// reference is the loop's, with the loop's side `how` run while the poster
/// is held between its handoff and its wake.
fn postHeld(carrier: *Carrier, how: LoopSide.How) !bool {
    // The loop's reference.
    const sink = try TaskSink.create(testing.allocator);
    // The poster's, carried by its task.
    carrier.sink = sink.retain();
    var loop: LoopSide = .{ .sink = sink, .how = how };
    sink.probe.after_handoff = .{ .context = &loop, .call = LoopSide.call };
    return switch (how) {
        .runs_posted, .ends_first => sink.post(carrier.task()),
        .runs_urgent => sink.postUrgent(carrier.task()),
    };
}

test "uaf430: a post whose task carries the poster's only reference writes nothing to the sink once the loop has run the task and ended (GH #430)" {
    var carrier: Carrier = .{ .sink = undefined };
    try testing.expect(try postHeld(&carrier, .runs_posted));
    try testing.expectEqual(@as(u32, 1), carrier.ran);
    try testing.expectEqual(@as(u32, 0), carrier.dropped);
}

test "uaf430: an urgent post whose task carries the poster's only reference writes nothing to the sink once the loop has run the task and ended (GH #430)" {
    var carrier: Carrier = .{ .sink = undefined };
    try testing.expect(try postHeld(&carrier, .runs_urgent));
    try testing.expectEqual(@as(u32, 1), carrier.ran);
    try testing.expectEqual(@as(u32, 0), carrier.dropped);
}

test "uaf430: a post whose task the loop's end drops writes nothing to the sink once the loop has ended (GH #430)" {
    var carrier: Carrier = .{ .sink = undefined };
    // Accepted: the task was in the inbox when the loop ended, which dropped it.
    try testing.expect(try postHeld(&carrier, .ends_first));
    try testing.expectEqual(@as(u32, 0), carrier.ran);
    try testing.expectEqual(@as(u32, 1), carrier.dropped);
}

/// A task whose drop posts to the sink that is dropping it - a task whose
/// payload, dropped, sends word to an endpoint of the same loop - and the
/// task that post carries.
const SelfPoster = struct {
    sink: *TaskSink,
    late: Late = .{},
    dropped: u32 = 0,

    const Late = struct {
        ran: u32 = 0,
        dropped: u32 = 0,

        fn run(data: ?*anyopaque) void {
            const self: *Late = @ptrCast(@alignCast(data.?));
            self.ran += 1;
        }

        fn drop(data: ?*anyopaque) void {
            const self: *Late = @ptrCast(@alignCast(data.?));
            self.dropped += 1;
        }
    };

    fn run(_: ?*anyopaque) void {
        @panic("a task of a sink whose last reference went never runs");
    }

    fn drop(data: ?*anyopaque) void {
        const self: *SelfPoster = @ptrCast(@alignCast(data.?));
        self.dropped += 1;
        // The sink is closed: the post drops its own task and is refused.
        if (self.sink.post(.{ .run = Late.run, .drop = Late.drop, .data = &self.late, .source = .internal })) @panic("a closed sink took a post");
    }
};

test "uaf430: a post made by a task's drop while the sink's last reference goes is refused, and the sink is freed once (GH #430)" {
    const sink = try TaskSink.create(testing.allocator);
    var poster: SelfPoster = .{ .sink = sink };
    try testing.expect(sink.post(.{ .run = SelfPoster.run, .drop = SelfPoster.drop, .data = &poster, .source = .internal }));
    // The last reference: close drops the queued task, whose drop posts to
    // the sink it is being dropped by; the sink is freed after it, once.
    sink.release();
    try testing.expectEqual(@as(u32, 1), poster.dropped);
    try testing.expectEqual(@as(u32, 0), poster.late.ran);
    try testing.expectEqual(@as(u32, 1), poster.late.dropped);
}
