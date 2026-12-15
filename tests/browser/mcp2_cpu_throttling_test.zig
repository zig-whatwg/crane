//! Lane mcp2, batch 4b item 6: EventLoop CPU throttling unit & Browser tests.
//!
//! Verifies:
//! - Default rate is 1.0 (unthrottled); `setCpuThrottlingRate` clamps <= 1.0
//!   and NaN to 1.0 and clears residual debt.
//! - Multi-task work is slowed proportionally by `rate`, while bursts of tiny
//!   sub-millisecond tasks accumulate debt instead of multiplying OS sleep
//!   granularity.
//! - A real Browser's JS `setTimeout` chain reflects throttling and restores
//!   normal speed when reset to 1.0.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const give_up = @import("give_up");

fn realNs() i64 {
    return @intCast(platform.monotonicNow().ns);
}

fn spinNs(duration_ns: i64) void {
    const start = realNs();
    while (realNs() - start < duration_ns) {}
}

test "EventLoop setCpuThrottlingRate defaults to 1.0 and clamps <= 1.0 and NaN" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;

    try testing.expectEqual(@as(f64, 1.0), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(4.0);
    try testing.expectEqual(@as(f64, 4.0), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(2.5);
    try testing.expectEqual(@as(f64, 2.5), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(0.5);
    try testing.expectEqual(@as(f64, 1.0), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(3.0);
    loop.setCpuThrottlingRate(-1.0);
    try testing.expectEqual(@as(f64, 1.0), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(3.0);
    loop.setCpuThrottlingRate(0.0);
    try testing.expectEqual(@as(f64, 1.0), loop.cpuThrottlingRate());
    loop.setCpuThrottlingRate(3.0);
    loop.setCpuThrottlingRate(std.math.nan(f64));
    try testing.expectEqual(@as(f64, 1.0), loop.cpuThrottlingRate());
}

test "EventLoop CPU throttling slows queued tasks proportionally and accumulates sub-ms debt" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const loop = browser.event_loop orelse return error.NoEventLoop;

    const SpinTask = struct {
        spin_ns: i64,
        ran: usize = 0,
        fn run(ctx: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            spinNs(self.spin_ns);
            self.ran += 1;
        }
    };

    // Only lower bounds on wall time, which host load cannot break; whether
    // the throttle paused, and how much, from its own record
    // (EventLoop.cpu_throttle_paused_ns). `throttled >= 2 x base` and
    // `reset x 2 <= throttled + 15 ms` compared two timed runs, which a
    // stalled host breaks (lane flakes4, queue 68; lesson
    // testing-a-wall-clock-upper-bound-fails-under-pool-load-assert-on-the-record).

    // Baseline: 5 tasks x 5 ms = 25 ms work at rate 1.0, no pause.
    var work: SpinTask = .{ .spin_ns = 5 * std.time.ns_per_ms };
    for (0..5) |_| loop.eventLoop().queueTask(.{ .callback = &SpinTask.run, .context = &work, .source = .internal });
    var paused_before = loop.cpu_throttle_paused_ns;
    const t0 = realNs();
    _ = loop.runOnceBlocking(0);
    const base_ns = realNs() - t0;
    try testing.expectEqual(@as(usize, 5), work.ran);
    try testing.expect(base_ns >= 20 * std.time.ns_per_ms);
    try testing.expectEqual(paused_before, loop.cpu_throttle_paused_ns);

    // Throttled 4x: 25 ms work + 75 ms throttle pause = ~100 ms. The pause
    // owed is 3 x 25 ms; a sleep's overshoot carries as credit (at most
    // 4 ms), so the throttle pays at least 71 ms of it.
    loop.setCpuThrottlingRate(4.0);
    work.ran = 0;
    for (0..5) |_| loop.eventLoop().queueTask(.{ .callback = &SpinTask.run, .context = &work, .source = .internal });
    paused_before = loop.cpu_throttle_paused_ns;
    const t1 = realNs();
    _ = loop.runOnceBlocking(0);
    const throttled_ns = realNs() - t1;
    try testing.expectEqual(@as(usize, 5), work.ran);
    try testing.expect(throttled_ns >= 85 * std.time.ns_per_ms);
    const paused_4x = loop.cpu_throttle_paused_ns - paused_before;
    if (paused_4x < 65 * std.time.ns_per_ms) std.debug.print("the throttle paused {d} ms for five 5 ms tasks at 4x, not ~75\n", .{paused_4x / std.time.ns_per_ms});
    try testing.expect(paused_4x >= 65 * std.time.ns_per_ms);

    // Burst of 50 tiny 200 us tasks (10 ms total work) at 4x: ~40 ms total,
    // confirming debt accumulation avoids sleeping once per microsecond task.
    var tiny: SpinTask = .{ .spin_ns = 200 * std.time.ns_per_us };
    for (0..50) |_| loop.eventLoop().queueTask(.{ .callback = &SpinTask.run, .context = &tiny, .source = .internal });
    const t2 = realNs();
    _ = loop.runOnceBlocking(0);
    const tiny_ns = realNs() - t2;
    try testing.expectEqual(@as(usize, 50), tiny.ran);
    try testing.expect(tiny_ns >= 28 * std.time.ns_per_ms);

    // Reset to 1.0: debt cleared, and the throttle pauses no more.
    loop.setCpuThrottlingRate(1.0);
    work.ran = 0;
    for (0..5) |_| loop.eventLoop().queueTask(.{ .callback = &SpinTask.run, .context = &work, .source = .internal });
    paused_before = loop.cpu_throttle_paused_ns;
    const t3 = realNs();
    _ = loop.runOnceBlocking(0);
    const reset_ns = realNs() - t3;
    try testing.expectEqual(@as(usize, 5), work.ran);
    try testing.expect(reset_ns >= 20 * std.time.ns_per_ms);
    try testing.expectEqual(paused_before, loop.cpu_throttle_paused_ns);
}

test "Browser JS setTimeout chain slows under EventLoop CPU throttling and restores at rate 1.0" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("data:text/html,<title>T</title>", .window);
    const loop = browser.event_loop orelse return error.NoEventLoop;

    const run_chain =
        \\window.__done = false;
        \\window.__elapsed = 0;
        \\(() => {
        \\  const start = performance.now();
        \\  let n = 0;
        \\  function step() {
        \\    const t = performance.now();
        \\    while (performance.now() - t < 8) {}
        \\    if (++n < 5) {
        \\      setTimeout(step, 0);
        \\    } else {
        \\      // Measure in a follow-up macrotask so the 5th step's throttle
        \\      // sleep has also elapsed (5 * 32 ms = ~160 ms at 4x vs ~40 ms at 1x).
        \\      setTimeout(() => {
        \\        window.__elapsed = performance.now() - start;
        \\        window.__done = true;
        \\      }, 0);
        \\    }
        \\  }
        \\  setTimeout(step, 0);
        \\})();
    ;

    const ctx = browser.current_context orelse return error.NoContext;
    const Wait = struct {
        c: @TypeOf(ctx),
        fn met(ptr: ?*anyopaque) bool {
            const self: *@This() = @ptrCast(@alignCast(ptr.?));
            const res = self.c.evaluateScriptToString("window.__done === true", testing.allocator) catch return false;
            defer testing.allocator.free(res);
            return std.mem.eql(u8, res, "true");
        }
    };
    var wait: Wait = .{ .c = ctx };

    // Warm up V8/timers (especially under TSan) so baseline does not include
    // cold script compilation latency.
    const rw = try ctx.evaluateScriptToString(run_chain, testing.allocator);
    testing.allocator.free(rw);
    _ = try browser.spinEventLoopUntil(.{ .context = &wait, .met = Wait.met }, 5_000);

    // Unthrottled baseline: ~40 ms.
    const r0 = try ctx.evaluateScriptToString(run_chain, testing.allocator);
    testing.allocator.free(r0);
    _ = try browser.spinEventLoopUntil(.{ .context = &wait, .met = Wait.met }, 5_000);
    const base_str = try ctx.evaluateScriptToString("String(window.__elapsed)", testing.allocator);
    defer testing.allocator.free(base_str);
    const base_ms = try std.fmt.parseFloat(f64, base_str);
    try testing.expect(base_ms >= 30.0);

    // 4x throttled: ~160 ms. Only lower bounds on wall time - host load can
    // only lengthen a chain - and the throttle's own record for the rest.
    loop.setCpuThrottlingRate(4.0);
    const paused_before = loop.cpu_throttle_paused_ns;
    const r1 = try ctx.evaluateScriptToString(run_chain, testing.allocator);
    testing.allocator.free(r1);
    _ = try browser.spinEventLoopUntil(.{ .context = &wait, .met = Wait.met }, 5_000);
    const thr_str = try ctx.evaluateScriptToString("String(window.__elapsed)", testing.allocator);
    defer testing.allocator.free(thr_str);
    const thr_ms = try std.fmt.parseFloat(f64, thr_str);
    try testing.expect(thr_ms >= 130.0);
    // Five 8 ms steps at 4x owe 3 x 40 ms; the throttle paid at least most of it.
    const paused_4x = loop.cpu_throttle_paused_ns - paused_before;
    if (paused_4x < 100 * std.time.ns_per_ms) std.debug.print("the throttle paused {d} ms for the 4x chain, not ~120\n", .{paused_4x / std.time.ns_per_ms});
    try testing.expect(paused_4x >= 100 * std.time.ns_per_ms);

    // Restored to 1.0: the throttle pauses no more. Asserted on its record,
    // not on the chain's wall time - a TSan verify on server1 at load 29 read
    // 41.9 ms unthrottled, 170.6 ms at 4x and 193.8 ms restored, with no
    // throttle code on the rate-1.0 path (lane mcp3, 2026-11-27).
    loop.setCpuThrottlingRate(1.0);
    const paused_restored = loop.cpu_throttle_paused_ns;
    const r2 = try ctx.evaluateScriptToString(run_chain, testing.allocator);
    testing.allocator.free(r2);
    _ = try browser.spinEventLoopUntil(.{ .context = &wait, .met = Wait.met }, 5_000);
    const rst_str = try ctx.evaluateScriptToString("window.__done === true", testing.allocator);
    defer testing.allocator.free(rst_str);
    try testing.expectEqualStrings("true", rst_str);
    try testing.expectEqual(paused_restored, loop.cpu_throttle_paused_ns);
}

// Lane mcp3, batch B (audit report C, M5): the throttle's debt is no longer
// one blocking sleep of up to 10 s on the Browser's thread. It is a wait in
// which other threads' posts - a DevTools session's message, the host's
// stop - are served, the rest of the debt carried to the next task: Chrome's
// ThreadCPUThrottler suspends the renderer's main thread in slices while
// V8 still serves the inspector's interrupting tasks
// (third_party/blink/renderer/platform/scheduler/common/thread_cpu_throttler.cc;
// core/inspector/inspector_task_runner.cc).

/// A task that turns the throttle to `rate` and runs `spin_ns` of work: the
/// loop then owes (rate - 1) x spin_ns.
const ThrottledWork = struct {
    rate: f64,
    spin_ns: i64,

    /// The rate, set by a task of its own: the loop decides whether a posted
    /// task is throttled before it runs it (runOnePosted), so the work must
    /// come in the next one.
    fn setRate(ctx: ?*anyopaque, b: *Browser) void {
        const self: *ThrottledWork = @ptrCast(@alignCast(ctx.?));
        if (b.event_loop) |loop| loop.setCpuThrottlingRate(self.rate);
    }

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        _ = b;
        const self: *ThrottledWork = @ptrCast(@alignCast(ctx.?));
        spinNs(self.spin_ns);
    }

    /// Post the rate, then the work.
    fn post(self: *ThrottledWork, host: *browser_mod.BrowserHost) bool {
        return host.post(self, setRate, drop) and host.post(self, run, drop);
    }

    fn drop(ctx: ?*anyopaque) void {
        _ = ctx;
    }
};

/// runtime.BrowserPause's test-build record of the throttle's pauses (this
/// suite does not import runtime; the host's field names the type).
const ThrottleRecord = std.meta.Child(std.meta.Child(@FieldType(browser_mod.BrowserHost, "pause"))).ThrottleRecord;

/// The CPU throttle's pauses of `host`'s Browser report to `record` from now
/// on, set on the Browser's thread. `record` must outlive the Browser.
fn recordThrottle(host: *browser_mod.BrowserHost, record: *ThrottleRecord) !void {
    const Set = struct {
        host: *browser_mod.BrowserHost,
        record: *ThrottleRecord,
        fn run(ctx: ?*anyopaque, b: *Browser) void {
            _ = b;
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            self.host.pause.?.throttle_record = self.record;
        }
    };
    var set: Set = .{ .host = host, .record = record };
    try host.call(&set, Set.run);
}

/// 200 ms of work at 51x: 10 s owed, the most the loop carries
/// (EventLoop.max_throttle_debt_ns) - far past any stall between the test's
/// steps, so the pause is still paying it when the test acts.
const owed_rate = 51.0;

/// Post the throttled work and wait until the loop's pause began to wait on
/// its debt (the record's `wait`), with only a give-up: ORDER, counted, not
/// a sleep that bets the pause has begun (lane count1).
fn startDebt(host: *browser_mod.BrowserHost, record: *ThrottleRecord) !void {
    try recordThrottle(host, record);
    var work: ThrottledWork = .{ .rate = owed_rate, .spin_ns = 200 * std.time.ns_per_ms };
    try testing.expect(work.post(host));
    const deadline: give_up.Deadline = .default();
    while (record.count(.wait) == 0) {
        try deadline.check("the throttle's pause on its debt");
        platform.sleepThread(std.time.ns_per_ms);
    }
}

test "CPU throttling: a session message posted while the loop pays its debt runs at once, not after the debt" {
    var record: ThrottleRecord = .{};
    const host = try browser_mod.BrowserHost.start(testing.allocator, .{ .snapshot_path = "" });
    defer host.stop();
    try startDebt(host, &record);

    const Message = struct {
        ran: std.atomic.Value(bool) = .init(false),
        /// The loop's debt as the message ran: still owed while the pause
        /// pays it, paid once the pause has ended.
        debt_ns: std.atomic.Value(i64) = .init(0),
        fn run(ctx: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            if (b.event_loop) |loop| self.debt_ns.store(loop.cpu_throttle_debt_ns, .release);
            self.ran.store(true, .release);
        }
        fn drop(ctx: ?*anyopaque) void {
            _ = ctx;
        }
    };
    var message: Message = .{};
    try testing.expect(host.postSessionMessage(&message, Message.run, Message.drop));
    const deadline: give_up.Deadline = .default();
    while (!message.ran.load(.acquire)) {
        try deadline.check("the session message posted during the debt");
        platform.sleepThread(std.time.ns_per_ms);
    }
    // It ran inside the pause: the debt still owed, the pause not ended at
    // its deadline.
    const debt_ms = @divTrunc(message.debt_ns.load(.acquire), std.time.ns_per_ms);
    if (debt_ms <= 0 or record.count(.deadline) != 0) {
        std.debug.print("the session message ran with {d} ms of the debt owed, after {d} pauses ended at their deadline\n", .{ debt_ms, record.count(.deadline) });
        return error.SessionMessageWaitedForTheDebt;
    }
}

test "CPU throttling: stopping the host while the loop pays its debt ends the pause, not the debt's deadline" {
    var record: ThrottleRecord = .{};
    const host = try browser_mod.BrowserHost.start(testing.allocator, .{ .snapshot_path = "" });
    startDebt(host, &record) catch |err| {
        host.stop();
        return err;
    };
    host.stop();
    // The stop interrupted the pause (BrowserPause.interruptThrottle; the
    // flag stays, so every pause after it ends at once too); the 10 s debt
    // never reached its deadline. A stop that waited for the debt returns
    // only once it has.
    try testing.expect(record.count(.interrupted) >= 1);
    try testing.expectEqual(@as(u32, 0), record.count(.deadline));
}
