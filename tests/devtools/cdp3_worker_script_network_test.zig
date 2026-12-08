//! A worker's main script on its page's sessions (GH #87, queue 295; lane
//! cdp3 3a). Chrome fetches a dedicated or shared worker's main script in the
//! browser process and tells the frame that made the worker - its ancestor
//! frame's sessions - as it starts: devtools_instrumentation::
//! OnWorkerMainScriptRequestWillBeSent (content/browser/devtools/
//! devtools_instrumentation.cc, from worker_script_fetcher.cc), the request
//! named by the worker's DevTools token, which is its target id. Chrome for
//! Testing 157.0.8103.78, raw-CDP probe tmp/probes/cdp3/probe10.mjs ->
//! result-probe10-chrome-1.txt:
//! - a shared worker's script and a dedicated worker's each give the page's
//!   session exactly Network.requestWillBeSent (requestId the worker's target
//!   id, loaderId "", frameId the creating frame, type Script, documentURL the
//!   script's own URL, initiator other), requestWillBeSentExtraInfo and
//!   responseReceivedExtraInfo under that id - no responseReceived, no
//!   loadingFinished;
//! - a script the server answers 404 gives the same three;
//! - a nested dedicated worker's script gives the page nothing;
//! - the page's network idleness does not wait for it (networkIdle fired
//!   while a shared worker's script was still being served).
//! A page session's Fetch hold of the script names it with the same id
//! (networkId; probe9b row 0).

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");

const Fixture = fixture.Fixture;
const LeakChecked = fixture.LeakChecked;
const Parsed = std.json.Parsed(std.json.Value);

/// The target id of the shared worker whose URL ends with `suffix`, from its
/// Target.targetCreated on the browser session, into `buffer`.
fn sharedTargetIdOf(fx: *Fixture, suffix: []const u8, buffer: *[32]u8) ![]const u8 {
    return targetIdFrom(fx, "Target.targetCreated", "", "shared_worker", suffix, buffer);
}

/// The target id of the page's dedicated worker whose URL ends with
/// `suffix`, from its Target.attachedToTarget on the page's session (the
/// page auto-attaches its workers: a dedicated worker is no target the
/// browser session discovers), into `buffer`.
fn dedicatedTargetIdOf(fx: *Fixture, suffix: []const u8, buffer: *[32]u8) ![]const u8 {
    return targetIdFrom(fx, "Target.attachedToTarget", fx.page_session, "worker", suffix, buffer);
}

fn targetIdFrom(fx: *Fixture, method: []const u8, session: []const u8, kind: []const u8, suffix: []const u8, buffer: *[32]u8) ![]const u8 {
    while (true) {
        const created = try fx.awaitEvent(method, session, kind);
        defer created.deinit();
        if (!std.mem.endsWith(u8, cdp.stringAt(created.value, "params.targetInfo.url") orelse "", suffix)) continue;
        const id = cdp.stringAt(created.value, "params.targetInfo.targetId").?;
        if (id.len != buffer.len) return error.UnexpectedTargetId;
        @memcpy(buffer, id);
        return buffer;
    }
}

/// The methods of the queued Network events on `session` whose requestId is
/// `id`, in order, joined with "," - after a devtools-thread round trip, so
/// what the Browser sent before it is there. OWNED.
fn networkEventsFor(fx: *Fixture, session: []const u8, id: []const u8) ![]u8 {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(fx.allocator);
    for (fx.client.?.queued.items) |text| {
        const parsed = std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{}) catch continue;
        defer parsed.deinit();
        const method = cdp.stringAt(parsed.value, "method") orelse continue;
        if (!std.mem.startsWith(u8, method, "Network.")) continue;
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session)) continue;
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "params.requestId") orelse "", id)) continue;
        if (out.items.len > 0) try out.append(fx.allocator, ',');
        try out.appendSlice(fx.allocator, method);
    }
    return out.toOwnedSlice(fx.allocator);
}

/// The queued `method` event on `session` whose request URL ends with
/// `suffix` (not taken off the queue), or null. OWNED.
fn queuedRequestEvent(fx: *Fixture, method: []const u8, session: []const u8, suffix: []const u8) !?Parsed {
    for (fx.client.?.queued.items) |text| {
        const parsed = try std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{});
        const matches = std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", method) and
            std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session) and
            std.mem.endsWith(u8, cdp.stringAt(parsed.value, "params.request.url") orelse "", suffix);
        if (matches) return parsed;
        parsed.deinit();
    }
    return null;
}

/// The page session's requestWillBeSent for the worker script `suffix`: the
/// shape Chrome gives it.
fn expectScriptRequest(fx: *Fixture, suffix: []const u8, target_id: []const u8) !void {
    const sent = (try queuedRequestEvent(fx, "Network.requestWillBeSent", fx.page_session, suffix)) orelse return error.NoRequestWillBeSent;
    defer sent.deinit();
    try testing.expectEqualStrings(target_id, cdp.stringAt(sent.value, "params.requestId").?);
    try testing.expectEqualStrings("", cdp.stringAt(sent.value, "params.loaderId").?);
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(sent.value, "params.frameId").?);
    try testing.expectEqualStrings("Script", cdp.stringAt(sent.value, "params.type").?);
    try testing.expectEqualStrings("other", cdp.stringAt(sent.value, "params.initiator.type").?);
    try testing.expectEqualStrings(cdp.stringAt(sent.value, "params.request.url").?, cdp.stringAt(sent.value, "params.documentURL").?);
}

const three = "Network.requestWillBeSent,Network.requestWillBeSentExtraInfo,Network.responseReceivedExtraInfo";

test "a shared worker's main script: its creating page's session gets requestWillBeSent under the worker's target id (loaderId \"\", the page's frame, type Script, its own URL as documentURL, initiator other) and the two ExtraInfo events, and nothing else" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.sh = new SharedWorker('/shared.js'); sh.port.onmessage = (e) => log.push(e.data); sh.port.start(); 0"));
    var id_buffer: [32]u8 = undefined;
    const target_id = try sharedTargetIdOf(&fx, "/shared.js", &id_buffer);
    try fx.expectLog(1, "connected");
    const methods = try networkEventsFor(&fx, fx.page_session, target_id);
    defer fx.allocator.free(methods);
    try testing.expectEqualStrings(three, methods);
    try expectScriptRequest(&fx, "/shared.js", target_id);
}

test "a dedicated worker's main script: the page's session gets the same three events under the worker's target id, and nothing else" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    var id_buffer: [32]u8 = undefined;
    const target_id = try dedicatedTargetIdOf(&fx, "/dw.js", &id_buffer);
    try fx.expectLog(1, "started");
    const methods = try networkEventsFor(&fx, fx.page_session, target_id);
    defer fx.allocator.free(methods);
    try testing.expectEqualStrings(three, methods);
    try expectScriptRequest(&fx, "/dw.js", target_id);
}

test "a worker script the server answers 404: the page's session gets the same three events, and the SharedWorker its error" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.bad = new SharedWorker('/missing.js'); bad.onerror = () => log.push('error'); 0"));
    var id_buffer: [32]u8 = undefined;
    const target_id = try sharedTargetIdOf(&fx, "/missing.js", &id_buffer);
    try fx.expectLog(1, "error");
    const methods = try networkEventsFor(&fx, fx.page_session, target_id);
    defer fx.allocator.free(methods);
    try testing.expectEqualStrings(three, methods);
    try expectScriptRequest(&fx, "/missing.js", target_id);
}

test "a nested dedicated worker's main script: the page's session hears nothing of it (its creator is a worker)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    try fx.expectLog(1, "started");
    fx.allocator.free(try fx.evaluate("w.postMessage('nest'); 0"));
    try fx.expectLog(2, "started,nested started");
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    if (try queuedRequestEvent(&fx, "Network.requestWillBeSent", fx.page_session, "/nested.js")) |found| {
        found.deinit();
        return error.NestedScriptReported;
    }
}

test "a page whose shared worker's script is never answered still reaches networkIdle: the script is reported on its session and not counted" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Page.enable", "{}", fx.page_session);
    try fx.ok("Page.setLifecycleEventsEnabled", "{\"enabled\":true}", fx.page_session);
    try fx.ok("Network.enable", "{}", fx.page_session);
    var url_buffer: [96]u8 = undefined;
    var params_buffer: [160]u8 = undefined;
    try fx.ok("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try fx.url(&url_buffer, "/idle.html")}), fx.page_session);
    while (true) {
        const event = try fx.awaitEvent("Page.lifecycleEvent", fx.page_session, null);
        defer event.deinit();
        if (std.mem.eql(u8, cdp.stringAt(event.value, "params.name").?, "networkIdle")) break;
    }
    // The script is reported on the page's session - its request never ends.
    // Chrome's browser process starts the fetch at once (probe10 W5: its
    // requestWillBeSent 16 ms in, networkIdle at 1.0 s); Crane's worker
    // fetches its script on its own thread once that has started, so the
    // event may come after networkIdle: what is pinned is that it comes and
    // that networkIdle did not wait for the request.
    while (true) {
        const sent = try fx.awaitEvent("Network.requestWillBeSent", fx.page_session, null);
        defer sent.deinit();
        if (std.mem.endsWith(u8, cdp.stringAt(sent.value, "params.request.url") orelse "", "/hang?idle")) break;
    }
}

test "a page session's Fetch hold of its dedicated worker's script names it by the worker's target id (networkId), as its Network events do" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*dw.js*\"}]}", fx.page_session);
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const paused = try fx.awaitEvent("Fetch.requestPaused", fx.page_session, null);
    defer paused.deinit();
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Fetch.continueRequest", try std.fmt.bufPrint(&params_buffer, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(paused.value, "params.requestId").?}), fx.page_session);
    try fx.expectLog(1, "started");
    var id_buffer: [32]u8 = undefined;
    const target_id = try dedicatedTargetIdOf(&fx, "/dw.js", &id_buffer);
    try testing.expectEqualStrings(target_id, cdp.stringAt(paused.value, "params.networkId").?);
}
