//! GH #220: a tab whose page keeps its agent's thread busy with work that
//! always returns - tasks posted back to back, fetches back to back, an
//! infinite scroll that never stops (GH #217's reddit.com feed) - is still
//! navigated away from, by the browser's UI (BrowserHost.navigate:
//! Browser.navigateTraversable, the address bar) and by CDP's Page.navigate,
//! within a bound. The pages are busynav1_site.zig's.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const browser_mod = @import("browser");
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");
const site_mod = @import("busynav1_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Site = site_mod.Site;
const LeakChecked = fixture.LeakChecked;

/// How long a navigation away from a busy page may take, a host's load
/// included: Chrome commits a browser-initiated navigation whatever the
/// old page's tasks do.
const bound_ms: i64 = 10_000;
/// How long the test waits before it calls the navigation a hang.
const guard_ms: u64 = 30_000;
/// How long the busy page runs before the navigation starts: its backlog
/// builds.
const busy_ms: u64 = 1_500;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

fn nowMs() i64 {
    return platform.monotonicMillis();
}

/// Open the busy page `path` in a tab of a fresh host, let it run, then
/// navigate the tab to /other.html as the address bar does: how long the
/// navigation took to load the new page (null: not within the guard).
fn navigateAwayFrom(path: []const u8) !void {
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
    sleepMs(busy_ms);

    // The page's script still answers: an evaluation waits only for the
    // task running now.
    const evaluate_start = nowMs();
    const counted = host.evaluate(allocator, tab, "String(window.n)", .{}, guard_ms) catch |err| {
        std.debug.print("{s}: evaluate failed after {d} ms: {s}\n", .{ path, nowMs() - evaluate_start, @errorName(err) });
        return err;
    };
    const evaluate_ms = nowMs() - evaluate_start;
    defer counted.deinit(allocator);

    const start = nowMs();
    const loaded = host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = guard_ms }) catch |err| {
        std.debug.print("{s}: navigation away not loaded after {d} ms ({s}); /other.html requested {d} times; the page had counted {s} (evaluate {d} ms)\n", .{ path, nowMs() - start, @errorName(err), site.other_requests.load(.acquire), counted.json, evaluate_ms });
        return err;
    };
    defer allocator.free(loaded);
    const took = nowMs() - start;
    std.debug.print("{s}: counted {s} (evaluate {d} ms); navigation away loaded in {d} ms\n", .{ path, counted.json, evaluate_ms, took });
    try testing.expect(std.mem.endsWith(u8, loaded, "/other.html"));
    try testing.expect(took <= bound_ms);
}

test "busy page 1: the address bar navigates away from a page that runs 32 setTimeout(0) chains" {
    try navigateAwayFrom("/timers.html");
}

test "busy page 2: the address bar navigates away from a page that runs 32 postMessage loops" {
    try navigateAwayFrom("/messages.html");
}

test "busy page 3: the address bar navigates away from a page that runs 32 MessageChannel ping-pongs" {
    try navigateAwayFrom("/channel.html");
}

test "busy page 4: the address bar navigates away from a page that runs 32 fetch loops to its own host" {
    try navigateAwayFrom("/fetches.html");
}

test "busy page 5: the address bar navigates away from a page whose fetches to its own host outrun the host's connections" {
    try navigateAwayFrom("/fanout.html");
}

test "busy page 6: the address bar navigates away from an infinite scroll whose sentinel always intersects (GH #217)" {
    try navigateAwayFrom("/feed.html");
}

test "busy page 7: the address bar navigates away from a page that does all of these at once" {
    try navigateAwayFrom("/mixed.html");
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

test "busy page 8: CDP Page.navigate away from a page that does all of these at once is answered and the new page loads" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try fixture.Fixture.open(allocator, .{});
    defer fx.close();

    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    const busy = try fx.host.navigate(allocator, fx.tab, try site.url(&url_buffer, "/mixed.html"), .{ .wait = .complete, .timeout_ms = guard_ms });
    allocator.free(busy);
    sleepMs(busy_ms);

    const start = nowMs();
    const nav = try fx.sendOnly("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/other.html")}), fx.page_session);
    const answered = (try answerWithin(&fx, nav, @intCast(guard_ms))) orelse {
        std.debug.print("Page.navigate: no answer after {d} ms; /other.html requested {d} times\n", .{ nowMs() - start, site.other_requests.load(.acquire) });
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
            std.debug.print("Page.navigate answered in {d} ms; the new page not loaded after {d} ms: {s}\n", .{ answer_ms, nowMs() - start, result.json });
            return error.NeverLoaded;
        }
        sleepMs(20);
    }
    const took = nowMs() - start;
    std.debug.print("Page.navigate answered in {d} ms; the new page loaded in {d} ms\n", .{ answer_ms, took });
    try testing.expect(took <= bound_ms);
}
