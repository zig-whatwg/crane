//! Browser.runEventLoopBlocking runs at least one turn of its loop however
//! late its thread gets to that turn: a call with no time left - (0), or a
//! budget its thread lost before the turn - is "a single non-blocking
//! check", as its doc says, never no turn at all (GH #444, lane flk444,
//! [ruling flk444-1]).
//!
//! It checked its deadline before its first turn. A thread descheduled for
//! the call's whole budget between its first clock read and that check ran
//! no turn, so the task its caller meant to end did not end: oom418's
//! reservations test found its 'kept' write's storage reservation still
//! held, once in about 20,000 loaded runs; and (0) ran nothing every time.
//! The adversary below holds the thread at that step (Browser.run_probe, a
//! test build's hold) instead of waiting for a loaded host to.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;

/// Run `body` on a thread of its own: a test that makes a Browser on its own
/// thread, with no BrowserHost, starts it there (tests/AGENTS.md: a test
/// that needs a fresh per-thread state).
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn open() !*Browser {
    return Browser.init(testing.allocator, .{ .snapshot_path = "" });
}

fn zeroIsOneTurn() !void {
    const b = try open();
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const turns = loop.turns;
    _ = try b.runEventLoopBlocking(0);
    try testing.expectEqual(turns + 1, loop.turns);
}

test "runEventLoopBlocking(0) runs exactly one turn: a single non-blocking check" {
    try onFreshThread(zeroIsOneTurn);
}

/// The adversary: it holds the Browser's thread at the wait's named step -
/// after its first clock read, before its first turn - for the call's whole
/// budget and two milliseconds more (the clock's whole milliseconds round
/// the deadline down), as the host's scheduler held a thread on a loaded
/// host. Holding the thread is its subject, not a wait for work.
const PastTheDeadline = struct {
    held: bool = false,

    fn hold(context: *anyopaque, timeout_ms: u64) void {
        const self: *PastTheDeadline = @ptrCast(@alignCast(context));
        self.held = true;
        std.Io.sleep(testing.io, .fromMilliseconds(@intCast(timeout_ms + 2)), .awake) catch {};
    }
};

fn heldPastTheDeadline() !void {
    const b = try open();
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    var adversary: PastTheDeadline = .{};
    b.run_probe.before_first_turn = .{ .context = &adversary, .call = PastTheDeadline.hold };
    const turns = loop.turns;
    _ = try b.runEventLoopBlocking(10);
    try testing.expect(adversary.held);
    // Its one turn - and only one: the deadline has passed when it ends.
    try testing.expectEqual(turns + 1, loop.turns);
}

test "a thread held past runEventLoopBlocking's deadline before its first turn still runs that turn, and only that one" {
    try onFreshThread(heldPastTheDeadline);
}
