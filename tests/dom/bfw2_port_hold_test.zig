//! A port message that joins the queue of an end whose owner is a suspended
//! worker is charged to that worker's hold budget (GitHub #633, lane bfw2,
//! [ruling bfw2-3]): a MessagePort flood posts ONE "has messages" task to
//! the worker's sink while the messages wait in the channel's queue, so the
//! queue's own growth is what End.post charges - `hold_item_bytes` plus the
//! message's bytes. The charge that passes the budget wakes the worker's
//! loop, which answers the trip.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const port_channels = @import("dom").port_channels;
const Channel = port_channels.Channel;
const PortMessage = port_channels.PortMessage;
const TaskSink = runtime.TaskSink;
const task_sink = runtime.task_sink;

const hooks: port_channels.ReceiverHooks = .{ .deliver = deliverNothing, .closed = closedNothing };
fn deliverNothing(_: *anyopaque, _: u64, _: *port_channels.Delivery) void {}
fn closedNothing(_: *anyopaque, _: u64) void {}

var receiver: u8 = 0;

/// A message of `len` serialized bytes and `buffer` transferred bytes.
fn message(len: usize, buffer: usize) !*PortMessage {
    const allocator = testing.allocator;
    const bytes = try allocator.alloc(u8, len);
    @memset(bytes, 'x');
    const buffers = try allocator.alloc([]u8, if (buffer > 0) 1 else 0);
    if (buffer > 0) {
        buffers[0] = try allocator.alloc(u8, buffer);
        @memset(buffers[0], 0);
    }
    var result: runtime.SerializedWithTransfer = .{ .serialized = bytes, .array_buffers = buffers, .platform_objects = &.{} };
    return PortMessage.create(allocator, &result, &.{});
}

/// Drop the notifications the sink holds; each releases its channel
/// reference.
fn drain(sink: *TaskSink) !void {
    var taken: std.ArrayListUnmanaged(runtime.CrossThreadTask) = .empty;
    defer taken.deinit(testing.allocator);
    try sink.takeAll(&taken, testing.allocator);
    for (taken.items) |t| t.drop(t.data);
}

const Pair = struct {
    channel: *Channel,
    sink: *TaskSink,

    /// A channel whose end 1 is bound and enabled for an owner on `sink`.
    fn make() !Pair {
        const channel = try Channel.create(testing.allocator);
        const sink = try TaskSink.create(testing.allocator);
        channel.end(1).bind(.{ .sink = sink, .receiver = &receiver, .generation = 0, .hooks = &hooks });
        channel.end(1).enable();
        return .{ .channel = channel, .sink = sink };
    }

    fn done(self: Pair) !void {
        try drain(self.sink);
        self.channel.end(0).discard();
        self.channel.end(1).discard();
        try drain(self.sink);
        self.sink.release();
    }
};

test "bfw2: a port message to a suspended worker's end is charged its item cost and its bytes" {
    const pair = try Pair.make();
    pair.sink.beginHolding();
    pair.channel.end(0).post(try message(1000, 24));
    pair.channel.end(0).post(try message(10, 0));
    // The messages' charges; the one "has messages" task's own.
    try testing.expectEqual(task_sink.hold_item_bytes * 3 + 1000 + 24 + 10, pair.sink.heldBytes());
    try pair.done();
}

test "bfw2: a port message to an end whose owner is not suspended is charged nothing" {
    const pair = try Pair.make();
    pair.channel.end(0).post(try message(1000, 0));
    try testing.expectEqual(@as(u64, 0), pair.sink.heldBytes());
    try pair.done();
}

test "bfw2: a port flood past the budget trips the meter and wakes the worker's loop" {
    const pair = try Pair.make();
    pair.sink.beginHolding();
    pair.channel.end(0).post(try message(@intCast(task_sink.hold_budget_bytes / 2), 0));
    try testing.expect(!pair.sink.takeHoldTrip());
    // The first message posted the one "has messages" task (its wake); the
    // second posts none, so only its trip can wake the loop.
    const before = pair.sink.wakeWord();
    pair.channel.end(0).post(try message(@intCast(task_sink.hold_budget_bytes / 2), 0));
    try testing.expect(pair.sink.wakeWord() != before);
    try testing.expect(pair.sink.takeHoldTrip());
    try pair.done();
}
