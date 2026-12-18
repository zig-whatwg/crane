//! Two fetch()es of one URL whose response has an ETag and no freshness, in
//! a Browser (GitHub #588, lane net10). The second fetch starts while the
//! first one's body is still arriving. Chrome 159 and Firefox 161 send it
//! with If-None-Match, answered 304, and serve the stored body (Chrome at
//! the first one's headers, Firefox once its write ended; lane net10's
//! probe, 2026-12-18); Safari 27.3 sends it unconditionally. Crane waits for
//! the write to end, then revalidates: the server counts one 200 and one
//! 304, and both fetches read the whole body.
//!
//! Deterministic: the server sends the headers and half the body at once
//! and the rest only when the test lets it go (`trickle`), after the page
//! started the second fetch. Each Browser allocates from a leak-checking
//! DebugAllocator of its own.
const std = @import("std");
const Browser = @import("browser").Browser;
const http = @import("hc1_http_server.zig");

const body = "the first half of it|and the second half";

const page_url = "http://hc1.test/page.html";

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, browser.allocator);
}

fn waitForAnswer(browser: *Browser) ![]u8 {
    for (0..3000) |_| {
        const answer = try evaluate(browser, "globalThis.answer");
        if (!std.mem.eql(u8, answer, "pending")) return answer;
        browser.allocator.free(answer);
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

fn runInPage(browser: *Browser, comptime source: []const u8) ![]u8 {
    const launch = "globalThis.answer = 'pending'; (async () => {" ++ source ++ "})().then(r => { answer = String(r); }, e => { answer = 'threw:' + e; }); 'ok'";
    const started = try evaluate(browser, launch);
    browser.allocator.free(started);
    return waitForAnswer(browser);
}

fn expectInPage(browser: *Browser, comptime source: []const u8, want: []const u8) !void {
    const got = try runInPage(browser, source);
    defer browser.allocator.free(got);
    try std.testing.expectEqualStrings(want, got);
}

fn startBrowser(allocator: std.mem.Allocator, server: *http.Server) !*Browser {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const browser = try Browser.init(allocator, .{
        .snapshot_path = "",
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
    errdefer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body>", .{ .base_url = page_url });
    return browser;
}

const DebugAllocator = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

/// A few turns of the page's loop: long enough for a request that does not
/// wait to have left.
const settle_turns = "await new Promise(r => setTimeout(r, 30));";

test "net10 validator wait Browser: a second fetch of an ETag-only URL whose body is still arriving revalidates once it is stored - one 200, one 304" {
    const routes = [_]http.Route{.{ .path = "/etag", .body = body, .cache_control = "", .etag = "\"v1\"", .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();

    // The first fetch's headers are in, half its body; then the second.
    try expectInPage(browser, "const a = await fetch('/etag'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/etag').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    // It waits for the response on its way: no second request yet (before
    // #588 it went at once, with no validator, and got a second 200).
    try std.testing.expectEqual(@as(u32, 1), server.count("/etag"));
    server.release();
    try expectInPage(browser, "return [await globalThis.a, await globalThis.b].join(',');", body ++ "," ++ body);
    // Then it revalidated what was stored: If-None-Match, answered 304.
    try std.testing.expectEqual(@as(u32, 2), server.count("/etag"));
    try std.testing.expectEqual(@as(u32, 1), server.notModified("/etag"));
}

test "net10 validator wait Browser: with no validator the second fetch still goes at once (GitHub #583 unchanged)" {
    const routes = [_]http.Route{.{ .path = "/bare", .body = body, .cache_control = "", .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const a = await fetch('/bare'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/bare').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    for (0..500) |_| {
        if (server.count("/bare") >= 2) break;
        _ = try browser.runEventLoopBlocking(10);
    }
    try std.testing.expectEqual(@as(u32, 2), server.count("/bare"));
    server.release();
    try expectInPage(browser, "return [await globalThis.a, await globalThis.b].join(',');", body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 0), server.notModified("/bare"));
}
