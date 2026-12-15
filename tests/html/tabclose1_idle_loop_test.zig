//! An idle Browser's thread sleeps (GH #138, lane tabclose1).
//!
//! The report: after every tab of an MCP session was closed, the process kept
//! eight `crane-browser` threads (one per browser context) and used 9.6% CPU
//! doing nothing. Measured on the release console (main c34e17d7d): every idle
//! window loop turned every millisecond - native_timer.zig's max_block_ms
//! capped the turn's wait (event_loop.zig step 4) - and each idle turn ran the
//! heap's decommitAged over all four partitions. A Browser with no tab, or
//! with one idle about:blank tab, cost about 2.5% of a core for as long as it
//! lived. Chromium's renderer main thread sleeps until its next delayed task
//! (base/message_loop/message_pump_default.cc, MessagePumpDefault::Run:
//! event_.TimedWait(next_work_info.remaining_delay()), or event_.Wait() with
//! none), and Crane's own worker loop already waits that way
//! (src/html/worker_event_loop.zig `waitBound`).
//!
//! The first two tests are the bug: a sleeping loop turns a handful of times
//! a second, not a thousand. The rest pin what a sleeping loop must still do
//! by itself: fire a timer on time, run a command posted from another thread
//! at once, and give the heap's empty spans back once they have aged.

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

/// The most turns a sleeping loop may run in a second: its own wake-ups
/// (an engine task, the heap's decommit when it comes due, the idle memory
/// release) and the two commands that read the count. A loop that turns
/// every millisecond runs about a thousand.
const sleeping_turns_per_second = 20;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

/// The Browser's loop's turn count, read on its thread.
fn turnsOf(host: *BrowserHost) !u64 {
    const Read = struct {
        turns: u64 = 0,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            self.turns = if (b.event_loop) |loop| loop.turns else 0;
        }
    };
    var read: Read = .{};
    try host.call(&read, Read.run);
    return read.turns;
}

/// The turns the loop runs while nothing is asked of it for `ms`.
fn turnsWhileIdle(host: *BrowserHost, ms: u64) !u64 {
    const before = try turnsOf(host);
    sleepMs(ms);
    return (try turnsOf(host)) - before;
}

/// The host's first page's tab id.
fn firstTab(host: *BrowserHost) !Browser.TabId {
    const Read = struct {
        id: ?Browser.TabId = null,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            self.id = b.hostTraversableId();
        }
    };
    var read: Read = .{};
    try host.call(&read, Read.run);
    return read.id orelse error.NoFirstPage;
}

test "a Browser whose every tab closed sleeps: a handful of loop turns a second, not one a millisecond" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();

    // A tab that worked, then closed - and the Browser's first page with it:
    // the Browser of a CDP browser context whose tabs were all closed.
    const tab = try host.createTab(.{});
    allocator.free(try host.navigate(allocator, tab, "data:text/html,<title>t</title><script>setTimeout(() => {}, 1)</script>", .{ .wait = .complete, .timeout_ms = 10_000 }));
    try host.closeTab(tab, .{});
    try host.closeTab(try firstTab(host), .{});
    const tabs = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, tabs);
    try testing.expectEqual(@as(usize, 0), tabs.len);

    // Past the idle delay (200 ms) and the heap's span age (200 ms): what
    // an idle stretch does once is done.
    sleepMs(600);
    const turns = try turnsWhileIdle(host, 1_000);
    if (turns > sleeping_turns_per_second) std.debug.print("a tab-less Browser's loop turned {d} times in 1 s\n", .{turns});
    try testing.expect(turns <= sleeping_turns_per_second);
}

test "a Browser with one idle about:blank tab sleeps too" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();

    sleepMs(600);
    const turns = try turnsWhileIdle(host, 1_000);
    if (turns > sleeping_turns_per_second) std.debug.print("an idle Browser's loop turned {d} times in 1 s\n", .{turns});
    try testing.expect(turns <= sleeping_turns_per_second);
}

/// Every wait a sleeping loop is about to make, held against its next
/// timer (EventLoop.before_wait, on the loop's thread): a wait longer than
/// the time to the next timer, plus the millisecond its whole-millisecond
/// rounding gives, sleeps past it.
const TimerWaits = struct {
    loop: @FieldType(Browser, "event_loop") = null,
    waits: std.atomic.Value(u32) = .init(0),
    past_timer: std.atomic.Value(u32) = .init(0),
    worst_ns: std.atomic.Value(u64) = .init(0),

    fn run(context: *anyopaque, wait_ns: u64) void {
        const self: *TimerWaits = @ptrCast(@alignCast(context));
        const loop = self.loop orelse return;
        const mgr = loop.timer_manager orelse return;
        const due_ms = mgr.getNextTimerDeadline() orelse return;
        _ = self.waits.fetchAdd(1, .monotonic);
        if (wait_ns > (due_ms + 1) * std.time.ns_per_ms) {
            _ = self.past_timer.fetchAdd(1, .monotonic);
            _ = self.worst_ns.fetchMax(wait_ns, .monotonic);
        }
    }

    /// On the Browser's thread (BrowserHost.call).
    fn install(context: ?*anyopaque, b: *Browser) void {
        const self: *TimerWaits = @ptrCast(@alignCast(context.?));
        const loop = b.event_loop orelse return;
        self.loop = loop;
        loop.before_wait = .{ .context = self, .run = run };
    }

    fn uninstall(context: ?*anyopaque, b: *Browser) void {
        _ = context;
        if (b.event_loop) |loop| loop.before_wait = null;
    }
};

test "a timer armed in a sleeping Browser fires on time: no wait of its loop sleeps past it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try firstTab(host);
    var waits: TimerWaits = .{};
    try host.call(&waits, TimerWaits.install);
    defer host.call(&waits, TimerWaits.uninstall) catch {};

    // The timer fires no sooner than asked - the page's own clock, a lower
    // bound - and every wait the loop made while it was armed ended by its
    // deadline: ORDER, checked at each wait, never a bound on how late a
    // loaded host ran it (lane count1; was "at most 250 ms late").
    const result = try host.evaluate(allocator, tab, "new Promise((resolve) => { const t0 = performance.now(); setTimeout(() => resolve(Math.round(performance.now() - t0 - 300)), 300); })", .{ .await_promise = true }, 60_000);
    defer result.deinit(allocator);
    try testing.expect(result.kind == .success);
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, result.json, .{});
    defer parsed.deinit();
    const late_ms = parsed.value.object.get("value").?.integer;
    try testing.expect(late_ms >= 0);
    try testing.expect(waits.waits.load(.acquire) >= 1);
    if (waits.past_timer.load(.acquire) != 0) {
        std.debug.print("{d} of the loop's waits slept past its next timer, the longest {d} ms\n", .{ waits.past_timer.load(.acquire), waits.worst_ns.load(.acquire) / std.time.ns_per_ms });
        return error.SleptPastTheTimer;
    }
}

/// The loop's sink, read on the Browser's thread: the Browser's for its life.
fn sinkOf(host: *BrowserHost) !*@typeInfo(@typeInfo(@TypeOf(EventLoop.taskSink)).@"fn".return_type.?).pointer.child {
    const Read = struct {
        sink: ?*@typeInfo(@typeInfo(@TypeOf(EventLoop.taskSink)).@"fn".return_type.?).pointer.child = null,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            if (b.event_loop) |loop| self.sink = loop.taskSink();
        }
    };
    var read: Read = .{};
    try host.call(&read, Read.run);
    return read.sink orelse error.NoEventLoop;
}

const EventLoop = @typeInfo(@typeInfo(@FieldType(Browser, "event_loop")).optional.child).pointer.child;

// A command posted to a sleeping Browser moves the wake word its loop waits
// on (TaskSink.post's notify, counted: TaskSink.Probe.notifies) and runs -
// [ruling count1-11]; was "within 250 ms" of real time. The bare-notify test
// below pins that a moved word ends the wait. Not covered: a lost futexWake
// for a waiter already blocked - the OS futex's part, not this code's.
test "a command posted to a sleeping Browser runs at once: its post wakes the loop" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const sink = try sinkOf(host);
    sleepMs(1_000);
    const notified_before = sink.probe.notifies.load(.acquire);
    _ = try turnsOf(host);
    try testing.expect(sink.probe.notifies.load(.acquire) > notified_before);
}

test "a sleeping Browser still gives back the heap spans a task emptied" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();

    // A command (a task of the loop) makes and frees 50,000 State-sized
    // blocks; the loop then has nothing to do.
    const Churn = struct {
        decommitted: usize = 0,
        committed: usize = 0,
        grew: bool = false,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const engine = b.scope.existingHeapEngine() orelse return;
            const start = engine.stats().objects;
            self.decommitted = start.spans_decommitted;
            self.committed = start.committed_span_bytes;
            var blocks: [50_000]?[*]u8 = @splat(null);
            for (&blocks) |*block| block.* = b.scope.arena.createRaw(112, 8) catch null;
            self.grew = engine.stats().objects.committed_span_bytes >= start.committed_span_bytes + 1024 * 1024;
            for (blocks) |block| if (block) |p| b.scope.arena.destroyRaw(p, 112, 8);
        }
    };
    var churn: Churn = .{};
    try host.call(&churn, Churn.run);
    try testing.expect(churn.grew);

    // Past its idle delay (200 ms) and the spans' age (200 ms), the loop
    // gives them back on its idle turns - back to within a span (at most
    // 64 KiB, on any host) of the start. Read until it has, a second apart -
    // a read is a task, which ends the loop's idle stretch, so the reads
    // leave it idle stretches several times the 400 ms it needs - with only a
    // give-up: how soon is the host's ([ruling count1-10]; was one read after
    // 1.5 s, which a starved loop could miss).
    const Read = struct {
        decommitted: usize = 0,
        committed: usize = 0,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const engine = b.scope.existingHeapEngine() orelse return;
            self.decommitted = engine.stats().objects.spans_decommitted;
            self.committed = engine.stats().objects.committed_span_bytes;
        }
    };
    const given_back: give_up.Deadline = .default();
    while (true) {
        sleepMs(1_000);
        var read: Read = .{};
        try host.call(&read, Read.run);
        if (read.decommitted > churn.decommitted and read.committed <= churn.committed + 64 * 1024) break;
        given_back.check("the sleeping Browser's decommit of the emptied spans") catch |err| {
            std.debug.print("decommitted {d} (was {d}); committed {d} bytes, the start {d}\n", .{ read.decommitted, churn.decommitted, read.committed, churn.committed });
            return err;
        };
    }
}

test "a bare notify that lands between the turn's look and its wait ends the wait at once" {
    // The network's news of a fetch (event_loop wireFetches) and the
    // engine's tasks (V8's foreground runner) reach a sleeping loop as a
    // bare TaskSink.notify - no task in the inbox for the look to find. One
    // that lands after the turn looked, before it waits, must end that
    // wait: with no millisecond cap on the wait any more, a lost one leaves
    // the loop asleep until its next deadline. The loop's seam
    // (EventLoop.before_wait) puts the notify exactly there, on the loop's
    // own thread: no timing decides the order. That it ended the wait is
    // COUNTED, not timed ([ruling count1-11]): the wait found the wake word
    // already moved past the one the turn read before its look
    // (TaskSink.Probe.stale_waits, a test build's), so the futex returned at
    // once. Dropping the notify, or reading the word after the look, leaves
    // the count still. Not covered: a lost futexWake for a waiter already
    // blocked - the OS futex's part, not this code's.
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    // Driven as BrowserHost drives its loop: an idle turn sleeps.
    loop.sleeps_when_idle = true;

    const Land = struct {
        loop: @TypeOf(loop),
        /// The wait the turn was about to make when the notify landed.
        landed_before_ns: ?u64 = null,
        /// The sink's stale waits just before the notify.
        stale_before: u64 = 0,
        fn run(context: *anyopaque, wait_ns: u64) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            // A wait of a second or more: the sleeping loop's, once the
            // page's start is behind it.
            if (self.landed_before_ns != null or wait_ns < std.time.ns_per_s) return;
            self.landed_before_ns = wait_ns;
            self.stale_before = self.loop.sink.probe.stale_waits;
            self.loop.sink.notify();
        }
    };
    var land: Land = .{ .loop = loop };
    loop.before_wait = .{ .context = &land, .run = Land.run };
    defer loop.before_wait = null;

    // Turns until one is about to sleep a second or more - once the page's
    // start and the idle stretch's release and decommit are behind it.
    const deadline: give_up.Deadline = .default();
    while (land.landed_before_ns == null and !deadline.expired()) _ = loop.runOnceBlocking(2_000);
    const wait_ns = land.landed_before_ns orelse return error.NeverAboutToSleep;
    // The turn whose wait the notify landed before has returned: that wait
    // found the word moved, and did not sleep.
    const stale = loop.sink.probe.stale_waits - land.stale_before;
    if (stale != 1) std.debug.print("a notify before a {d} ms wait: {d} waits found the word moved (want 1)\n", .{ wait_ns / std.time.ns_per_ms, stale });
    try testing.expectEqual(@as(u64, 1), stale);
}

test "a loop turned for a goal that changes between turns, with no task, still turns: the console's two looks" {
    // The console (tools/repl.zig) turns its own Browser's loop with
    // spinEventLoopUntil, and its goal changes between turns with no task to
    // say so: after an input it ran itself it waits for two looks, and its
    // deadlines are read there. Only a host's loop, whose goal moves with its
    // tasks and posts (BrowserHost: readiness waits, the stop command),
    // sleeps to its next wake-up; this one turns as it always did, at most a
    // millisecond a turn (GH #138: tests-repl live_page_test's .newtab test
    // waited out its 20 s load deadline once every loop slept).
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;
    // The idle stretch's release and decommit behind it: nothing of its own
    // is left to wake the loop (fifteen turns of up to 100 ms, counted).
    for (0..15) |_| _ = loop.runOnceBlocking(100);

    // Every wait the spin's turns make is a millisecond at most: the loop
    // turns, it never sleeps to a wake-up (EventLoop.before_wait).
    const Waits = struct {
        longest_ns: u64 = 0,
        fn run(context: *anyopaque, wait_ns: u64) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.longest_ns = @max(self.longest_ns, wait_ns);
        }
    };
    var waits: Waits = .{};
    loop.before_wait = .{ .context = &waits, .run = Waits.run };
    defer loop.before_wait = null;

    const Looks = struct {
        polls: u32 = 0,
        fn met(context: *anyopaque) bool {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.polls += 1;
            return self.polls >= 3;
        }
    };
    var looks: Looks = .{};
    _ = try browser.spinEventLoopUntil(.{ .context = &looks, .met = Looks.met }, 60_000);
    try testing.expect(looks.polls >= 3);
    if (waits.longest_ns > std.time.ns_per_ms) std.debug.print("a turn of the spin waited {d} us\n", .{waits.longest_ns / std.time.ns_per_us});
    try testing.expect(waits.longest_ns <= std.time.ns_per_ms);
}
