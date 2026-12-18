//! GH #616: a fixture opened with a give-up (f3_worker_fixture.zig
//! `Options.give_up`) has it on its host from the host's start, before the
//! fixture's own navigation; one opened without keeps real-time limits.

const std = @import("std");
const testing = std.testing;
const fixture = @import("f3_worker_fixture.zig");
const stream_mod = @import("busynav1_stream.zig");

const LeakChecked = fixture.LeakChecked;

test "a fixture opened with a give-up has it on its host, and one opened without has none (GH #616)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");

    var with = try fixture.Fixture.open(gpa.allocator(), .{ .give_up = stream_mod.host_give_up });
    defer with.close();
    const set = with.host.test_give_up orelse return error.NoGiveUp;
    try testing.expect(set.read == stream_mod.host_give_up.read);
    try testing.expectEqual(stream_mod.host_give_up.quiet_ms, set.quiet_ms);
    try testing.expectEqual(stream_mod.host_give_up.limit_ms, set.limit_ms);

    var without = try fixture.Fixture.open(gpa.allocator(), .{});
    defer without.close();
    try testing.expect(without.host.test_give_up == null);
}
