//! The daemon's shutdown is bounded however busy its page is (GH #161, lane
//! idle2).
//!
//! The report: with a page's script saturating the agent thread, crane's
//! daemon took 16-42 s to exit on SIGINT, once over 20 s (and was killed).
//! Its end stopped the MCP and DevTools servers - each DevTools session's
//! uninstall waiting behind the page's tasks, aborting one script per 20 ms
//! round - then let the logger go of the Browser (a command that waited
//! behind every queued task, no abort at all), then stopped the Browser (one
//! abort, then a stop command behind the page's queued tasks and due
//! timers). Chrome never waits for a page at its end: headless Chrome's
//! SIGINT handler destroys its browser contexts on the UI thread
//! (headless/lib/browser/headless_browser_main_parts_posix.cc,
//! BrowserShutdownHandler -> HeadlessBrowserImpl::Shutdown) and every
//! renderer process is terminated, its script with it
//! (content/browser/child_process_launcher.cc, ~ChildProcessLauncher ->
//! ForceNormalProcessTerminationSync: process.Terminate; chromium
//! 354778f756b8).
//!
//! The test COUNTS the page's callbacks that start after the shutdown began
//! (each logs as it starts, before its busy work): the shutdown is bounded
//! when none runs after it, whatever the page has queued. The daemon's own
//! sequence is crane.stopServing, then Logger.detach and BrowserHost.stop,
//! as serveDaemon runs them.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const browser_mod = @import("browser");
const devtools = @import("devtools");
const give_up = @import("give_up");

/// A page whose queued work holds its Browser's thread for seconds: 400
/// timer callbacks due at once, each logging "tick" as it starts and then
/// running a loop of 20 million steps (about 20-40 ms), never yielding
/// between them. No clock: the work is counted in steps.
const busy_page = "data:text/html,<script>" ++
    "function busy(){let x=0;for(let i=0;i<2e7;i++)x+=i;return x}" ++
    "for(let n=0;n<400;n++)setTimeout(()=>{console.log('tick');busy()},0);" ++
    "</script>";

/// How many "tick" lines the logger has written.
fn ticks(logger: *crane.Logger, out: *std.Io.Writer.Allocating) usize {
    std.Io.Threaded.mutexLockUncancelable(&logger.mutex);
    defer std.Io.Threaded.mutexUnlock(&logger.mutex);
    return std.mem.count(u8, out.written(), "[console.log] tick");
}

test "the daemon's shutdown ends a page that saturates its Browser's thread: none of the page's queued callbacks starts after it" {
    if (!devtools.enabled) return error.SkipZigTest;
    const host = try browser_mod.BrowserHost.start(testing.allocator, .{});
    var host_stopped = false;
    defer if (!host_stopped) host.stop();

    const dt_server = try devtools.Server.start(testing.allocator, .{ .port = 0, .default_host = host });
    var dt_stopped = false;
    defer if (!dt_stopped) dt_server.stop();
    const http_srv = try devtools.mcp.http.HttpServer.start(testing.allocator, dt_server, .{ .host = "127.0.0.1", .port = 0 });
    var http_stopped = false;
    defer if (!http_stopped) http_srv.stop();

    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var logger = crane.Logger.init(testing.allocator, &out.writer);
    try logger.attach(host);
    var detached = false;
    defer if (!detached) logger.detach(host);

    const Nav = struct {
        err: ?anyerror = null,
        fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            const id = b.hostTraversableId() orelse return;
            b.navigateTraversable(id, busy_page) catch |e| {
                self.err = e;
            };
        }
    };
    var nav: Nav = .{};
    try host.call(&nav, Nav.run);
    if (nav.err) |e| return e;

    // The page is busy: its callbacks have begun.
    const deadline: give_up.Deadline = .default();
    while (ticks(&logger, &out) < 3) {
        if (deadline.expired()) return error.PageNeverRan;
        try testing.io.sleep(.fromMilliseconds(10), .awake);
    }

    // The daemon's end, in serveDaemon's order.
    const before = ticks(&logger, &out);
    var servers: crane.Servers = .{ .mcp = http_srv, .devtools = dt_server, .announce_cdp = true };
    http_stopped = true;
    dt_stopped = true;
    crane.stopServing(&logger, host, &servers);
    logger.detach(host);
    detached = true;
    host.stop();
    host_stopped = true;

    const after = ticks(&logger, &out) - before;
    if (after > 1) std.debug.print("{d} of the page's callbacks started after the shutdown began ({d} before it)\n", .{ after, before });
    try testing.expect(after <= 1);
}
