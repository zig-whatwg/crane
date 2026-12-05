//! Fetch interception on a service worker's own session (lane cdpworker1
//! batch F3c2a, GH #87; queue 129). Chrome holds a service worker's requests
//! on the worker's session, where Fetch.enable is sent - its browser-side
//! FetchHandler and interceptor, the page's. Chrome for Testing
//! 157.0.8103.78, raw-CDP probes tmp/probes/cdpworker1/probe5.mjs and
//! upstream-repro.mjs -> result-chrome-5.txt, result-chrome-5e-held-fixed.txt
//! (the service worker chosen by URL: tmp/probes/cdpworker1/README.md):
//! - a fetch() of the worker pauses as interception-job-<n>.0, resourceType
//!   "XHR", frameId the worker's target id, networkId its Network requestId;
//!   continueRequest sends it, fulfillRequest and failRequest answer it;
//! - the response stage carries the status, text and headers, and
//!   getResponseBody answers base64; continueResponse hands it on;
//! - Fetch.disable lets a held request go on, and a later continueRequest is
//!   -32000 "Fetch domain is not enabled"; a detach lets it go on too;
//! - a service worker held for the debugger with Fetch enabled pauses its
//!   importScripts (resourceType "Script") and then its fetch() (XHR); the
//!   import reports Network events on the worker's session;
//! - a shared worker's Fetch.enable pauses nothing there (its requests pause
//!   on the browser session: queue 202), and a dedicated worker's session
//!   has no Fetch domain.
//! A worker blocked in a held importScripts is let go when its session
//! detaches, and when it is terminated - as Blink aborts a worker's
//! synchronous loads at "terminate a worker" (ThreadedMessagingProxyBase::
//! TerminateGlobalScope signals terminate_sync_load_event_): no hang, no
//! leak, nothing read after it went (the poisoning allocator).

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const sessionOf = fixture.sessionOf;
const LeakChecked = fixture.LeakChecked;

/// The page's `ask(message)`: posts `message` to its active service worker
/// with a port, and resolves with the worker's answer.
const ask_js = "window.ask = (m) => navigator.serviceWorker.ready.then((reg) => new Promise((r) => { const c = new MessageChannel(); c.port1.onmessage = (e) => r(e.data); reg.active.postMessage(m, [c.port2]); })); 0";

/// The answer to a `fetch|/data.json...` that reached the site.
const ok_answer = "{\"type\":\"string\",\"value\":\"status 200 {\\\"ok\\\":true}\"}";

const no_answer = "{\"type\":\"string\",\"value\":\"no answer\"}";

/// `pending` - the page's question - raced against half a second.
const pending_or_none = "Promise.race([pending, new Promise((r) => setTimeout(() => r('no answer'), 500))])";

/// A service worker's session and target, as its attachedToTarget named them.
const Service = struct {
    session_buffer: [64]u8 = undefined,
    session_len: usize = 0,
    target_buffer: [64]u8 = undefined,
    target_len: usize = 0,

    fn session(self: *const Service) []const u8 {
        return self.session_buffer[0..self.session_len];
    }

    fn target(self: *const Service) []const u8 {
        return self.target_buffer[0..self.target_len];
    }

    fn take(self: *Service, attached: std.json.Value) void {
        const s = cdp.stringAt(attached, "params.sessionId").?;
        @memcpy(self.session_buffer[0..s.len], s);
        self.session_len = s.len;
        const t = cdp.stringAt(attached, "params.targetInfo.targetId").?;
        @memcpy(self.target_buffer[0..t.len], t);
        self.target_len = t.len;
    }
};

/// The page registers the service worker at `script` (`state`: 'pending',
/// then 'resolved' or 'rejected <name>'), and its session attaches on the
/// browser session - waiting for the debugger when the fixture asked so.
fn registerService(fx: *Fixture, script: []const u8, sw: *Service) !void {
    fx.allocator.free(try fx.evaluate(ask_js));
    var source_buffer: [256]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "window.state = 'pending'; navigator.serviceWorker.register('{s}').then(() => {{ state = 'resolved'; }}, (e) => {{ state = 'rejected ' + e.name; }}); 0", .{script})));
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "service_worker");
    defer attached.deinit();
    sw.take(attached.value);
}

/// The page's registration of `script`, once it settled.
fn expectState(fx: *Fixture, expected: []const u8) !void {
    var expected_buffer: [128]u8 = undefined;
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (state !== 'pending') { clearInterval(t); r(state); } }, 5); })", try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"{s}\"}}", .{expected}));
}

/// A running service worker at /sw.js (not held), its registration ready.
fn startService(fx: *Fixture, sw: *Service) !void {
    try registerService(fx, "/sw.js", sw);
    try expectState(fx, "resolved");
}

/// The page asks its service worker `message`; the answer is `pending`.
fn ask(fx: *Fixture, message: []const u8) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "window.pending = ask('{s}'); 0", .{message})));
}

/// `method` on `session` for the interception `id`, with `extra` params
/// (",\"name\":value..." or ""), answered with a result.
fn decide(fx: *Fixture, method: []const u8, id: []const u8, extra: []const u8, session: []const u8) !void {
    var params_buffer: [512]u8 = undefined;
    try fx.ok(method, try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"{s}}}", .{ id, extra }), session);
}

/// `method` on `session` answered with error `code` and `message`.
fn expectError(fx: *Fixture, method: []const u8, params: []const u8, session: []const u8, code: i64, message: []const u8) !void {
    const r = try fx.call(method, params, session);
    defer r.deinit();
    const err = cdp.at(r.value, "error") orelse {
        std.debug.print("{s} answered with a result, not {d} '{s}'\n", .{ method, code, message });
        return error.ExpectedError;
    };
    try testing.expectEqual(code, cdp.at(err, "code").?.integer);
    try testing.expectEqualStrings(message, cdp.stringAt(err, "message").?);
}

fn targetParams(buffer: []u8, key: []const u8, value: []const u8) ![]const u8 {
    return std.fmt.bufPrint(buffer, "{{\"{s}\":\"{s}\"}}", .{ key, value });
}

test "F3c2a 1: a service worker's fetch pauses on its own session in Chrome's shape - interception-job-<n>.0, resourceType XHR, frameId its target id, networkId its Network requestId - and continueRequest sends it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Network.enable", "{}", sw.session());
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-1");
    const sent = try fx.awaitEvent("Network.requestWillBeSent", sw.session(), null);
    defer sent.deinit();
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    try testing.expect(std.mem.startsWith(u8, id, "interception-job-"));
    try testing.expect(std.mem.endsWith(u8, id, ".0"));
    var url_buffer: [96]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/data.json?held-1"), cdp.stringAt(paused.value, "params.request.url").?);
    try testing.expectEqualStrings("GET", cdp.stringAt(paused.value, "params.request.method").?);
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(sw.target(), cdp.stringAt(paused.value, "params.frameId").?);
    try testing.expectEqualStrings(cdp.stringAt(sent.value, "params.requestId").?, cdp.stringAt(paused.value, "params.networkId").?);
    // Held: the site has not seen it.
    try fx.expectEvaluate(pending_or_none, no_answer);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-1"));

    try decide(&fx, "Fetch.continueRequest", id, "", sw.session());
    try fx.expectEvaluate("pending", ok_answer);
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/data.json?held-1"));
}

test "F3c2a 2: fulfillRequest answers a service worker's held fetch with its status, headers and body, and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-2");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    // "fulfilled", base64.
    try decide(&fx, "Fetch.fulfillRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"responseCode\":201,\"responseHeaders\":[{\"name\":\"content-type\",\"value\":\"text/plain\"}],\"body\":\"ZnVsZmlsbGVk\"", sw.session());
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"status 201 fulfilled\"}");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-2"));
}

test "F3c2a 3: failRequest fails a service worker's held fetch - a TypeError in the worker - and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-3");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    try decide(&fx, "Fetch.failRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"errorReason\":\"Failed\"", sw.session());
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"ERR TypeError\"}");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-3"));
}

test "F3c2a 4: at the response stage a service worker's request pauses with the network's status, text and headers; getResponseBody answers its body base64 and continueResponse hands it on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*/data.json*\",\"requestStage\":\"Response\"}]}", sw.session());

    try ask(&fx, "fetch|/data.json?resp-4");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    try testing.expectEqual(@as(i64, 200), cdp.at(paused.value, "params.responseStatusCode").?.integer);
    try testing.expectEqualStrings("OK", cdp.stringAt(paused.value, "params.responseStatusText").?);
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    var content_type: ?[]const u8 = null;
    for (cdp.at(paused.value, "params.responseHeaders").?.array.items) |h| {
        if (std.ascii.eqlIgnoreCase(cdp.stringAt(h, "name").?, "content-type")) content_type = cdp.stringAt(h, "value");
    }
    try testing.expectEqualStrings("application/json", content_type orelse return error.NoContentType);
    // It went: the network answered it.
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/data.json?resp-4"));

    var params_buffer: [128]u8 = undefined;
    const body = try fx.call("Fetch.getResponseBody", try targetParams(&params_buffer, "requestId", id), sw.session());
    defer body.deinit();
    try testing.expectEqualStrings("eyJvayI6dHJ1ZX0=", cdp.stringAt(body.value, "result.body").?);
    try testing.expect(cdp.at(body.value, "result.base64Encoded").?.bool);

    try decide(&fx, "Fetch.continueResponse", id, "", sw.session());
    try fx.expectEvaluate("pending", ok_answer);
}

test "F3c2a 5: Fetch.disable lets a service worker's held fetch go on, and a continueRequest after it is Chrome's -32000 'Fetch domain is not enabled'" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-5");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    try fx.ok("Fetch.disable", "{}", sw.session());
    try fx.expectEvaluate("pending", ok_answer);
    var params_buffer: [128]u8 = undefined;
    try expectError(&fx, "Fetch.continueRequest", try targetParams(&params_buffer, "requestId", id), sw.session(), -32000, "Fetch domain is not enabled");
}

test "F3c2a 6: a service worker session that detaches lets its held fetch go on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-6");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try targetParams(&params_buffer, "sessionId", sw.session()), "");
    try fx.expectEvaluate("pending", ok_answer);
}

// Stated deviation, from F3a's worker lifetime (F3a 16, ruling cdpworker1-15):
// Target.closeTarget ends a service worker, and its sessions hear
// Inspector.targetCrashed and detach. Chrome 157 keeps the stopped service
// worker's session attached, so a continueRequest there is -32602 "Invalid
// InterceptionId." (result-chrome-5e-held-fixed.txt); here the session is
// gone, and it is -32001 "Session with given id not found.". The held fetch
// gets no answer in both.
test "F3c2a 7: Target.closeTarget on a service worker with a fetch held ends it - no answer, targetCrashed, the detach - and leaks nothing" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);
    try fx.ok("Fetch.enable", "{}", sw.session());

    try ask(&fx, "fetch|/data.json?held-7");
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer paused.deinit();
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.closeTarget", try targetParams(&params_buffer, "targetId", sw.target()), "");
    const crashed = try fx.awaitEvent("Inspector.targetCrashed", sw.session(), null);
    crashed.deinit();
    const detached = try fx.awaitEvent("Target.detachedFromTarget", "", null);
    defer detached.deinit();
    try testing.expectEqualStrings(sw.session(), cdp.stringAt(detached.value, "params.sessionId").?);
    try fx.expectEvaluate(pending_or_none, no_answer);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-7"));
    var continue_buffer: [128]u8 = undefined;
    try expectError(&fx, "Fetch.continueRequest", try targetParams(&continue_buffer, "requestId", id), sw.session(), -32001, "Session with given id not found.");
}

/// A service worker at /sw-import.js held for the debugger, with Network and
/// Fetch enabled on its session before it runs: it is released, and blocks
/// in its importScripts' request, which pauses - that event.
fn heldImport(fx: *Fixture, sw: *Service) !std.json.Parsed(std.json.Value) {
    try registerService(fx, "/sw-import.js", sw);
    try fx.ok("Network.enable", "{}", sw.session());
    try fx.ok("Fetch.enable", "{}", sw.session());
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", sw.session());
    const paused = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    errdefer paused.deinit();
    var url_buffer: [96]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/import.js"), cdp.stringAt(paused.value, "params.request.url").?);
    try testing.expectEqualStrings("Script", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(sw.target(), cdp.stringAt(paused.value, "params.frameId").?);
    // The worker waits in its import: its registration has not settled.
    try fx.expectEvaluate("state", "{\"type\":\"string\",\"value\":\"pending\"}");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/import.js"));
    return paused;
}

test "F3c2a 8: Fetch.enable on a service worker held for the debugger pauses its importScripts (Script, with its Network events on the worker's session) and then its fetch (XHR)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = true });
    defer fx.close();
    var sw: Service = .{};
    const paused = try heldImport(&fx, &sw);
    defer paused.deinit();
    // A behaviour change of this batch: the import is the worker's own
    // request, reported on its session as Chrome does (networkId 94514.7 in
    // result-chrome-5e-held-fixed.txt) - type Script, under the networkId
    // the pause names.
    const sent = try fx.awaitEvent("Network.requestWillBeSent", sw.session(), null);
    defer sent.deinit();
    var url_buffer: [96]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, "/import.js"), cdp.stringAt(sent.value, "params.request.url").?);
    try testing.expectEqualStrings("Script", cdp.stringAt(sent.value, "params.type").?);
    const network_id = cdp.stringAt(sent.value, "params.requestId").?;
    try testing.expectEqualStrings(network_id, cdp.stringAt(paused.value, "params.networkId").?);

    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "", sw.session());
    try expectState(&fx, "resolved");
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/import.js"));
    const finished = try fx.awaitEvent("Network.loadingFinished", sw.session(), null);
    defer finished.deinit();
    try testing.expectEqualStrings(network_id, cdp.stringAt(finished.value, "params.requestId").?);

    // Then its fetch, as a running worker's.
    try ask(&fx, "fetch|/data.json?after-import");
    const later = try fx.awaitEvent("Fetch.requestPaused", sw.session(), null);
    defer later.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(later.value, "params.resourceType").?);
    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(later.value, "params.requestId").?, "", sw.session());
    try fx.expectEvaluate("pending", ok_answer);
}

test "F3c2a 9: a service worker blocked in a held importScripts is let go when its session detaches - the import goes on and its registration settles" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = true });
    defer fx.close();
    var sw: Service = .{};
    const paused = try heldImport(&fx, &sw);
    paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try targetParams(&params_buffer, "sessionId", sw.session()), "");
    try expectState(&fx, "resolved");
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/import.js"));
    try ask(&fx, "hello");
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"count 1\"}");
}

test "F3c2a 10: Target.closeTarget on a service worker blocked in a held importScripts ends it - the import is aborted, its registration rejects, nothing hangs or leaks" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = true });
    defer fx.close();
    var sw: Service = .{};
    const paused = try heldImport(&fx, &sw);
    paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.closeTarget", try targetParams(&params_buffer, "targetId", sw.target()), "");
    const crashed = try fx.awaitEvent("Inspector.targetCrashed", sw.session(), null);
    crashed.deinit();
    const detached = try fx.awaitEvent("Target.detachedFromTarget", "", null);
    detached.deinit();
    // "Terminate a worker" aborted the held load (Blink's
    // terminate_sync_load_event_): it never reached the site, and Run
    // Service Worker failed - Update rejects with a TypeError.
    try expectState(&fx, "rejected TypeError");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/import.js"));
}

test "F3c2a 11: pins - a shared worker's Fetch.enable answers and pauses nothing on its session; a dedicated worker's session has no Fetch domain" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false, .browser_auto_attach = false });
    defer fx.close();

    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const dedicated = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer dedicated.deinit();
    var dedicated_buffer: [64]u8 = undefined;
    const dedicated_session = sessionOf(dedicated.value, &dedicated_buffer);
    try expectError(&fx, "Fetch.enable", "{}", dedicated_session, -32601, "'Fetch.enable' wasn't found");
    try expectError(&fx, "Fetch.continueRequest", "{\"requestId\":\"interception-job-1.0\"}", dedicated_session, -32601, "'Fetch.continueRequest' wasn't found");

    fx.allocator.free(try fx.evaluate("window.answers = []; window.sw = new SharedWorker('/shared.js'); sw.port.onmessage = (e) => answers.push(e.data); 0"));
    const shared = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer shared.deinit();
    var shared_buffer: [64]u8 = undefined;
    const shared_session = sessionOf(shared.value, &shared_buffer);
    try fx.ok("Fetch.enable", "{}", shared_session);
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (answers.length >= 1) { clearInterval(t); r(answers[0]); } }, 5); })", "{\"type\":\"string\",\"value\":\"connected\"}");
    fx.allocator.free(try fx.evaluate("sw.port.postMessage('/data.json?shared'); 0"));
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (answers.length >= 2) { clearInterval(t); r(answers[1]); } }, 5); })", "{\"type\":\"string\",\"value\":\"status 200\"}");
    try testing.expectEqual(@as(usize, 0), fx.client.?.dropQueued("Fetch.requestPaused"));
}

/// The next `count` Fetch.requestPaused on `session`: each continued at
/// once, its answer not waited for.
fn continueEach(fx: *Fixture, session: []const u8, count: usize) !void {
    for (0..count) |_| {
        const paused = try fx.awaitEvent("Fetch.requestPaused", session, null);
        defer paused.deinit();
        var params_buffer: [128]u8 = undefined;
        _ = try fx.sendOnly("Fetch.continueRequest", try targetParams(&params_buffer, "requestId", cdp.stringAt(paused.value, "params.requestId").?), session);
    }
}

test "F3c2a 12: stress - a service worker's burst of held fetches decided while its session detaches, then while it is closed: every decision lands or is dropped, nothing is read after it went (poisoning allocator, TSan)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var sw: Service = .{};
    try startService(&fx, &sw);

    // Half the burst continued, the rest let go by the detach - with the
    // continues' tasks still on their way to the worker.
    try fx.ok("Fetch.enable", "{}", sw.session());
    try ask(&fx, "burst|16");
    try continueEach(&fx, sw.session(), 8);
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try targetParams(&params_buffer, "sessionId", sw.session()), "");
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"burst done\"}");

    // A new session; a burst; a few continued, then the worker closed with
    // the rest held and the continues in flight.
    var attach_buffer: [160]u8 = undefined;
    const attached = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&attach_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{sw.target()}), "");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const again = cdp.stringAt(attached.value, "result.sessionId").?;
    @memcpy(session_buffer[0..again.len], again);
    const session = session_buffer[0..again.len];
    try fx.ok("Fetch.enable", "{}", session);
    try ask(&fx, "burst|16");
    try continueEach(&fx, session, 4);
    try fx.ok("Target.closeTarget", try targetParams(&params_buffer, "targetId", sw.target()), "");
    const crashed = try fx.awaitEvent("Inspector.targetCrashed", session, null);
    crashed.deinit();
}
