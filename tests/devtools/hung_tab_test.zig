//! A tab whose script never returns does not take the browser down with it
//! (GH #130, lane cdpworker1). All of a Browser's tabs share its thread and
//! its agent. A tab's while(true) holds that thread, and before this every
//! command that needed it waited: createTarget, the closeTarget that would
//! end the tab, and even disposeBrowserContext and Server.stop, whose
//! uninstallAndWait blocked the DevTools thread itself.
//!
//! Chrome for Testing 157.0.8103.78, raw-CDP probe
//! tmp/probes/hungtab/probe2.mjs -> result-chrome-2.txt (each tab on a site
//! of its own):
//! - createTarget is answered in ~20 ms while another tab loops, and the new
//!   tab loads;
//! - closeTarget on the looping tab answers at once, and its
//!   detachedFromTarget and targetDestroyed follow ~0.5 s later; its
//!   looping Runtime.evaluate is never answered;
//! - Runtime.terminateExecution answers {} at once; the looping evaluate
//!   fails with -32000 "Execution was terminated", and the tab evaluates
//!   1+1 right after. Asked with nothing running, it ends nothing: the next
//!   evaluate runs;
//! - Page.navigate on a looping tab answers at once, and the looping
//!   evaluate fails with -32000. Cross-site, the new page loads at once (a
//!   new renderer). Same-site, it never loads while the old renderer spins.
//!
//! Crane runs every tab of a Browser on one thread, so the new page can load
//! only once the old document's script has stopped. Crane therefore aborts
//! it (HTML 8.1.4.5 "abort a running script"), as Chrome's cross-site
//! navigation outruns the old renderer and Firefox cancels content script
//! when the user navigates away (dom.ipc.cancel_content_js_when_navigating).
//! That is the issue's "done when". Tabs here come from the fixture's site
//! (f3_worker_site.zig): /page.html, /other/page.html, /data.json.
//!
//! No test here reads the time (tests/AGENTS.md, "Tests come first"; lane
//! count1). "At once" is ORDER, asserted by events: a looping script logs
//! before it loops and never returns, so an answer that comes after its log
//! came while it held the thread; a script that must be running when a
//! command arrives waits in an alert the test answers. Every wait ends on
//! its event, or fails at the give-up limit (module give_up) - a hang's
//! bound, never a bound under test.

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");
const platform = @import("platform");
const browser_mod = @import("browser");
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const LeakChecked = fixture.LeakChecked;
const Parsed = std.json.Parsed(std.json.Value);

/// A script that logs "looping", then never returns (`startLoop`).
const forever = "{\"expression\":\"console.log('looping'); while (true) {}\"}";

/// The pause between two evaluations of `evaluateUntil`: a poll's pace,
/// never a wait for work to happen.
fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

/// The answer to command `id` if it is queued now. OWNED, or null.
fn takeQueuedAnswer(fx: *Fixture, id: i64) !?Parsed {
    const client = fx.client.?;
    var prefix_buffer: [32]u8 = undefined;
    const prefix = try std.fmt.bufPrint(&prefix_buffer, "{{\"id\":{d},", .{id});
    for (client.queued.items, 0..) |text, i| {
        if (!std.mem.startsWith(u8, text, prefix)) continue;
        const owned = client.queued.orderedRemove(i);
        defer fx.allocator.free(owned);
        return try std.json.parseFromSlice(std.json.Value, fx.allocator, owned, .{});
    }
    return null;
}

/// The answer to command `id` once it comes, or null once `deadline` (a
/// give-up limit) has passed: each round is a DevTools-thread round trip
/// (Browser.getVersion), never a wait on a Browser's thread. OWNED.
fn answerBy(fx: *Fixture, id: i64, deadline: *const give_up.Deadline) !?Parsed {
    while (true) {
        if (try takeQueuedAnswer(fx, id)) |answer| return answer;
        if (deadline.expired()) return null;
        const r = try fx.call("Browser.getVersion", "{}", "");
        r.deinit();
    }
}

/// The answer to command `id` if it has come by the end of one more
/// DevTools-thread round trip - no wait for it. OWNED, or null.
fn takeAnswer(fx: *Fixture, id: i64) !?Parsed {
    if (try takeQueuedAnswer(fx, id)) |answer| return answer;
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    return takeQueuedAnswer(fx, id);
}

/// The answer to `id`, or the test fails naming `what` at the give-up
/// limit.
fn expectAnswer(fx: *Fixture, id: i64, what: []const u8) !Parsed {
    const deadline: give_up.Deadline = .default();
    return (try answerBy(fx, id, &deadline)) orelse {
        std.debug.print("{s}: no answer by the give-up limit ({d} ms)\n", .{ what, give_up.default_ms });
        return error.GaveUp;
    };
}

/// Command `id` - a script that never returns by itself - has no answer:
/// what came before this came while it ran.
fn expectStillRunning(fx: *Fixture, id: i64, what: []const u8) !void {
    const answer = (try takeAnswer(fx, id)) orelse return;
    defer answer.deinit();
    std.debug.print("{s} was answered, so it no longer ran: {f}\n", .{ what, std.json.fmt(answer.value, .{}) });
    return error.ScriptEnded;
}

/// What an event must carry besides its method and session.
const EventFilter = struct {
    /// params.targetId (any when null).
    target_id: ?[]const u8 = null,
    /// A console call's first argument, params.args[0].value (any when
    /// null).
    first_arg: ?[]const u8 = null,
};

fn eventMatches(value: std.json.Value, method: []const u8, session: []const u8, filter: EventFilter) bool {
    if (!std.mem.eql(u8, cdp.stringAt(value, "method") orelse "", method)) return false;
    if (!std.mem.eql(u8, cdp.stringAt(value, "sessionId") orelse "", session)) return false;
    if (filter.target_id) |want| if (!std.mem.eql(u8, cdp.stringAt(value, "params.targetId") orelse "", want)) return false;
    if (filter.first_arg) |want| {
        const args = cdp.at(value, "params.args") orelse return false;
        if (args != .array or args.array.items.len == 0) return false;
        if (!std.mem.eql(u8, cdp.stringAt(args.array.items[0], "value") orelse "", want)) return false;
    }
    return true;
}

/// The next `method` event on `session` that `filter` matches, or the test
/// fails naming `what` at the give-up limit. OWNED.
fn expectEvent(fx: *Fixture, method: []const u8, session: []const u8, filter: EventFilter, what: []const u8) !Parsed {
    const client = fx.client.?;
    const deadline: give_up.Deadline = .default();
    while (true) {
        var i: usize = 0;
        while (i < client.queued.items.len) : (i += 1) {
            const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, client.queued.items[i], .{});
            if (eventMatches(parsed.value, method, session, filter)) {
                fx.allocator.free(client.queued.orderedRemove(i));
                return parsed;
            }
            parsed.deinit();
        }
        try deadline.check(what);
        const r = try fx.call("Browser.getVersion", "{}", "");
        r.deinit();
    }
}

/// The console call on `session` whose first argument is `text`: the
/// script that made it is running (V8's inspector sends it as it is made,
/// v8_wrapper.cpp's Channel::sendNotification). Runtime.enable on
/// `session` first.
fn expectLog(fx: *Fixture, session: []const u8, text: []const u8) !void {
    const logged = try expectEvent(fx, "Runtime.consoleAPICalled", session, .{ .first_arg = text }, text);
    logged.deinit();
}

/// `forever` on `session`, once it runs: its evaluate's id (never
/// answered unless something ends the loop).
fn startLoop(fx: *Fixture, session: []const u8) !i64 {
    try fx.ok("Runtime.enable", "{}", session);
    const id = try fx.sendOnly("Runtime.evaluate", forever, session);
    try expectLog(fx, session, "looping");
    return id;
}

/// The alert a script of `session`'s opened: it waits there, running
/// nothing, until the test answers it (Page.handleJavaScriptDialog).
/// Page.enable on `session` first.
fn expectDialog(fx: *Fixture, session: []const u8) !void {
    const opening = try expectEvent(fx, "Page.javascriptDialogOpening", session, .{}, "Page.javascriptDialogOpening");
    opening.deinit();
}

fn targetParams(buffer: []u8, key: []const u8, value: []const u8) ![]const u8 {
    return std.fmt.bufPrint(buffer, "{{\"{s}\":\"{s}\"}}", .{ key, value });
}

/// A tab the browser session made with Target.createTarget, and its flat
/// session.
const Tab = struct {
    target_buffer: [64]u8 = undefined,
    target_len: usize = 0,
    session_buffer: [64]u8 = undefined,
    session_len: usize = 0,

    fn target(self: *const Tab) []const u8 {
        return self.target_buffer[0..self.target_len];
    }

    fn session(self: *const Tab) []const u8 {
        return self.session_buffer[0..self.session_len];
    }

    fn setTarget(self: *Tab, id: []const u8) void {
        @memcpy(self.target_buffer[0..id.len], id);
        self.target_len = id.len;
    }

    /// Attach to it (flat).
    fn attach(self: *Tab, fx: *Fixture) !void {
        var params_buffer: [160]u8 = undefined;
        const id = try fx.sendOnly("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{self.target()}), "");
        const attached = try expectAnswer(fx, id, "Target.attachToTarget");
        defer attached.deinit();
        const s = cdp.stringAt(attached.value, "result.sessionId") orelse return error.AttachRefused;
        @memcpy(self.session_buffer[0..s.len], s);
        self.session_len = s.len;
    }
};

/// Target.createTarget for `path` of the site (in `context` when given),
/// once answered.
fn createTab(fx: *Fixture, path: []const u8, context: ?[]const u8) !Tab {
    var url_buffer: [96]u8 = undefined;
    const url = try fx.url(&url_buffer, path);
    var params_buffer: [256]u8 = undefined;
    const params = if (context) |c|
        try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ url, c })
    else
        try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{url});
    const id = try fx.sendOnly("Target.createTarget", params, "");
    const created = try expectAnswer(fx, id, "Target.createTarget");
    defer created.deinit();
    var tab: Tab = .{};
    tab.setTarget(cdp.stringAt(created.value, "result.targetId") orelse return error.CreateRefused);
    return tab;
}

/// `expression` evaluated on `session` until it is `expected`, or the test
/// fails at the give-up limit.
fn evaluateUntil(fx: *Fixture, session: []const u8, expression: []const u8, expected: []const u8) !void {
    var params_buffer: [256]u8 = undefined;
    const params = try std.fmt.bufPrint(&params_buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{expression});
    const deadline: give_up.Deadline = .default();
    var last_buffer: [512]u8 = undefined;
    var last: []const u8 = "no answer";
    while (true) {
        const id = try fx.sendOnly("Runtime.evaluate", params, session);
        if (try answerBy(fx, id, &deadline)) |answer| {
            defer answer.deinit();
            if (std.mem.eql(u8, cdp.stringAt(answer.value, "result.result.value") orelse "", expected)) return;
            last = std.fmt.bufPrint(&last_buffer, "{f}", .{std.json.fmt(answer.value, .{})}) catch "an answer too long to show";
        }
        if (deadline.expired()) {
            std.debug.print("{s} never evaluated to {s} by the give-up limit ({d} ms); the last answer: {s}\n", .{ expression, expected, give_up.default_ms, last });
            return error.NeverEvaluated;
        }
        sleepMs(50);
    }
}

/// Until the tab of `session` shows its own document at `path`, loaded. Its
/// readiness alone says nothing: a new tab's initial about:blank document is
/// "complete" from its creation (HTML: a Document's current document
/// readiness is initially "complete"), before the navigation to `path`
/// commits - and a same-origin commit that comes after the test went on
/// replaces that document in the same Window, ending the timers it had
/// (hung tab 12 and 14 lost the other tab's timer that way on a starved
/// host: GH #261, #200).
fn waitForPage(fx: *Fixture, session: []const u8, path: []const u8) !void {
    var expected_buffer: [128]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buffer, "{s} complete", .{path});
    try evaluateUntil(fx, session, "location.pathname + ' ' + document.readyState", expected);
}

/// `waitForPage` for the window the first page opened as `w`, read from the
/// first page's session.
fn waitForOpenedPage(fx: *Fixture, path: []const u8) !void {
    var expected_buffer: [128]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buffer, "{s} complete", .{path});
    try evaluateUntil(fx, fx.page_session, "String(w.location.pathname) + ' ' + String(w.document.readyState)", expected);
}

/// The Browser's clock - its event loop's - read on its thread: a virtual one
/// when the fixture asked for it (Fixture.Options.virtual_clock). Valid while
/// the fixture's Browser lives.
fn browserClockOf(fx: *Fixture) !platform.BrowserClock {
    const Read = struct {
        clock: platform.BrowserClock = .real,
        fn run(context: ?*anyopaque, b: *browser_mod.Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            if (b.event_loop) |loop| self.clock = loop.browser_clock;
        }
    };
    var read: Read = .{};
    try fx.host.call(&read, Read.run);
    if (read.clock.isReal()) return error.NoVirtualClock;
    return read.clock;
}

/// The -32000 error an evaluate's answer carries.
fn expectServerError(answer: std.json.Value, message: ?[]const u8) !void {
    const err = cdp.at(answer, "error") orelse {
        std.debug.print("expected an error, got {f}\n", .{std.json.fmt(answer, .{})});
        return error.ExpectedError;
    };
    try testing.expectEqual(@as(i64, -32000), cdp.at(err, "code").?.integer);
    if (message) |m| try testing.expectEqualStrings(m, cdp.stringAt(err, "message").?);
}

test "hung tab 1: Target.closeTarget on a tab running while(true) ends it, and a tab created during the loop is answered while it loops and loads once the loop is gone" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    const loop = try startLoop(&fx, fx.page_session);
    // Answered though the Browser's thread is held (Chrome: ~20 ms): the
    // loop had started, and it was still running after the answer.
    var b = try createTab(&fx, "/other/page.html", null);
    try expectStillRunning(&fx, loop, "the looping evaluate");

    var params_buffer: [128]u8 = undefined;
    const close = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", fx.pageId()), "");
    const closed = try expectAnswer(&fx, close, "Target.closeTarget");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    // The loop never ends by itself: only the close ends its tab.
    const destroyed = try expectEvent(&fx, "Target.targetDestroyed", "", .{ .target_id = fx.pageId() }, "the looping tab's Target.targetDestroyed");
    destroyed.deinit();

    // The tab made during the loop is there and loads.
    try b.attach(&fx);
    try waitForPage(&fx, b.session(), "/other/page.html");
}

test "hung tab 2: Page.navigate away from a tab running while(true) stops its script, commits and loads" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Page.enable", "{}", fx.page_session);
    _ = fx.client.?.dropQueued("Page.loadEventFired");

    const loop = try startLoop(&fx, fx.page_session);
    var url_buffer: [96]u8 = undefined;
    var params_buffer: [160]u8 = undefined;
    const nav = try fx.sendOnly("Page.navigate", try targetParams(&params_buffer, "url", try fx.url(&url_buffer, "/other/page.html")), fx.page_session);
    const navigated = try expectAnswer(&fx, nav, "Page.navigate");
    defer navigated.deinit();
    try testing.expect(cdp.at(navigated.value, "result.frameId") != null);
    // The looping evaluate fails with -32000. Chrome says "Inspected target
    // navigated or closed"; Crane's comes from V8's inspector, whose
    // terminated evaluate says "Execution was terminated".
    const looped = try expectAnswer(&fx, loop, "the looping evaluate");
    defer looped.deinit();
    try expectServerError(looped.value, null);
    const loaded = try expectEvent(&fx, "Page.loadEventFired", fx.page_session, .{}, "Page.loadEventFired");
    loaded.deinit();
    try evaluateUntil(&fx, fx.page_session, "location.pathname", "/other/page.html");
}

test "hung tab 3: Runtime.terminateExecution ends a running while(true) at once - the evaluate fails with 'Execution was terminated' and the tab runs script after; with nothing running it ends nothing" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    const loop = try startLoop(&fx, fx.page_session);
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const answered = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    defer answered.deinit();
    try testing.expect(cdp.at(answered.value, "error") == null);
    // The loop never ends by itself: only the termination answers it.
    const looped = try expectAnswer(&fx, loop, "the looping evaluate");
    defer looped.deinit();
    try expectServerError(looped.value, "Execution was terminated");
    try evaluateUntil(&fx, fx.page_session, "String(1 + 1)", "2");

    // Asked while nothing runs: the next evaluate is not terminated
    // (result-chrome-2.txt: 2+2 after an idle terminateExecution).
    const idle = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const idle_answer = try expectAnswer(&fx, idle, "the idle Runtime.terminateExecution");
    idle_answer.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(2 + 2)", "4");
}

test "hung tab 4: an abort is only ever for its own tab - closing an idle tab leaves another tab's busy script alone, and a terminateExecution racing the end of a tab's scripts never ends another tab's" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    var b = try createTab(&fx, "/other/page.html", null);
    try b.attach(&fx);
    try waitForPage(&fx, b.session(), "/other/page.html");
    const c = try createTab(&fx, "/other/page.html", null);
    try fx.ok("Page.enable", "{}", fx.page_session);

    // Closing idle tab C while A runs a script: A's script runs to its end.
    // A waits in an alert while C closes, so the close's abort is asked
    // while A's script is on the stack, and reaches A's interrupt checks
    // in the loop after the alert, where an abort that took A's script for
    // C's would end it.
    const busy = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"(() => { alert('busy'); let n = 0; for (let i = 0; i < 1000000; i++) n += i; return 'done'; })()\",\"returnByValue\":true}", fx.page_session);
    try expectDialog(&fx, fx.page_session);
    var params_buffer: [128]u8 = undefined;
    const close = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", c.target()), "");
    const closed = try expectAnswer(&fx, close, "Target.closeTarget C");
    closed.deinit();
    try expectStillRunning(&fx, busy, "A's script, while C closed");
    const handled = try fx.call("Page.handleJavaScriptDialog", "{\"accept\":true}", fx.page_session);
    handled.deinit();
    const done = try expectAnswer(&fx, busy, "A's busy script");
    defer done.deinit();
    try testing.expectEqualStrings("done", cdp.stringAt(done.value, "result.result.value") orelse "");

    // A's short scripts, each with a terminateExecution on A sent right
    // behind it, and B's script behind that: whichever run the abort
    // reaches, it is never B's (condition 2: an abort arriving as A's run
    // ends, the next run another tab's). A race by design: each of A's
    // scripts is a counted loop with an interrupt check every turn.
    var a_ids: [40]i64 = undefined;
    var b_ids: [40]i64 = undefined;
    for (&a_ids, &b_ids) |*a_id, *b_id| {
        a_id.* = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"(() => { let n = 0; for (let i = 0; i < 100000; i++) n += i; return 'a'; })()\",\"returnByValue\":true}", fx.page_session);
        _ = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
        b_id.* = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"'b'\",\"returnByValue\":true}", b.session());
    }
    for (b_ids) |id| {
        const answer = try expectAnswer(&fx, id, "B's script");
        defer answer.deinit();
        try testing.expectEqualStrings("b", cdp.stringAt(answer.value, "result.result.value") orelse "");
    }
    for (a_ids) |id| {
        const answer = try expectAnswer(&fx, id, "A's script");
        defer answer.deinit();
        if (cdp.at(answer.value, "error") != null) {
            try expectServerError(answer.value, "Execution was terminated");
        } else {
            try testing.expectEqualStrings("a", cdp.stringAt(answer.value, "result.result.value") orelse "");
        }
    }
}

test "hung tab 5: Target.disposeBrowserContext and Server.stop come back while a tab's script never returns - a dispose right behind a closeTarget too - and nothing leaks" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    var params_buffer: [160]u8 = undefined;
    for (0..2) |round| {
        const made = try fx.call("Target.createBrowserContext", "{}", "");
        defer made.deinit();
        const context = cdp.stringAt(made.value, "result.browserContextId").?;
        var tab = try createTab(&fx, "/page.html", context);
        try tab.attach(&fx);
        try waitForPage(&fx, tab.session(), "/page.html");
        _ = try startLoop(&fx, tab.session());
        // Round 1: the abort closeTarget asks for is still on its way as
        // the Browser goes.
        if (round == 1) _ = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", tab.target()), "");
        // Answered at all means it came back: the loop never ends by itself.
        const dispose = try fx.sendOnly("Target.disposeBrowserContext", try targetParams(&params_buffer, "browserContextId", context), "");
        const disposed = try expectAnswer(&fx, dispose, "Target.disposeBrowserContext");
        defer disposed.deinit();
        try testing.expect(cdp.at(disposed.value, "error") == null);
    }

    // The server's stop, the console's own tab looping: it returns at all
    // (a stop that waited on the loop never would; the launcher's per-test
    // limit is its give-up).
    _ = try startLoop(&fx, fx.page_session);
    fx.stopServer();
}

test "hung tab 6: a target created while another tab loops takes its session's commands and answers them in order once the loop is gone; one closed before then never becomes a tab" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    const loop = try startLoop(&fx, fx.page_session);
    var b = try createTab(&fx, "/other/page.html", null);
    try b.attach(&fx);
    const enable = try fx.sendOnly("Page.enable", "{}", b.session());
    const where = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"'evaluated'\",\"returnByValue\":true}", b.session());
    // Closed while it waits: it never becomes a tab.
    const c = try createTab(&fx, "/other/page.html", null);
    var params_buffer: [128]u8 = undefined;
    const close_c = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", c.target()), "");
    const closed_c = try expectAnswer(&fx, close_c, "Target.closeTarget C");
    closed_c.deinit();
    const c_destroyed = try expectEvent(&fx, "Target.targetDestroyed", "", .{ .target_id = c.target() }, "C's Target.targetDestroyed");
    c_destroyed.deinit();
    // All of it while A's loop still held the thread.
    try expectStillRunning(&fx, loop, "the looping evaluate");

    // The loop goes.
    const close_a = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", fx.pageId()), "");
    const closed_a = try expectAnswer(&fx, close_a, "Target.closeTarget A");
    closed_a.deinit();
    // B's commands, in the order sent.
    const enabled = try expectAnswer(&fx, enable, "B's Page.enable");
    defer enabled.deinit();
    try testing.expect(cdp.at(enabled.value, "error") == null);
    const evaluated = try expectAnswer(&fx, where, "B's evaluate");
    defer evaluated.deinit();
    try testing.expectEqualStrings("evaluated", cdp.stringAt(evaluated.value, "result.result.value") orelse "");
    try waitForPage(&fx, b.session(), "/other/page.html");

    // C is no target and no tab.
    const listed = try fx.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        try testing.expect(!std.mem.eql(u8, cdp.stringAt(info, "targetId").?, c.target()));
    }
}

test "hung tab 7: stress - tabs made, closed, terminated and navigated while scripts loop and end, then the context disposed: every command answers, nothing is read after it went (poisoning allocator, TSan)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    var params_buffer: [160]u8 = undefined;
    const made = try fx.call("Target.createBrowserContext", "{}", "");
    defer made.deinit();
    const context = cdp.stringAt(made.value, "result.browserContextId").?;
    for (0..3) |_| {
        var a = try createTab(&fx, "/page.html", context);
        try a.attach(&fx);
        try waitForPage(&fx, a.session(), "/page.html");
        _ = try fx.sendOnly("Runtime.evaluate", forever, a.session());
        var ids: [12]i64 = undefined;
        var n: usize = 0;
        // Tabs asked for during the loop, one closed at once.
        for (0..3) |_| {
            var url_buffer: [96]u8 = undefined;
            ids[n] = try fx.sendOnly("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ try fx.url(&url_buffer, "/other/page.html"), context }), "");
            n += 1;
        }
        ids[n] = try fx.sendOnly("Runtime.terminateExecution", "{}", a.session());
        n += 1;
        _ = try fx.sendOnly("Runtime.evaluate", forever, a.session());
        ids[n] = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", a.target()), "");
        n += 1;
        for (ids[0..n]) |id| {
            const answer = try expectAnswer(&fx, id, "a command of the stress round");
            answer.deinit();
        }
    }
    const dispose = try fx.sendOnly("Target.disposeBrowserContext", try targetParams(&params_buffer, "browserContextId", context), "");
    const disposed = try expectAnswer(&fx, dispose, "Target.disposeBrowserContext");
    disposed.deinit();
}

// Condition 3 (main, #130): a tab whose script waits in a synchronous fetch.
// One that DevTools Fetch holds is let go when its tab closes, as a detach
// lets it go (fetch_interception release): this test. One waiting on the
// network itself (a sync XHR to a server that does not answer) cannot be
// interrupted: closeTarget closes that tab only once the request returns or
// fails (the queue item main files).
test "hung tab 8: Target.closeTarget on a tab whose script waits in a synchronous XHR that DevTools Fetch holds lets the request go and closes the tab" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*hold*\"}]}", fx.page_session);
    _ = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"(() => { const x = new XMLHttpRequest(); x.open('GET', '/data.json?hold', false); x.send(); while (true) {} })()\"}", fx.page_session);
    const paused = try expectEvent(&fx, "Fetch.requestPaused", fx.page_session, .{}, "Fetch.requestPaused");
    paused.deinit();

    var params_buffer: [128]u8 = undefined;
    const close = try fx.sendOnly("Target.closeTarget", try targetParams(&params_buffer, "targetId", fx.pageId()), "");
    const closed = try expectAnswer(&fx, close, "Target.closeTarget");
    closed.deinit();
    const destroyed = try expectEvent(&fx, "Target.targetDestroyed", "", .{ .target_id = fx.pageId() }, "the held tab's Target.targetDestroyed");
    destroyed.deinit();
}

test "hung tab 9: an abort that reaches a tab's script at its last interrupt check never ends the next script - another tab's runs to completion" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    var b = try createTab(&fx, "/other/page.html", null);
    try b.attach(&fx);
    try waitForPage(&fx, b.session(), "/other/page.html");
    const enabled = try fx.call("Page.enable", "{}", fx.page_session);
    enabled.deinit();

    for (0..3) |_| {
        // A pauses on an alert, which runs nothing meanwhile; the
        // terminateExecution asked then is due when A resumes, at the call
        // right after the alert - A's last interrupt check, past which A
        // returns with no check left for the abort to land on.
        const a = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"alert('x'); (function () {})(); 'a'\",\"returnByValue\":true}", fx.page_session);
        try expectDialog(&fx, fx.page_session);
        const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
        const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
        termed.deinit();
        const handled = try fx.call("Page.handleJavaScriptDialog", "{\"accept\":true}", fx.page_session);
        handled.deinit();
        const a_answer = try expectAnswer(&fx, a, "A's script");
        defer a_answer.deinit();
        try testing.expectEqualStrings("a", cdp.stringAt(a_answer.value, "result.result.value") orelse "");
        // B's script, the agent's next: the abort ended with A's.
        const b_id = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"(function () { return 'b'; })()\",\"returnByValue\":true}", b.session());
        const b_answer = try expectAnswer(&fx, b_id, "B's script");
        defer b_answer.deinit();
        try testing.expectEqualStrings("b", cdp.stringAt(b_answer.value, "result.result.value") orelse "");
    }
}

test "hung tab 10: a terminateExecution that finds the tab inside a microtask checkpoint waits for it - another tab's promise reactions queued in that checkpoint still run" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    // On the virtual clock: the checkpoint's bound (ScriptAbort.
    // microtask_bound_ns) is the Browser's time, which stands still while
    // the checkpoint runs - a stalled host never reaches it here.
    var fx = try Fixture.open(gpa.allocator(), .{ .virtual_clock = true });
    defer fx.close();
    // B: a tab A opened, same-origin, on the same agent.
    const opened = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"window.w = window.open('/page.html', 'b'); 'opened'\",\"returnByValue\":true,\"userGesture\":true}", fx.page_session);
    const opened_answer = try expectAnswer(&fx, opened, "window.open");
    opened_answer.deinit();
    try waitForOpenedPage(&fx, "/page.html");

    // With no abort, a job of A's that queues a reaction of B's has B run it.
    const control = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"Promise.resolve().then(() => { w.Promise.resolve().then(new w.Function('window.ranControl = 1')); }); 'queued'\",\"returnByValue\":true}", fx.page_session);
    const control_answer = try expectAnswer(&fx, control, "A's control script");
    control_answer.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(w.ranControl)", "1");

    // A's job queues a reaction of B's, then waits in an alert, which runs
    // nothing meanwhile, and runs a loop after it. The abort asked during
    // the alert reaches the job at the loop's interrupt checks, inside the
    // checkpoint, and waits for it, so B's reaction is not discarded with
    // the rest of the agent's queue.
    try fx.ok("Page.enable", "{}", fx.page_session);
    const queued = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"Promise.resolve().then(() => { w.Promise.resolve().then(new w.Function('window.ranB = 1')); alert('x'); let n = 0; for (let i = 0; i < 1000000; i++) n += i; }); 'queued'\",\"returnByValue\":true}", fx.page_session);
    try expectDialog(&fx, fx.page_session);
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();
    const handled = try fx.call("Page.handleJavaScriptDialog", "{\"accept\":true}", fx.page_session);
    handled.deinit();
    const queued_answer = try expectAnswer(&fx, queued, "A's script");
    defer queued_answer.deinit();
    try testing.expectEqualStrings("queued", cdp.stringAt(queued_answer.value, "result.result.value") orelse "");
    try evaluateUntil(&fx, fx.page_session, "String(w.ranB)", "1");
}

test "hung tab 11: a microtask chain that never ends is stopped once the checkpoint has run past its bound on the Browser's clock - never by the host's time - and the tab runs script after" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .virtual_clock = true });
    defer fx.close();
    const clock = try browserClockOf(&fx);

    try fx.ok("Runtime.enable", "{}", fx.page_session);
    const hung = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"Promise.resolve().then(() => { console.log('hung'); for (;;) {} }); 'queued'\",\"returnByValue\":true}", fx.page_session);
    try expectLog(&fx, fx.page_session, "hung");
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();
    const six = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"String(3 + 3)\",\"returnByValue\":true}", fx.page_session);

    // More of the host's time than the bound passes, and the chain runs on:
    // the bound is the Browser's clock, which stands still while the
    // checkpoint runs. A wait for at least that long - load only lengthens
    // it - then an absence check (before, the host's clock ended the chain
    // here).
    sleepMs(@intCast(2 * @divTrunc(browser_mod.BrowserHost.TabScriptAbort.microtask_bound_ns, std.time.ns_per_ms)));
    try expectStillRunning(&fx, six, "3 + 3, behind the hung checkpoint");

    // The Browser's clock passes the bound (the testing platform's clock,
    // moved through the protocol's fast-forward, as its advanceClock moves
    // it). The next interrupt - the requester's renewal, or this second
    // request - aborts the chain where it stands.
    const bound: u64 = @intCast(browser_mod.BrowserHost.TabScriptAbort.microtask_bound_ns);
    _ = clock.maybeFastForwardToWakeUp(.{ .ns = clock.monotonicNow().ns + bound });
    const again = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const again_answer = try expectAnswer(&fx, again, "the second Runtime.terminateExecution");
    again_answer.deinit();
    const answered = try expectAnswer(&fx, six, "3 + 3, after the bound");
    defer answered.deinit();
    try testing.expectEqualStrings("6", cdp.stringAt(answered.value, "result.result.value") orelse "");
    if (try takeAnswer(&fx, hung)) |answer| answer.deinit();
}

test "hung tab 12: a tab's script that terminateExecution ended takes nothing of another tab's with it - neither the jobs queued meanwhile nor that tab's next script" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    // B: a tab A opened, same-origin, on the same agent.
    const opened = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"window.w = window.open('/page.html', 'b'); 'opened'\",\"returnByValue\":true,\"userGesture\":true}", fx.page_session);
    const opened_answer = try expectAnswer(&fx, opened, "window.open");
    opened_answer.deinit();
    try waitForOpenedPage(&fx, "/page.html");

    // A's timer - a task of the page's own, which the host runs as a script
    // (prepare, call, clean up and its checkpoint), as a crawled page's
    // scripts are - queues a promise job of B's and a timer of B's, then
    // never returns. Its termination must end with A's script: not discard
    // B's job with the agent's queue at the clean up's checkpoint, nor end
    // B's timer, the agent's next script.
    try fx.ok("Runtime.enable", "{}", fx.page_session);
    const armed = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"setTimeout(() => { w.Promise.resolve().then(new w.Function('window.jobB = 1')); w.setTimeout(new w.Function('window.timerB = 1'), 0); console.log('looping'); while (true) {} }, 0); 'armed'\",\"returnByValue\":true}", fx.page_session);
    const armed_answer = try expectAnswer(&fx, armed, "A's evaluate");
    armed_answer.deinit();
    try expectLog(&fx, fx.page_session, "looping");
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(w.jobB) + ' ' + String(w.timerB)", "1 1");
}

test "hung tab 13: a listener that terminateExecution ends inside the rendering update leaves no script of its frame open - the frame ends, and the tab renders and runs script after" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    // A visible document's tasks are timed as Long Animation Frames (record
    // task start time step 1): its frames have a style and layout stack.
    try evaluateUntil(&fx, fx.page_session, "document.visibilityState", "visible");

    // A Web Animations finish listener runs inside the rendering update:
    // "update animations and send events" (HTML update the rendering step
    // 11) dispatches it after that step's microtask checkpoint, and nothing
    // after it performs one before step 21 - unless the listener's own
    // clean up after running script does. It logs, then never returns: the
    // abort, asked once the log came, is what ends it.
    try fx.ok("Runtime.enable", "{}", fx.page_session);
    const armed = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"document.documentElement.animate(null, 1).onfinish = () => { console.log('listening'); while (true) {} }; 'armed'\",\"returnByValue\":true}", fx.page_session);
    const armed_answer = try expectAnswer(&fx, armed, "the evaluate that arms the listener");
    armed_answer.deinit();
    try expectLog(&fx, fx.page_session, "listening");
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();

    // The frame the listener ran in ended, and the Browser goes on: the tab
    // runs script, and a later frame runs its animation frame callback.
    try evaluateUntil(&fx, fx.page_session, "String(4 + 4)", "8");
    const asked = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"requestAnimationFrame(() => { window.framed = 1; }); 'asked'\",\"returnByValue\":true}", fx.page_session);
    const asked_answer = try expectAnswer(&fx, asked, "the requestAnimationFrame evaluate");
    asked_answer.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(window.framed)", "1");
}

test "hung tab 14: an abort that reaches a tab's event listener at its last interrupt check takes nothing of another tab's with it - neither the jobs queued meanwhile nor that tab's next script" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    // B: a tab A opened, same-origin, on the same agent.
    const opened = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"window.w = window.open('/page.html', 'b'); 'opened'\",\"returnByValue\":true,\"userGesture\":true}", fx.page_session);
    const opened_answer = try expectAnswer(&fx, opened, "window.open");
    opened_answer.deinit();
    try waitForOpenedPage(&fx, "/page.html");
    const enabled = try fx.call("Page.enable", "{}", fx.page_session);
    enabled.deinit();

    // A's message listener - an event listener a task calls, as a crawled
    // page's are - queues a promise job of B's and a timer of B's, pauses on
    // an alert, which runs nothing meanwhile, and returns right after one
    // more call: its last interrupt check, where the abort asked during the
    // alert is decided. The termination that follows must end with A's
    // listener: not discard B's job with the agent's queue at the checkpoint
    // after the listener, nor end B's timer, the agent's next script.
    const armed = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"addEventListener('message', () => { w.Promise.resolve().then(new w.Function('window.jobB = 1')); w.setTimeout(new w.Function('window.timerB = 1'), 0); alert('x'); (function () {})(); }); postMessage('go', '*'); 'armed'\",\"returnByValue\":true}", fx.page_session);
    const armed_answer = try expectAnswer(&fx, armed, "the evaluate that arms the listener");
    armed_answer.deinit();
    try expectDialog(&fx, fx.page_session);
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const handled = try fx.call("Page.handleJavaScriptDialog", "{\"accept\":true}", fx.page_session);
    handled.deinit();
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(w.jobB) + ' ' + String(w.timerB)", "1 1");
}

test "hung tab 15: a ResizeObserver callback that terminateExecution ends inside the rendering update leaves no script of its frame open - the frame ends, and the tab renders and runs script after" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try evaluateUntil(&fx, fx.page_session, "document.visibilityState", "visible");

    // The crawl's own shape (the post-mortem of the crash: a user callback
    // the abort ended after the style step): a ResizeObserver's callback
    // runs inside the rendering update, where step 16 broadcasts the active
    // resize observations after the style step, and nothing after it
    // performs a checkpoint before step 21 - unless the callback's own clean
    // up after running script does. A target's first observation is always
    // active (its last reported size starts at -1 x -1, as in Chrome). The
    // callback logs, then never returns: the abort, asked once the log came,
    // is what ends it. The animation frame request makes the rendering
    // update come; its callback runs in step 14, before the observer's.
    try fx.ok("Runtime.enable", "{}", fx.page_session);
    const armed = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"new ResizeObserver(() => { console.log('observing'); while (true) {} }).observe(document.body); requestAnimationFrame(() => {}); 'armed'\",\"returnByValue\":true}", fx.page_session);
    const armed_answer = try expectAnswer(&fx, armed, "the evaluate that arms the observer");
    armed_answer.deinit();
    try expectLog(&fx, fx.page_session, "observing");
    const term = try fx.sendOnly("Runtime.terminateExecution", "{}", fx.page_session);
    const termed = try expectAnswer(&fx, term, "Runtime.terminateExecution");
    termed.deinit();

    // The frame the callback ran in ended, and the Browser goes on: the tab
    // runs script, and a later frame runs its animation frame callback.
    try evaluateUntil(&fx, fx.page_session, "String(5 + 5)", "10");
    const asked = try fx.sendOnly("Runtime.evaluate", "{\"expression\":\"requestAnimationFrame(() => { window.framed = 1; }); 'asked'\",\"returnByValue\":true}", fx.page_session);
    const asked_answer = try expectAnswer(&fx, asked, "the requestAnimationFrame evaluate");
    asked_answer.deinit();
    try evaluateUntil(&fx, fx.page_session, "String(window.framed)", "1");
}
