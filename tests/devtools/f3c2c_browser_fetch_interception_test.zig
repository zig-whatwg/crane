//! The browser session's Fetch domain: a worker's requests held on the BROWSER
//! session (lane cdp2 batch F3c2c, GH #87, queue 202; [ruling cdp2-9]).
//! Chrome asks a target's FetchHandlers and then every browser session's when
//! a URLLoaderFactory is made (content/browser/devtools/
//! devtools_instrumentation.cc WillCreateURLLoaderFactoryParams::Run, 157), so
//! the browser session's Fetch.enable takes the requests of the workers made
//! while it is enabled, after their own targets' sessions. Chrome for Testing
//! 157.0.8103.78, raw-CDP probes tmp/probes/cdp2/probe9.mjs, probe9b.mjs,
//! probe9c.mjs, probe9d.mjs -> result-probe9*-chrome-1.txt:
//! - a shared worker started after the enable: its script pauses on the
//!   browser session (resourceType Other, frameId the creating page's main
//!   frame); its fetch() (XHR) and importScripts (Script) with frameId the
//!   shared worker's target id and networkId its session's Network requestId;
//!   its synchronous XHR while the page evaluates; the response stage,
//!   getResponseBody, fulfill and fail as on a page session;
//! - Fetch.disable lets a held request go on, and a later continueRequest is
//!   -32000 "Fetch domain is not enabled"; an enable after it does not reach a
//!   worker that was already running, nor does any enable reach a worker
//!   started before it;
//! - Target.closeTarget with a synchronous XHR held: the target goes, the page
//!   answers, and a later continueRequest answers ok;
//! - a dedicated worker's and a service worker's requests pause on their own
//!   targets' sessions first, then on the browser session under a new job id;
//! - the shared worker's own session's Fetch.enable pauses nothing.

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");
const platform = @import("platform");

const Fixture = fixture.Fixture;
const sessionOf = fixture.sessionOf;
const LeakChecked = fixture.LeakChecked;

/// A worker target's session and id, as its attachedToTarget named them.
const Worker = struct {
    session_buffer: [64]u8 = undefined,
    session_len: usize = 0,
    target_buffer: [64]u8 = undefined,
    target_len: usize = 0,

    fn session(self: *const Worker) []const u8 {
        return self.session_buffer[0..self.session_len];
    }

    fn target(self: *const Worker) []const u8 {
        return self.target_buffer[0..self.target_len];
    }

    fn take(self: *Worker, attached: std.json.Value) void {
        const s = cdp.stringAt(attached, "params.sessionId").?;
        @memcpy(self.session_buffer[0..s.len], s);
        self.session_len = s.len;
        const t = cdp.stringAt(attached, "params.targetInfo.targetId").?;
        @memcpy(self.target_buffer[0..t.len], t);
        self.target_len = t.len;
    }
};

/// The browser session's Fetch.enable with `params`.
fn enableBrowser(fx: *Fixture, params: []const u8) !void {
    try fx.ok("Fetch.enable", params, "");
}

/// The page makes the shared worker at `script` (`sw`), its answers in
/// `answers`. Not waited for.
fn newShared(fx: *Fixture, script: []const u8) !void {
    var source_buffer: [256]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "window.answers = []; window.sw = new SharedWorker('{s}'); sw.port.onmessage = (e) => answers.push(e.data); 0", .{script})));
}

/// The shared worker's attach on the browser session.
fn attachedShared(fx: *Fixture, worker: *Worker) !void {
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer attached.deinit();
    worker.take(attached.value);
}

fn askShared(fx: *Fixture, message: []const u8) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "sw.port.postMessage('{s}'); 0", .{message})));
}

/// The page's `answers` once it holds `count`, joined with ",". A quote in an
/// answer comes back JSON-escaped.
fn expectAnswers(fx: *Fixture, count: usize, expected: []const u8) !void {
    var source_buffer: [256]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ if (answers.length >= {d}) {{ clearInterval(t); r(answers.join(',')); }} }}, 5); }})", .{count});
    var expected_buffer: [256]u8 = undefined;
    try fx.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"{s}\"}}", .{expected}));
}

/// `answers` still holds `count` after `ms`: the worker waits in a held
/// request (before this batch nothing held it, and the red fails here).
fn expectStillWaiting(fx: *Fixture, count: usize, ms: u32) !void {
    var source_buffer: [160]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => setTimeout(() => r(answers.length), {d}))", .{ms});
    var expected_buffer: [64]u8 = undefined;
    try fx.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"number\",\"value\":{d}}}", .{count}));
}

/// The next Fetch.requestPaused on `session` ("": the browser session), for
/// `path`, as Chrome names a held request: a job at its first hop.
fn pausedOn(fx: *Fixture, session: []const u8, path: []const u8) !std.json.Parsed(std.json.Value) {
    const paused = try fx.awaitEvent("Fetch.requestPaused", session, null);
    errdefer paused.deinit();
    var url_buffer: [128]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, path), cdp.stringAt(paused.value, "params.request.url").?);
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    try testing.expect(std.mem.startsWith(u8, id, "interception-job-"));
    try testing.expect(std.mem.endsWith(u8, id, ".0"));
    return paused;
}

/// `method` on `session` for the interception `id`, with `extra` params
/// (",\"name\":value..." or ""), answered with a result.
fn decide(fx: *Fixture, session: []const u8, method: []const u8, id: []const u8, extra: []const u8) !void {
    var params_buffer: [512]u8 = undefined;
    try fx.ok(method, try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"{s}}}", .{ id, extra }), session);
}

fn requestIdParams(buffer: []u8, id: []const u8) ![]const u8 {
    return std.fmt.bufPrint(buffer, "{{\"requestId\":\"{s}\"}}", .{id});
}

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

/// The job number of an interception id ("interception-job-<job>.<hop>").
fn jobOf(id: []const u8) !u64 {
    const rest = id["interception-job-".len..];
    const dot = std.mem.indexOfScalar(u8, rest, '.') orelse return error.BadInterceptionId;
    return std.fmt.parseInt(u64, rest[0..dot], 10);
}

/// Whether a Fetch.requestPaused for `path` is queued, after a round trip.
fn pauseQueued(fx: *Fixture, path: []const u8) !bool {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    for (fx.client.?.queued.items) |text| {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{});
        defer parsed.deinit();
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", "Fetch.requestPaused")) continue;
        if (std.mem.endsWith(u8, cdp.stringAt(parsed.value, "params.request.url") orelse "", path)) return true;
    }
    return false;
}

/// A shared worker at /shared.js started after the browser session's
/// Fetch.enable with `patterns`, connected (its script not taken), attached on
/// the browser session with Network enabled on its session.
fn startedShared(fx: *Fixture, patterns: []const u8, worker: *Worker) !void {
    try enableBrowser(fx, patterns);
    try newShared(fx, "/shared.js");
    try attachedShared(fx, worker);
    try expectAnswers(fx, 1, "connected");
    try fx.ok("Network.enable", "{}", worker.session());
}

const data_patterns = "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}";

test "F3c2c 1: a shared worker started after the browser session's Fetch.enable pauses its script there - resourceType Other, frameId the page's main frame - and runs once continued" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try enableBrowser(&fx, "{\"patterns\":[{\"urlPattern\":\"*shared.js*\"}]}");

    try newShared(&fx, "/shared.js");
    try expectStillWaiting(&fx, 0, 300);
    const paused = try pausedOn(&fx, "", "/shared.js");
    defer paused.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(paused.value, "params.frameId").?);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/shared.js"));
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try expectAnswers(&fx, 1, "connected");
}

test "F3c2c 2: its fetch() pauses on the browser session as XHR, frameId the shared worker's target id, networkId its session's Network requestId; continueRequest sends it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, data_patterns, &worker);

    try askShared(&fx, "/data.json?held-2");
    try expectStillWaiting(&fx, 1, 300);
    const sent = try fx.awaitEvent("Network.requestWillBeSent", worker.session(), null);
    defer sent.deinit();
    const paused = try pausedOn(&fx, "", "/data.json?held-2");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(worker.target(), cdp.stringAt(paused.value, "params.frameId").?);
    try testing.expectEqualStrings(cdp.stringAt(sent.value, "params.requestId").?, cdp.stringAt(paused.value, "params.networkId").?);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-2"));
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try expectAnswers(&fx, 2, "connected,status 200");
}

test "F3c2c 3: its importScripts pauses on the browser session as Script, and reports Network type Other on its session" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, "{\"patterns\":[{\"urlPattern\":\"*import.js*\"}]}", &worker);

    try askShared(&fx, "import|/import.js");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOn(&fx, "", "/import.js");
    defer paused.deinit();
    try testing.expectEqualStrings("Script", cdp.stringAt(paused.value, "params.resourceType").?);
    const sent = try fx.awaitEvent("Network.requestWillBeSent", worker.session(), null);
    defer sent.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(sent.value, "params.type").?);
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try expectAnswers(&fx, 2, "connected,imported yes");
}

test "F3c2c 4: its synchronous XHR pauses on the browser session; the page evaluates while the worker waits; fulfillRequest answers it and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, data_patterns, &worker);

    try askShared(&fx, "sync|/data.json?held-4");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOn(&fx, "", "/data.json?held-4");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try fx.expectEvaluate("1 + 1", "{\"type\":\"number\",\"value\":2}");
    try decide(&fx, "", "Fetch.fulfillRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"responseCode\":203,\"responseHeaders\":[{\"name\":\"content-type\",\"value\":\"text/plain\"}],\"body\":\"ZnVsZmlsbGVk\"");
    try expectAnswers(&fx, 2, "connected,status 203 fulfilled");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-4"));
}

test "F3c2c 5: at the response stage the browser session holds the same job with the network's status; getResponseBody answers base64 and continueResponse hands it on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, "{\"patterns\":[{\"urlPattern\":\"*data.json*\"},{\"urlPattern\":\"*resp*\",\"requestStage\":\"Response\"}]}", &worker);

    try askShared(&fx, "/data.json?resp-5");
    const request = try pausedOn(&fx, "", "/data.json?resp-5");
    defer request.deinit();
    const id = cdp.stringAt(request.value, "params.requestId").?;
    try decide(&fx, "", "Fetch.continueRequest", id, "");
    const response = try pausedOn(&fx, "", "/data.json?resp-5");
    defer response.deinit();
    try testing.expectEqualStrings(id, cdp.stringAt(response.value, "params.requestId").?);
    try testing.expectEqual(@as(i64, 200), cdp.at(response.value, "params.responseStatusCode").?.integer);
    var params_buffer: [128]u8 = undefined;
    const body = try fx.call("Fetch.getResponseBody", try requestIdParams(&params_buffer, id), "");
    defer body.deinit();
    try testing.expectEqualStrings("eyJvayI6dHJ1ZX0=", cdp.stringAt(body.value, "result.body").?);
    try testing.expect(cdp.at(body.value, "result.base64Encoded").?.bool);
    try decide(&fx, "", "Fetch.continueResponse", id, "");
    try expectAnswers(&fx, 2, "connected,status 200");
}

test "F3c2c 6: failRequest on the browser session fails a shared worker's held fetch - a TypeError in the worker - and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, data_patterns, &worker);

    try askShared(&fx, "/data.json?held-6");
    const paused = try pausedOn(&fx, "", "/data.json?held-6");
    defer paused.deinit();
    try decide(&fx, "", "Fetch.failRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"errorReason\":\"BlockedByClient\"");
    try expectAnswers(&fx, 2, "connected,ERR TypeError");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-6"));
}

test "F3c2c 7: Fetch.disable on the browser session lets a held request go on and a later continueRequest is -32000 'Fetch domain is not enabled'; an enable after it does not reach the running worker" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, data_patterns, &worker);

    try askShared(&fx, "/data.json?held-7");
    const paused = try pausedOn(&fx, "", "/data.json?held-7");
    defer paused.deinit();
    try fx.ok("Fetch.disable", "{}", "");
    try expectAnswers(&fx, 2, "connected,status 200");
    var params_buffer: [128]u8 = undefined;
    try expectError(&fx, "Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(paused.value, "params.requestId").?), "", -32000, "Fetch domain is not enabled");

    // Chrome's factory rule: the worker was made under the enable that went.
    try enableBrowser(&fx, data_patterns);
    try askShared(&fx, "/data.json?after-7");
    try expectAnswers(&fx, 3, "connected,status 200,status 200");
    try testing.expect(!try pauseQueued(&fx, "/data.json?after-7"));
}

test "F3c2c 8: Target.closeTarget on a shared worker waiting in a held synchronous XHR ends it - no hang, the page answers - and a later continueRequest answers ok, as Chrome's does" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var worker: Worker = .{};
    try startedShared(&fx, data_patterns, &worker);

    try askShared(&fx, "sync|/data.json?held-8");
    const paused = try pausedOn(&fx, "", "/data.json?held-8");
    defer paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{worker.target()}), "");
    const detached = try fx.awaitEvent("Target.detachedFromTarget", "", null);
    detached.deinit();
    try fx.expectEvaluate("2 + 2", "{\"type\":\"number\",\"value\":4}");
    var continue_buffer: [128]u8 = undefined;
    try fx.ok("Fetch.continueRequest", try requestIdParams(&continue_buffer, cdp.stringAt(paused.value, "params.requestId").?), "");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-8"));
}

test "F3c2c 9: a shared worker started before the browser session's Fetch.enable is not held by it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try newShared(&fx, "/shared.js");
    var worker: Worker = .{};
    try attachedShared(&fx, &worker);
    try expectAnswers(&fx, 1, "connected");
    try enableBrowser(&fx, data_patterns);

    try askShared(&fx, "/data.json?before-9");
    try expectAnswers(&fx, 2, "connected,status 200");
    try testing.expect(!try pauseQueued(&fx, "/data.json?before-9"));
    // The Fetch domain is there: a later worker's request is held.
    fx.allocator.free(try fx.evaluate("window.late = new SharedWorker('/shared.js?late'); late.port.onmessage = (e) => { if (e.data !== 'connected') answers.push('late ' + e.data); }; late.port.postMessage('/data.json?late-9'); 0"));
    const paused = try pausedOn(&fx, "", "/data.json?late-9");
    defer paused.deinit();
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try expectAnswers(&fx, 3, "connected,status 200,late status 200");
}

test "F3c2c 10: a dedicated worker started after the browser session's Fetch.enable pauses on its page's session first, then on the browser session under a new job id" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try enableBrowser(&fx, data_patterns);
    try fx.ok("Fetch.enable", data_patterns, fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    try fx.expectLog(1, "started");

    fx.allocator.free(try fx.evaluate("w.postMessage('fetch|/data.json?chain-10'); 0"));
    const first = try pausedOn(&fx, fx.page_session, "/data.json?chain-10");
    defer first.deinit();
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(first.value, "params.frameId").?);
    try decide(&fx, fx.page_session, "Fetch.continueRequest", cdp.stringAt(first.value, "params.requestId").?, "");
    const second = try pausedOn(&fx, "", "/data.json?chain-10");
    defer second.deinit();
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(second.value, "params.frameId").?);
    try testing.expectEqualStrings("XHR", cdp.stringAt(second.value, "params.resourceType").?);
    try testing.expectEqualStrings(cdp.stringAt(first.value, "params.networkId").?, cdp.stringAt(second.value, "params.networkId").?);
    // Each interceptor's own job (Chrome: page job-5.0, then browser job-6.0).
    try testing.expect(try jobOf(cdp.stringAt(second.value, "params.requestId").?) > try jobOf(cdp.stringAt(first.value, "params.requestId").?));
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(second.value, "params.requestId").?, "");
    try fx.expectLog(2, "started,status 200");
}

/// The page's `ask(message)` to its active service worker, answered on a port
/// (f3_worker_site.zig service_js).
const ask_js = "window.ask = (m) => navigator.serviceWorker.ready.then((reg) => new Promise((r) => { const c = new MessageChannel(); c.port1.onmessage = (e) => r(e.data); reg.active.postMessage(m, [c.port2]); })); 0";

test "F3c2c 11: a service worker started after the browser session's Fetch.enable pauses there with frameId its target id; with its own session's Fetch too, there first and then on the browser session under a new job id" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try enableBrowser(&fx, data_patterns);
    fx.allocator.free(try fx.evaluate(ask_js));
    fx.allocator.free(try fx.evaluate("window.state = 'pending'; navigator.serviceWorker.register('/sw.js').then(() => { state = 'resolved'; }, (e) => { state = 'rejected ' + e.name; }); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "service_worker");
    defer attached.deinit();
    var sw: Worker = .{};
    sw.take(attached.value);
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (state !== 'pending') { clearInterval(t); r(state); } }, 5); })", "{\"type\":\"string\",\"value\":\"resolved\"}");

    fx.allocator.free(try fx.evaluate("window.pending = ask('fetch|/data.json?sw-11a'); 0"));
    const only = try pausedOn(&fx, "", "/data.json?sw-11a");
    defer only.deinit();
    try testing.expectEqualStrings(sw.target(), cdp.stringAt(only.value, "params.frameId").?);
    try testing.expectEqualStrings("XHR", cdp.stringAt(only.value, "params.resourceType").?);
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(only.value, "params.requestId").?, "");
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"status 200 {\\\"ok\\\":true}\"}");

    try fx.ok("Fetch.enable", data_patterns, sw.session());
    fx.allocator.free(try fx.evaluate("window.pending = ask('fetch|/data.json?sw-11b'); 0"));
    const own = try pausedOn(&fx, sw.session(), "/data.json?sw-11b");
    defer own.deinit();
    try decide(&fx, sw.session(), "Fetch.continueRequest", cdp.stringAt(own.value, "params.requestId").?, "");
    const browser = try pausedOn(&fx, "", "/data.json?sw-11b");
    defer browser.deinit();
    try testing.expect(try jobOf(cdp.stringAt(browser.value, "params.requestId").?) > try jobOf(cdp.stringAt(own.value, "params.requestId").?));
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(browser.value, "params.requestId").?, "");
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"status 200 {\\\"ok\\\":true}\"}");
}

test "F3c2c 12: pin - a shared worker's own session answers Fetch.enable and pauses nothing" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try newShared(&fx, "/shared.js");
    var worker: Worker = .{};
    try attachedShared(&fx, &worker);
    try expectAnswers(&fx, 1, "connected");
    try fx.ok("Fetch.enable", "{}", worker.session());
    try askShared(&fx, "/data.json?own-12");
    try expectAnswers(&fx, 2, "connected,status 200");
    try testing.expect(!try pauseQueued(&fx, "/data.json?own-12"));
}

test "F3c2c 13: one counter for the server - two browser contexts' shared workers held on the browser session never share an interception id" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try enableBrowser(&fx, data_patterns);
    try newShared(&fx, "/shared.js");
    try expectAnswers(&fx, 1, "connected");
    try askShared(&fx, "/data.json?ctx-a");
    const a = try pausedOn(&fx, "", "/data.json?ctx-a");
    defer a.deinit();

    // A second context's page, and its own shared worker.
    const context = try fx.call("Target.createBrowserContext", "{}", "");
    defer context.deinit();
    const context_id = cdp.stringAt(context.value, "result.browserContextId").?;
    var params_buffer: [256]u8 = undefined;
    var url_buffer: [128]u8 = undefined;
    const created = try fx.call("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ try fx.url(&url_buffer, "/page.html"), context_id }), "");
    defer created.deinit();
    const attach = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(created.value, "result.targetId").?}), "");
    defer attach.deinit();
    const other = cdp.stringAt(attach.value, "result.sessionId").?;
    try fx.ok("Runtime.evaluate", "{\"expression\":\"window.sw2 = new SharedWorker('/shared.js'); sw2.port.postMessage('/data.json?ctx-b'); 0\"}", other);
    const b = try pausedOn(&fx, "", "/data.json?ctx-b");
    defer b.deinit();
    try testing.expect(try jobOf(cdp.stringAt(b.value, "params.requestId").?) != try jobOf(cdp.stringAt(a.value, "params.requestId").?));

    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(a.value, "params.requestId").?, "");
    try decide(&fx, "", "Fetch.continueRequest", cdp.stringAt(b.value, "params.requestId").?, "");
    try expectAnswers(&fx, 2, "connected,status 200");
    try fx.ok("Target.disposeBrowserContext", try std.fmt.bufPrint(&params_buffer, "{{\"browserContextId\":\"{s}\"}}", .{context_id}), "");
}

test "F3c2c 14: the connection whose browser session holds a shared worker's request closes, and the request goes on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    var path_buffer: [96]u8 = undefined;
    const second = try cdp.Client.openWebSocket(fx.allocator, fx.server.?.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{fx.server.?.browser_id.slice()}), null);
    var second_open = true;
    defer if (second_open) second.close();
    const enabled = try second.call("Fetch.enable", data_patterns, "");
    defer enabled.deinit();
    if (cdp.at(enabled.value, "result") == null) return error.FetchEnableRefused;
    try newShared(&fx, "/shared.js");
    try expectAnswers(&fx, 1, "connected");

    try askShared(&fx, "/data.json?gone-14");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try second.waitEvent("Fetch.requestPaused");
    paused.deinit();
    second.close();
    second_open = false;
    try expectAnswers(&fx, 2, "connected,status 200");
}

/// How many Fetch.requestPaused are queued.
fn queuedPauses(fx: *Fixture) !usize {
    var n: usize = 0;
    for (fx.client.?.queued.items) |text| {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{});
        defer parsed.deinit();
        if (std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", "Fetch.requestPaused")) n += 1;
    }
    return n;
}

/// Every shared worker the page started (`answers` holds one `connected` per
/// worker) has connected, `count` in all, every request the browser session
/// held meanwhile continued (its answer not waited for: a decision on a hold
/// a disable let go is answered with an error, which is right). A hold's
/// requestPaused goes before anything lets it go (F3c2c 17), so before its
/// worker connects and before the answer that counts the worker: once all
/// have connected, a requestPaused still queued is for a hold a Fetch.disable
/// already let go, and it is dropped - the next pausedOn would read it as its
/// own request's. GH #398: the page session's evaluate can be answered before
/// the browser session's Fetch.disable (two sessions, no order between them),
/// so a round's requestPaused and the disable's answer can come after the
/// first look and before the one that counts every worker; with the client
/// thread held back 30 ms before the disable and before the next round's
/// first look, every run read a stale /shared.js?r3 pause (30/30).
fn drainConnected(fx: *Fixture, count: usize) !void {
    const deadline = platform.monotonicMillis() + fixture.event_deadline_ms;
    var source_buffer: [96]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "answers.filter((a) => a === 'connected').length >= {d}", .{count});
    while (true) {
        const done = try fx.evaluate(source);
        defer fx.allocator.free(done);
        if (std.mem.indexOf(u8, done, "true") != null) {
            _ = fx.client.?.dropQueued("Fetch.requestPaused");
            return;
        }
        if (platform.monotonicMillis() >= deadline) return error.WorkersNeverConnected;
        const client = fx.client.?;
        var i: usize = 0;
        while (i < client.queued.items.len) {
            const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, client.queued.items[i], .{});
            defer parsed.deinit();
            if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", "Fetch.requestPaused")) {
                i += 1;
                continue;
            }
            var params_buffer: [128]u8 = undefined;
            _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(parsed.value, "params.requestId").?), "");
            fx.allocator.free(client.queued.orderedRemove(i));
        }
        const r = try fx.call("Browser.getVersion", "{}", "");
        r.deinit();
    }
}

test "F3c2c 15: stress - the browser session's Fetch.enable races shared workers' relays opening; then a held synchronous XHR races continueRequest against Fetch.disable, and another races Target.closeTarget: every hold is decided or let go, every worker connects, nothing hangs or is read after it went (poisoning allocator, TSan)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    fx.allocator.free(try fx.evaluate("window.answers = []; window.start = (u) => { const s = new SharedWorker(u); s.port.onmessage = (e) => answers.push(e.data); return s; }; 0"));
    const script_patterns = "{\"patterns\":[{\"urlPattern\":\"*shared.js*\"}]}";

    // The enable serial against the relay's open: each worker's script is held
    // or not as the enable came before its relay opened or not.
    var round: usize = 0;
    while (round < 4) : (round += 1) {
        _ = try fx.sendOnly("Fetch.enable", script_patterns, "");
        var source_buffer: [192]u8 = undefined;
        fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "start('/shared.js?r{d}a'); start('/shared.js?r{d}b'); start('/shared.js?r{d}c'); 0", .{ round, round, round })));
        _ = try fx.sendOnly("Fetch.disable", "{}", "");
        try drainConnected(&fx, 3 * (round + 1));
    }

    // A decision against Fetch.disable, both on the devtools thread, the
    // worker's thread waiting in the hold.
    try enableBrowser(&fx, data_patterns);
    fx.allocator.free(try fx.evaluate("window.sw = start('/shared.js?d'); 0"));
    try drainConnected(&fx, 13);
    fx.allocator.free(try fx.evaluate("sw.port.postMessage('sync|/data.json?race-15'); 0"));
    const held = try pausedOn(&fx, "", "/data.json?race-15");
    defer held.deinit();
    var params_buffer: [128]u8 = undefined;
    _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(held.value, "params.requestId").?), "");
    try fx.ok("Fetch.disable", "{}", "");
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { const a = answers.find((m) => m.startsWith('status ')); if (a) { clearInterval(t); r(a); } }, 5); })", "{\"type\":\"string\",\"value\":\"status 200 {\\\"ok\\\":true}\"}");

    // Target.closeTarget against a held synchronous XHR.
    try enableBrowser(&fx, data_patterns);
    fx.allocator.free(try fx.evaluate("window.last = start('/shared.js?e'); 0"));
    try drainConnected(&fx, 14);
    fx.allocator.free(try fx.evaluate("last.port.postMessage('sync|/data.json?close-15'); 0"));
    const closing = try pausedOn(&fx, "", "/data.json?close-15");
    defer closing.deinit();
    const listed = try fx.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (!std.mem.endsWith(u8, cdp.stringAt(info, "url") orelse "", "/shared.js?e")) continue;
        var close_buffer: [128]u8 = undefined;
        _ = try fx.sendOnly("Target.closeTarget", try std.fmt.bufPrint(&close_buffer, "{{\"targetId\":\"{s}\"}}", .{cdp.stringAt(info, "targetId").?}), "");
    }
    _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(closing.value, "params.requestId").?), "");
    try fx.expectEvaluate("2 + 2", "{\"type\":\"number\",\"value\":4}");
}

test "F3c2c 16: Target.closeTarget on a shared worker whose script the browser session holds ends it before it started: no error at its SharedWorker, nothing reaches the network, and a later continueRequest answers ok" {
    // Queue 294: the script is fetched on the worker's own thread, so the
    // worker - and its target - exist while the browser session holds it. A
    // worker ended before it started tells its SharedWorkers nothing, as
    // Firefox (RemoteWorkerController::Shutdown while pending calls no
    // observer) and Safari (WebSharedWorkerServer::shutDownSharedWorker
    // notifies no object) do; only Chrome's ~SharedWorkerHost sends
    // OnScriptLoadFailed then (golden rule 2, the majority).
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    try enableBrowser(&fx, "{\"patterns\":[{\"urlPattern\":\"*shared.js*\"}]}");

    fx.allocator.free(try fx.evaluate("window.answers = []; window.sw = new SharedWorker('/shared.js?closed-16'); sw.onerror = () => answers.push('error'); sw.port.onmessage = (e) => answers.push(e.data); 0"));
    // Its target exists while its script is fetched (the browser session
    // auto-attaches it only as its script is about to run).
    const created = try fx.awaitEvent("Target.targetCreated", "", "shared_worker");
    defer created.deinit();
    const paused = try pausedOn(&fx, "", "/shared.js?closed-16");
    defer paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{cdp.stringAt(created.value, "params.targetInfo.targetId").?}), "");
    const destroyed = try fx.awaitEvent("Target.targetDestroyed", "", null);
    destroyed.deinit();
    try expectStillWaiting(&fx, 0, 300);
    var continue_buffer: [128]u8 = undefined;
    try fx.ok("Fetch.continueRequest", try requestIdParams(&continue_buffer, cdp.stringAt(paused.value, "params.requestId").?), "");
    try expectStillWaiting(&fx, 0, 100);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/shared.js?closed-16"));
}

test "F3c2c 17: Fetch.disable against shared workers' scripts being held - every requestPaused of a hold it lets go comes before its answer, none after it (GH #398)" {
    // A hold is put, and its requestPaused sent, under the lock a disable
    // removes the session's entry under (worker_fetch_observer `hold`), and
    // the disable lets the holds go only after: whatever a disable let go was
    // reported before its answer, and nothing is held for the session after
    // it. Chrome's Fetch.disable continues what its interceptor held, whose
    // requestPaused it sent before, in the session's order. So a requestPaused
    // left over from a disabled round is the test's to drop (F3c2c 15's
    // drainConnected), never a late report.
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = false });
    defer fx.close();
    fx.allocator.free(try fx.evaluate("window.answers = []; window.start = (u) => { const s = new SharedWorker(u); s.port.onmessage = (e) => answers.push(e.data); return s; }; 0"));

    var round: usize = 0;
    while (round < 4) : (round += 1) {
        try enableBrowser(&fx, "{\"patterns\":[{\"urlPattern\":\"*shared.js*\"}]}");
        var source_buffer: [192]u8 = undefined;
        fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "start('/shared.js?r{d}a-17'); start('/shared.js?r{d}b-17'); start('/shared.js?r{d}c-17'); 0", .{ round, round, round })));
        // The disable races the workers' script holds; what came before its
        // answer is queued when it returns.
        try fx.ok("Fetch.disable", "{}", "");
        const before = try queuedPauses(&fx);
        try testing.expect(before <= 3);
        // Every worker connects (each hold was let go), and its answer comes
        // after anything a hold of its script sent: none was sent late.
        var connected_buffer: [192]u8 = undefined;
        try fx.expectEvaluate(try std.fmt.bufPrint(&connected_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ if (answers.filter((a) => a === 'connected').length >= {d}) {{ clearInterval(t); r(true); }} }}, 5); }})", .{3 * (round + 1)}), "{\"type\":\"boolean\",\"value\":true}");
        try testing.expectEqual(before, try queuedPauses(&fx));
        _ = fx.client.?.dropQueued("Fetch.requestPaused");
    }
}
