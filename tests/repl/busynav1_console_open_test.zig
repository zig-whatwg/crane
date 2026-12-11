//! GH #220, the browser console's path - the terminal's thread reads the
//! line and posts it to the Browser's loop, as on a real terminal
//! (tools/repl.zig `Terminal`): `.open` is the address bar
//! (Browser.navigateTraversable, user involvement "browser UI").
//!
//! - From a page that keeps the agent's thread busy with tasks that each
//!   return, the new page loads within one queue of the old page's tasks and
//!   two tasks (the line and the response each wait for the task running
//!   then; the commit's task waits its turn), and a second for a loaded host
//!   (tests/devtools/busynav1_busy_page_navigation_test.zig has Chrome's
//!   numbers and the design). Before the fix the line, the navigation's
//!   response and its commit each waited behind the page's queued tasks.
//! - From a page whose script never yields, the script is stopped once it
//!   has held the thread for BrowserHost.navigate_hang_ms, and the new page
//!   loads ([ruling busynav1-1]: Firefox cancels a tab's content script when
//!   the user navigates it away, dom.ipc.cancel_content_js_when_navigating;
//!   Chrome's cross-site navigation leaves the busy renderer behind). Before
//!   the fix the line never ran.
//!
//! The pages are busynav1_site.zig's.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const engine = @import("engine");
const repl = @import("repl");
const Console = repl.Console;
const Terminal = repl.Terminal;
const clock = @import("clock");
const Site = @import("busynav1_site.zig").Site;

/// A pipe the test writes the console's input into.
const Pipe = struct {
    read: std.posix.fd_t,
    write: std.posix.fd_t,

    fn open() !Pipe {
        var fds: [2]std.posix.fd_t = undefined;
        if (std.c.pipe(&fds) != 0) return error.PipeFailed;
        return .{ .read = fds[0], .write = fds[1] };
    }

    fn send(self: *Pipe, text: []const u8) !void {
        var rest = text;
        while (rest.len > 0) {
            const n = std.c.write(self.write, rest.ptr, rest.len);
            if (n <= 0) return error.WriteFailed;
            rest = rest[@intCast(n)..];
        }
    }

    fn close(self: *Pipe) void {
        if (self.write >= 0) _ = std.c.close(self.write);
        _ = std.c.close(self.read);
    }
};

/// Stops a script that would hold the test's thread past `after_ms`, so a
/// console that never runs the line fails instead of hanging; says whether
/// it had to.
const Watchdog = struct {
    browser: *Browser,
    after_ms: i64,
    done: std.atomic.Value(bool) = .init(false),
    fired: std.atomic.Value(bool) = .init(false),

    fn run(self: *Watchdog) void {
        const start = clock.monotonicMillis();
        while (!self.done.load(.acquire)) {
            if (clock.monotonicMillis() - start >= self.after_ms) {
                self.fired.store(true, .release);
                if (comptime engine.capabilities.script_abort != .unsupported) {
                    if (self.browser.getAgent()) |agent| engine.abortRunningScript(agent);
                }
            }
            std.Io.sleep(std.testing.io, .fromMilliseconds(50), .awake) catch {};
        }
    }
};

/// Types the line `send_after_ms` after it starts, from its own thread - as
/// a user types while the page runs - and says when.
const Typist = struct {
    pipe: *Pipe,
    line: []const u8,
    send_after_ms: u64,
    sent_at: std.atomic.Value(i64) = .init(0),
    failed: bool = false,

    fn run(self: *Typist) void {
        std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(self.send_after_ms)), .awake) catch {};
        self.sent_at.store(clock.monotonicMillis(), .release);
        self.pipe.send(self.line) catch {
            self.failed = true;
        };
    }
};

/// The console on `from`, its page left running for `run_ms`; then `.open
/// /other.html` typed `send_after_ms` later through the terminal: how long
/// from the line until "Navigated to" printed, and whether the watchdog had
/// to stop a script.
fn openAwayFrom(from: []const u8, run_ms: u64, send_after_ms: u64) !struct { took: i64, watchdog_fired: bool } {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    const start_url = try site.url(testing.allocator, from);
    defer testing.allocator.free(start_url);
    const other = try site.url(testing.allocator, "/other.html");
    defer testing.allocator.free(other);

    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    var output: std.Io.Writer.Allocating = .init(testing.allocator);
    defer output.deinit();
    var console = Console.init(testing.allocator, browser, &output.writer);
    defer console.deinit();
    console.load_timeout_ms = 30_000;
    console.open(start_url);
    try console.runUntilReady();
    // The page runs, as it does while the console waits for input. (A page
    // that never yields starts its loop in the spin below, with the line
    // already on its way.)
    if (run_ms > 0) {
        const Never = struct {
            fn met(_: *anyopaque) bool {
                return false;
            }
        };
        var nothing: u8 = 0;
        _ = try browser.spinEventLoopUntil(.{ .context = &nothing, .met = Never.met }, run_ms);
    }

    var pipe = try Pipe.open();
    defer pipe.close();
    var terminal = try Terminal.init(testing.allocator, testing.io, &console, browser, .{ .handle = pipe.read, .flags = .{ .nonblocking = false } }, &output.writer);
    defer terminal.deinit();
    try terminal.start();
    defer terminal.stop();
    var watchdog: Watchdog = .{ .browser = browser, .after_ms = 15_000 };
    const watchdog_thread = try std.Thread.spawn(.{}, Watchdog.run, .{&watchdog});
    defer {
        watchdog.done.store(true, .release);
        watchdog_thread.join();
    }
    console.begin();

    const navigated = try std.fmt.allocPrint(testing.allocator, "Navigated to {s} (200)\n", .{other});
    defer testing.allocator.free(navigated);
    const line = try std.fmt.allocPrint(testing.allocator, ".open {s}\n", .{other});
    defer testing.allocator.free(line);
    var typist: Typist = .{ .pipe = &pipe, .line = line, .send_after_ms = send_after_ms };
    const typist_thread = try std.Thread.spawn(.{}, Typist.run, .{&typist});
    const Printed = struct {
        console: *Console,
        output: *std.Io.Writer.Allocating,
        text: []const u8,
        fn met(context: *anyopaque) bool {
            const goal: *@This() = @ptrCast(@alignCast(context));
            goal.console.poll();
            std.Io.Threaded.mutexLockUncancelable(&goal.console.out_mutex);
            defer std.Io.Threaded.mutexUnlock(&goal.console.out_mutex);
            return std.mem.indexOf(u8, goal.output.written(), goal.text) != null;
        }
    };
    var printed: Printed = .{ .console = &console, .output = &output, .text = navigated };
    const outcome = try browser.spinEventLoopUntil(.{ .context = &printed, .met = Printed.met }, 40_000);
    const printed_at = clock.monotonicMillis();
    typist_thread.join();
    if (typist.failed) return error.TestLineNotSent;
    const took = printed_at - typist.sent_at.load(.acquire);
    const fired = watchdog.fired.load(.acquire);
    watchdog.done.store(true, .release);
    if (outcome != .met) {
        std.debug.print("never printed {s} in {d} ms; printed:\n{s}\n", .{ navigated, took, output.written() });
        return error.TestNotPrinted;
    }
    try pipe.send(".exit\n");
    _ = try browser.spinEventLoopUntil(.{ .context = &console, .met = Console.exitGoal }, 20_000);
    return .{ .took = took, .watchdog_fired = fired };
}

test "busy page: .open, read by the terminal, navigates away from a page whose every task runs 500 ms, and the new page loads within one queue and two tasks" {
    const r = try openAwayFrom("/heavy.html", 1_500, 0);
    if (r.took > 4_000) std.debug.print(".open took {d} ms\n", .{r.took});
    try testing.expect(!r.watchdog_fired);
    try testing.expect(r.took <= 4_000);
}

test "hung page: .open, read by the terminal, stops the script of a page that never yields, and the new page loads" {
    // The line comes once the page's script is looping (from 50 ms after
    // its load, while the console waits for input).
    const r = try openAwayFrom("/hang.html", 0, 500);
    if (r.watchdog_fired or r.took > 6_000) std.debug.print(".open took {d} ms; the test's watchdog stopped the script: {}\n", .{ r.took, r.watchdog_fired });
    try testing.expect(!r.watchdog_fired);
    try testing.expect(r.took <= 6_000);
}
