//! tests/support/give_up.zig: the wall clock's two jobs in a test - a
//! give-up limit of 30 s or more, and a lower bound (lane count1,
//! [ruling count1-1]).

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");

fn secondsAgo(s: i96) std.Io.Timestamp {
    const now = std.Io.Timestamp.now(testing.io, .awake);
    return .{ .nanoseconds = now.nanoseconds - s * std.time.ns_per_s };
}

test "a give-up limit is never under the floor, and the default is past it" {
    try testing.expect(give_up.floor_ms >= 30_000);
    try testing.expect(give_up.default_ms >= give_up.floor_ms);
    const d = give_up.Deadline.default();
    try testing.expectEqual(give_up.default_ms, d.limit_ms);
    try testing.expectEqual(@as(u64, 45_000), give_up.Deadline.start(45_000).limit_ms);
}

test "a wait within its limit goes on; one past it gave up, and says what never came" {
    const fresh = give_up.Deadline.default();
    try testing.expect(!fresh.expired());
    try fresh.check("the page's load");
    const past: give_up.Deadline = .{ .started = secondsAgo(61), .limit_ms = give_up.default_ms };
    try testing.expect(past.expired());
    try testing.expectError(error.GaveUp, past.check("the page's load"));
}

test "a lower bound holds once the time has passed, and fails before" {
    const long_ago: give_up.Elapsed = .{ .started = secondsAgo(2) };
    try testing.expect(long_ago.atLeast(1_000));
    try long_ago.expectAtLeast(1_000, "a one-second timer");
    const just_now = give_up.Elapsed.start();
    try testing.expect(!just_now.atLeast(60_000));
    try testing.expectError(error.TestUnexpectedResult, just_now.expectAtLeast(60_000, "a one-minute timer"));
}
