//! A navigation the browser's own UI starts - the address bar, CDP/MCP
//! Page.navigate - has no sourceDocument, and HTML "snapshot source snapshot
//! params" step 1 gives it has transient activation TRUE (navigate step 2;
//! step 5 asserts its userInvolvement is "browser UI"). "Create navigation
//! params by fetching" step 9 then sets the request's user-activation, and
//! Fetch Metadata sends `Sec-Fetch-User: ?1` (Chrome; Firefox's
//! dom/security/SecFetch.cpp AddSecFetchUser; Safari ships no
//! Sec-Fetch-User). A traversal or reload with no source document is not
//! one: "apply the history step" step 12.4 snapshots the navigable's active
//! document instead, whose Window has no activation here
//! (fetch/metadata/generated/window-history.https.sub.html: no
//! sec-fetch-user for history.back/forward). Lane secfetchuser1.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const Site = @import("site.zig").Site;

const TitleGoal = struct {
    browser: *Browser,
    prefix: []const u8,
    seen: ?[]u8 = null,

    fn met(context: *anyopaque) bool {
        const self: *TitleGoal = @ptrCast(@alignCast(context));
        const ctx = self.browser.current_context orelse return false;
        const title = ctx.evaluateScriptToString("document.title", testing.allocator) catch return false;
        if (std.mem.startsWith(u8, title, self.prefix)) {
            self.seen = title;
            return true;
        }
        testing.allocator.free(title);
        return false;
    }
};

/// Run the loop until the page's title starts with `prefix` ("loads <n>"),
/// and expect it to be `expected`.
fn expectTitle(browser: *Browser, prefix: []const u8, expected: []const u8) !void {
    var goal: TitleGoal = .{ .browser = browser, .prefix = prefix };
    const outcome = try browser.spinEventLoopUntil(.{ .context = &goal, .met = TitleGoal.met }, 15_000);
    defer if (goal.seen) |title| testing.allocator.free(title);
    try testing.expectEqual(Browser.SpinOutcome.met, outcome);
    try testing.expectEqualStrings(expected, goal.seen.?);
}

test "the address bar's navigation sends Sec-Fetch-User: ?1; the browser's reload and the page's own reload do not" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    const url = try site.url(testing.allocator, "/user-activation.html");
    defer testing.allocator.free(url);

    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    // The embedder's first load and the console's .open: navigate with no
    // sourceDocument, userInvolvement "browser UI" - activation true.
    try browser.navigate(url, .window);
    try expectTitle(browser, "loads 1", "loads 1 user ?1");
    try browser.navigateInPlace(url);
    try expectTitle(browser, "loads 2", "loads 2 user ?1");

    // The reload button: "reload" -> "apply the history step" with no source
    // snapshot params, so step 12.4 snapshots the active document, which has
    // no transient activation.
    try browser.reloadTraversable(browser.hostTraversableId() orelse return error.NoTraversable);
    try expectTitle(browser, "loads 3", "loads 3 user -");

    // The page's own location.reload(), with no activation: none either.
    try browser.current_context.?.runScript("location.reload();");
    try expectTitle(browser, "loads 4", "loads 4 user -");
}

test "CDP Page.navigate sends Sec-Fetch-User: ?1; back and forward do not" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    const first = try site.url(testing.allocator, "/user-activation.html?first");
    defer testing.allocator.free(first);
    const second = try site.url(testing.allocator, "/user-activation.html?second");
    defer testing.allocator.free(second);

    // No back/forward cache: back and forward here fetch their pages again,
    // whose requests this test reads (since GitHub #534 a host page is kept
    // as a popup's is - [ruling bfh1-16]).
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .back_forward_cache_size = 0 });
    defer browser.deinit();
    try browser.navigate(first, .window);
    try expectTitle(browser, "loads 1", "loads 1 user ?1");
    const id = browser.hostTraversableId() orelse return error.NoTraversable;

    // Page.navigate (Browser.navigateNavigable): "browser UI", no
    // sourceDocument.
    _ = try browser.navigateNavigable(id, second, .{});
    try expectTitle(browser, "loads 2", "loads 2 user ?1");

    // The back button: "traverse the history by a delta" with no
    // sourceDocument; the entry's document is fetched again (the site
    // answers Cache-Control: no-store), and its request takes the active
    // document's snapshot - no activation.
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try expectTitle(browser, "loads 3", "loads 3 user -");
    // And forward.
    try testing.expect(try browser.traverseHistoryByDelta(id, 1));
    try expectTitle(browser, "loads 4", "loads 4 user -");
}
