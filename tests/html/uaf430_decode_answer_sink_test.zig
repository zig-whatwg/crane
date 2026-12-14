//! GH #430, the writer the flake had: a Browser's image decode thread
//! answers a decode by posting a task to the asker's loop's sink
//! (dom.image_decodes ImageDecodes.run), and the task - the job - carries
//! the thread's only reference to that sink. Once the post has handed the
//! task over, the loop may run it, the asker may let go of its job (the
//! job's reference to the sink goes with it) and the loop may end, freeing
//! the sink, while the decode thread has not yet reached the post's wake.
//! In tests/html/imgdecode1_decode_order_test.zig "decode() called before
//! the load resolves after the load event" that order ended in `panic:
//! write after free` at offset 100 of the freed TaskSink - its `wake` word,
//! which the post's wake writes - when the Browser ended (seed
//! 0x6372031c98e29ffe, batch 2228, Linux, in a full test run).
//!
//! The test holds the decode thread at that moment (TaskSink
//! `Probe.after_handoff`) and runs the asker's side in that order there: on
//! std.testing.allocator a write into the freed sink is a "write after
//! free" panic when the test's allocator is checked.

const std = @import("std");
const dom = @import("dom");
const platform = @import("platform");
const runtime = @import("runtime");

const image_decodes = dom.image_decodes;
const Job = image_decodes.Job;
const Encoded = @typeInfo(@FieldType(Job, "encoded")).pointer.child;
const TaskSink = runtime.TaskSink;
const Signal = runtime.task_sink.Signal;
const testing = std.testing;

/// The decode thread, held where its answer's post has handed the task over
/// and not yet woken the loop.
const DecodeThreadHold = struct {
    handed_over: Signal = .{},
    go_on: Signal = .{},

    fn call(context: *anyopaque) void {
        const self: *DecodeThreadHold = @ptrCast(@alignCast(context));
        self.handed_over.set();
        self.go_on.wait();
    }
};

/// The asker: what its answer saw, on its loop's thread.
const Asker = struct {
    answered: u32 = 0,
    decoded: bool = false,

    fn answer(job: *Job) void {
        const self: *Asker = @ptrCast(@alignCast(job.owner));
        self.answered += 1;
        const result = job.takeResult() orelse return;
        const image = result catch return;
        self.decoded = true;
        job.allocator.free(image.pixels.slice());
    }
};

test "uaf430: the decode thread's answer writes nothing to the asker's loop's sink once the loop has run it, the asker let go of the job and the loop ended (GH #430)" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    const smiley = try std.Io.Dir.cwd().readFileAlloc(testing.io, "tests/wpt/images/smiley.png", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(smiley);
    const encoded = try Encoded.create(testing.allocator, smiley, "image/png");
    defer encoded.release();

    // The Browser's decode threads; its end joins them.
    var decodes = image_decodes.ImageDecodes.init(testing.allocator);
    defer decodes.deinit();
    // The asker's loop's sink: this is the loop's reference.
    const sink = try TaskSink.create(testing.allocator);
    var hold: DecodeThreadHold = .{};
    // Never leave the decode thread held at the join, whatever fails.
    defer hold.go_on.set();
    sink.probe.after_handoff = .{ .context = &hold, .call = DecodeThreadHold.call };

    // The job holds the sink and the encoded image; the asker keeps its own
    // reference to the job (to cancel it), as HTMLImageElement's decode does.
    var asker: Asker = .{};
    const job = try Job.create(testing.allocator, .{
        .encoded = encoded,
        .sink = sink,
        .global = .none,
        .owner = &asker,
        .owner_generation = 0,
        .request_generation = 0,
        .answer = Asker.answer,
    });
    try testing.expect(decodes.post(job));
    hold.handed_over.wait();

    // The asker's loop, while the decode thread is held: a turn takes the
    // answer and runs it (the decode thread's reference to the job goes)...
    var taken: std.ArrayListUnmanaged(runtime.CrossThreadTask) = .empty;
    defer taken.deinit(testing.allocator);
    try sink.takeAll(&taken, testing.allocator);
    try testing.expectEqual(@as(usize, 1), taken.items.len);
    for (taken.items) |task| task.run(task.data);
    try testing.expectEqual(@as(u32, 1), asker.answered);
    try testing.expect(asker.decoded);
    // ...the asker lets go of its job, and the job's reference to the sink
    // goes with it...
    job.release();
    // ...and the loop ends, as EventLoop.deinit lets go of its sink.
    sink.release();
    // The decode thread goes on from its handoff; the join is the deferred
    // end of `decodes`.
    hold.go_on.set();
}
