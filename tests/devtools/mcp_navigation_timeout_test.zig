//! GH #120: the built-in MCP server's navigate_page and new_page answer by
//! the clock. Each of their waits has a deadline that a stream of events
//! cannot push back, and the browser stays usable for the next call.
//!
//! The reference is chrome-devtools-mcp 1.13.0 (src/tools/pages.ts,
//! src/utils/WaitForHelper.ts) over Puppeteer's page.goto: its
//! LifecycleWatcher starts the timeout before Page.navigate, so goto rejects
//! "Navigation timeout of <t> ms exceeded" at <t>, one deadline over the
//! navigation's answer and its load. navigate_page reports that in its text,
//! then waits up to <t> again for the navigation it saw start
//! (waitForEventsAfterAction's race with timeout(options.timeout), a timer
//! started after the action) and up to 3 s for a stable DOM. new_page fails
//! with goto's error and closes the tab it opened. Measured against Chrome
//! for Testing 157 (tmp/probes/cdp2/probe120.mjs, result-ref-chat-2.txt,
//! T = 3000): navigate_page on a page whose image never answers replied
//! after 6114 ms (2T and the stable DOM's ~100 ms), on a main resource that
//! never answers after 9010 ms and on a script that never returns after
//! 9005 ms (2T and the stable DOM's 3 s timeout); new_page after 3048 to
//! 3539 ms, its tab closed; the next navigation answered in ~120 ms.
//!
//! Before the fix every wait counted only the 10 ms slices in which no
//! message came, so a page that logs at every timer turn kept a navigation
//! from ever timing out.

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");

const Harness = @import("mcp1_harness.zig").Harness;
const Site = @import("mcp_timeout_site.zig").Site;

/// The timeout each call names: its answer names it back ("Navigation
/// timeout of 1000 ms exceeded"), which shows the call's own timeout ended
/// the wait. How long the call took is a LOWER bound only (lane count1): a
/// timeout never ends a wait early, and a loaded host only lengthens it. A
/// call that never answered (GH #120) hangs the test to the launcher's limit.
const timeout_ms = 1000;
/// navigate_page's waits: goto's timeout, then the started navigation's
/// timeout again (the reference's floor).
const navigate_floor_ms = 2 * timeout_ms;

const Timed = struct { text: []const u8, is_error: bool, since: give_up.Elapsed };

fn timedTool(h: *Harness, name: []const u8, arguments: []const u8) !Timed {
    const since: give_up.Elapsed = .start();
    const r = try h.tool(name, arguments);
    return .{ .text = r.text, .is_error = r.is_error, .since = since };
}

fn navigateArgs(h: *Harness, url: []const u8, timeout: ?u32) ![]const u8 {
    const a = h.arena.allocator();
    if (timeout) |t| return std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f},\"timeout\":{d}}}", .{ std.json.fmt(url, .{}), t });
    return std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f}}}", .{std.json.fmt(url, .{})});
}

fn newPageArgs(h: *Harness, url: []const u8, timeout: u32) ![]const u8 {
    return std.fmt.allocPrint(h.arena.allocator(), "{{\"url\":{f},\"timeout\":{d}}}", .{ std.json.fmt(url, .{}), timeout });
}

const goto_timeout_line = std.fmt.comptimePrint("Unable to navigate in the selected page: Navigation timeout of {d} ms exceeded.\n", .{timeout_ms});

/// The next navigation of page 1 succeeds: the browser is usable.
fn expectNavigates(h: *Harness, site: *Site) !void {
    const ok = try site.url(h.arena.allocator(), "/ok.html");
    const r = try timedTool(h, "navigate_page", try navigateArgs(h, ok, null));
    const want = try std.fmt.allocPrint(h.arena.allocator(), "Successfully navigated to {s}.\n", .{ok});
    try testing.expect(std.mem.startsWith(u8, r.text, want));
}

test "navigate_page answers by the clock while the page logs at every timer turn, and the next navigation works (GH #120)" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const url = try site.url(h.arena.allocator(), "/stream.html?navigate");
    const r = try timedTool(&h, "navigate_page", try navigateArgs(&h, url, timeout_ms));
    try testing.expect(!r.is_error);
    try testing.expect(std.mem.startsWith(u8, r.text, goto_timeout_line));
    try r.since.expectAtLeast(navigate_floor_ms, "navigate_page's two timeouts");
    try expectNavigates(&h, site);
}

test "new_page fails by the clock while its page logs at every timer turn, and closes its tab (GH #120)" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const url = try site.url(h.arena.allocator(), "/stream.html?new");
    const r = try timedTool(&h, "new_page", try newPageArgs(&h, url, timeout_ms));
    try testing.expect(r.is_error);
    try testing.expect(std.mem.startsWith(u8, r.text, std.fmt.comptimePrint("Error: Navigation timeout of {d} ms exceeded", .{timeout_ms})));
    try r.since.expectAtLeast(timeout_ms, "new_page's timeout");
    const pages = try h.tool("list_pages", "{}");
    try testing.expectEqualStrings("## Pages\n1: about:blank [selected]", pages.text);
    try expectNavigates(&h, site);
}

test "navigate_page to a main resource that never answers reports goto's timeout, as Puppeteer's single deadline does (GH #120)" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const url = try site.url(h.arena.allocator(), "/hang?main");
    const r = try timedTool(&h, "navigate_page", try navigateArgs(&h, url, timeout_ms));
    try testing.expect(!r.is_error);
    try testing.expect(std.mem.startsWith(u8, r.text, goto_timeout_line));
    try r.since.expectAtLeast(navigate_floor_ms, "navigate_page's two timeouts");
    try expectNavigates(&h, site);
}

test "navigate_page to a page whose script never returns answers by its timeout, and the next navigation ends the script (GH #120)" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const url = try site.url(h.arena.allocator(), "/loop.html");
    const r = try timedTool(&h, "navigate_page", try navigateArgs(&h, url, timeout_ms));
    try testing.expect(!r.is_error);
    try testing.expect(std.mem.startsWith(u8, r.text, goto_timeout_line));
    try r.since.expectAtLeast(navigate_floor_ms, "navigate_page's two timeouts");
    try expectNavigates(&h, site);
}

test "new_page to a page whose script never returns fails by its timeout and closes its tab (GH #120)" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const url = try site.url(h.arena.allocator(), "/loop.html");
    const r = try timedTool(&h, "new_page", try newPageArgs(&h, url, timeout_ms));
    try testing.expect(r.is_error);
    try testing.expect(std.mem.startsWith(u8, r.text, std.fmt.comptimePrint("Error: Navigation timeout of {d} ms exceeded", .{timeout_ms})));
    try r.since.expectAtLeast(timeout_ms, "new_page's timeout");
    const pages = try h.tool("list_pages", "{}");
    try testing.expectEqualStrings("## Pages\n1: about:blank [selected]", pages.text);
    try expectNavigates(&h, site);
}
