//! A Browser's request for a URL whose cacheable response another fetch of
//! the same Browser is still bringing - its request out, or its body half
//! there - is answered from that response once it is stored: the server
//! sees one request (GitHub #570, lane hc1, [ruling hc1-1]). For a
//! subresource, for a navigation (an iframe's), and for a dedicated worker
//! on its own thread waiting on its page's fetch. The writer aborted sends
//! the waiter to the network (no hang); the waiter aborted leaves the
//! writer alone; a Browser that ends with a waiter pending ends cleanly.
//!
//! Deterministic: the server holds the response (`hold`) or the second half
//! of its body (`trickle`) until the test lets it go, which it does only
//! after the page started the second request - so the second request always
//! starts while the first is in flight, whatever the host's load. Each
//! Browser allocates from a leak-checking DebugAllocator of its own.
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

/// Run `source` (an async function's body, its result a string) in the
/// page, and answer its result.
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
/// wait to have left (the server counts it whenever it arrives).
const settle_turns = "await new Promise(r => setTimeout(r, 30));";

test "hc1 in-flight Browser: a fetch while the URL's body is half there is answered from it - one request" {
    const routes = [_]http.Route{.{ .path = "/mid.txt", .body = body, .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    // The first response's headers are in, half its body; then the second.
    try expectInPage(browser, "const a = await fetch('/mid.txt'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/mid.txt').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "return [await globalThis.a, await globalThis.b].join(',');", body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/mid.txt"));
}

test "hc1 in-flight Browser: a fetch while the URL's request is out, before any response, waits for it - one request" {
    const routes = [_]http.Route{.{ .path = "/held.txt", .body = body, .hold = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "globalThis.a = fetch('/held.txt').then(r => r.text());" ++
        "globalThis.b = fetch('/held.txt').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "return [await globalThis.a, await globalThis.b].join(',');", body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/held.txt"));
}

test "hc1 in-flight Browser: an iframe navigation while the document's body is half there is answered from it - one request" {
    const doc = "<!doctype html><body>framed document, first half|and its second half";
    const routes = [_]http.Route{.{ .path = "/frame.html", .body = doc, .content_type = "text/html", .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const a = await fetch('/frame.html'); globalThis.a = a.text();" ++
        "const f = document.createElement('iframe');" ++
        "globalThis.framed = new Promise(resolve => { f.onload = () => resolve(f.contentDocument.body.textContent); });" ++
        "f.src = '/frame.html'; document.body.append(f);" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "const text = await globalThis.a; return [text.length, await globalThis.framed].join(',');", "68,framed document, first half|and its second half");
    try std.testing.expectEqual(@as(u32, 1), server.count("/frame.html"));
}

test "hc1 in-flight Browser: a dedicated worker's fetch, on its own thread, waits on its page's and is answered from it" {
    const routes = [_]http.Route{.{ .path = "/shared.txt", .body = body, .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser,
        \\const a = await fetch('/shared.txt'); globalThis.a = a.text();
        \\const source = `onmessage = async () => {
        \\  const p = fetch('http://hc1.test/shared.txt');
        \\  postMessage('started');
        \\  postMessage(await (await p).text());
        \\};`;
        \\const worker = new Worker(URL.createObjectURL(new Blob([source], { type: 'text/javascript' })));
        \\globalThis.worker = worker;
        \\const messages = [];
        \\let started, finished;
        \\const once = new Promise(r => { started = r; });
        \\globalThis.fromWorker = new Promise(r => { finished = r; });
        \\worker.onmessage = e => { messages.push(e.data); if (messages.length === 1) started(); else finished(e.data); };
        \\worker.postMessage('go');
        \\await once;
    ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "const text = [await globalThis.a, await globalThis.fromWorker].join(','); globalThis.worker.terminate(); return text;", body ++ "," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/shared.txt"));
}

test "hc1 in-flight Browser: the writer aborted mid-body sends its waiter to the network, which answers it" {
    const routes = [_]http.Route{.{ .path = "/abort.txt", .body = body, .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const controller = new AbortController();" ++
        "const a = await fetch('/abort.txt', { signal: controller.signal });" ++
        "globalThis.a = a.text().then(() => 'read', e => e.name);" ++
        "globalThis.b = fetch('/abort.txt').then(r => r.text());" ++ settle_turns ++
        "controller.abort();" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "return [await globalThis.a, await globalThis.b].join(',');", "AbortError," ++ body);
    // The waiter asked the network itself once nothing was to be stored.
    try std.testing.expectEqual(@as(u32, 2), server.count("/abort.txt"));
}

test "hc1 in-flight Browser: the waiter aborted leaves the writer alone - it is stored, and the next fetch is a hit" {
    const routes = [_]http.Route{.{ .path = "/waiter.txt", .body = body, .trickle = true }};
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const a = await fetch('/waiter.txt'); globalThis.a = a.text();" ++
        "const controller = new AbortController();" ++
        "globalThis.b = fetch('/waiter.txt', { signal: controller.signal }).then(() => 'resolved', e => e.name);" ++
        settle_turns ++ "controller.abort();" ++ settle_turns ++ "return 'started';", "started");
    server.release();
    try expectInPage(browser, "const a = await globalThis.a; const b = await globalThis.b;" ++
        "const c = await (await fetch('/waiter.txt')).text(); return [a, b, c].join(',');", body ++ ",AbortError," ++ body);
    try std.testing.expectEqual(@as(u32, 1), server.count("/waiter.txt"));
}

test "hc1 in-flight Browser: a Browser that ends with a request waiting on another ends cleanly" {
    const routes = [_]http.Route{.{ .path = "/end.txt", .body = body, .trickle = true }};
    // The server outlives the Browser: its trickled half goes only at stop.
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var debug: DebugAllocator = .init;
    defer std.testing.expect(debug.deinit() == .ok) catch @panic("leaked");
    const browser = try startBrowser(debug.allocator(), server);
    defer browser.deinit();
    try expectInPage(browser, "const a = await fetch('/end.txt'); globalThis.a = a.text();" ++
        "globalThis.b = fetch('/end.txt').then(r => r.text());" ++ settle_turns ++ "return 'started';", "started");
    // Ends here, the writer mid-body and its waiter waiting: the deferred
    // deinit, then the allocator's leak check.
    try std.testing.expectEqual(@as(u32, 1), server.count("/end.txt"));
}
