//! A suspended worker's sink holds what is posted to it, and meters it
//! (GitHub #633, lane bfw2, [ruling bfw2-3]): while holding, each post is
//! charged `hold_item_bytes` plus its payload (`CrossThreadTask.size`);
//! the charge that takes the total past `hold_budget_bytes` trips the meter
//! once, and the loop answers the trip (`takeHoldTrip`) once. A sink that
//! is not holding charges nothing; ending the hold resets it.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const task_sink = runtime.task_sink;
const TaskSink = runtime.TaskSink;

fn noop(_: ?*anyopaque) void {}

fn task(size: usize) runtime.CrossThreadTask {
    return .{ .run = noop, .drop = noop, .data = null, .source = .dom_manipulation, .size = size };
}

/// Drop what the sink holds: the tasks carry nothing.
fn drain(sink: *TaskSink) !void {
    var taken: std.ArrayListUnmanaged(runtime.CrossThreadTask) = .empty;
    defer taken.deinit(testing.allocator);
    try sink.takeAll(&taken, testing.allocator);
}

test "bfw2: a holding sink charges each post its item cost and payload" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    sink.beginHolding();
    try testing.expect(sink.post(task(0)));
    try testing.expect(sink.post(task(1000)));
    try testing.expectEqual(task_sink.hold_item_bytes * 2 + 1000, sink.heldBytes());
    try testing.expect(!sink.takeHoldTrip());
    try drain(sink);
}

test "bfw2: a sink that is not holding charges nothing" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    try testing.expect(sink.post(task(5000)));
    try testing.expectEqual(@as(u64, 0), sink.heldBytes());
    try testing.expect(!sink.chargeHeld(task_sink.hold_budget_bytes * 2));
    try testing.expect(!sink.takeHoldTrip());
    try drain(sink);
}

test "bfw2: the charge past the budget trips the meter once, and the trip is answered once" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    sink.beginHolding();
    // Exactly at the budget: not past it.
    try testing.expect(!sink.chargeHeld(task_sink.hold_budget_bytes));
    try testing.expect(!sink.takeHoldTrip());
    // One byte past it: tripped, by this charge only.
    try testing.expect(sink.chargeHeld(1));
    try testing.expect(!sink.chargeHeld(1));
    try testing.expect(sink.takeHoldTrip());
    try testing.expect(!sink.takeHoldTrip());
    // Still charged after the trip, never tripped again in this hold.
    try testing.expect(sink.post(task(10)));
    try testing.expect(!sink.takeHoldTrip());
    try drain(sink);
}

test "bfw2: a flood of empty posts trips the meter by their item cost alone" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    sink.beginHolding();
    const items = task_sink.hold_budget_bytes / task_sink.hold_item_bytes;
    var i: u64 = 0;
    while (i < items) : (i += 1) try testing.expect(sink.post(task(0)));
    try testing.expect(!sink.takeHoldTrip());
    try testing.expect(sink.post(task(0)));
    try testing.expect(sink.takeHoldTrip());
    try drain(sink);
}

test "bfw2: ending the hold resets the meter; a new hold starts from nothing" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    sink.beginHolding();
    try testing.expect(sink.chargeHeld(task_sink.hold_budget_bytes + 1));
    sink.endHolding();
    try testing.expectEqual(@as(u64, 0), sink.heldBytes());
    try testing.expect(!sink.takeHoldTrip());
    try testing.expect(!sink.chargeHeld(task_sink.hold_budget_bytes * 2));
    sink.beginHolding();
    try testing.expect(sink.post(task(100)));
    try testing.expectEqual(task_sink.hold_item_bytes + 100, sink.heldBytes());
    try testing.expect(!sink.takeHoldTrip());
    try drain(sink);
}

test "bfw2: a post a closed sink refuses is not charged" {
    const sink = try TaskSink.create(testing.allocator);
    defer sink.release();
    sink.beginHolding();
    sink.close();
    try testing.expect(!sink.post(task(100)));
    try testing.expectEqual(@as(u64, 0), sink.heldBytes());
}
