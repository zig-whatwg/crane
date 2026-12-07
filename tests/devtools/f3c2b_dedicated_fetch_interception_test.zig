//! A dedicated worker's requests held on its PAGE's session (lane cdp2 batch
//! F3c2b, GH #87; ruling cdp2-2). Chrome's FetchHandler is browser-side, and
//! a page session's Fetch.enable takes its dedicated workers' requests too.
//! Chrome for Testing 157.0.8103.78, raw-CDP probes tmp/probes/cdp2/probe7.mjs
//! -> result-probe7-chrome-1.txt and probe8.mjs -> result-probe8-chrome-1.txt:
//! - the worker's script, its fetch(), importScripts and synchronous XHR, and
//!   a nested worker's fetch() all pause on the page session as
//!   interception-job-<n>.0 with frameId the page's main frame (its target
//!   id); resourceType is "Other" for the script, "XHR" for fetch() and XHR,
//!   "Script" for importScripts; networkId is the worker session's Network
//!   requestId;
//! - one job counter runs across the page's own requests and its workers';
//! - a nested worker's script is not held at all;
//! - the page evaluates while the worker waits in a held synchronous XHR;
//! - the response stage, getResponseBody, fulfillRequest, failRequest and
//!   continueResponse answer on the page session;
//! - Fetch.disable lets a held request go on, and a later continueRequest is
//!   -32000 "Fetch domain is not enabled";
//! - terminate() while a synchronous XHR is held answers at once, a later
//!   continueRequest is -32602 "Invalid InterceptionId.", no further Fetch
//!   event comes, and the page still answers;
//! - a module worker's script and its static import pause as "Other", its
//!   dynamic import() as "Script";
//! - a worker's importScripts and synchronous XHR report Network events on
//!   the worker's session (type "Other" and "XHR"), their ExtraInfo on the
//!   page's.
//! A dedicated worker's own session still has no Fetch domain (ruling
//! cdpworker1-9, amended). Residuals stated in the batch report: the
//! worker's script reports no Network event here, so its networkId is the
//! worker's request id (Chrome: its page Network id); a static import's
//! documentURL is the worker script's (Chrome: the page's).

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const sessionOf = fixture.sessionOf;
const LeakChecked = fixture.LeakChecked;

/// A dedicated worker `w` of the page at `script` (a module worker when
/// `module`), its messages logged in `log`. Not waited for.
fn newWorker(fx: *Fixture, script: []const u8, module: bool) !void {
    var source_buffer: [256]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "window.log = []; window.w = new Worker('{s}'{s}); w.onmessage = (e) => log.push(e.data); 0", .{ script, if (module) ", { type: 'module' }" else "" });
    fx.allocator.free(try fx.evaluate(source));
}

/// The dedicated worker /dw.js, started and attached (not held), with
/// Network enabled on its session: its session, copied into `buffer`. The
/// page's log then holds "started".
fn startWorker(fx: *Fixture, buffer: []u8) ![]const u8 {
    try newWorker(fx, "/dw.js", false);
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    const session = sessionOf(attached.value, buffer);
    try fx.expectLog(1, "started");
    try fx.ok("Network.enable", "{}", session);
    return session;
}

/// Post `message` to the worker.
fn post(fx: *Fixture, message: []const u8) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('{s}'); 0", .{message})));
}

/// The page's log still holds `count` entries after `ms`: the worker waits
/// in a held request (at main, before this batch, its answer came - the
/// red fails here at once instead of at an event's deadline).
fn expectStillWaiting(fx: *Fixture, count: usize, ms: u32) !void {
    var source_buffer: [160]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => setTimeout(() => r(log.length), {d}))", .{ms});
    var expected_buffer: [64]u8 = undefined;
    try fx.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"number\",\"value\":{d}}}", .{count}));
}

/// The next Fetch.requestPaused on the page's session, for `path` - any
/// other request that pauses first fails the test, but the page's own icon
/// fetch: its /favicon.ico, made after its load, pauses whenever Fetch takes
/// every URL, and is continued (lesson testing-a-cdp-test-reads-its-own-
/// requests-network-events-never-the-first; it paused first in a batched
/// verify run).
fn pausedOnPage(fx: *Fixture, path: []const u8) !std.json.Parsed(std.json.Value) {
    const paused = while (true) {
        const next = try fx.awaitEvent("Fetch.requestPaused", fx.page_session, null);
        if (!std.mem.endsWith(u8, cdp.stringAt(next.value, "params.request.url").?, "/favicon.ico")) break next;
        defer next.deinit();
        var params_buffer: [128]u8 = undefined;
        _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(next.value, "params.requestId").?), fx.page_session);
    };
    errdefer paused.deinit();
    var url_buffer: [128]u8 = undefined;
    try testing.expectEqualStrings(try fx.url(&url_buffer, path), cdp.stringAt(paused.value, "params.request.url").?);
    // Chrome's shape: a job of the page's, at its first hop, on the page's
    // main frame (its target id).
    const id = cdp.stringAt(paused.value, "params.requestId").?;
    try testing.expect(std.mem.startsWith(u8, id, "interception-job-"));
    try testing.expect(std.mem.endsWith(u8, id, ".0"));
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(paused.value, "params.frameId").?);
    return paused;
}

/// `method` on the page's session for the interception `id`, with `extra`
/// params (",\"name\":value..." or ""), answered with a result.
fn decide(fx: *Fixture, method: []const u8, id: []const u8, extra: []const u8) !void {
    var params_buffer: [512]u8 = undefined;
    try fx.ok(method, try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"{s}}}", .{ id, extra }), fx.page_session);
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

fn requestIdParams(buffer: []u8, id: []const u8) ![]const u8 {
    return std.fmt.bufPrint(buffer, "{{\"requestId\":\"{s}\"}}", .{id});
}

/// The job number of an interception id ("interception-job-<job>.<hop>").
fn jobOf(id: []const u8) !u64 {
    const rest = id["interception-job-".len..];
    const dot = std.mem.indexOfScalar(u8, rest, '.') orelse return error.BadInterceptionId;
    return std.fmt.parseInt(u64, rest[0..dot], 10);
}

/// The queued `method` event on `session` for the request at `path`, after
/// one devtools-thread round trip - what the worker sent before it answered
/// its owner is queued by then. Null when none is. OWNED.
fn queuedFor(fx: *Fixture, method: []const u8, session: []const u8, path: []const u8) !?std.json.Parsed(std.json.Value) {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    const client = fx.client.?;
    var i: usize = 0;
    while (i < client.queued.items.len) : (i += 1) {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, client.queued.items[i], .{});
        const keep = blk: {
            if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", method)) break :blk false;
            if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session)) break :blk false;
            const url = cdp.stringAt(parsed.value, "params.request.url") orelse break :blk false;
            break :blk std.mem.endsWith(u8, url, path);
        };
        if (keep) {
            fx.allocator.free(client.queued.orderedRemove(i));
            return parsed;
        }
        parsed.deinit();
    }
    return null;
}

/// The queued event `method` on `session` whose requestId is `request_id`,
/// after one round trip; whether one is.
fn queuedWithId(fx: *Fixture, method: []const u8, session: []const u8, request_id: []const u8) !bool {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    for (fx.client.?.queued.items) |text| {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{});
        defer parsed.deinit();
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", method)) continue;
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session)) continue;
        if (std.mem.eql(u8, cdp.stringAt(parsed.value, "params.requestId") orelse "", request_id)) return true;
    }
    return false;
}

test "F3c2b 1: a dedicated worker's script pauses on its page's session - resourceType Other, frameId the page's main frame - and starts once continued" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try newWorker(&fx, "/dw.js", false);
    try expectStillWaiting(&fx, 0, 300);
    const paused = try pausedOnPage(&fx, "/dw.js");
    defer paused.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings("GET", cdp.stringAt(paused.value, "params.request.method").?);
    // Held: the site has not seen it.
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/dw.js"));

    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try fx.expectLog(1, "started");
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/dw.js"));
}

test "F3c2b 2: a dedicated worker's fetch() pauses on the page's session as XHR, its networkId the worker session's Network requestId, and continueRequest sends it; the worker's own session still has no Fetch domain" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "fetch|/data.json?held-2");
    try expectStillWaiting(&fx, 1, 300);
    const sent = try fx.awaitEvent("Network.requestWillBeSent", worker_session, null);
    defer sent.deinit();
    const paused = try pausedOnPage(&fx, "/data.json?held-2");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(cdp.stringAt(sent.value, "params.requestId").?, cdp.stringAt(paused.value, "params.networkId").?);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-2"));
    // The worker's session answers Fetch as before (ruling cdpworker1-9).
    try expectError(&fx, "Fetch.enable", "{}", worker_session, -32601, "'Fetch.enable' wasn't found");

    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try fx.expectLog(2, "started,status 200");
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/data.json?held-2"));
}

test "F3c2b 3: a dedicated worker's importScripts pauses on the page's session as Script, and the import runs once continued" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "import|/import.js");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/import.js");
    defer paused.deinit();
    try testing.expectEqualStrings("Script", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/import.js"));

    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try fx.expectLog(2, "started,imported yes");
}

test "F3c2b 4: a dedicated worker's synchronous XHR pauses on the page's session as XHR; the page evaluates while the worker waits; fulfillRequest answers it and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "sync|/data.json?held-4");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/data.json?held-4");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    // The page's thread is not the one waiting.
    try fx.expectEvaluate("1 + 1", "{\"type\":\"number\",\"value\":2}");

    // "fulfilled", base64.
    try decide(&fx, "Fetch.fulfillRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"responseCode\":203,\"responseHeaders\":[{\"name\":\"content-type\",\"value\":\"text/plain\"}],\"body\":\"ZnVsZmlsbGVk\"");
    try fx.expectLog(2, "started,status 203 fulfilled");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-4"));
}

test "F3c2b 5: at the response stage a dedicated worker's fetch pauses on the page's session with the network's status; getResponseBody answers its body base64 and continueResponse hands it on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"},{\"urlPattern\":\"*resp*\",\"requestStage\":\"Response\"}]}", fx.page_session);

    try post(&fx, "fetch|/data.json?resp-5");
    try expectStillWaiting(&fx, 1, 300);
    const request = try pausedOnPage(&fx, "/data.json?resp-5");
    defer request.deinit();
    const id = cdp.stringAt(request.value, "params.requestId").?;
    try testing.expect(cdp.at(request.value, "params.responseStatusCode") == null);
    try decide(&fx, "Fetch.continueRequest", id, "");

    const response = try pausedOnPage(&fx, "/data.json?resp-5");
    defer response.deinit();
    // The same job, now at its response.
    try testing.expectEqualStrings(id, cdp.stringAt(response.value, "params.requestId").?);
    try testing.expectEqual(@as(i64, 200), cdp.at(response.value, "params.responseStatusCode").?.integer);
    var params_buffer: [128]u8 = undefined;
    const body = try fx.call("Fetch.getResponseBody", try requestIdParams(&params_buffer, id), fx.page_session);
    defer body.deinit();
    try testing.expectEqualStrings("eyJvayI6dHJ1ZX0=", cdp.stringAt(body.value, "result.body").?);
    try testing.expect(cdp.at(body.value, "result.base64Encoded").?.bool);
    try decide(&fx, "Fetch.continueResponse", id, "");
    try fx.expectLog(2, "started,status 200");
}

test "F3c2b 6: failRequest on the page's session fails a dedicated worker's held fetch - a TypeError in the worker - and nothing reaches the network" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "fetch|/data.json?held-6");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/data.json?held-6");
    defer paused.deinit();
    try decide(&fx, "Fetch.failRequest", cdp.stringAt(paused.value, "params.requestId").?, ",\"errorReason\":\"BlockedByClient\"");
    try fx.expectLog(2, "started,ERR TypeError");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-6"));
}

test "F3c2b 7: a nested worker's script is not held, and its fetch pauses on the page's session with the page's main frame" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "nestfetch");
    try expectStillWaiting(&fx, 1, 500);
    // The first pause is the nested worker's fetch: its script went
    // unheld (Chrome 157 holds no nested worker's script).
    const paused = try pausedOnPage(&fx, "/data.json?nested");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqual(@as(usize, 1), fx.site.countOf("/nested-fetch.js"));
    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(paused.value, "params.requestId").?, "");
    try fx.expectLog(2, "started,nested status {\\\"ok\\\":true}");
}

test "F3c2b 8: Fetch.disable on the page's session lets a dedicated worker's held fetch go on, and a continueRequest after it is Chrome's -32000 'Fetch domain is not enabled'" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "fetch|/data.json?held-8");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/data.json?held-8");
    defer paused.deinit();
    try fx.ok("Fetch.disable", "{}", fx.page_session);
    try fx.expectLog(2, "started,status 200");
    var params_buffer: [128]u8 = undefined;
    try expectError(&fx, "Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(paused.value, "params.requestId").?), fx.page_session, -32000, "Fetch domain is not enabled");
}

test "F3c2b 9: terminate() while a dedicated worker's synchronous XHR is held answers at once; a continueRequest after it is -32602 'Invalid InterceptionId.', no Fetch event follows, and the page answers" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "sync|/data.json?held-9");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/data.json?held-9");
    defer paused.deinit();
    try fx.expectEvaluate("(w.terminate(), 'terminated')", "{\"type\":\"string\",\"value\":\"terminated\"}");
    var params_buffer: [128]u8 = undefined;
    try expectError(&fx, "Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(paused.value, "params.requestId").?), fx.page_session, -32602, "Invalid InterceptionId.");
    if (try queuedFor(&fx, "Fetch.requestPaused", fx.page_session, "/data.json?held-9")) |again| {
        again.deinit();
        return error.FetchEventAfterTerminate;
    }
    try fx.expectEvaluate("2 + 2", "{\"type\":\"number\",\"value\":4}");
    try testing.expectEqual(@as(usize, 0), fx.site.countOf("/data.json?held-9"));
}

test "F3c2b 10: one job counter runs across the page's own requests and its dedicated worker's" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", fx.page_session);

    fx.allocator.free(try fx.evaluate("window.pending = fetch('/data.json?page-10').then((r) => 'status ' + r.status); 0"));
    const page = try pausedOnPage(&fx, "/data.json?page-10");
    defer page.deinit();
    const page_id = cdp.stringAt(page.value, "params.requestId").?;
    try decide(&fx, "Fetch.continueRequest", page_id, "");
    try fx.expectEvaluate("pending", "{\"type\":\"string\",\"value\":\"status 200\"}");

    try post(&fx, "fetch|/data.json?worker-10");
    try expectStillWaiting(&fx, 1, 300);
    const worker = try pausedOnPage(&fx, "/data.json?worker-10");
    defer worker.deinit();
    const worker_id = cdp.stringAt(worker.value, "params.requestId").?;
    try testing.expectEqual(try jobOf(page_id) + 1, try jobOf(worker_id));
    try decide(&fx, "Fetch.continueRequest", worker_id, "");
    try fx.expectLog(2, "started,status 200");
}

test "F3c2b 11: the page's session detaching lets the synchronous XHR its dedicated worker waits in go on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try post(&fx, "sync|/data.json?held-11");
    try expectStillWaiting(&fx, 1, 300);
    const paused = try pausedOnPage(&fx, "/data.json?held-11");
    paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&params_buffer, "{{\"sessionId\":\"{s}\"}}", .{fx.page_session}), "");
    try fx.expectLog(2, "started,status 200 {\\\"ok\\\":true}");
}

test "F3c2b 12: a module worker's script and its static import pause on the page's session as Other, its dynamic import() as Script" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    try fx.ok("Fetch.enable", "{}", fx.page_session);

    try newWorker(&fx, "/module.js", true);
    try expectStillWaiting(&fx, 0, 300);
    const script = try pausedOnPage(&fx, "/module.js");
    defer script.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(script.value, "params.resourceType").?);
    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(script.value, "params.requestId").?, "");

    const static = try pausedOnPage(&fx, "/static.js");
    defer static.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(static.value, "params.resourceType").?);
    try expectStillWaiting(&fx, 0, 100);
    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(static.value, "params.requestId").?, "");
    try fx.expectLog(1, "started");

    try post(&fx, "go");
    const dynamic = try pausedOnPage(&fx, "/dynamic.js");
    defer dynamic.deinit();
    try testing.expectEqualStrings("Script", cdp.stringAt(dynamic.value, "params.resourceType").?);
    try decide(&fx, "Fetch.continueRequest", cdp.stringAt(dynamic.value, "params.requestId").?, "");
    try fx.expectLog(2, "started,static S dynamic D");
}

test "F3c2b 13: a dedicated worker's importScripts and synchronous XHR report their Network events on the worker's session - type Other and XHR, no frameId, loaderId empty, the worker script as documentURL - and their ExtraInfo on the page's" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    const worker_session = try startWorker(&fx, &session_buffer);
    try fx.ok("Network.enable", "{}", fx.page_session);
    var url_buffer: [128]u8 = undefined;
    const script_url = try fx.url(&url_buffer, "/dw.js");

    try post(&fx, "import|/import.js");
    try fx.expectLog(2, "started,imported yes");
    const imported = (try queuedFor(&fx, "Network.requestWillBeSent", worker_session, "/import.js")) orelse return error.NoRequestWillBeSent;
    defer imported.deinit();
    try testing.expectEqualStrings("Other", cdp.stringAt(imported.value, "params.type").?);
    try testing.expectEqualStrings("", cdp.stringAt(imported.value, "params.loaderId").?);
    try testing.expect(cdp.at(imported.value, "params.frameId") == null);
    try testing.expectEqualStrings(script_url, cdp.stringAt(imported.value, "params.documentURL").?);
    const import_id = cdp.stringAt(imported.value, "params.requestId").?;
    try testing.expect(try queuedWithId(&fx, "Network.loadingFinished", worker_session, import_id));
    try testing.expect(try queuedWithId(&fx, "Network.requestWillBeSentExtraInfo", fx.page_session, import_id));

    try post(&fx, "sync|/data.json?sync-13");
    try fx.expectLog(3, "started,imported yes,status 200 {\\\"ok\\\":true}");
    const synced = (try queuedFor(&fx, "Network.requestWillBeSent", worker_session, "/data.json?sync-13")) orelse return error.NoRequestWillBeSent;
    defer synced.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(synced.value, "params.type").?);
    try testing.expectEqualStrings(script_url, cdp.stringAt(synced.value, "params.documentURL").?);
    const sync_id = cdp.stringAt(synced.value, "params.requestId").?;
    try testing.expect(try queuedWithId(&fx, "Network.loadingFinished", worker_session, sync_id));
    try testing.expect(try queuedWithId(&fx, "Network.responseReceivedExtraInfo", fx.page_session, sync_id));
}

/// Continue the next `count` requests paused on the page's session, each
/// sent without waiting for its answer (the decisions race what follows).
fn continueEach(fx: *Fixture, count: usize) !void {
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const paused = try fx.awaitEvent("Fetch.requestPaused", fx.page_session, null);
        defer paused.deinit();
        var params_buffer: [128]u8 = undefined;
        _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(paused.value, "params.requestId").?), fx.page_session);
    }
}

/// The next request paused on the page's session for `path` - every other
/// one that pauses first (the looping worker's) continued, its answer not
/// waited for.
fn heldFor(fx: *Fixture, path: []const u8) !std.json.Parsed(std.json.Value) {
    while (true) {
        const paused = try fx.awaitEvent("Fetch.requestPaused", fx.page_session, null);
        if (std.mem.endsWith(u8, cdp.stringAt(paused.value, "params.request.url").?, path)) return paused;
        defer paused.deinit();
        var params_buffer: [128]u8 = undefined;
        _ = try fx.sendOnly("Fetch.continueRequest", try requestIdParams(&params_buffer, cdp.stringAt(paused.value, "params.requestId").?), fx.page_session);
    }
}

/// The page's log holds `count` answers of the second worker's synchronous
/// XHRs, each let go or continued.
fn expectSyncAnswers(fx: *Fixture, count: usize) !void {
    var source_buffer: [256]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ const n = log.filter((m) => m === 'w2 status 200 {{\"ok\":true}}').length; if (n >= {d}) {{ clearInterval(t); r(n); }} }}, 5); }})", .{count});
    var expected_buffer: [64]u8 = undefined;
    try fx.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"number\",\"value\":{d}}}", .{count}));
}

test "F3c2b 14: stress - Fetch.disable runs on the Browser's thread while a dedicated worker's request is held (a looping fetch, a synchronous XHR its thread waits in) and decisions are in flight; then the page's session detaches with one held; then the workers end: every hold is decided or let go, nothing hangs, nothing is read after it went (poisoning allocator, TSan)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    var session_buffer: [64]u8 = undefined;
    _ = try startWorker(&fx, &session_buffer);
    // A second worker, for synchronous XHRs: its thread waits in each.
    fx.allocator.free(try fx.evaluate("window.w2 = new Worker('/dw.js'); w2.onmessage = (e) => log.push('w2 ' + e.data); 0"));
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (log.includes('w2 started')) { clearInterval(t); r(true); } }, 5); })", "{\"type\":\"boolean\",\"value\":true}");
    const patterns = "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}";
    try fx.ok("Fetch.enable", patterns, fx.page_session);

    // Three threads at one hold: the worker's holds it, the devtools
    // thread's continues are on their way, and the Browser's thread runs
    // Fetch.disable, which lets it go.
    try post(&fx, "loop|/data.json?loop");
    var round: usize = 0;
    var answers: usize = 0;
    while (round < 6) : (round += 1) {
        if (round % 2 == 0) {
            try continueEach(&fx, 2);
            const held = try fx.awaitEvent("Fetch.requestPaused", fx.page_session, null);
            held.deinit();
        } else {
            var source_buffer: [96]u8 = undefined;
            fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w2.postMessage('sync|/data.json?sync-{d}'); 0", .{round})));
            var path_buffer: [48]u8 = undefined;
            const held = try heldFor(&fx, try std.fmt.bufPrint(&path_buffer, "/data.json?sync-{d}", .{round}));
            held.deinit();
        }
        try fx.ok("Fetch.disable", "{}", fx.page_session);
        if (round % 2 == 1) {
            answers += 1;
            try expectSyncAnswers(&fx, answers);
        }
        try fx.ok("Fetch.enable", patterns, fx.page_session);
    }

    // A synchronous XHR held, the loop's fetch held or on its way, a
    // continue in flight - and the page's session detaches.
    fx.allocator.free(try fx.evaluate("w2.postMessage('sync|/data.json?sync-last'); 0"));
    const last = try heldFor(&fx, "/data.json?sync-last");
    last.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&params_buffer, "{{\"sessionId\":\"{s}\"}}", .{fx.page_session}), "");
    try expectSyncAnswers(&fx, answers + 1);

    // The workers end with requests in flight; the page answers.
    try fx.expectEvaluate("(w.terminate(), w2.terminate(), 'terminated')", "{\"type\":\"string\",\"value\":\"terminated\"}");
    try fx.expectEvaluate("2 + 2", "{\"type\":\"number\",\"value\":4}");
}
