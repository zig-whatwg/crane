//! Two fetch()es of one URL at once, in a Browser (GitHub #583, lane hc2,
//! [ruling hc2-1]). What the three browsers do with Promise.all of two
//! fetch()es of one URL (Chrome 159, Firefox 161, Safari 27.3; the probe
//! and its log: lane hc2's evidence, probe-browsers/), and what Crane does:
//! - A. headers late, no freshness, no validators: Chrome and Firefox send
//!   the second request when the first one's headers come (2016 / 2056 ms
//!   for two 1 s responses); Safari at once (1006 ms). Crane: the first pair
//!   as Chrome and Firefox; once the key's response could not answer the
//!   request that waited, later pairs overlap, as Safari's do.
//! - B. headers late, max-age: Chrome and Firefox one request; Safari two.
//!   Crane one.
//! - D. headers at once, body slow, no freshness: Chrome and Safari overlap;
//!   Firefox waits for the whole body (4169 ms). Crane overlaps.
//! - E. headers at once, body slow, max-age: Chrome joins the writer,
//!   Firefox waits for the end, one request each; Safari two. Crane one.
//!
//! Deterministic: the server holds each answer (`hold`) or the second half
//! of its body (`trickle`) until the test lets it go, which it does only
//! after the page started the second request. Each Browser allocates from
//! a leak-checking DebugAllocator of its own.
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

/// Turn the page's loop until the server has counted `want` requests for
/// `path` - a request that does not wait reaches it in a few turns.
fn expectCount(browser: *Browser, server: *http.Server, path: []const u8, want: u32) !void {
    for (0..500) |_| {
        if (server.count(path) >= want) break;
        _ = try browser.runEventLoopBlocking(10);
    }
    try std.testing.expectEqual(want, server.count(path));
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

/// Two fetch()es of `path` at once, both answers still held.
const start_pair = "globalThis.a = fetch(PATH).then(r => r.text());" ++
    "globalThis.b = fetch(PATH).then(r => r.text());" ++ settle_turns ++ "return 'started';";
const both = "return [await globalThis.a, await globalThis.b].join(',');";

fn pairOf(comptime path: []const u8) []const u8 {
    return "const PATH = '" ++ path ++ "';" ++ start_pair;
}

test "hc2 same URL Browser: A - a URL with no cache headers: the first pair waits for the headers, a later pair overlaps" {
    const routes = [_]http.Route{.{ .path = "/poll", .body = body, .cache_control = "", .hold = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();

    // The first round: the second fetch waits for the first one's headers
    // (Chrome 159 and Firefox 161 likewise).
    try expectInPage(browser, comptime pairOf("/poll"), "started");
    try std.testing.expectEqual(@as(u32, 1), server.count("/poll"));
    server.release();
    try expectInPage(browser, both, body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 2), server.count("/poll"));

    // That response could not answer the fetch that waited for it: from
    // here the key's fetches overlap (before #583: the second waited again,
    // every round).
    for (0..2) |round| {
        server.rehold();
        try expectInPage(browser, comptime pairOf("/poll"), "started");
        try expectCount(browser, server, "/poll", @intCast(4 + 2 * round));
        server.release();
        try expectInPage(browser, both, body ++ "," ++ body);
    }
}

test "hc2 same URL Browser: B - a cacheable URL whose headers are late: one request for the pair" {
    const routes = [_]http.Route{.{ .path = "/fresh", .body = body, .hold = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, comptime pairOf("/fresh"), "started");
    server.release();
    try expectInPage(browser, both, body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/fresh"));
}

test "hc2 same URL Browser: D - a URL with no cache headers whose body is slow: the pair overlaps" {
    const routes = [_]http.Route{.{ .path = "/big", .body = body, .cache_control = "", .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    // The first response's headers are in, half its body; then the second
    // fetch, which the headers already said the first cannot answer.
    try expectInPage(browser, "const a = await fetch('/big'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/big').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    try expectCount(browser, server, "/big", 2);
    server.release();
    try expectInPage(browser, both, body ++ "," ++ body);
}

test "hc2 same URL Browser: E - a cacheable URL whose body is slow: one request, the second fetch served from it" {
    const routes = [_]http.Route{.{ .path = "/bigfresh", .body = body, .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const a = await fetch('/bigfresh'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/bigfresh').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, both, body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/bigfresh"));
}
