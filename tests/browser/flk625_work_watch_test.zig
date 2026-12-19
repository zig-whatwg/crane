//! GH #631: what BrowserHost.TestWorkWatch - the one watch a test's host
//! call and its wait on a page's progress share - counts as the Browser's
//! thread working.
//!
//! An idle Browser's loop still turns a few times a second (tabclose1: "a
//! handful of loop turns a second"), each turn costing microseconds of CPU.
//! A watch that counted any movement of the thread's CPU time as work never
//! saw an idle Browser stop: the busy-page tests' own wait on an idle page
//! ended at its 180 s whole limit, not its 30 s quiet one (1 of 15 runs on
//! Linux, whose CPU clock steps in 10 ms ticks; every run where it steps
//! in nanoseconds). The thread is read here through a fake reader, so each
//! look sees exactly the CPU time and run state the test gives it.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const BrowserHost = browser_mod.BrowserHost;
const give_up = @import("give_up");

/// A poisoning leak-checker (tests/AGENTS.md: never a bare std.heap.DebugAllocator).
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

/// A thread as the watch reads it: each read adds `per_read_ns` of CPU time.
/// The watch's `tid` is this reader's address.
const FakeThread = struct {
    cpu_ns: u64 = 0,
    per_read_ns: u64,
    runnable: bool = false,

    fn read(tid: u64) ?BrowserHost.TestThreadState {
        const self: *FakeThread = @ptrFromInt(tid);
        self.cpu_ns += self.per_read_ns;
        return .{ .cpu_ns = self.cpu_ns, .runnable = self.runnable };
    }
};

fn sleepMs(ms: u64) void {
    std.Io.sleep(testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

/// Look at `thread` through a watch every 10 ms until the watch gives up:
/// `stopped` after `quiet_ms` without work, or `limit` after `limit_ms`.
fn watchUntilGivenUp(thread: *FakeThread, quiet_ms: u64, limit_ms: u64) !BrowserHost.TestWorkWatch.Verdict {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const host = try BrowserHost.start(gpa.allocator(), .{});
    defer host.stop();
    var watch: BrowserHost.TestWorkWatch = .start(host, .{ .read = FakeThread.read, .quiet_ms = quiet_ms, .limit_ms = limit_ms });
    watch.tid = @intFromPtr(thread);
    const deadline: give_up.Deadline = .default();
    while (true) {
        sleepMs(10);
        const verdict = watch.look(false);
        if (verdict == .stopped or verdict == .limit) return verdict;
        deadline.check("the watch to give up") catch return error.NeverGaveUp;
    }
}

test "a thread that waits and takes a sliver of CPU at each look - an idle loop's turns - reads stopped after the quiet limit (GH #631)" {
    // 20 us a look, every 10 ms or more: 0.2% of the time at most.
    var thread: FakeThread = .{ .per_read_ns = 20 * std.time.ns_per_us };
    try testing.expectEqual(BrowserHost.TestWorkWatch.Verdict.stopped, try watchUntilGivenUp(&thread, 300, 5_000));
}

test "a thread that waits but uses a working share of CPU reads working until the whole limit (GH #631)" {
    // 5 ms a look, every 10 ms: half the time on a host that looks on time,
    // and still far above the quiet share on one that looks ten times late.
    var thread: FakeThread = .{ .per_read_ns = 5 * std.time.ns_per_ms };
    try testing.expectEqual(BrowserHost.TestWorkWatch.Verdict.limit, try watchUntilGivenUp(&thread, 300, 1_000));
}

test "a starved thread - runnable, with only a sliver of CPU - reads working until the whole limit: runnable wins over its share (GH #631)" {
    var thread: FakeThread = .{ .per_read_ns = 20 * std.time.ns_per_us, .runnable = true };
    try testing.expectEqual(BrowserHost.TestWorkWatch.Verdict.limit, try watchUntilGivenUp(&thread, 300, 1_000));
}

test "a thread that is not runnable and uses no CPU reads stopped after the quiet limit (GH #616)" {
    var thread: FakeThread = .{ .per_read_ns = 0 };
    try testing.expectEqual(BrowserHost.TestWorkWatch.Verdict.stopped, try watchUntilGivenUp(&thread, 300, 5_000));
}
