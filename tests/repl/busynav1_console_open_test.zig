//! GH #220, the browser console's path - the terminal's thread reads the
//! line and posts it to the Browser's loop, as on a real terminal
//! (tools/repl.zig `Terminal`): `.open` is the address bar
//! (Browser.navigateTraversable, user involvement "browser UI").
//!
//! - From a page that keeps the agent's thread busy with tasks that each
//!   return, neither the line nor the navigation's response waits for the
//!   page's queued tasks - each waits only for the task running when it
//!   came - and the commit's task waits its turn behind them, one queue at
//!   most (tests/devtools/busynav1_busy_page_navigation_test.zig has
//!   Chrome's numbers and the design). Before the fix the line, the
//!   navigation's response and its commit each waited behind the page's
//!   queued tasks.
//! - From a page whose script never yields, the script is stopped once it
//!   has held the thread for BrowserHost.navigate_hang_ms, and the new page
//!   loads ([ruling busynav1-1]: Firefox cancels a tab's content script when
//!   the user navigates it away, dom.ipc.cancel_content_js_when_navigating;
//!   Chrome's cross-site navigation leaves the busy renderer behind). The
//!   stopped task is the old page's last. Before the fix the line never ran.
//!
//! HOW THE TESTS MEASURE (GH #453, [rulings flk453-1, flk453-2, tests-1]):
//! never in time. Every task of the pages logs its start to the console,
//! which prints it into the console's output on the Browser's thread
//! (Console.reportMessage); a listener of the Browser's (host_events) writes
//! the navigation's milestones into the same output on the same thread. The
//! output is one stream in the order the Browser made it, and each claim is
//! a count of the page's tasks between two of its marks. The line is typed
//! as chain 0's task starts, the first task of a round of the page's queue.
//! Wall time only bounds how long the test waits before it gives up.
//!
//! The pages are busynav1_site.zig's.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const host_events = browser_mod.host_events;
const engine = @import("engine");
const repl = @import("repl");
const Console = repl.Console;
const Terminal = repl.Terminal;
const clock = @import("clock");
const site_mod = @import("busynav1_site.zig");
const Site = site_mod.Site;

/// How long the test waits for anything before it gives up: never a claim
/// about how long a navigation takes.
const guard_ms: i64 = 30_000;

/// At most how many of the busy page's tasks start while the line, or the
/// navigation's response, waits: the claim is one (the task running when it
/// came); the rest is margin for counts - a thread outside the Browser's
/// (the terminal's, the network's) that comes late adds tasks without
/// changing any order - below the `heavy_chains - 1` or more a step that
/// waits for the page's queue counts from chain 0 ([ruling flk453-2]).
const leg_bound: u32 = 5;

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

/// Stops a script that would hold the test's thread past the give-up, so a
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

/// A copy of the console's output from `from` on, taken under its lock (the
/// terminal's thread writes there too). OWNED.
fn copyOutput(console: *Console, output: *std.Io.Writer.Allocating, from: usize) ![]u8 {
    std.Io.Threaded.mutexLockUncancelable(&console.out_mutex);
    defer std.Io.Threaded.mutexUnlock(&console.out_mutex);
    return testing.allocator.dupe(u8, output.written()[from..]);
}

/// How many times chain 0's task has started in `text`.
fn chainZeroStarts(text: []const u8) u32 {
    const line = std.fmt.comptimePrint("{s} 0\n", .{site_mod.task_log});
    return @intCast(std.mem.count(u8, text, line));
}

/// Types the line, from its own thread - as a user types while the page
/// runs - as soon as chain 0's task has started `zeros` times in the
/// output, and says where the output stood then: everything before that
/// came before the line.
const Typist = struct {
    pipe: *Pipe,
    console: *Console,
    output: *std.Io.Writer.Allocating,
    line: []const u8,
    zeros: u32,
    sent_at: std.atomic.Value(usize) = .init(0),
    failed: bool = false,

    fn run(self: *Typist) void {
        const deadline = clock.monotonicMillis() + guard_ms;
        while (true) {
            std.Io.Threaded.mutexLockUncancelable(&self.console.out_mutex);
            const text = self.output.written();
            const seen = chainZeroStarts(text) >= self.zeros;
            if (seen) self.sent_at.store(text.len, .release);
            std.Io.Threaded.mutexUnlock(&self.console.out_mutex);
            if (seen) break;
            if (clock.monotonicMillis() >= deadline) {
                self.failed = true;
                return;
            }
            std.Io.sleep(std.testing.io, .fromMilliseconds(2), .awake) catch {};
        }
        self.pipe.send(self.line) catch {
            self.failed = true;
        };
    }
};

/// A listener of the Browser's: the milestones of the navigation to
/// /other.html written into the console's output as lines (`@started`,
/// `@ready`, `@committed`, and `@load` for any load), on the Browser's
/// thread, among the page's console messages.
const Marks = struct {
    console: *Console,
    output: *std.Io.Writer.Allocating,
    const to = "/other.html";

    fn onEvent(context: *anyopaque, event: *const host_events.Event) void {
        const self: *Marks = @ptrCast(@alignCast(context));
        const milestone = switch (event.*) {
            .navigation => |m| m,
            else => return,
        };
        const mark: []const u8 = switch (milestone.event) {
            .started => |e| if (std.mem.endsWith(u8, e.url, to)) "@started\n" else return,
            .ready_to_commit => |e| if (std.mem.endsWith(u8, e.url, to)) "@ready\n" else return,
            .committed => |e| if (std.mem.endsWith(u8, e.url, to)) "@committed\n" else return,
            .load => "@load\n",
            else => return,
        };
        std.Io.Threaded.mutexLockUncancelable(&self.console.out_mutex);
        defer std.Io.Threaded.mutexUnlock(&self.console.out_mutex);
        self.output.writer.writeAll(mark) catch {};
    }
};

/// The page's tasks that started in each leg of the navigation, read from
/// the output after the line was typed.
const Legs = struct {
    /// Until the navigation started.
    command: u32 = 0,
    /// From there until its response was taken (ready to commit).
    response: u32 = 0,
    /// From there until the commit.
    commit: u32 = 0,
    /// After the commit, until a load.
    after_commit: u32 = 0,
};

fn readLegs(text: []const u8) !Legs {
    const Phase = enum { command, response, commit, after_commit };
    var phase: Phase = .command;
    var legs: Legs = .{};
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, site_mod.task_log ++ " ")) {
            switch (phase) {
                .command => legs.command += 1,
                .response => legs.response += 1,
                .commit => legs.commit += 1,
                .after_commit => legs.after_commit += 1,
            }
            continue;
        }
        const step: Phase = if (std.mem.eql(u8, line, "@started"))
            .command
        else if (std.mem.eql(u8, line, "@ready"))
            .response
        else if (std.mem.eql(u8, line, "@committed"))
            .commit
        else if (std.mem.eql(u8, line, "@load") and phase == .after_commit)
            return legs
        else
            continue;
        if (step != phase) {
            std.debug.print("the navigation's {s} came in the {s} leg ({any}):\n{s}\n", .{ @tagName(step), @tagName(phase), legs, text });
            return error.OutOfOrder;
        }
        phase = @fromBackingInt(@intCast(@backingInt(phase) + 1));
    }
    std.debug.print("the navigation did not load ({any}):\n{s}\n", .{ legs, text });
    return error.NeverLoaded;
}

/// The console on `from`; once chain 0's task has started `zeros` times,
/// `.open /other.html` typed through the terminal: the page's tasks in each
/// leg of that navigation, and whether the test's watchdog had to stop a
/// script.
fn openAwayFrom(from: []const u8, zeros: u32) !struct { legs: Legs, watchdog_fired: bool } {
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
    // The page's console messages print into the output, among the marks.
    try console.attach();
    console.load_timeout_ms = @intCast(guard_ms);
    var marks: Marks = .{ .console = &console, .output = &output };
    const listener: host_events.Listener = .{ .context = &marks, .on_event = Marks.onEvent };
    try browser.addListener(listener);
    defer browser.removeListener(listener);
    console.open(start_url);
    try console.runUntilReady();

    var pipe = try Pipe.open();
    defer pipe.close();
    var terminal = try Terminal.init(testing.allocator, testing.io, &console, browser, .{ .handle = pipe.read, .flags = .{ .nonblocking = false } }, &output.writer);
    defer terminal.deinit();
    try terminal.start();
    defer terminal.stop();
    var watchdog: Watchdog = .{ .browser = browser, .after_ms = guard_ms };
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
    // The page runs, as it does while the console waits for input, and the
    // line comes as chain 0 starts. (A page that never yields starts its
    // looping task in this spin, the line on its way once it has.)
    var typist: Typist = .{ .pipe = &pipe, .console = &console, .output = &output, .line = line, .zeros = zeros };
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
    const outcome = try browser.spinEventLoopUntil(.{ .context = &printed, .met = Printed.met }, @intCast(guard_ms + 10_000));
    typist_thread.join();
    if (typist.failed) return error.TestLineNotSent;
    const fired = watchdog.fired.load(.acquire);
    watchdog.done.store(true, .release);
    const after_line = try copyOutput(&console, &output, typist.sent_at.load(.acquire));
    defer testing.allocator.free(after_line);
    if (outcome != .met) {
        std.debug.print("never printed {s}; printed after the line:\n{s}\n", .{ navigated, after_line });
        return error.TestNotPrinted;
    }
    const legs = try readLegs(after_line);
    try pipe.send(".exit\n");
    _ = try browser.spinEventLoopUntil(.{ .context = &console, .met = Console.exitGoal, .next_look = Console.nextLook }, @intCast(guard_ms));
    return .{ .legs = legs, .watchdog_fired = fired };
}

test "busy page: .open, read by the terminal, navigates away from a page whose every task runs 500 ms: neither the line nor the response waits for the page's queued tasks, the commit waits for one queue at most, and none of the old page's tasks runs after it" {
    // Chain 0's second start: every chain has run.
    const r = try openAwayFrom("/heavy.html", 2);
    const legs = r.legs;
    const kept = legs.command <= leg_bound and legs.response <= leg_bound and legs.commit <= site_mod.heavy_chains and legs.after_commit == 0;
    if (!kept or r.watchdog_fired) std.debug.print(".open: the busy page's tasks: {d} before the navigation started (at most {d}), {d} before its response was taken (at most {d}), {d} before the commit (at most {d}), {d} after it (none); the test's watchdog stopped a script: {}\n", .{ legs.command, leg_bound, legs.response, leg_bound, legs.commit, site_mod.heavy_chains, legs.after_commit, r.watchdog_fired });
    try testing.expect(!r.watchdog_fired);
    try testing.expect(legs.command <= leg_bound);
    try testing.expect(legs.response <= leg_bound);
    try testing.expect(legs.commit <= site_mod.heavy_chains);
    try testing.expectEqual(@as(u32, 0), legs.after_commit);
}

test "hung page: .open, read by the terminal, stops the script of a page that never yields, and the new page loads; the stopped task is the old page's last" {
    // The line comes once the page's looping task has started.
    const r = try openAwayFrom("/hang.html", 1);
    const legs = r.legs;
    const tasks = legs.command + legs.response + legs.commit + legs.after_commit;
    if (r.watchdog_fired or tasks != 0) std.debug.print(".open: the old page's tasks after its stopped one: {any}; the test's watchdog stopped the script: {}\n", .{ legs, r.watchdog_fired });
    try testing.expect(!r.watchdog_fired);
    try testing.expectEqual(@as(u32, 0), tasks);
}
