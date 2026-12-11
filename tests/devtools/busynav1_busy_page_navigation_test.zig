//! GH #220: a tab whose page keeps its agent's thread busy with work that
//! always returns - tasks posted back to back, fetches back to back, an
//! infinite scroll that never stops (GH #217's reddit.com feed), tasks that
//! each run long - is navigated away from within a bound, by the browser's
//! UI (BrowserHost.navigate: Browser.navigateTraversable, the address bar,
//! as WebDriver and the C API drive it), by CDP's Page.navigate and by the
//! built-in MCP server's navigate_page. The pages are busynav1_site.zig's.
//!
//! What Chrome does (Chrome for Testing 157.0.8103.78, raw CDP,
//! tmp/probes/busynav1/probe-chrome.mjs -> result-chrome-1.txt): from a page
//! whose queue always holds 8 tasks of 250 ms, Page.navigate is answered in
//! 5 ms; a same-site navigation commits after the task running at the
//! moment (Page.frameNavigated at 251 ms) and loads after one queue (2253
//! ms); a cross-site one loads in 9 ms, in a new renderer. Chrome runs a
//! navigation's request and response in the browser process, and sends the
//! commit of a visible outermost main frame as an urgent message, which the
//! renderer runs ahead of the page's queued tasks
//! (RenderFrameHostImpl::MakeUrgentMessageScopeIfNeeded, NavigationClient
//! [SupportsUrgent] CommitNavigation; MainThreadSchedulerImpl
//! should_prioritize_ipc_tasks). From pages whose tasks are each short, it
//! loads at once either way (/timers.html: 21 ms).
//!
//! Before the fix every step of Crane's navigation - the command, the
//! response, the commit - waited behind the page's queued tasks: about three
//! and a half queues before the new page loaded (from a queue of 400 ms: 1.4
//! s; Page.navigate answered after 0.6 s).

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const browser_mod = @import("browser");
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");
const Harness = @import("mcp1_harness.zig").Harness;
const site_mod = @import("busynav1_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Site = site_mod.Site;
const LeakChecked = fixture.LeakChecked;

/// How long a navigation away from a busy page may take to load the new
/// page. /heavy.html's queue holds about 2 s of tasks (each chain queues its
/// next task as it runs, so about four tasks are always queued). The
/// browser's own steps wait only for the task running at the moment - the
/// command once, the response once - and the commit's task waits its turn
/// behind the page's, as the spec and Gecko have it ([ruling busynav1-1]):
/// one queue and two tasks, 3 s, measured 2.85 to 3.0 s (busynav1 at
/// ef448ef40). Chrome commits an urgent message after one task and loads
/// after one queue (2.25 s); Crane does not ([ruling busynav1-5]: no urgent
/// commit). The bound is one queue, two tasks and 1 s of margin for a loaded
/// host; before the fix Crane took 6.4 to 8 s, so it still fails at main by
/// 2.4 to 4 s.
const bound_ms: i64 = 4_000;
/// How long the test waits before it calls a navigation a hang.
const guard_ms: u64 = 30_000;
/// How long the busy page runs before the navigation starts.
const busy_ms: u64 = 1_500;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

fn nowMs() i64 {
    return platform.monotonicMillis();
}

/// Open the busy page `path` in a tab of a fresh host, let it run for
/// `run_ms`, then navigate the tab to /other.html as the address bar does:
/// the new page loads within the bound.
fn navigateAwayFrom(path: []const u8, run_ms: u64) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});

    var url_buffer: [128]u8 = undefined;
    const busy = try host.navigate(allocator, tab, try site.url(&url_buffer, path), .{ .wait = .complete, .timeout_ms = guard_ms });
    allocator.free(busy);
    sleepMs(run_ms);

    const start = nowMs();
    const loaded = host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = guard_ms }) catch |err| {
        std.debug.print("{s}: the new page not loaded after {d} ms ({s})\n", .{ path, nowMs() - start, @errorName(err) });
        return err;
    };
    defer allocator.free(loaded);
    const took = nowMs() - start;
    if (took > bound_ms) std.debug.print("{s}: the new page loaded after {d} ms\n", .{ path, took });
    try testing.expect(std.mem.endsWith(u8, loaded, "/other.html"));
    try testing.expect(took <= bound_ms);
}

test "busy page 1: the address bar navigates away from a page that posts tasks, messages and fetches back to back" {
    try navigateAwayFrom("/mixed.html", busy_ms);
}

test "busy page 2: the address bar navigates away from an infinite scroll that has grown for 5 s (GH #217)" {
    try navigateAwayFrom("/feed.html", 5_000);
}

test "busy page 3: the address bar navigates away from a page whose every task runs 500 ms, within one queue and two tasks" {
    try navigateAwayFrom("/heavy.html", busy_ms);
}

/// The answer to command `id`, if it comes within `ms`: each round is a
/// DevTools-thread round trip (Browser.getVersion). OWNED, or null.
fn answerWithin(fx: *fixture.Fixture, id: i64, ms: i64) !?std.json.Parsed(std.json.Value) {
    const client = fx.client.?;
    var prefix_buffer: [32]u8 = undefined;
    const prefix = try std.fmt.bufPrint(&prefix_buffer, "{{\"id\":{d},", .{id});
    const deadline = nowMs() + ms;
    while (true) {
        for (client.queued.items, 0..) |text, i| {
            if (!std.mem.startsWith(u8, text, prefix)) continue;
            const owned = client.queued.orderedRemove(i);
            defer fx.allocator.free(owned);
            return try std.json.parseFromSlice(std.json.Value, fx.allocator, owned, .{});
        }
        if (nowMs() >= deadline) return null;
        const r = try fx.call("Browser.getVersion", "{}", "");
        r.deinit();
        sleepMs(5);
    }
}

/// CDP Page.navigate away from the busy page `path` to /other.html: it is
/// answered, and the new page loads, within the bound.
fn cdpNavigateAwayFrom(path: []const u8) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{});
    defer fx.close();

    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    const busy = try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, path), .{ .wait = .complete, .timeout_ms = guard_ms });
    allocator.free(busy);
    sleepMs(busy_ms);

    const start = nowMs();
    const nav = try fx.sendOnly("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/other.html")}), fx.page_session);
    const answered = (try answerWithin(&fx, nav, @intCast(guard_ms))) orelse {
        std.debug.print("{s}: Page.navigate not answered after {d} ms\n", .{ path, nowMs() - start });
        return error.NoAnswerInTime;
    };
    defer answered.deinit();
    const answer_ms = nowMs() - start;
    try testing.expect(cdp.at(answered.value, "result.frameId") != null);
    // The new page loads: the tab shows it, complete.
    while (true) {
        const result = try fx.host.evaluate(allocator, fx.tab, "location.pathname + ' ' + document.readyState", .{}, guard_ms);
        defer result.deinit(allocator);
        if (std.mem.indexOf(u8, result.json, "/other.html complete") != null) break;
        if (nowMs() - start > @as(i64, @intCast(guard_ms))) {
            std.debug.print("{s}: Page.navigate answered after {d} ms; the new page not loaded after {d} ms: {s}\n", .{ path, answer_ms, nowMs() - start, result.json });
            return error.NeverLoaded;
        }
        sleepMs(20);
    }
    const took = nowMs() - start;
    if (took > bound_ms) std.debug.print("{s}: Page.navigate answered after {d} ms; the new page loaded after {d} ms\n", .{ path, answer_ms, took });
    try testing.expect(took <= bound_ms);
}

test "busy page 4: CDP Page.navigate away from a page that posts tasks, messages and fetches back to back is answered and the new page loads" {
    try cdpNavigateAwayFrom("/mixed.html");
}

test "busy page 5: CDP Page.navigate away from a page whose every task runs 500 ms is answered and the new page loads within one queue and two tasks" {
    try cdpNavigateAwayFrom("/heavy.html");
}

test "busy page 6: MCP navigate_page away from a page whose every task runs 500 ms navigates within a 4 s timeout" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const site = try Site.start(gpa.allocator());
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const a = h.arena.allocator();

    var url_buffer: [128]u8 = undefined;
    const heavy = try a.dupe(u8, try site.url(&url_buffer, "/heavy.html"));
    const opened = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f}}}", .{std.json.fmt(heavy, .{})}));
    try testing.expect(std.mem.startsWith(u8, opened.text, try std.fmt.allocPrint(a, "Successfully navigated to {s}.\n", .{heavy})));
    sleepMs(busy_ms);

    const other = try a.dupe(u8, try site.url(&url_buffer, "/other.html"));
    const r = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f},\"timeout\":4000}}", .{std.json.fmt(other, .{})}));
    const want = try std.fmt.allocPrint(a, "Successfully navigated to {s}.\n", .{other});
    if (!std.mem.startsWith(u8, r.text, want)) std.debug.print("navigate_page answered: {s}\n", .{r.text});
    try testing.expect(std.mem.startsWith(u8, r.text, want));
}

test "busy page 7: the old page's tasks that run while the navigation commits see only the old document, and none runs after its pagehide - the new one is created early, never shown early ([ruling busynav1-3])" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});

    var url_buffer: [128]u8 = undefined;
    const busy = try host.navigate(allocator, tab, try site.url(&url_buffer, "/heavy-log.html"), .{ .wait = .complete, .timeout_ms = guard_ms });
    allocator.free(busy);
    sleepMs(busy_ms);
    const navigation_start = platform.wallMillis();
    const loaded = try host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = guard_ms });
    allocator.free(loaded);

    // The new page reads what the old one noted (same origin, same tab:
    // the same sessionStorage).
    const logged = try host.evaluate(allocator, tab, "sessionStorage.log", .{}, 10_000);
    defer logged.deinit(allocator);
    const remote = try std.json.parseFromSlice(std.json.Value, allocator, logged.json, .{});
    defer remote.deinit();
    const text = cdp.stringAt(remote.value, "value") orelse return error.NoLog;
    const log = try std.json.parseFromSlice(std.json.Value, allocator, text, .{});
    defer log.deinit();
    const entries = log.value.array.items;
    try testing.expect(entries.len >= 2);
    var during: usize = 0;
    for (entries, 0..) |entry, i| {
        const kind = cdp.stringAt(entry, "kind").?;
        const last = i == entries.len - 1;
        // The pagehide comes last: no task of the old page runs after it.
        if (!std.mem.eql(u8, kind, if (last) "pagehide" else "task")) {
            std.debug.print("entry {d} of {d} is {s}: {s}\n", .{ i, entries.len, kind, text });
            return error.TestUnexpectedEntry;
        }
        // Every one saw the old document, whole.
        const path = cdp.stringAt(entry, "path").?;
        const title = cdp.stringAt(entry, "title").?;
        const same = cdp.at(entry, "same").?.bool;
        if (!std.mem.eql(u8, path, "/heavy-log.html") or !std.mem.eql(u8, title, "heavy-log") or !same) {
            std.debug.print("entry {d} saw another document: {s}\n", .{ i, text });
            return error.TestSawNewDocument;
        }
        if (!last and cdp.at(entry, "t").?.integer >= navigation_start) during += 1;
    }
    // Tasks of the old page did run while the navigation went on: the
    // commit waits for its place behind them.
    if (during == 0) std.debug.print("no task of the old page ran during the navigation: {s}\n", .{text});
    try testing.expect(during > 0);
}
