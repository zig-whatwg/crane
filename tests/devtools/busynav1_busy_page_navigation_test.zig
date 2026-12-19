//! GH #220, #453: a tab whose page keeps its agent's thread busy with work
//! that always returns - tasks posted back to back, fetches back to back, an
//! infinite scroll that never stops (GH #217's reddit.com feed), tasks that
//! each run long - is navigated away from by the browser's UI
//! (BrowserHost.navigate: Browser.navigateTraversable, the address bar, as
//! WebDriver and the C API drive it), by CDP's Page.navigate and by the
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
//! and a half queues before the new page loaded. Now the command and the
//! response run at the task boundary after they arrive, ahead of the page's
//! queued tasks, and only the commit's task waits its turn behind them, as
//! the spec and Gecko have it ([rulings busynav1-1, busynav1-5]).
//!
//! HOW THE TESTS MEASURE (GH #453, [rulings flk453-1, tests-1]): never in
//! time. Every task of /heavy.html logs its chain to the console as it
//! starts, and a DevTools session with Page, Runtime and Network enabled
//! reads those logs among the navigation's own events in ONE stream, in the
//! order the Browser's thread made them (one link, first in first out). A
//! claim is a count of the page's tasks between two of those events. The
//! test starts the navigation as it reads chain 0's log - the first task of
//! a round of the page's queue - so a step that waits for the queue waits
//! for the round's other tasks. Wall time only bounds how long a test waits
//! at all before it calls a navigation a hang (`guard_ms`; each host call's
//! give-up watches the Browser's thread, busynav1_stream.zig
//! `giveUpWhenStopped`, GH #616): a host that runs
//! the test slowly stretches every task's wall time but not their order.
//! The wall-clock bound these tests had (4 s) failed on a host at load 25
//! on 18 cores while the Browser's order was intact (GH #453: 848 traced
//! runs, every leg's count within its claim).
//!
//! The pages whose tasks are each short (busy pages 1, 2, 4) make no order
//! claim: their loops refill the queue as fast as it drains, and a count of
//! their work scales with the host's speed. Their claim is that the
//! navigation completes at all; before the give-up. The work each test lets
//! its page do first is waited for by the page's own count, whose give-up
//! restarts while the count grows, under a limit on the whole wait five
//! times a starved host's time (`untilWork`, GH #605): a 30 s give-up on
//! the whole wait failed a starved host whose page was still working.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");
const site_mod = @import("busynav1_site.zig");
const stream_mod = @import("busynav1_stream.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Site = site_mod.Site;
const LeakChecked = fixture.LeakChecked;

const guard_ms = stream_mod.guard_ms;
const sleepMs = stream_mod.sleepMs;
const give_up = @import("give_up");
const Stream = stream_mod.Stream;
const Legs = stream_mod.Legs;
const observe = stream_mod.observe;
const readLegs = stream_mod.readLegs;

/// /heavy.html's chains: its queue holds one task of each.
const chains = site_mod.heavy_chains;

/// At most how many of the busy page's tasks start in a leg that waits only
/// for the task running when its work came - the command's (from the last
/// task the test saw when it started the navigation to the navigation's
/// start) and the response's (from the start to the response taken). The
/// claim is one (GH #453's census: 0 or 1 in each of 848 runs). The rest is
/// margin for COUNTS: a thread outside the Browser's - the devtools thread,
/// the network thread, the test's own - that comes late adds tasks without
/// changing any order. It stays below what a step that waits for the page's
/// queue counts from chain 0: the other `chains - 1` tasks of the round, or
/// more ([ruling flk453-2]).
const leg_bound: u32 = 5;

/// The order a navigation away from /heavy.html keeps: neither the command
/// nor the response waits for the page's queued tasks (at most `leg_bound`
/// tasks each), the commit waits for one queue at most (one task per
/// chain), and none of the old page's tasks runs after the commit.
fn expectOrder(what: []const u8, legs: Legs) !void {
    const kept = legs.command <= leg_bound and legs.response <= leg_bound and legs.commit <= chains and legs.after_commit == 0;
    if (!kept) std.debug.print("{s}: the busy page's tasks: {d} before the navigation started (at most {d}), {d} before its response was taken (at most {d}), {d} before the commit (at most {d}), {d} after it (none)\n", .{ what, legs.command, leg_bound, legs.response, leg_bound, legs.commit, chains, legs.after_commit });
    try testing.expect(legs.command <= leg_bound);
    try testing.expect(legs.response <= leg_bound);
    try testing.expect(legs.commit <= chains);
    try testing.expectEqual(@as(u32, 0), legs.after_commit);
}

// ============================================================================
// Pages whose tasks are each short: the navigation completes
// ============================================================================

/// The longest `untilWork` waits in all, its page working or not: a host too
/// slow for the work fails by name with the count it reached
/// (error.PageTooSlow) instead of holding a gate until the launcher's
/// per-test timeout (300 s, which also covers the test's two navigations
/// and its teardown) ends it unnamed. The starved hosts that failed the old
/// wait were doing /feed.html's 40 pages in about 35 s; this is five times
/// that.
const work_limit_ms: u64 = 180_000;

/// Wait until the page in `tab` has counted `work` units of its work
/// (`window.n`). The give-up is on the page's own progress, not on the
/// length of the wait (GH #605): how fast the page works is the host's
/// speed - a starved host grew /feed.html to 38 of its 40 pages in the 30 s
/// a give-up on the whole wait allowed - so the give-up restarts each time
/// the count grows, and a page that counts nothing more for `guard_ms`, one
/// that stopped working, fails (error.PageStoppedWorking). `work_limit_ms`
/// bounds the whole wait.
fn untilWork(allocator: std.mem.Allocator, host: *BrowserHost, tab: Browser.TabId, work: u32) !void {
    var counted: f64 = 0;
    var stalled: give_up.Deadline = .start(guard_ms);
    const whole: give_up.Deadline = .start(work_limit_ms);
    while (true) {
        const r = try host.evaluate(allocator, tab, "window.n || 0", .{}, give_up.hostCall(guard_ms));
        defer r.deinit(allocator);
        const parsed = try std.json.parseFromSlice(std.json.Value, allocator, r.json, .{});
        defer parsed.deinit();
        const n: f64 = switch (cdp.at(parsed.value, "value") orelse .null) {
            .integer => |i| @floatFromInt(i),
            .float => |f| f,
            else => 0,
        };
        if (n >= @as(f64, @floatFromInt(work))) return;
        if (n > counted) {
            counted = n;
            stalled = .start(guard_ms);
        } else if (stalled.expired()) {
            std.debug.print("the page stopped at {d} of {d} units of work: none more in {d} ms (the give-up)\n", .{ n, work, guard_ms });
            return error.PageStoppedWorking;
        }
        if (whole.expired()) {
            std.debug.print("the page was still working, at {d} of {d} units of work, when the wait's limit passed ({d} ms): the host is too slow for this test\n", .{ n, work, work_limit_ms });
            return error.PageTooSlow;
        }
        sleepMs(20);
    }
}

/// Open the busy page `path` in a tab of a fresh host, let it do `work`
/// units of its work, then navigate the tab to /other.html as the address
/// bar does: the new page loads (before the give-up).
fn navigateAwayFrom(path: []const u8, work: u32) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    stream_mod.giveUpWhenStopped(host);
    const tab = try host.createTab(.{});

    var url_buffer: [128]u8 = undefined;
    const busy = try host.navigate(allocator, tab, try site.url(&url_buffer, path), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) });
    allocator.free(busy);
    try untilWork(allocator, host, tab, work);

    const loaded = host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) }) catch |err| {
        std.debug.print("{s}: the new page not loaded ({s})\n", .{ path, @errorName(err) });
        return err;
    };
    defer allocator.free(loaded);
    try testing.expect(std.mem.endsWith(u8, loaded, "/other.html"));
}

test "busy page 1: the address bar navigates away from a page that posts tasks, messages and fetches back to back" {
    try navigateAwayFrom("/mixed.html", 2_000);
}

test "busy page 2: the address bar navigates away from an infinite scroll that has grown by 40 pages (GH #217)" {
    try navigateAwayFrom("/feed.html", 40);
}

// ============================================================================
// /heavy.html, whose every task runs 500 ms: the navigation's order
// ============================================================================

/// A fixture on /heavy.html with its page session observed, read until
/// chain 0 has started its second round: the moment a test starts its
/// navigation.
fn openHeavy(allocator: std.mem.Allocator, site: *Site, stream: *Stream, fx: *fixture.Fixture) !void {
    try observe(fx.client.?, fx.page_session);
    var url_buffer: [128]u8 = undefined;
    allocator.free(try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/heavy.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) }));
    stream.* = .init(fx.client.?, allocator);
    try stream.untilChainZero(2);
}

test "busy page 3: the address bar navigates away from a page whose every task runs 500 ms: neither the command nor the response waits for the page's queued tasks, the commit waits for one queue at most, and none of the old page's tasks runs after it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{ .give_up = stream_mod.host_give_up });
    defer fx.close();
    var stream: Stream = undefined;
    try openHeavy(allocator, site, &stream, &fx);

    var url_buffer: [128]u8 = undefined;
    const loaded = try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) });
    defer allocator.free(loaded);
    try testing.expect(std.mem.endsWith(u8, loaded, "/other.html"));
    try expectOrder("the address bar", try readLegs(&stream, "/other.html", .response_received));
}

/// The answer to command `id`, if it comes before the give-up: each round
/// is a DevTools-thread round trip (Browser.getVersion). OWNED, or null.
fn answerWithin(fx: *fixture.Fixture, id: i64) !?std.json.Parsed(std.json.Value) {
    const client = fx.client.?;
    var prefix_buffer: [32]u8 = undefined;
    const prefix = try std.fmt.bufPrint(&prefix_buffer, "{{\"id\":{d},", .{id});
    const deadline: give_up.Deadline = .start(guard_ms);
    while (true) {
        for (client.queued.items, 0..) |text, i| {
            if (!std.mem.startsWith(u8, text, prefix)) continue;
            const owned = client.queued.orderedRemove(i);
            defer fx.allocator.free(owned);
            return try std.json.parseFromSlice(std.json.Value, fx.allocator, owned, .{});
        }
        if (deadline.expired()) return null;
        const r = try fx.call("Browser.getVersion", "{}", "");
        r.deinit();
        sleepMs(5);
    }
}

test "busy page 4: CDP Page.navigate away from a page that posts tasks, messages and fetches back to back is answered and the new page loads" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{ .give_up = stream_mod.host_give_up });
    defer fx.close();

    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    allocator.free(try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/mixed.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) }));
    try untilWork(allocator, fx.host, fx.tab, 2_000);

    const nav = try fx.sendOnly("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/other.html")}), fx.page_session);
    const answered = (try answerWithin(&fx, nav)) orelse {
        std.debug.print("/mixed.html: Page.navigate not answered\n", .{});
        return error.NoAnswer;
    };
    defer answered.deinit();
    try testing.expect(cdp.at(answered.value, "result.frameId") != null);
    // The new page loads: the tab shows it, complete.
    const deadline: give_up.Deadline = .start(guard_ms);
    while (true) {
        const result = try fx.host.evaluate(allocator, fx.tab, "location.pathname + ' ' + document.readyState", .{}, give_up.hostCall(guard_ms));
        defer result.deinit(allocator);
        if (std.mem.indexOf(u8, result.json, "/other.html complete") != null) break;
        if (deadline.expired()) {
            std.debug.print("/mixed.html: the new page not loaded: {s}\n", .{result.json});
            return error.NeverLoaded;
        }
        sleepMs(20);
    }
}

test "busy page 5: CDP Page.navigate away from a page whose every task runs 500 ms: neither the command nor its response waits for the page's queued tasks, the answer comes before the commit's queue, and none of the old page's tasks runs after the commit" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{ .give_up = stream_mod.host_give_up });
    defer fx.close();
    var stream: Stream = undefined;
    try openHeavy(allocator, site, &stream, &fx);

    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    const nav = try fx.sendOnly("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/other.html")}), fx.page_session);
    try expectOrder("Page.navigate", try readLegs(&stream, "/other.html", .{ .answer = nav }));
}

/// The MCP server's tools/call `name` with `arguments`: its first text.
fn mcpTool(server: *devtools.mcp.server.McpServer, arena: std.mem.Allocator, id: u32, name: []const u8, arguments: []const u8) ![]const u8 {
    const message = try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/call\",\"params\":{{\"name\":\"{s}\",\"arguments\":{s}}}}}", .{ id, name, arguments });
    const answer = (try server.handle(arena, message)) orelse return error.NoAnswer;
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, answer, .{});
    const result = parsed.object.get("result") orelse return error.NoResult;
    return result.object.get("content").?.array.items[0].object.get("text").?.string;
}

test "busy page 6: MCP navigate_page away from a page whose every task runs 500 ms keeps the address bar's order" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    stream_mod.giveUpWhenStopped(host);
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    const mcp_server = try devtools.mcp.server.McpServer.createWith(allocator, server, .{});
    defer mcp_server.destroy();
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    _ = (try mcp_server.handle(a, "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-11-25\",\"capabilities\":{},\"clientInfo\":{\"name\":\"test\",\"version\":\"1\"}}}")) orelse return error.NoAnswer;

    var url_buffer: [128]u8 = undefined;
    const heavy = try a.dupe(u8, try site.url(&url_buffer, "/heavy.html"));
    const opened = try mcpTool(mcp_server, a, 2, "navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f}}}", .{std.json.fmt(heavy, .{})}));
    try testing.expect(std.mem.startsWith(u8, opened, try std.fmt.allocPrint(a, "Successfully navigated to {s}.\n", .{heavy})));

    // A DevTools client of the same server observes the page MCP drives.
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    if (client.upgrade_status != 101) return error.UpgradeRefused;
    var page_id: [32]u8 = undefined;
    const session = try fixture.Fixture.attachPage(allocator, client, heavy, &page_id);
    defer allocator.free(session);
    try observe(client, session);
    var stream: Stream = .init(client, allocator);
    // What Runtime.enable replayed came before its answer: the page's tasks
    // from before the observer, dropped.
    stream.dropInHand();
    try stream.untilChainZero(1);

    const other = try a.dupe(u8, try site.url(&url_buffer, "/other.html"));
    const navigated = try mcpTool(mcp_server, a, 3, "navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f},\"timeout\":{d}}}", .{ std.json.fmt(other, .{}), guard_ms }));
    const want = try std.fmt.allocPrint(a, "Successfully navigated to {s}.\n", .{other});
    if (!std.mem.startsWith(u8, navigated, want)) std.debug.print("navigate_page answered: {s}\n", .{navigated});
    try testing.expect(std.mem.startsWith(u8, navigated, want));
    try expectOrder("navigate_page", try readLegs(&stream, "/other.html", .response_received));
}

test "busy page 7: the old page's tasks that run while the navigation commits see only the old document, and none runs after its pagehide - the new one is created early, never shown early ([ruling busynav1-3])" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{ .give_up = stream_mod.host_give_up });
    defer fx.close();
    try observe(fx.client.?, fx.page_session);

    var url_buffer: [128]u8 = undefined;
    allocator.free(try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/heavy-log.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) }));
    var stream: Stream = .init(fx.client.?, allocator);
    try stream.untilChainZero(2);
    const loaded = try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(guard_ms) });
    allocator.free(loaded);
    const legs = try readLegs(&stream, "/other.html", .response_received);
    // Tasks of the old page did run while the navigation went on: the
    // commit waits for its place behind them. None ran after it.
    if (legs.commit == 0 or legs.after_commit != 0) std.debug.print("the old page's tasks: {any}\n", .{legs});
    try testing.expect(legs.commit > 0);
    try testing.expectEqual(@as(u32, 0), legs.after_commit);

    // The new page reads what the old one noted (same origin, same tab:
    // the same sessionStorage).
    const logged = try fx.host.evaluate(allocator, fx.tab, "sessionStorage.log", .{}, give_up.hostCall(guard_ms));
    defer logged.deinit(allocator);
    const remote = try std.json.parseFromSlice(std.json.Value, allocator, logged.json, .{});
    defer remote.deinit();
    const text = cdp.stringAt(remote.value, "value") orelse return error.NoLog;
    const log = try std.json.parseFromSlice(std.json.Value, allocator, text, .{});
    defer log.deinit();
    const entries = log.value.array.items;
    try testing.expect(entries.len >= 2);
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
    }
}
