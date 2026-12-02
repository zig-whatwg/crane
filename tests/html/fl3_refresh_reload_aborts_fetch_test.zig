//! A declarative refresh to the document's own URL is a reload, and the
//! reload aborts the document's fetches once it begins.
//!
//! HTML's "shared declarative refresh steps" navigate (step 13), and navigate
//! step 24.3 aborts the active document and its descendants as soon as
//! beforeunload lets the navigation go on - before the replacement is
//! fetched. Crane reloads instead, as all three browsers do for a refresh to
//! the same URL (Document.refreshComesDue); its "apply the reload history
//! step" kept no abort, so a fetch the refreshing document had started raced
//! the reload's response: html/webappapis/dynamic-markup-insertion/
//! opening-the-input-stream/abort-refresh-immediate.window.js's fetch()
//! cases failed whenever the fetch's answer came first (lane flaky3). Firefox
//! and Safari stop the old document's loads when the reload begins
//! (nsDocShell::InternalLoad's StopInternal(STOP_NETWORK),
//! FrameLoader::continueLoadAfterNavigationPolicy's stopAllLoaders).
//!
//! The interleaving is forced by the loopback server: the page's fetch is
//! answered after 300 ms, the reloaded page after 1,500 ms. Without the abort
//! the fetch resolves first, every run. The page is the top-level one, and
//! window.name - kept by the browsing context across the reload - carries
//! the outcome to the reloaded document, which starts no fetch of its own.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const page_url = "http://fl3refresh.test/page.html";
const held_page_url = "http://fl3refresh.test/held-page.html";

const routes = [_]http.Route{
    .{
        .path = "/page.html",
        .content_type = "text/html",
        .body =
        \\<!doctype html><meta http-equiv=refresh content=0><script>
        \\  if (!name) onload = () => fetch('/slow.txt').then(() => { name = 'resolved'; }, () => { name = 'rejected'; });
        \\</script>
        ,
        .delay_ms = 1500,
    },
    .{ .path = "/slow.txt", .content_type = "text/plain", .body = "late", .delay_ms = 300 },
    // The refresh is inserted by the test once the fetch is at the server,
    // whose answer waits until the test lets it go.
    .{
        .path = "/held-page.html",
        .content_type = "text/html",
        .body =
        \\<!doctype html><script>
        \\  if (!name) onload = () => fetch('/held-slow.txt').then(() => { name = 'resolved'; }, () => { name = 'rejected'; });
        \\</script>
        ,
        .delay_ms = 1500,
    },
    .{ .path = "/held-slow.txt", .content_type = "text/plain", .body = "late", .held = true },
};

fn answer(browser: *Browser, script: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(script, testing.allocator);
}

fn openBrowser(server: *http.Server) !*Browser {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    return Browser.init(testing.allocator, .{
        .snapshot_path = "",
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
}

/// Turn the loop until the page's `name` says how its fetch ended (at most
/// 400 turns of 10 ms), and expect "rejected": the reload aborted it.
fn expectRejected(browser: *Browser) !void {
    var turns: usize = 0;
    while (turns < 400) : (turns += 1) {
        _ = try browser.runEventLoopBlocking(10);
        const now = try answer(browser, "name");
        defer testing.allocator.free(now);
        if (now.len > 0) break;
    }
    const result = try answer(browser, "name");
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("rejected", result);
}

test "a refresh's reload aborts the fetch its document started, before the reloaded document arrives" {
    // The fetch is at the server - a state awaited - when the refresh
    // comes: the abort is of a request in flight (lane netthread1: a request
    // goes out from the Browser's network thread, so one aborted in the task
    // that started it may or may not have left; the case below keeps that
    // shape).
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    const browser = try openBrowser(server);
    defer browser.deinit();
    try browser.navigate(held_page_url, .window);
    var turns: usize = 0;
    while (turns < 400 and server.count("/held-slow.txt") == 0) : (turns += 1) _ = try browser.runEventLoopBlocking(10);
    try testing.expectEqual(@as(u32, 1), server.count("/held-slow.txt"));
    // A refresh to the document's own URL, inserted now: HTML processes a
    // <meta http-equiv=refresh> when it is inserted.
    {
        const page = browser.current_context orelse return error.NoPage;
        try page.runScript("document.head.insertAdjacentHTML('beforeend', '<meta http-equiv=refresh content=0>');");
    }
    try expectRejected(browser);
    server.release("/held-slow.txt");
    turns = 0;
    while (turns < 100 and server.count("/held-page.html") < 2) : (turns += 1) _ = try browser.runEventLoopBlocking(10);
    try testing.expectEqual(@as(u32, 2), server.count("/held-page.html"));
    try testing.expectEqual(@as(u32, 1), server.count("/held-slow.txt"));
}

test "a refresh due at once aborts the fetch its document's onload started, sent or not" {
    // The original shape: the refresh comes due right after load, in the
    // turn after the one that started the fetch, which may or may not have
    // left the Browser by then. Either way the fetch is aborted, and nothing
    // of it is left.
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    const browser = try openBrowser(server);
    defer browser.deinit();
    try browser.navigate(page_url, .window);
    try expectRejected(browser);
    try testing.expect(server.count("/slow.txt") <= 1);
    var turns: usize = 0;
    while (turns < 100 and server.count("/page.html") < 2) : (turns += 1) _ = try browser.runEventLoopBlocking(10);
    try testing.expectEqual(@as(u32, 2), server.count("/page.html"));
}
