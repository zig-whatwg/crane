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

const platform = @import("platform");
const is_testing = std.mem.eql(u8, platform.name, "testing");

/// A virtual-clock Browser (the testing platform's: BrowserConfig.platform)
/// whose page armed a timer 5 s ahead: the loop is idle and a wake-up is due
/// later. A turn that may not wait (max_wait_ms 0: the non-blocking check)
/// leaves the clock where it was - as Chromium's MOCK_TIME advances only a
/// run that would block, never a quit-when-idle one
/// (base/test/task_environment.cc, MockTimeDomain::MaybeFastForwardToWakeUp:
/// "if (quit_when_idle_requested) { return false; }") - and the timer stays
/// unfired; a turn that may wait moves the clock to the timer, which fires
/// in the turns after it.
fn virtualClockStandsForANonBlockingTurn() !void {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const page = b.current_context orelse return error.NoPage;
    const armed = try page.evaluateScriptToString("globalThis.t0 = performance.now(); globalThis.fired = false; setTimeout(() => fired = true, 5000); 'armed'", testing.allocator);
    testing.allocator.free(armed);
    const turns = loop.turns;
    _ = loop.runOnceBlocking(0);
    _ = try b.runEventLoopBlocking(0);
    try testing.expectEqual(turns + 2, loop.turns);
    const still = try page.evaluateScriptToString("String(performance.now() - t0) + ' ' + fired", testing.allocator);
    defer testing.allocator.free(still);
    try testing.expectEqualStrings("0 false", still);
    // A turn that may wait: the clock moves to the timer's due time.
    _ = loop.runOnceBlocking(10);
    const moved = try page.evaluateScriptToString("String(performance.now() - t0)", testing.allocator);
    defer testing.allocator.free(moved);
    try testing.expectEqualStrings("5000", moved);
    // The timer is due: the loop's next turns fire it, and nothing moves
    // the clock further (no wake-up is left). The bound is a guard: the
    // loop ends at once when its work is done.
    _ = try b.runEventLoopBlocking(1_000);
    const fired = try page.evaluateScriptToString("String(performance.now() - t0) + ' ' + fired", testing.allocator);
    defer testing.allocator.free(fired);
    try testing.expectEqualStrings("5000 true", fired);
}

test "a non-blocking turn never moves a virtual clock; a turn that may wait moves it to the due timer" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onFreshThread(virtualClockStandsForANonBlockingTurn);
}
