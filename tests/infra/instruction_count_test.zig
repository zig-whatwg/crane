//! tests/support/instruction_count.zig, the test helper that counts the
//! instructions a piece of code retires (lane count1; the user, 2026-12-14:
//! "tests shouldn't be checking time, they should be checking instruction
//! count"). These pin what it counts on each OS, and that it says why it
//! cannot count instead of falling back to time.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const instruction_count = @import("instruction_count");

/// Work the optimizer cannot remove: `n` rounds of a data-dependent update,
/// a handful of instructions each.
fn spin(n: u64) u64 {
    var x: u64 = 0x9e3779b97f4a7c15;
    var i: u64 = 0;
    while (i < n) : (i += 1) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        std.mem.doNotOptimizeAway(x);
    }
    return x;
}

test "a spin of N rounds counts at least N instructions, and twice the rounds about twice the count" {
    const n: u64 = 2_000_000;
    const one = try instruction_count.of(spin, .{n});
    const two = try instruction_count.of(spin, .{2 * n});
    // At least one instruction a round; a reading costs a few thousand.
    try testing.expect(one >= n);
    try testing.expect(two >= 2 * n);
    // The work doubles and the count with it: within 10% each way, kernel
    // work included (macOS counts it).
    try testing.expect(two * 10 >= one * 18);
    try testing.expect(two * 10 <= one * 22);
}

test "a call too small to count alone is counted many at once and divided" {
    // 1,000 rounds of the spin: at least 1,000 instructions a call, and far
    // under the 2,000 rounds' count.
    const one = try instruction_count.perCall(200, 3, spin, .{1_000});
    try testing.expect(one >= 1_000);
    const two = try instruction_count.perCall(200, 3, spin, .{2_000});
    try testing.expect(two * 10 >= one * 18);
    try testing.expect(two * 10 <= one * 22);
}

test "a counter counts from its start: what ran before it is not in it" {
    _ = spin(4_000_000);
    var counter = try instruction_count.Counter.start();
    defer counter.deinit();
    const at_start = counter.read();
    // Only the reading's own instructions: far below the spin before it.
    try testing.expect(at_start < 1_000_000);
    _ = spin(1_000_000);
    try testing.expect(counter.read() - at_start >= 1_000_000);
}

/// A thread that waits for `go`, spins `rounds` rounds, sets `done`: the
/// test thread meanwhile blocks on `done`, retiring next to nothing.
const Spinner = struct {
    rounds: u64,
    go: std.Io.Event = .unset,
    done: std.Io.Event = .unset,

    fn run(self: *Spinner) void {
        self.go.waitUncancelable(testing.io);
        _ = spin(self.rounds);
        self.done.set(testing.io);
    }

    /// Lets the thread spin and waits for it to end its rounds.
    fn spinNow(self: *Spinner) void {
        self.go.set(testing.io);
        self.done.waitUncancelable(testing.io);
    }
};

/// Rounds of a spin no reading of the counter comes near: at least three
/// instructions a round, so 60 M or more.
const big = 20_000_000;

test "Linux counts this thread and the threads it starts after the counter; one already running is not in it" {
    if (builtin.os.tag != .linux) return error.SkipZigTest;
    var before: Spinner = .{ .rounds = big };
    const before_thread = try std.Thread.spawn(.{}, Spinner.run, .{&before});
    // A skip below still lets the thread run out before the join.
    defer before_thread.join();
    defer before.go.set(testing.io);

    var counter = try instruction_count.Counter.start();
    defer counter.deinit();
    // The thread started before the counter spins; this one blocks.
    before.spinNow();
    const without = counter.read();
    try testing.expect(without < big);

    // A thread started now is counted, its rounds and all.
    var after: Spinner = .{ .rounds = big };
    const after_thread = try std.Thread.spawn(.{}, Spinner.run, .{&after});
    after.spinNow();
    after_thread.join();
    try testing.expect(counter.read() - without >= big);
}

test "macOS counts the whole process: a thread already running is in it" {
    if (builtin.os.tag != .macos) return error.SkipZigTest;
    var before: Spinner = .{ .rounds = big };
    const before_thread = try std.Thread.spawn(.{}, Spinner.run, .{&before});
    // A skip below still lets the thread run out before the join.
    defer before_thread.join();
    defer before.go.set(testing.io);

    var counter = try instruction_count.Counter.start();
    defer counter.deinit();
    before.spinNow();
    try testing.expect(counter.read() >= big);
}

test "a host that cannot count says why, and the test skips: never a time instead" {
    // Each reason names what refused the count.
    try testing.expect(std.mem.indexOf(u8, instruction_count.reason(.not_permitted), "perf_event_paranoid") != null);
    try testing.expect(std.mem.indexOf(u8, instruction_count.reason(.no_counter), "virtual machine") != null);
    try testing.expect(std.mem.indexOf(u8, instruction_count.reason(.many_browsers), "busy Browser") != null);
    try testing.expect(std.mem.indexOf(u8, instruction_count.reason(.unsupported_os), "no instruction counter") != null);
    // And skipping is the test's answer for each.
    try testing.expectEqual(error.SkipZigTest, instruction_count.skip(.no_counter));
}

test "a budget is the plain Debug build's, scaled for ThreadSanitizer's instrumentation" {
    try testing.expectEqual(@as(u64, 1000) * (if (builtin.sanitize_thread) instruction_count.tsan_factor else 1), instruction_count.budget(1000));
    try testing.expect(instruction_count.tsan_factor >= 2);
}
