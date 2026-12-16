//! BrowserHost.endPages: a host ends its Browser's pages for good, as a
//! browser terminates its renderer processes at shutdown (GH #161, lane
//! idle2). Chrome never waits for a page's script then: each renderer process
//! is terminated (content/browser/child_process_launcher.cc,
//! ~ChildProcessLauncher -> ForceNormalProcessTerminationSync:
//! process.Terminate(RESULT_CODE_NORMAL_EXIT), not a crash; chromium
//! 354778f756b8).
//!
//! Each test COUNTS the page's callbacks that start after endPages (each
//! logs as it starts) and checks what the host says afterwards; nothing is
//! timed. The pages never yield on their own: a stop command queued behind
//! them would wait for ever.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const developer_console = Browser.developer_console;
const give_up = @import("give_up");

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

/// Counts the page's "tick" messages, on the Browser's thread.
const Ticks = struct {
    count: std.atomic.Value(u32) = .init(0),

    fn report(context: *anyopaque, message: *const developer_console.Message) void {
        const self: *Ticks = @ptrCast(@alignCast(context));
        if (std.mem.indexOf(u8, message.text, "tick") != null) _ = self.count.fetchAdd(1, .acq_rel);
    }

    fn read(self: *Ticks) u32 {
        return self.count.load(.acquire);
    }
};

/// Attach `ticks` as the Browser's developer console and open `url` in its
/// first tab.
fn openCounting(host: *BrowserHost, ticks: *Ticks, url: []const u8) !void {
    const Open = struct {
        ticks: *Ticks,
        url: []const u8,
        err: ?anyerror = null,
        fn run(ctx: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            b.attachDeveloperConsole(.{ .context = self.ticks, .report = Ticks.report }) catch |e| {
                self.err = e;
                return;
            };
            const id = b.hostTraversableId() orelse {
                self.err = error.NoFirstTab;
                return;
            };
            b.navigateTraversable(id, self.url) catch |e| {
                self.err = e;
            };
        }
    };
    var open: Open = .{ .ticks = ticks, .url = url };
    try host.call(&open, Open.run);
    if (open.err) |e| return e;
}

/// Until the page has started `n` callbacks (the give-up turns a page that
/// never ran into a failure).
fn waitForTicks(ticks: *Ticks, n: u32) !void {
    const deadline: give_up.Deadline = .default();
    while (ticks.read() < n) {
        if (deadline.expired()) return error.PageNeverRan;
        try testing.io.sleep(.fromMilliseconds(10), .awake);
    }
}

fn nothing(_: ?*anyopaque, _: *Browser) void {}

/// endPages, then the host's end: the callbacks that started after it.
fn endAndCount(host: *BrowserHost, ticks: *Ticks) !u32 {
    const before = ticks.read();
    host.endPages();
    // The Browser ends on its own thread, by itself: no command is needed.
    host.waitEnded();
    const after = ticks.read() - before;
    if (after > 1) std.debug.print("{d} of the page's callbacks started after endPages ({d} before it)\n", .{ after, before });
    // Ended without a crash: a shutdown is never announced as one.
    try testing.expectEqual(@as(?Browser.CrashReason, null), host.crashReason());
    // Every command after it is dropped.
    try testing.expectError(error.BrowserGone, host.call(null, nothing));
    return after;
}

/// A loop of 20 million steps, about 20-40 ms of script with no clock.
const busy = "function busy(){let x=0;for(let i=0;i<2e7;i++)x+=i;return x}";

test "endPages ends a page whose microtasks queue themselves for ever: none of its callbacks starts after it, and the Browser ends without a crash" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const host = try BrowserHost.start(gpa.allocator(), .{});
    defer host.stop();
    var ticks: Ticks = .{};
    // One microtask checkpoint that never ends: each microtask queues the
    // next. A stop command waits behind it for ever, and an abort waits for
    // the checkpoint's end (GH #130).
    try openCounting(host, &ticks, "data:text/html,<script>" ++ busy ++
        "setTimeout(()=>{(async()=>{for(;;){console.log('tick');busy();await null}})()},0)</script>");
    try waitForTicks(&ticks, 3);
    try testing.expect(try endAndCount(host, &ticks) <= 1);
}

test "endPages ends a page with hundreds of busy tasks queued: none of them starts after it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const host = try BrowserHost.start(gpa.allocator(), .{});
    defer host.stop();
    var ticks: Ticks = .{};
    // 400 timers due at once and a message to itself per callback: the
    // thread runs one busy task after another for seconds.
    try openCounting(host, &ticks, "data:text/html,<script>" ++ busy ++
        "const c=new MessageChannel();c.port1.onmessage=()=>{console.log('tick');busy();c.port2.postMessage(0)};" ++
        "for(let n=0;n<400;n++)setTimeout(()=>{console.log('tick');busy()},0);c.port2.postMessage(0)</script>");
    try waitForTicks(&ticks, 3);
    try testing.expect(try endAndCount(host, &ticks) <= 1);
}

/// A timer whose callback runs at least 60 ms - past the 50 ms of a long
/// animation frame (Long Animation Frames §3.2.1, dom.frame_timing
/// .long_frame_threshold_ms) - says so, and never returns. It is queued from
/// an animation frame callback, so it runs after that rendering update with
/// none coming (no callback or frame request left): its frame ends with the
/// task ("record task end time" step 8), not at a rendering update a killed
/// agent never reaches. The data: URL keeps each line break as %0A: the URL
/// parser drops raw ones.
const long_frame_page =
    \\data:text/html,<script>requestAnimationFrame(()=>setTimeout(()=>{console.log('tick');%0A
    \\// wall-clock: lower bound: the callback must outlast a long animation frame's 50 ms, which load only lengthens%0A
    \\const t0=performance.now();while(performance.now()-t0<60){}%0A
    \\console.log('tick');for(;;){}},0))</script>
;

test "endPages ends a task whose script ran past a long animation frame: the Browser ends without a crash, its frame never queued" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const host = try BrowserHost.start(gpa.allocator(), .{});
    defer host.stop();
    var ticks: Ticks = .{};
    // The second tick is logged 60 ms or more into the task, which then
    // never returns: endPages kills it with the callback's script still on
    // its frame's style and layout stack - a killed agent's checkpoint never
    // finishes the pending script (HTML "perform a microtask checkpoint"
    // step 8) - and the task's end then ends a frame of 60 ms or more.
    try openCounting(host, &ticks, long_frame_page);
    try waitForTicks(&ticks, 2);
    try testing.expect(try endAndCount(host, &ticks) == 0);
}

test "endPages after the Browser has ended does nothing, and stop still returns" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const host = try BrowserHost.start(gpa.allocator(), .{});
    defer host.stop();
    host.endPages();
    host.waitEnded();
    host.endPages();
    try testing.expectEqual(@as(?Browser.CrashReason, null), host.crashReason());
}
