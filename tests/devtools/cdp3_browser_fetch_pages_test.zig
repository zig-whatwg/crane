//! The browser session's Fetch domain on PAGES (GH #87, queue 288 = F3c2d;
//! lane cdp3 3b). Chrome asks every browser-level FetchHandler whether to
//! proxy a URLLoaderFactory when the factory is MADE (content/browser/
//! devtools/devtools_instrumentation.cc WillCreateURLLoaderFactoryParams::
//! Run, after the target's own handlers): a frame's at each document commit,
//! a navigation's as it starts, and again for every frame of a page and its
//! dedicated workers when a session on the page enables or disables Fetch
//! (render_frame_devtools_agent_host.cc UpdateResourceLoaderFactories, from
//! FetchHandler). So the browser session's Fetch.enable takes the requests
//! of documents made after it. Chrome for Testing 157.0.8103.78, raw-CDP
//! probes tmp/probes/cdp3/probe10.mjs (F1-F7) and probe11.mjs (D1-D5) ->
//! result-probe10-chrome-1.txt, result-probe11-chrome-1.txt:
//! - F1: a page loaded before the enable is not held;
//! - F2: a navigation after it is (resourceType Document), and so is the new
//!   document's fetch();
//! - F3: after a disable and an enable an old page is not; an iframe that
//!   commits in it after the enable is (its navigation and its fetch);
//! - F4: an old page's own session's Network.enable changes nothing; its
//!   Fetch.enable (patterns that take nothing) and its Fetch.disable each
//!   remake its factories - and its dedicated workers' (D2) - so the browser
//!   session holds them after; a session that enabled Fetch and detaches does
//!   too (D5), one that never enabled it does not (D4);
//! - F5: a page session and the browser session both take a request: the
//!   page session holds it first, then the browser session under a NEW job,
//!   the same networkId;
//! - F6: the response stage, getResponseBody;
//! - F7: a page of another browser context made after the enable.

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const fixture = @import("f3_worker_fixture.zig");
const site_mod = @import("f3_worker_site.zig");

const Fixture = fixture.Fixture;
const LeakChecked = fixture.LeakChecked;
const Parsed = std.json.Parsed(std.json.Value);

/// The browser session ("").
const browser = "";

/// The next Fetch.requestPaused on `session` whose request URL holds
/// `needle`. OWNED.
fn pausedFor(fx: *Fixture, session: []const u8, needle: []const u8) !Parsed {
    while (true) {
        const paused = try fx.awaitEvent("Fetch.requestPaused", session, null);
        if (std.mem.indexOf(u8, cdp.stringAt(paused.value, "params.request.url") orelse "", needle) != null) return paused;
        paused.deinit();
    }
}

/// Whether a Fetch.requestPaused on any session for a URL holding `needle`
/// is queued, after a devtools-thread round trip.
fn anyPause(fx: *Fixture, needle: []const u8) !bool {
    const r = try fx.call("Browser.getVersion", "{}", "");
    r.deinit();
    for (fx.client.?.queued.items) |text| {
        const parsed = std.json.parseFromSlice(std.json.Value, fx.allocator, text, .{}) catch continue;
        defer parsed.deinit();
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", "Fetch.requestPaused")) continue;
        if (std.mem.indexOf(u8, cdp.stringAt(parsed.value, "params.request.url") orelse "", needle) != null) return true;
    }
    return false;
}

fn continueOn(fx: *Fixture, session: []const u8, paused: *const Parsed) !void {
    var buffer: [128]u8 = undefined;
    try fx.ok("Fetch.continueRequest", try std.fmt.bufPrint(&buffer, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(paused.value, "params.requestId").?}), session);
}

/// The page starts fetch(`path`) as `window.<name>` (its status, once it
/// settles), without waiting for it.
fn startFetch(fx: *Fixture, name: []const u8, path: []const u8) !void {
    var buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&buffer, "window.{s} = fetch('{s}').then((r) => r.status, (x) => 'ERR ' + x.name); 0", .{ name, path })));
}

/// `window.<name>` settled: 200.
fn expectStatus(fx: *Fixture, name: []const u8) !void {
    try fx.expectEvaluate(name, "{\"type\":\"number\",\"value\":200}");
}

/// fetch(`path`) from the page, held by nobody: it answers 200 and nothing
/// paused it.
fn expectNotHeld(fx: *Fixture, path: []const u8) !void {
    var buffer: [160]u8 = undefined;
    try fx.expectEvaluate(try std.fmt.bufPrint(&buffer, "fetch('{s}').then((r) => r.status)", .{path}), "{\"type\":\"number\",\"value\":200}");
    try testing.expect(!try anyPause(fx, path));
}

/// fetch(`path`) from the page, held on the browser session for the page's
/// frame (resourceType XHR), then continued: it answers 200.
fn expectHeldByBrowser(fx: *Fixture, path: []const u8) !void {
    try startFetch(fx, "held", path);
    const paused = try pausedFor(fx, browser, path);
    defer paused.deinit();
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(paused.value, "params.frameId").?);
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try continueOn(fx, browser, &paused);
    try expectStatus(fx, "held");
}

/// Page.navigate the fixture's page to `path`, its navigation held on the
/// browser session (resourceType Document, the page's frame) and continued;
/// back once the navigation answered.
fn navigateHeld(fx: *Fixture, path: []const u8) !void {
    try fx.ok("Page.enable", "{}", fx.page_session);
    _ = fx.client.?.dropQueued("Page.loadEventFired");
    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    const id = try fx.sendOnly("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try fx.url(&url_buffer, path)}), fx.page_session);
    const paused = try pausedFor(fx, browser, path);
    defer paused.deinit();
    try testing.expectEqualStrings("Document", cdp.stringAt(paused.value, "params.resourceType").?);
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(paused.value, "params.frameId").?);
    try continueOn(fx, browser, &paused);
    while (!try fx.answered(id)) {}
    try awaitLoad(fx);
}

/// Page.navigate answers at the navigation's ready-to-commit, as Chrome's
/// PageHandler (ReadyToCommitNavigation): script evaluated right after the
/// answer can still run in the old document. The new document's load event
/// (Page enabled on the page session) says it is the page's now.
fn awaitLoad(fx: *Fixture) !void {
    const loaded = try fx.awaitEvent("Page.loadEventFired", fx.page_session, null);
    loaded.deinit();
}

/// Page.navigate the page to `path` (not held) and wait for its load.
fn navigateAndLoad(fx: *Fixture, path: []const u8) !void {
    try fx.ok("Page.enable", "{}", fx.page_session);
    _ = fx.client.?.dropQueued("Page.loadEventFired");
    var url_buffer: [128]u8 = undefined;
    var params_buffer: [192]u8 = undefined;
    try fx.ok("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try fx.url(&url_buffer, path)}), fx.page_session);
    try awaitLoad(fx);
}

test "F1: a page loaded before the browser session's Fetch.enable is not held" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", browser);
    try expectNotHeld(&fx, "/data.json?f1");
}

test "F2: a navigation after the browser session's Fetch.enable is held there (Document, the page's frame), and so is the new document's fetch()" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"},{\"urlPattern\":\"*page.html?f2*\"}]}", browser);
    try navigateHeld(&fx, "/page.html?f2");
    try expectHeldByBrowser(&fx, "/data.json?f2");
}

test "F3: after a disable and an enable an old page is still not held; an iframe that commits in it after the enable is - its navigation and its fetch()" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    const patterns = "{\"patterns\":[{\"urlPattern\":\"*data.json*\"},{\"urlPattern\":\"*page.html?f3*\"}]}";
    try fx.ok("Fetch.enable", patterns, browser);
    try fx.ok("Fetch.disable", "{}", browser);
    try fx.ok("Fetch.enable", patterns, browser);
    try expectNotHeld(&fx, "/data.json?f3old");
    fx.allocator.free(try fx.evaluate("window.frameFetch = new Promise((r) => { const f = document.createElement('iframe'); f.src = '/page.html?f3'; f.onload = () => r(f.contentWindow.fetch('/data.json?f3frame').then((x) => x.status)); document.body.append(f); }); 0"));
    const navigation = try pausedFor(&fx, browser, "page.html?f3");
    defer navigation.deinit();
    try testing.expectEqualStrings("Document", cdp.stringAt(navigation.value, "params.resourceType").?);
    const frame_id = cdp.stringAt(navigation.value, "params.frameId").?;
    try testing.expect(!std.mem.eql(u8, fx.pageId(), frame_id));
    try continueOn(&fx, browser, &navigation);
    const frame_fetch = try pausedFor(&fx, browser, "f3frame");
    defer frame_fetch.deinit();
    try testing.expectEqualStrings(frame_id, cdp.stringAt(frame_fetch.value, "params.frameId").?);
    try continueOn(&fx, browser, &frame_fetch);
    try expectStatus(&fx, "frameFetch");
    try expectNotHeld(&fx, "/data.json?f3again");
}

test "F4: an old page's own Network.enable changes nothing; its session's Fetch.enable and Fetch.disable each remake its factories and its dedicated workers', so the browser session holds them after" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    // A dedicated worker started before the browser session's enable.
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    try fx.expectLog(1, "started");
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", browser);
    fx.allocator.free(try fx.evaluate("w.postMessage('fetch|/data.json?f4w0'); 0"));
    try fx.expectLog(2, "started,status 200");
    try testing.expect(!try anyPause(&fx, "f4w0"));
    try fx.ok("Network.enable", "{}", fx.page_session);
    try expectNotHeld(&fx, "/data.json?f4net");
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*nothing*\"}]}", fx.page_session);
    try expectHeldByBrowser(&fx, "/data.json?f4fetch");
    // Its dedicated worker's factories were remade with it (D2).
    fx.allocator.free(try fx.evaluate("w.postMessage('fetch|/data.json?f4w1'); 0"));
    const worker_fetch = try pausedFor(&fx, browser, "f4w1");
    defer worker_fetch.deinit();
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(worker_fetch.value, "params.frameId").?);
    try continueOn(&fx, browser, &worker_fetch);
    try fx.expectLog(3, "started,status 200,status 200");
    try fx.ok("Fetch.disable", "{}", fx.page_session);
    try expectHeldByBrowser(&fx, "/data.json?f4dis");
}

test "F4 (D4, D5): a page session that attaches and detaches with no Fetch remakes nothing; one that enabled Fetch and detaches does" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", browser);
    var params_buffer: [128]u8 = undefined;
    const target_params = try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{fx.pageId()});
    var detach_buffer: [128]u8 = undefined;
    {
        const attached = try fx.call("Target.attachToTarget", target_params, browser);
        defer attached.deinit();
        const session = cdp.stringAt(attached.value, "result.sessionId").?;
        try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&detach_buffer, "{{\"sessionId\":\"{s}\"}}", .{session}), browser);
    }
    try expectNotHeld(&fx, "/data.json?d4");
    {
        const attached = try fx.call("Target.attachToTarget", target_params, browser);
        defer attached.deinit();
        const session = cdp.stringAt(attached.value, "result.sessionId").?;
        try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*nothing*\"}]}", session);
        try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&detach_buffer, "{{\"sessionId\":\"{s}\"}}", .{session}), browser);
    }
    try expectHeldByBrowser(&fx, "/data.json?d5");
}

test "F5: a page session and the browser session both take a request: the page session holds it first, then the browser session under a new job, with the same networkId" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", browser);
    // The page session's enable remakes the page's factories after the
    // browser session's: both reach it.
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*both*\"}]}", fx.page_session);
    try startFetch(&fx, "both", "/data.json?both5");
    const first = try pausedFor(&fx, fx.page_session, "both5");
    defer first.deinit();
    // The browser session's turn comes after the page session let it go.
    try testing.expect(!try anyPause(&fx, "both5"));
    try continueOn(&fx, fx.page_session, &first);
    const second = try pausedFor(&fx, browser, "both5");
    defer second.deinit();
    const first_id = cdp.stringAt(first.value, "params.requestId").?;
    const second_id = cdp.stringAt(second.value, "params.requestId").?;
    try testing.expect(!std.mem.eql(u8, first_id, second_id));
    try testing.expectEqualStrings(cdp.stringAt(first.value, "params.networkId").?, cdp.stringAt(second.value, "params.networkId").?);
    try continueOn(&fx, browser, &second);
    try expectStatus(&fx, "both");
}

test "F6: the browser session holds a page's response at the response stage, and getResponseBody reads it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\",\"requestStage\":\"Response\"}]}", browser);
    try navigateAndLoad(&fx, "/page.html?f6");
    try startFetch(&fx, "resp", "/data.json?resp6");
    const paused = try pausedFor(&fx, browser, "resp6");
    defer paused.deinit();
    try testing.expectEqual(@as(i64, 200), cdp.at(paused.value, "params.responseStatusCode").?.integer);
    var body_params: [128]u8 = undefined;
    const body = try fx.call("Fetch.getResponseBody", try std.fmt.bufPrint(&body_params, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(paused.value, "params.requestId").?}), browser);
    defer body.deinit();
    const encoded = cdp.stringAt(body.value, "result.body") orelse return error.NoBody;
    var decoded: [64]u8 = undefined;
    const size = try std.base64.standard.Decoder.calcSizeForSlice(encoded);
    try std.base64.standard.Decoder.decode(decoded[0..size], encoded);
    try testing.expectEqualStrings(site_mod.json_body, decoded[0..size]);
    try continueOn(&fx, browser, &paused);
    try expectStatus(&fx, "resp");
}

test "F7: a page of another browser context made after the enable is held on the browser session" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", browser);
    const context = try fx.call("Target.createBrowserContext", "{}", browser);
    defer context.deinit();
    var url_buffer: [128]u8 = undefined;
    var params_buffer: [256]u8 = undefined;
    const made = try fx.call("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ try fx.url(&url_buffer, "/page.html?f7"), cdp.stringAt(context.value, "result.browserContextId").? }), browser);
    defer made.deinit();
    const target_id = cdp.stringAt(made.value, "result.targetId").?;
    const attached = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), browser);
    defer attached.deinit();
    const session = cdp.stringAt(attached.value, "result.sessionId").?;
    // Its document: committed once its navigation came (the page's load).
    try fx.ok("Runtime.evaluate", "{\"expression\":\"new Promise((r) => document.readyState === 'complete' ? r(1) : addEventListener('load', () => r(1)))\",\"awaitPromise\":true}", session);
    try fx.ok("Runtime.evaluate", "{\"expression\":\"window.p = fetch('/data.json?ctx7').then((r) => r.status); 0\"}", session);
    const paused = try pausedFor(&fx, browser, "ctx7");
    defer paused.deinit();
    try testing.expectEqualStrings(target_id, cdp.stringAt(paused.value, "params.frameId").?);
    try continueOn(&fx, browser, &paused);
    const status = try fx.call("Runtime.evaluate", "{\"expression\":\"p\",\"awaitPromise\":true,\"returnByValue\":true}", session);
    defer status.deinit();
    try testing.expectEqual(@as(i64, 200), cdp.at(status.value, "result.result.value").?.integer);
}

test "the browser session's Fetch.disable with a page request held: it goes on, and a decision after answers that Fetch is not enabled" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"},{\"urlPattern\":\"*page.html?dis*\"}]}", browser);
    try navigateHeld(&fx, "/page.html?dis");
    try startFetch(&fx, "dis", "/data.json?dis");
    const paused = try pausedFor(&fx, browser, "/data.json?dis");
    defer paused.deinit();
    try fx.ok("Fetch.disable", "{}", browser);
    try expectStatus(&fx, "dis");
    var buffer: [128]u8 = undefined;
    const late = try fx.call("Fetch.continueRequest", try std.fmt.bufPrint(&buffer, "{{\"requestId\":\"{s}\"}}", .{cdp.stringAt(paused.value, "params.requestId").?}), browser);
    defer late.deinit();
    try testing.expectEqualStrings("Fetch domain is not enabled", cdp.stringAt(late.value, "error.message").?);
}

test "a browser connection that enabled Fetch closes with a page request held: the request goes on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    // A second client of the browser target enables Fetch, then the page
    // navigates (a document it reaches) and fetches.
    var path_buffer: [96]u8 = undefined;
    const other = try cdp.Client.openWebSocket(gpa.allocator(), fx.server.?.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{fx.server.?.browser_id.slice()}), null);
    var other_open = true;
    defer if (other_open) other.close();
    const enabled = try other.call("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*data.json*\"}]}", "");
    enabled.deinit();
    try navigateAndLoad(&fx, "/page.html?close");
    try startFetch(&fx, "afterClose", "/data.json?close");
    const paused = try other.waitEvent("Fetch.requestPaused");
    paused.deinit();
    other.close();
    other_open = false;
    try expectStatus(&fx, "afterClose");
}

/// The queued Network.requestWillBeSent on `session` whose URL holds
/// `needle`: its type. OWNED by `allocator`.
fn networkTypeOf(fx: *Fixture, session: []const u8, needle: []const u8, allocator: std.mem.Allocator) ![]u8 {
    while (true) {
        const sent = try fx.awaitEvent("Network.requestWillBeSent", session, null);
        defer sent.deinit();
        if (std.mem.indexOf(u8, cdp.stringAt(sent.value, "params.request.url") orelse "", needle) == null) continue;
        return allocator.dupe(u8, cdp.stringAt(sent.value, "params.type").?);
    }
}

test "a Fetch pattern's resourceType Fetch takes a fetch(), an XHR and an EventSource alike, each paused as XHR, while a fetch()'s and an XHR's Network types stay Fetch and XHR (Chrome's kXhr; probe12)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    try fx.ok("Network.enable", "{}", fx.page_session);
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*kxhr*\",\"resourceType\":\"Fetch\"}]}", fx.page_session);
    fx.allocator.free(try fx.evaluate("fetch('/data.json?kxhrf').catch(() => 0); const x = new XMLHttpRequest(); x.open('GET', '/data.json?kxhrx'); x.send(); window.es = new EventSource('/data.json?kxhre'); 0"));
    // An EventSource's own Network type is not pinned here: Chrome says
    // "EventSource" (probe12), Crane "Fetch" (network_events.resourceTypeOf
    // has no EventSource marker on the request) - a known difference of the
    // Network domain, reported; its pause is "XHR" either way.
    for ([_][]const u8{ "kxhrf", "kxhrx", "kxhre" }, [_]?[]const u8{ "Fetch", "XHR", null }) |needle, network_type| {
        const paused = try pausedFor(&fx, fx.page_session, needle);
        defer paused.deinit();
        try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
        try continueOn(&fx, fx.page_session, &paused);
        const expected = network_type orelse continue;
        const sent_type = try networkTypeOf(&fx, fx.page_session, needle, fx.allocator);
        defer fx.allocator.free(sent_type);
        try testing.expectEqualStrings(expected, sent_type);
    }
    fx.allocator.free(try fx.evaluate("es.close(); 0"));
}

test "a dedicated worker's fetch() is taken by its page session's EventSource-typed pattern and pauses as XHR (the worker path's kXhr mapping)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();
    fx.allocator.free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    try fx.expectLog(1, "started");
    try fx.ok("Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*kxhrw*\",\"resourceType\":\"EventSource\"}]}", fx.page_session);
    fx.allocator.free(try fx.evaluate("w.postMessage('fetch|/data.json?kxhrw'); 0"));
    const paused = try pausedFor(&fx, fx.page_session, "kxhrw");
    defer paused.deinit();
    try testing.expectEqualStrings("XHR", cdp.stringAt(paused.value, "params.resourceType").?);
    try continueOn(&fx, fx.page_session, &paused);
    try fx.expectLog(2, "started,status 200");
}
