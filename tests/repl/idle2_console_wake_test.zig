//! The console's event loop sleeps like every other Browser's (GH #201, lane
//! idle2).
//!
//! The report: an idle console (`crane repl`) woke its event loop every
//! millisecond - about 2.5% of a core doing nothing - while the Browsers a
//! DevTools or MCP client drives slept until their next timer, frame or
//! message (GH #138, tests/html/tabclose1_idle_loop_test.zig). The console's
//! loop kept the millisecond turn because some of what it waits for changed
//! between turns with nothing to wake the loop: after an input it ran itself
//! it waited for "two looks" (the tasks the input queued run in the next
//! turn), and it read its own deadlines while it polled. Chromium's renderer
//! main thread sleeps until its next delayed task
//! (base/message_loop/message_pump_default.cc, MessagePumpDefault::Run:
//! event_.TimedWait(next_work_info.remaining_delay()), or event_.Wait() with
//! none); so does every Crane loop now, and what the console waits for comes
//! as a task, a posted message or a deadline of its own.
//!
//! Each test COUNTS the loop's turns (EventLoop.turns): a loop that turns
//! every millisecond runs about a thousand a second, a sleeping one a handful
//! (tests/AGENTS.md, "Tests come first": counts, not times).

const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const Console = @import("repl").Console;
const give_up = @import("give_up");

/// The most turns a sleeping loop runs in a second, as tabclose1's test
/// allows: its own wake-ups (an engine task, the idle stretch's memory release
/// and the heap's decommit when they come due) and the ones the test's posts
/// make. A loop that turns every millisecond runs about a thousand.
const sleeping_turns_per_second = 20;

/// A Browser on about:blank and a console on it, printing into a buffer, as
/// piped input drives it (`wait_for_navigation`: every input is followed by a
/// wait for the navigation it may have started). Not moved once made.
const Fixture = struct {
    browser: *Browser,
    output: std.Io.Writer.Allocating,
    console: Console,

    fn init(self: *Fixture) !void {
        self.browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer self.browser.deinit();
        try self.browser.navigate("about:blank", .window);
        self.output = .init(testing.allocator);
        self.console = Console.init(testing.allocator, self.browser, &self.output.writer);
        self.console.wait_for_navigation = true;
    }

    fn deinit(self: *Fixture) void {
        self.console.deinit();
        self.output.deinit();
        self.browser.deinit();
    }

    /// Feed `line`: what the console printed for it.
    fn run(self: *Fixture, line: []const u8) ![]const u8 {
        self.output.clearRetainingCapacity();
        _ = try self.console.feedLine(line);
        return self.output.written();
    }

    /// The turns the Browser's loop has run.
    fn turns(self: *Fixture) u64 {
        return self.browser.event_loop.?.turns;
    }

    /// From now on, `waits` hears every wait a turn of the loop is about to
    /// make (EventLoop.before_wait): what the loop ASKED to sleep, a count of
    /// nanoseconds it computed - never a reading of the clock.
    fn watchWaits(self: *Fixture, waits: *Waits) void {
        self.browser.event_loop.?.before_wait = .{ .context = waits, .run = Waits.run };
    }

    fn unwatchWaits(self: *Fixture) void {
        self.browser.event_loop.?.before_wait = null;
    }
};

/// The longest wait the loop's turns asked for.
const Waits = struct {
    longest_ns: u64 = 0,
    count: u64 = 0,
    fn run(context: *anyopaque, wait_ns: u64) void {
        const self: *Waits = @ptrCast(@alignCast(context));
        self.longest_ns = @max(self.longest_ns, wait_ns);
        self.count += 1;
    }
};

/// A thread that posts `what` to the console's loop - as the terminal's
/// thread posts a line, the end of input or Ctrl+C (tools/repl.zig
/// `Terminal.post`) - once `after_ms` has passed, or at once when `cancel` is
/// set first (then it posts nothing).
const Poster = struct {
    console: *Console,
    browser: *Browser,
    what: What,
    /// 1 once the test no longer needs the post.
    cancelled: std.atomic.Value(u32) = .init(0),
    /// The post was made: the wait it gives up on had not ended (a hang).
    fired: std.atomic.Value(bool) = .init(false),
    thread: ?std.Thread = null,

    const What = enum {
        /// The end of input: the console exits once it is ready.
        exit,
        /// Ctrl+C while busy: the console stops waiting (the give-up).
        interrupt,
    };

    fn start(self: *Poster, after_ms: u64) !void {
        self.thread = try std.Thread.spawn(.{}, run, .{ self, after_ms });
    }

    /// Joins the thread; it posts nothing more.
    fn stop(self: *Poster) void {
        self.cancelled.store(1, .release);
        futexIo().futexWake(u32, &self.cancelled.raw, 1);
        if (self.thread) |t| t.join();
        self.thread = null;
    }

    fn run(self: *Poster, after_ms: u64) void {
        // Rounds of at most a second, so that `stop` ends the wait at once.
        var left = after_ms;
        while (left > 0 and self.cancelled.load(.acquire) == 0) {
            const round = @min(left, 1_000);
            futexIo().futexWaitTimeout(u32, &self.cancelled.raw, 0, .{ .duration = .{ .raw = .fromMilliseconds(@intCast(round)), .clock = .awake } }) catch {};
            left -= round;
        }
        if (self.cancelled.load(.acquire) != 0) return;
        self.fired.store(true, .release);
        const sink = self.browser.event_loop.?.taskSink();
        _ = sink.post(.{ .run = posted, .drop = dropped, .data = self, .source = .internal });
    }

    fn posted(data: ?*anyopaque) void {
        const self: *Poster = @ptrCast(@alignCast(data.?));
        switch (self.what) {
            .exit => self.console.requestExit(),
            .interrupt => self.console.interrupted(.busy),
        }
    }

    fn dropped(_: ?*anyopaque) void {}

    fn futexIo() std.Io {
        return std.Io.Threaded.global_single_threaded.io();
    }
};

test "an idle console sleeps at its prompt: a handful of loop turns a second, not one a millisecond" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    // The console's first input behind it.
    _ = try f.run("1 + 1");

    // The console's whole life (tools/repl.zig `main`): the loop spun until
    // it exits - here the end of input, posted a second from now, as the
    // terminal's thread posts it.
    var exit: Poster = .{ .console = &f.console, .browser = f.browser, .what = .exit };
    try exit.start(1_000);
    defer exit.stop();
    const before = f.turns();
    const outcome = try f.browser.spinEventLoopUntil(.{ .context = &f.console, .met = Console.exitGoal, .next_look = Console.nextLook }, give_up.floor_ms);
    const idle_turns = f.turns() - before;
    if (idle_turns >= sleeping_turns_per_second) std.debug.print("an idle console's loop turned {d} times in a second\n", .{idle_turns});
    try testing.expectEqual(Browser.SpinOutcome.met, outcome);
    try testing.expect(idle_turns < sleeping_turns_per_second);
}

test "a scripted input that starts no navigation is answered once the tasks it queued have run: no turn sleeps to wait for a look" {
    // Piped input waits, after each input, for the navigation the input may
    // have started - one a task it queued starts (a form's submission plans
    // its navigation in a task). That is a look after those tasks. Polled
    // between turns ("two looks"), a sleeping loop slept until something
    // else woke it - the idle stretch's memory release 200 ms on, or nothing
    // until the load deadline (GH #138's attempt: a console test waited out
    // its 20 s deadline). As a task queued behind the input's, the look runs
    // in the next turn, which then waits no more than the millisecond a turn
    // that worked waits.
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    // The deadline is the give-up: a wait that reaches it prints so.
    f.console.load_timeout_ms = give_up.floor_ms;
    var waits: Waits = .{};
    f.watchWaits(&waits);
    defer f.unwatchWaits();
    const before = f.turns();
    try testing.expectEqualStrings("2\n", try f.run("1 + 1"));
    const turns = f.turns() - before;
    if (turns > 10 or waits.longest_ns > std.time.ns_per_ms) std.debug.print("the input's answer took {d} turns of the loop, the longest asking to sleep {d} us\n", .{ turns, waits.longest_ns / std.time.ns_per_us });
    try testing.expect(turns <= 10);
    try testing.expect(waits.longest_ns <= std.time.ns_per_ms);
}

test "an evaluation the console stops waiting for ends at its deadline: the loop sleeps until it, and no longer" {
    // The console stops waiting for an input's promise after `deadline_ms`
    // (--timeout): its own deadline, which no task of the page moves. The
    // loop sleeps until it (the spin's next look), rather than turning every
    // millisecond to read it - or, with no next look, sleeping past it until
    // something else wakes it.
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    const deadline_ms = 300;
    f.console.deadline_ms = deadline_ms;
    // The give-up: Ctrl+C, posted if the wait has not ended by then.
    var give_up_post: Poster = .{ .console = &f.console, .browser = f.browser, .what = .interrupt };
    try give_up_post.start(give_up.floor_ms);
    defer give_up_post.stop();
    var waits: Waits = .{};
    f.watchWaits(&waits);
    defer f.unwatchWaits();
    const before = f.turns();
    const printed = try f.run("await new Promise(() => {})");
    const turns = f.turns() - before;
    give_up_post.stop();
    try testing.expect(!give_up_post.fired.load(.acquire));
    if (std.mem.indexOf(u8, printed, "still pending after 300 ms") == null) std.debug.print("printed: {s}\n", .{printed});
    try testing.expect(std.mem.indexOf(u8, printed, "still pending after 300 ms") != null);
    if (turns >= sleeping_turns_per_second or waits.longest_ns > deadline_ms * std.time.ns_per_ms) std.debug.print("a {d} ms wait for an evaluation turned the loop {d} times, the longest asking to sleep {d} ms\n", .{ deadline_ms, turns, waits.longest_ns / std.time.ns_per_ms });
    try testing.expect(turns < sleeping_turns_per_second);
    try testing.expect(waits.longest_ns <= deadline_ms * std.time.ns_per_ms);
}
