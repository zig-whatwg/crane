//! GH #616: a test's host call gives up on a Browser that STOPPED, not on one
//! that is slow.
//!
//! A host call - BrowserHost.evaluate, a navigation's readiness wait - is
//! answered when the Browser's thread reaches it. On a starved host one unit
//! of the Browser's work can take most of a minute of wall time (lane flk613's
//! census: busynav1 'busy page 2' at background QoS, 2 of 100 runs gave up
//! after 30 s with the loop inside one rendering update the whole time). A
//! test that opts its host in (`BrowserHost.test_give_up`) has its calls
//! fail only once the Browser's thread has been neither runnable nor using
//! CPU for the quiet limit - blocked, a Browser that stopped - or once the
//! whole limit has passed: a Browser that works without answering. The
//! thread is read from outside it, by its id (give_up.threadState).
//!
//! The Browser's thread is held here by a task of the test's own
//! (BrowserHost.post): spinning, a thread at work; blocked in a futex wait,
//! a thread that stopped.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const give_up = @import("give_up");

/// A poisoning leak-checker (tests/AGENTS.md: never a bare std.heap.DebugAllocator).
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

fn readThread(tid: u64) ?BrowserHost.TestThreadState {
    const state = give_up.threadState(tid) orelse return null;
    return .{ .cpu_ns = state.cpu_ns, .runnable = state.runnable };
}

fn currentTid() u64 {
    return @intCast(std.Thread.getCurrentId());
}

fn sleepMs(ms: u64) void {
    std.Io.sleep(testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

/// Holds the Browser's thread until the test lets it go: spinning (`spin`:
/// runnable, using CPU) or blocked in a futex wait (neither).
const Hold = struct {
    spin: bool,
    entered: std.atomic.Value(u32) = .init(0),
    go: std.atomic.Value(u32) = .init(0),

    /// Post it, and wait until it holds the thread.
    fn hold(self: *Hold, host: *BrowserHost) !void {
        if (!host.post(self, run, drop)) return error.BrowserGone;
        const deadline: give_up.Deadline = .default();
        while (self.entered.load(.acquire) == 0) {
            deadline.check("the holding task to start") catch return error.HoldNeverRan;
            sleepMs(1);
        }
    }

    fn release(self: *Hold) void {
        self.go.store(1, .release);
        testing.io.futexWake(u32, &self.go.raw, 1);
    }

    fn run(context: ?*anyopaque, b: *Browser) void {
        _ = b;
        const self: *Hold = @ptrCast(@alignCast(context.?));
        self.entered.store(1, .release);
        if (self.spin) {
            while (self.go.load(.acquire) == 0) std.atomic.spinLoopHint();
        } else {
            while (self.go.load(.acquire) == 0) testing.io.futexWaitUncancelable(u32, &self.go.raw, 0);
        }
    }

    fn drop(context: ?*anyopaque) void {
        _ = context;
    }
};

/// Lets a hold go once it has held the thread `ms` at least - a lower bound
/// (give_up.Elapsed): longer only makes the hold outlast more quiet limits.
const Releaser = struct {
    fn run(hold: *Hold, ms: u64) void {
        const since: give_up.Elapsed = .start();
        while (!since.atLeast(ms)) sleepMs(10);
        hold.release();
    }
};

test "a host call waits while the Browser's thread works, through any number of quiet limits (GH #616)" {
    if (readThread(currentTid()) == null) return error.SkipZigTest;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    host.test_give_up = .{ .read = readThread, .quiet_ms = 100, .limit_ms = give_up.host_call_limit_ms };

    // The thread works for ten quiet limits or more before it reaches the
    // call: the call waits it out.
    var hold: Hold = .{ .spin = true };
    defer hold.release();
    try hold.hold(host);
    const releaser = try std.Thread.spawn(.{}, Releaser.run, .{ &hold, 1_000 });
    defer releaser.join();
    const result = try host.evaluate(allocator, tab, "6 * 7", .{}, give_up.assertedTimeout(100, "the call waits past its own limit while the Browser's thread works"));
    defer result.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"number\",\"value\":42}", result.json);
    try testing.expectEqual(BrowserHost.TestGaveUp.no, host.test_gave_up.load(.acquire));
}

test "a host call on a Browser whose thread waits and uses nothing gives up after the quiet limit, and says the Browser stopped (GH #616)" {
    if (readThread(currentTid()) == null) return error.SkipZigTest;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    host.test_give_up = .{ .read = readThread, .quiet_ms = 100, .limit_ms = give_up.host_call_limit_ms };

    var hold: Hold = .{ .spin = false };
    defer hold.release();
    try hold.hold(host);
    // The call's own timeout_ms is not the give-up once a test's is set.
    try testing.expectError(error.Timeout, host.evaluate(allocator, tab, "1", .{}, give_up.assertedTimeout(1_000, "the call's own limit is not the give-up once the test's is set")));
    try testing.expectEqual(BrowserHost.TestGaveUp.stopped, host.test_gave_up.load(.acquire));
}

test "a host call on a Browser that works without ever answering gives up at the whole limit, and says so (GH #616)" {
    if (readThread(currentTid()) == null) return error.SkipZigTest;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    host.test_give_up = .{ .read = readThread, .quiet_ms = give_up.floor_ms, .limit_ms = 300 };

    var hold: Hold = .{ .spin = true };
    defer hold.release();
    try hold.hold(host);
    try testing.expectError(error.Timeout, host.evaluate(allocator, tab, "1", .{}, give_up.assertedTimeout(1_000, "the call's own limit is not the give-up once the test's is set")));
    try testing.expectEqual(BrowserHost.TestGaveUp.limit, host.test_gave_up.load(.acquire));
}

test "a thread reads runnable, its CPU time moving, while it spins, and not runnable while it waits (GH #616)" {
    if (give_up.threadState(currentTid()) == null) return error.SkipZigTest;
    // This thread, reading itself, runs.
    try testing.expect(give_up.threadState(currentTid()).?.runnable);

    const Subject = struct {
        spin: bool,
        tid: std.atomic.Value(u64) = .init(0),
        go: std.atomic.Value(u32) = .init(0),
        fn run(self: *@This()) void {
            self.tid.store(currentTid(), .release);
            if (self.spin) {
                while (self.go.load(.acquire) == 0) std.atomic.spinLoopHint();
            } else {
                while (self.go.load(.acquire) == 0) testing.io.futexWaitUncancelable(u32, &self.go.raw, 0);
            }
        }
        fn stop(self: *@This()) void {
            self.go.store(1, .release);
            testing.io.futexWake(u32, &self.go.raw, 1);
        }
        fn started(self: *@This()) !u64 {
            const deadline: give_up.Deadline = .default();
            while (self.tid.load(.acquire) == 0) {
                deadline.check("the thread to start") catch return error.NeverStarted;
                sleepMs(1);
            }
            return self.tid.load(.acquire);
        }
    };

    var spinner: Subject = .{ .spin = true };
    const spinning = try std.Thread.spawn(.{}, Subject.run, .{&spinner});
    defer spinning.join();
    defer spinner.stop();
    const spinner_tid = try spinner.started();
    const first = give_up.threadState(spinner_tid).?;
    try testing.expect(first.runnable);
    // Its CPU time moves (as fast as the host gives it a core).
    const deadline: give_up.Deadline = .default();
    while (give_up.threadState(spinner_tid).?.cpu_ns == first.cpu_ns) {
        deadline.check("a spinning thread's CPU time to move") catch return error.CpuTimeStill;
        sleepMs(10);
    }

    var waiter: Subject = .{ .spin = false };
    const waiting = try std.Thread.spawn(.{}, Subject.run, .{&waiter});
    defer waiting.join();
    defer waiter.stop();
    const waiter_tid = try waiter.started();
    // Once it waits in the futex, it reads not runnable.
    const asleep: give_up.Deadline = .default();
    while (give_up.threadState(waiter_tid).?.runnable) {
        asleep.check("a waiting thread to read not runnable") catch return error.NeverWaited;
        sleepMs(1);
    }
}

test "a /proc task stat line reads its state and CPU time, counted past a name with spaces and parentheses" {
    const state = give_up.parseLinuxStat("4242 (crane (a) b) R 1 1 1 0 -1 4194304 10 0 0 0 7 5 0 0 20 0 1 0 100 0 0\n").?;
    try testing.expect(state.runnable);
    try testing.expectEqual(@as(u64, 12 * 10 * std.time.ns_per_ms), state.cpu_ns);
    try testing.expect(!give_up.parseLinuxStat("4242 (x) S 1 1 1 0 -1 0 0 0 0 0 3 4 0 0 20 0 1 0 100 0 0").?.runnable);
    try testing.expect(give_up.parseLinuxStat("4242 (x) S 1") == null);
}
