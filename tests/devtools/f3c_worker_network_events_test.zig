//! Network events of a worker's own requests (lane cdpworker1 batch F3c1, GH
//! #87; queue 129). Each worker target is its own Network client in Chrome.
//! A worker's request reports on the worker's session, and only while
//! Network is enabled there. The page session gets none of it, except a
//! dedicated worker's ExtraInfo events, which Chrome attributes to the
//! worker's page under the same requestId. Chrome for Testing
//! 157.0.8103.78, raw-CDP probe tmp/probes/cdpworker1/probe4.mjs ->
//! result-chrome-4.txt:
//! - requestWillBeSent on the worker session has no frameId, loaderId "",
//!   the worker script's URL as documentURL and type "Fetch"; then
//!   responseReceived (hasExtraInfo: true), dataReceived and
//!   loadingFinished, all with the same requestId;
//! - a dedicated worker's requestWillBeSentExtraInfo and
//!   responseReceivedExtraInfo go to the PAGE session under that id; a
//!   shared worker's request has no ExtraInfo at all;
//! - getResponseBody answers on the worker session, and on the page session
//!   it is -32000 "No resource with given identifier found";
//! - a POST carries hasPostData and postData, and getRequestPostData
//!   answers on the worker session;
//! - nothing is reported after Network.disable, and a request still in
//!   flight when its worker is terminated reports nothing more.

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const sessionOf = fixture.sessionOf;
const LeakChecked = fixture.LeakChecked;

/// A dedicated worker `w` of the page, started and attached (not held), with
/// Network enabled on its session and on the page's: its session, copied
/// into `buffer`.
fn startWorker(fx: *Fixture, buffer: []u8, enable: bool) ![]const u8 {
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    const session = sessionOf(attached.value, buffer);
    try fx.expectLog(1, "started");
    try fx.ok("Network.enable", "{}", fx.page_session);
    if (enable) try fx.ok("Network.enable", "{}", session);
    return session;
}

/// Post `message` to the worker and wait for the page's log to hold
/// `count` entries, `expected` joined.
fn ask(fx: *Fixture, message: []const u8, count: usize, expected: []const u8) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('{s}'); 0", .{message})));
    try fx.expectLog(count, expected);
}

/// Whether any queued message is a `method` event - exactly, or any
/// Network event for "Network." - on `session` (any when null) for the
/// request `request_id`, after a devtools-thread round trip.
fn anyEvent(fx: *Fixture, method_name: []const u8, session: ?[]const u8, request_id: ?[]const u8) !bool {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    const prefix = std.mem.eql(u8, method_name, "Network.");
    for (fx.client.?.queued.items) |text| {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{});
        defer parsed.deinit();
        const method = cdp.stringAt(parsed.value, "method") orelse continue;
        if (if (prefix) !std.mem.startsWith(u8, method, method_name) else !std.mem.eql(u8, method, method_name)) continue;
        if (session) |want| if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", want)) continue;
        if (request_id) |id| if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "params.requestId") orelse "", id)) continue;
        return true;
    }
    return false;
}

/// The next `method` event on `session` for the request `request_id`: the
/// session's events for other requests are passed over. The page session
/// also hears the page's own requests once Network is enabled there - its
/// favicon, which the page may fetch late on a loaded host - so the first
/// ExtraInfo there need not be the worker's (a Linux gate at 6b811e219
/// read "75658.1", a page request, where F3c 1 waited for its worker's).
fn awaitFor(fx: *Fixture, method: []const u8, session: []const u8, request_id: []const u8) !std.json.Parsed(std.json.Value) {
    while (true) {
        const event = try fx.awaitEvent(method, session, null);
        if (std.mem.eql(u8, cdp.stringAt(event.value, "params.requestId") orelse "", request_id)) return event;
        event.deinit();
    }
}

test "F3c 1: a dedicated worker's fetch reports requestWillBeSent, responseReceived, dataReceived and loadingFinished on its session in Chrome's shape, and the page session gets only its two ExtraInfo events" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const session = try startWorker(&fx, &session_buffer, true);
    try ask(&fx, "fetch|/data.json?d1", 2, "started,status 200");

    const sent = try fx.awaitEvent("Network.requestWillBeSent", session, null);
    defer sent.deinit();
    var url_buffer: [96]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/data.json?d1"), cdp.stringAt(sent.value, "params.request.url").?);
    try testing.expectEqualStrings("", cdp.stringAt(sent.value, "params.loaderId").?);
    try testing.expect(cdp.at(sent.value, "params.frameId") == null);
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/dw.js"), cdp.stringAt(sent.value, "params.documentURL").?);
    try testing.expectEqualStrings("Fetch", cdp.stringAt(sent.value, "params.type").?);
    const id = cdp.stringAt(sent.value, "params.requestId").?;

    const received = try fx.awaitEvent("Network.responseReceived", session, null);
    defer received.deinit();
    try testing.expectEqualStrings(id, cdp.stringAt(received.value, "params.requestId").?);
    try testing.expectEqualStrings("", cdp.stringAt(received.value, "params.loaderId").?);
    try testing.expectEqualStrings("Fetch", cdp.stringAt(received.value, "params.type").?);
    try testing.expect(cdp.at(received.value, "params.hasExtraInfo").?.bool);
    try testing.expectEqual(@as(i64, 200), cdp.at(received.value, "params.response.status").?.integer);
    const data = try fx.awaitEvent("Network.dataReceived", session, null);
    defer data.deinit();
    try testing.expectEqualStrings(id, cdp.stringAt(data.value, "params.requestId").?);
    const finished = try fx.awaitEvent("Network.loadingFinished", session, null);
    defer finished.deinit();
    try testing.expectEqualStrings(id, cdp.stringAt(finished.value, "params.requestId").?);

    // The ExtraInfo goes to the page's session, under the worker request's id.
    const request_extra = try awaitFor(&fx, "Network.requestWillBeSentExtraInfo", fx.page_session, id);
    defer request_extra.deinit();
    try testing.expect(cdp.at(request_extra.value, "params.headers") != null);
    const response_extra = try awaitFor(&fx, "Network.responseReceivedExtraInfo", fx.page_session, id);
    defer response_extra.deinit();
    try testing.expectEqual(@as(i64, 200), cdp.at(response_extra.value, "params.statusCode").?.integer);
    // Nothing else of it on the page session; no ExtraInfo on the worker's.
    try testing.expect(!try anyEvent(&fx, "Network.requestWillBeSent", fx.page_session, id));
    try testing.expect(!try anyEvent(&fx, "Network.responseReceived", fx.page_session, id));
    try testing.expect(!try anyEvent(&fx, "Network.loadingFinished", fx.page_session, id));
    try testing.expect(!try anyEvent(&fx, "Network.requestWillBeSentExtraInfo", session, id));
}

test "F3c 2: getResponseBody answers a worker request's body on the worker session, and on the page session is Chrome's 'No resource with given identifier found'" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const session = try startWorker(&fx, &session_buffer, true);
    try ask(&fx, "fetch|/data.json?b1", 2, "started,status 200");
    const finished = try fx.awaitEvent("Network.loadingFinished", session, null);
    defer finished.deinit();
    var params_buffer: [96]u8 = undefined;
    const params = try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(finished.value, "params.requestId").?});

    const body = try fx.call("Network.getResponseBody", params, session);
    defer body.deinit();
    try testing.expectEqualStrings("{\"ok\":true}", cdp.stringAt(body.value, "result.body").?);
    try testing.expect(!cdp.at(body.value, "result.base64Encoded").?.bool);
    const on_page = try fx.call("Network.getResponseBody", params, fx.page_session);
    defer on_page.deinit();
    try testing.expectEqual(@as(i64, -32000), cdp.at(on_page.value, "error.code").?.integer);
    try testing.expectEqualStrings("No resource with given identifier found", cdp.stringAt(on_page.value, "error.message").?);
}

test "F3c 3: a worker's POST carries its body in requestWillBeSent, and getRequestPostData answers it on the worker session" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const session = try startWorker(&fx, &session_buffer, true);
    try ask(&fx, "post|/data.json?p1", 2, "started,status 200");
    const sent = try fx.awaitEvent("Network.requestWillBeSent", session, null);
    defer sent.deinit();
    try testing.expectEqualStrings("POST", cdp.stringAt(sent.value, "params.request.method").?);
    try testing.expect(cdp.at(sent.value, "params.request.hasPostData").?.bool);
    try testing.expectEqualStrings("hello worker", cdp.stringAt(sent.value, "params.request.postData").?);
    var params_buffer: [96]u8 = undefined;
    const post_data = try fx.call("Network.getRequestPostData", try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(sent.value, "params.requestId").?}), session);
    defer post_data.deinit();
    try testing.expectEqualStrings("hello worker", cdp.stringAt(post_data.value, "result.postData").?);
}

test "F3c 4: a worker's requests report nothing before Network.enable on its session, and nothing after Network.disable" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const session = try startWorker(&fx, &session_buffer, false);
    try ask(&fx, "fetch|/data.json?e0", 2, "started,status 200");
    try testing.expect(!try anyEvent(&fx, "Network.", session, null));

    try fx.ok("Network.enable", "{}", session);
    try ask(&fx, "fetch|/data.json?e1", 3, "started,status 200,status 200");
    const finished = try fx.awaitEvent("Network.loadingFinished", session, null);
    finished.deinit();
    try fx.ok("Network.disable", "{}", session);
    // Drop what came of e1, then nothing more may come.
    dropNetwork(&fx);
    try ask(&fx, "fetch|/data.json?e2", 4, "started,status 200,status 200,status 200");
    try testing.expect(!try anyEvent(&fx, "Network.", session, null));
}

test "F3c 5: a shared worker's fetch reports on the shared worker's session, with no ExtraInfo anywhere" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false, .browser_auto_attach = false });
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    try fx.expectEvaluate("new Promise((r) => { window.s = new SharedWorker('/shared.js'); s.port.onmessage = (e) => r(e.data); s.port.start(); })", "{\"type\":\"string\",\"value\":\"connected\"}");
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const session = sessionOf(attached.value, &session_buffer);
    try fx.ok("Network.enable", "{}", session);
    try fx.expectEvaluate("new Promise((r) => { s.port.onmessage = (e) => r(e.data); s.port.postMessage('/data.json?sh1'); })", "{\"type\":\"string\",\"value\":\"status 200\"}");

    const sent = try fx.awaitEvent("Network.requestWillBeSent", session, null);
    defer sent.deinit();
    var url_buffer: [96]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/shared.js"), cdp.stringAt(sent.value, "params.documentURL").?);
    const id = cdp.stringAt(sent.value, "params.requestId").?;
    const finished = try fx.awaitEvent("Network.loadingFinished", session, null);
    defer finished.deinit();
    try testing.expectEqualStrings(id, cdp.stringAt(finished.value, "params.requestId").?);
    try testing.expect(!try anyEvent(&fx, "Network.requestWillBeSentExtraInfo", null, id));
    try testing.expect(!try anyEvent(&fx, "Network.responseReceivedExtraInfo", null, id));
    try testing.expect(!try anyEvent(&fx, "Network.requestWillBeSent", fx.page_session, id));
}

test "F3c 6: a worker request still in flight when the worker is terminated reports nothing after requestWillBeSent, and nothing leaks" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const session = try startWorker(&fx, &session_buffer, true);
    fx.allocator.free(try fx.evaluate("w.postMessage('fetch|/hang?t1'); 0"));
    const sent = try fx.awaitEvent("Network.requestWillBeSent", session, null);
    defer sent.deinit();
    const id = cdp.stringAt(sent.value, "params.requestId").?;
    fx.allocator.free(try fx.evaluate("w.terminate(); 0"));
    const detached = try fx.awaitEvent("Target.detachedFromTarget", fx.page_session, null);
    detached.deinit();
    try testing.expect(!try anyEvent(&fx, "Network.loadingFailed", null, id));
    try testing.expect(!try anyEvent(&fx, "Network.responseReceived", null, id));
    try testing.expect(!try anyEvent(&fx, "Network.loadingFinished", null, id));
}

test "F3c 7: tabs whose dedicated worker fetches in a loop close one after another - every ExtraInfo the worker posted to its page either reaches it or is dropped, nothing read after the page went (poisoning allocator)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var cycle: usize = 0;
    while (cycle < 10) : (cycle += 1) {
        var url_buffer: [96]u8 = undefined;
        var params_buffer: [160]u8 = undefined;
        const created = try fx.call("Target.createTarget", "{\"url\":\"about:blank\"}", "");
        defer created.deinit();
        const target_id = cdp.stringAt(created.value, "result.targetId").?;
        const attached = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
        defer attached.deinit();
        const page = cdp.stringAt(attached.value, "result.sessionId").?;
        try fx.ok("Page.enable", "{}", page);
        try fx.ok("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try fx.url(&url_buffer, "/page.html")}), page);
        const loaded = try fx.awaitEvent("Page.loadEventFired", page, null);
        loaded.deinit();
        try fx.ok("Network.enable", "{}", page);
        try fx.ok("Target.setAutoAttach", "{\"autoAttach\":true,\"waitForDebuggerOnStart\":false,\"flatten\":true}", page);
        // The worker loops on /data.json; its ExtraInfo posts to this page
        // keep coming until the page closes under them.
        var evaluate_buffer: [320]u8 = undefined;
        const evaluated = try fx.call("Runtime.evaluate", try std.fmt.bufPrint(&evaluate_buffer, "{{\"expression\":\"new Promise((r) => {{ const w = new Worker('/dw.js'); w.onmessage = (e) => {{ if (e.data === 'looping') r(1); }}; w.postMessage('loop|/data.json?c{d}'); }})\",\"awaitPromise\":true}}", .{cycle}), page);
        evaluated.deinit();
        const worker_attached = try fx.awaitEvent("Target.attachedToTarget", page, "worker");
        defer worker_attached.deinit();
        var worker_buffer: [64]u8 = undefined;
        try fx.ok("Network.enable", "{}", sessionOf(worker_attached.value, &worker_buffer));
        try fx.ok("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{target_id}), "");
        const destroyed = try fx.awaitEvent("Target.targetDestroyed", "", null);
        destroyed.deinit();
        dropNetwork(&fx);
    }
}

/// Every queued Network event goes.
fn dropNetwork(fx: *Fixture) void {
    const client = fx.client.?;
    var i: usize = 0;
    while (i < client.queued.items.len) {
        if (std.mem.indexOf(u8, client.queued.items[i], "\"method\":\"Network.") != null) {
            fx.allocator.free(client.queued.orderedRemove(i));
        } else i += 1;
    }
}
