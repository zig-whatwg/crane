//! CDP Network on worker sessions (lane cdpworker1 batch F3b, GH #87): what
//! Puppeteer's NetworkManager.addClient sends a worker target's session -
//! Network.enable, its request rules, its extra headers, its user agent -
//! reaches that worker's own requests, and only while Network is enabled;
//! the page session's do not. Chrome for Testing 157.0.8103.78's answers,
//! from lane cdpworker1's raw-CDP probes (tmp/probes/cdpworker1/probe2.mjs
//! -> result-chrome-1.txt, probe3.mjs -> result-chrome-3.txt) and lane
//! mcp4's (tmp/probes/mcp4-workers/result-3.txt):
//! - rules on a worker's session block its fetch; the page's do not;
//! - rules with no Network.enable do not apply; Network.disable clears
//!   rules and headers;
//! - setExtraHTTPHeaders, Network.setUserAgentOverride and
//!   Emulation.setUserAgentOverride reach the worker's requests, not its
//!   navigator.userAgent;
//! - Fetch.enable answers on shared and service worker sessions, and is
//!   "'Fetch.enable' wasn't found" on a dedicated worker's (ruling
//!   cdpworker1-9, amended);
//! - Emulation.setDeviceMetricsOverride: "Operation is only supported for
//!   pages, not workers".

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const sessionOf = fixture.sessionOf;
const LeakChecked = fixture.LeakChecked;

const block_rule = "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/blocked*\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}";

/// A dedicated worker `w` of the page, started and attached (not held): its
/// session, copied into `buffer`. The page's log then holds "started".
fn startWorker(fx: *Fixture, buffer: []u8) ![]const u8 {
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    const session = sessionOf(attached.value, buffer);
    try fx.expectLog(1, "started");
    return session;
}

/// Post `message` to the worker and wait for the page's log to hold
/// `count` entries, `expected` joined.
fn ask(fx: *Fixture, message: []const u8, count: usize, expected: []const u8) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('{s}'); 0", .{message})));
    try fx.expectLog(count, expected);
}

fn expectError(fx: *Fixture, method: []const u8, params: []const u8, session: []const u8, code: i64, message: []const u8) !void {
    const r = try fx.call(method, params, session);
    defer r.deinit();
    try testing.expectEqual(code, cdp.at(r.value, "error.code").?.integer);
    try testing.expectEqualStrings(message, cdp.stringAt(r.value, "error.message").?);
}

test "F3b 1: rules sent to a worker's session block that worker's fetch; the page session's rules reach the page, not the worker" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);

    try fx.ok("Network.enable", "{}", worker_session);
    try fx.ok("Network.emulateNetworkConditionsByRule", block_rule, worker_session);
    try ask(&fx, "fetch|/blocked.json", 2, "started,ERR TypeError");
    try ask(&fx, "fetch|/data.json", 3, "started,ERR TypeError,status 200");

    // The page's own rules: its fetch blocked, the worker's not.
    try fx.ok("Network.enable", "{}", fx.page_session);
    try fx.ok("Network.emulateNetworkConditionsByRule", "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/data.json\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}", fx.page_session);
    try fx.expectEvaluate("fetch('/data.json').then((r) => 'status ' + r.status, (e) => 'ERR ' + e.name)", "{\"type\":\"string\",\"value\":\"ERR TypeError\"}");
    try ask(&fx, "fetch|/data.json", 4, "started,ERR TypeError,status 200,status 200");
}

test "F3b 2: a worker session's rules apply only while its Network is enabled, and Network.disable clears them" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);

    try fx.ok("Network.emulateNetworkConditionsByRule", block_rule, worker_session);
    try ask(&fx, "fetch|/blocked.json", 2, "started,status 200");
    try fx.ok("Network.enable", "{}", worker_session);
    try ask(&fx, "fetch|/blocked.json", 3, "started,status 200,ERR TypeError");
    try fx.ok("Network.disable", "{}", worker_session);
    try fx.ok("Network.enable", "{}", worker_session);
    try ask(&fx, "fetch|/blocked.json", 4, "started,status 200,ERR TypeError,status 200");
}

test "F3b 3: a worker session's extra headers and user agent reach the worker's requests, not its navigator; its detach clears them" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);
    var value_buffer: [256]u8 = undefined;

    try fx.ok("Network.enable", "{}", worker_session);
    try fx.ok("Network.setExtraHTTPHeaders", "{\"headers\":{\"x-worker\":\"one\"}}", worker_session);
    try fx.ok("Network.setUserAgentOverride", "{\"userAgent\":\"WorkerUA/1.0\"}", worker_session);
    try ask(&fx, "fetch|/data.json?one", 2, "started,status 200");
    try testing.expectEqualStrings("one", fx.site.xWorkerOf("/data.json?one", &value_buffer).?);
    try testing.expectEqualStrings("WorkerUA/1.0", fx.site.userAgentOf("/data.json?one", &value_buffer).?);
    // Its navigator keeps the user agent it was made with (Chrome 157:
    // result-chrome-1.txt).
    fx.allocator.free(try fx.evaluate("w.postMessage('ua'); 0"));
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (log.length >= 3) { clearInterval(t); r(log[2].includes('WorkerUA')); } }, 5); })", "{\"type\":\"boolean\",\"value\":false}");

    // Emulation's override reaches its requests too (result-chrome-3.txt).
    try fx.ok("Emulation.setUserAgentOverride", "{\"userAgent\":\"EmuUA/2.0\"}", worker_session);
    try fetchUntil(&fx, "/data.json?two", 4);
    try testing.expectEqualStrings("EmuUA/2.0", fx.site.userAgentOf("/data.json?two", &value_buffer).?);

    // The session goes: what it set goes with it.
    var params_buffer: [96]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&params_buffer, "{{\"sessionId\":\"{s}\"}}", .{worker_session}), fx.page_session);
    try fetchUntil(&fx, "/data.json?three", 5);
    try testing.expect(fx.site.xWorkerOf("/data.json?three", &value_buffer) == null);
    const after = fx.site.userAgentOf("/data.json?three", &value_buffer).?;
    try testing.expect(!std.mem.eql(u8, after, "EmuUA/2.0") and !std.mem.eql(u8, after, "WorkerUA/1.0"));
}

/// The worker fetches `path`; the page's log then holds `count` entries.
fn fetchUntil(fx: *Fixture, path: []const u8, count: usize) !void {
    var source_buffer: [256]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('fetch|{s}'); 0", .{path})));
    try fx.expectEvaluate(try std.fmt.bufPrint(&source_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ if (log.length >= {d}) {{ clearInterval(t); r(log[{d}]); }} }}, 5); }})", .{ count, count - 1 }), "{\"type\":\"string\",\"value\":\"status 200\"}");
}

test "F3b 4: Fetch.enable answers on shared and service worker sessions; a dedicated worker's is Chrome's 'wasn't found'" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false, .browser_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const dedicated = try startWorker(&fx, &session_buffer);
    try expectError(&fx, "Fetch.enable", "{}", dedicated, -32601, "'Fetch.enable' wasn't found");

    try fx.expectEvaluate("new Promise((r) => { window.s = new SharedWorker('/shared.js'); s.port.onmessage = (e) => r(e.data); s.port.start(); })", "{\"type\":\"string\",\"value\":\"connected\"}");
    const shared = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer shared.deinit();
    var shared_buffer: [64]u8 = undefined;
    const shared_session = sessionOf(shared.value, &shared_buffer);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*nothing*\"}]}", shared_session);
    try fx.ok("Fetch.disable", "{}", shared_session);

    try fx.expectEvaluate("navigator.serviceWorker.register('/sw.js').then(() => navigator.serviceWorker.ready).then(() => 'ready')", "{\"type\":\"string\",\"value\":\"ready\"}");
    const service = try fx.awaitEvent("Target.attachedToTarget", "", "service_worker");
    defer service.deinit();
    var service_buffer: [64]u8 = undefined;
    const service_session = sessionOf(service.value, &service_buffer);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*nothing*\"}]}", service_session);
    try fx.ok("Fetch.disable", "{}", service_session);
}

test "F3b 5: Emulation.setDeviceMetricsOverride on a worker session is Chrome's page-only refusal" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);
    try expectError(&fx, "Emulation.setDeviceMetricsOverride", "{\"width\":1,\"height\":1,\"deviceScaleFactor\":1,\"mobile\":false}", worker_session, -32000, "Operation is only supported for pages, not workers");
}

test "F3b 6: a command for a worker session after its worker ended gets 'Session with given id not found.'" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);
    fx.allocator.free(try fx.evaluate("w.terminate(); 0"));
    const detached = try fx.awaitEvent("Target.detachedFromTarget", fx.page_session, null);
    detached.deinit();
    // result-chrome-1.txt: -32001 once the detach was sent.
    try expectError(&fx, "Network.enable", "{}", worker_session, -32001, "Session with given id not found.");
}
