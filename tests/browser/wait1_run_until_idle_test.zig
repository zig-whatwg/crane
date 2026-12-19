//! Browser.runEventLoopUntilIdle: run the loop until it has nothing left to
//! do, at most a bound - and on a loop that is idle already, one turn that
//! waits for nothing (GH #630, lane wait1, [ruling wait1-1]).
//!
//! `runEventLoopBlocking(t)` is the wait-for-work entry: its first turn
//! sleeps until the loop's next wake-up, at most `t`, which is how an idle
//! Browser stops spinning (GH #138, #201). Used as "run until idle", it slept
//! the whole bound whenever the loop went idle with no last task: gc_bench
//! --loop waited 600 s on such batches. The run-until-idle entry is the
//! separate mode every engine has (Chromium's RunLoop::RunUntilIdle, Gecko's
//! NS_ProcessPendingEvents, glib's non-blocking iteration).
//!
//! The waits are COUNTED, never timed (tools/lint_test_clocks.zig): the
//! loop's seam before its wait (EventLoop.before_wait) records each wait the
//! loop asks for and ends it at once with a notify, so a wait the fix should
//! not make is seen without being slept.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const give_up = @import("give_up");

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

/// Every wait the loop asks for (EventLoop.before_wait, on the loop's
/// thread): counted, its longest kept - and ended at once by a notify of
/// the loop's sink, so the test never sleeps it.
const Waits = struct {
    loop: @FieldType(Browser, "event_loop"),
    asked: u32 = 0,
    longest_ns: u64 = 0,

    fn run(context: *anyopaque, wait_ns: u64) void {
        const self: *Waits = @ptrCast(@alignCast(context));
        self.asked += 1;
        self.longest_ns = @max(self.longest_ns, wait_ns);
        if (self.loop) |loop| loop.taskSink().notify();
    }

    fn reset(self: *Waits) void {
        self.asked = 0;
        self.longest_ns = 0;
    }
};

/// A Browser on about:blank whose loop has nothing left to do, with `waits`
/// installed on its loop.
fn settledBlank(waits: *Waits, b: *Browser) !void {
    const loop = b.event_loop orelse return error.NoEventLoop;
    waits.* = .{ .loop = loop };
    loop.before_wait = .{ .context = waits, .run = Waits.run };
    // The initial about:blank's own work, if any is left: each wait ends
    // at once (the notify), so this only turns until the work is done.
    const limit: give_up.Deadline = .default();
    while (loop.hasPendingWork()) {
        try limit.check("the initial about:blank's work");
        _ = try b.runEventLoopUntilIdle(give_up.default_ms);
    }
    waits.reset();
}

/// The #630 repro: a script that leaves no task, then the run-until-idle
/// call with a 5,000 ms bound - twenty times, so a batch that leaves the
/// loop idle at any point of its idle stretch (the young one, whose wait
/// step 6's idle release bounds, and the old one, whose wait nothing
/// bounds but the caller) is covered. Each call runs exactly one turn,
/// asks the loop for no wait at all, and leaves it idle.
fn idleRunAsksNoWait() !void {
    const b = try open();
    defer b.deinit();
    var waits: Waits = undefined;
    try settledBlank(&waits, b);
    const loop = b.event_loop.?;
    defer loop.before_wait = null;
    const page = b.current_context orelse return error.NoPage;
    for (0..20) |batch| {
        try page.runScript("for (let i = 0; i < 20; i++) { void document.createElement('div'); }");
        try testing.expect(!loop.hasPendingWork());
        const turns = loop.turns;
        _ = try b.runEventLoopUntilIdle(5_000);
        if (waits.asked != 0) {
            std.debug.print("batch {d}: the idle loop asked for {d} wait(s), the longest {d} ns\n", .{ batch, waits.asked, waits.longest_ns });
            return error.IdleRunWaited;
        }
        try testing.expectEqual(turns + 1, loop.turns);
        try testing.expect(!loop.hasPendingWork());
    }
}

test "runEventLoopUntilIdle on an idle loop runs one turn that waits for nothing, twenty batches running (GH #630)" {
    try onFreshThread(idleRunAsksNoWait);
}

/// The contrast, which stays: the wait-for-work entry on the same idle loop
/// still sleeps until the loop's next wake-up (GH #138, #201) - over the
/// same twenty batches, it asks for a wait.
fn blockingRunStillWaits() !void {
    const b = try open();
    defer b.deinit();
    var waits: Waits = undefined;
    try settledBlank(&waits, b);
    const loop = b.event_loop.?;
    defer loop.before_wait = null;
    const page = b.current_context orelse return error.NoPage;
    for (0..20) |_| {
        try page.runScript("for (let i = 0; i < 20; i++) { void document.createElement('div'); }");
        _ = try b.runEventLoopBlocking(5_000);
    }
    try testing.expect(waits.asked > 0);
    try testing.expect(!loop.hasPendingWork());
}

test "runEventLoopBlocking on an idle loop still waits for work: an idle Browser sleeps (GH #138, #201)" {
    try onFreshThread(blockingRunStillWaits);
}

/// Work on entry is run to its end: a chain of three zero-delay timers, each
/// queuing a task, all run before the call returns - the turns after the
/// first may wait for the timers, which are pending work.
fn pendingWorkRunsToItsEnd() !void {
    const b = try open();
    defer b.deinit();
    var waits: Waits = undefined;
    try settledBlank(&waits, b);
    const loop = b.event_loop.?;
    defer loop.before_wait = null;
    const page = b.current_context orelse return error.NoPage;
    try page.runScript(
        \\globalThis.steps = [];
        \\setTimeout(() => {
        \\  steps.push('t1');
        \\  setTimeout(() => {
        \\    steps.push('t2');
        \\    queueMicrotask(() => steps.push('m'));
        \\    setTimeout(() => { steps.push('t3'); }, 0);
        \\  }, 0);
        \\}, 0);
    );
    try testing.expect(loop.hasPendingWork());
    _ = try b.runEventLoopUntilIdle(give_up.default_ms);
    try testing.expect(!loop.hasPendingWork());
    const steps = try page.evaluateScriptToString("steps.join()", testing.allocator);
    defer testing.allocator.free(steps);
    try testing.expectEqualStrings("t1,t2,m,t3", steps);
}

test "runEventLoopUntilIdle runs the work pending on entry, and what it queues, to its end" {
    try onFreshThread(pendingWorkRunsToItsEnd);
}

fn zeroIsOneTurn() !void {
    const b = try open();
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const turns = loop.turns;
    _ = try b.runEventLoopUntilIdle(0);
    try testing.expectEqual(turns + 1, loop.turns);
}

test "runEventLoopUntilIdle(0) runs exactly one turn (GH #444)" {
    try onFreshThread(zeroIsOneTurn);
}

/// GH #444's adversary (tests/browser/flk444_run_event_loop_blocking_test.zig):
/// the thread held at the wait's named step - after its first clock read,
/// before its first turn - for the call's whole budget and two milliseconds
/// more. Holding the thread is its subject, not a wait for work.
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
    _ = try b.runEventLoopUntilIdle(10);
    try testing.expect(adversary.held);
    try testing.expectEqual(turns + 1, loop.turns);
}

test "a thread held past runEventLoopUntilIdle's bound before its first turn still runs that turn, and only that one (GH #444)" {
    try onFreshThread(heldPastTheDeadline);
}
