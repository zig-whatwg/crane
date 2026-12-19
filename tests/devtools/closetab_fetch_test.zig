//! Closing a tab whose page has fetches in flight (GH #111, queue 179;
//! ruling cdpworker1-19). The user's crash, nightly 2026-12-03 (main
//! 5441f7503, tmp/crashes/nightly-2026-12-03-closetab-loadingFailed.ips),
//! was EXC_BAD_ACCESS at 0x118. The path: Target.closeTarget ->
//! Browser.closeTab -> endHostPage, which ended the page's realm
//! (Context.deinit) and only then swept its agent's fetches. A fetch still
//! live was destroyed after its Window was freed. FetchJob.destroy told
//! the DevTools observer loadingFailed, and fetch_observer.attribute read
//! the request's Window.
//!
//! HTML's order is the other way round. "Destroy a document" step 2 aborts
//! it, and "abort a document" step 2 cancels every fetch in the context of
//! the document before the realm goes. Fetch §2.4: when a fetch group is
//! terminated, each fetch not done and not keepalive is terminated, and a
//! keepalive one goes on.
//!
//! Each test closes a tab with one kind of fetch in flight, held forever by
//! the site's /hang. The kinds are main-thread fetch(), XMLHttpRequest, an
//! <img>, a <script src>, an EventSource, a dynamic import(), a dedicated
//! worker's script fetch, and two dedicated workers' own fetches. A
//! last test runs them all at once. Each test passes only if the close
//! neither crashes nor leaks. A keepalive fetch in flight at the close
//! still reaches the server afterwards (Fetch §2.4: keepalive goes on). The
//! MCP server's close_page takes the same path.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const give_up = @import("give_up");
const cdp = @import("cdp_client.zig");
const site_mod = @import("closetab_site.zig");
const attachPage = @import("f3_worker_fixture.zig").Fixture.attachPage;
const Harness = @import("mcp1_harness.zig").Harness;

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// Wait until the site has seen every one of `targets`.
fn awaitRequests(site: *site_mod.Site, targets: []const []const u8) !void {
    const deadline = give_up.Deadline.default();
    for (targets) |t| {
        while (site.countOf(t) == 0) {
            if (deadline.expired()) {
                std.debug.print("no request for {s} in {d} ms\n", .{ t, give_up.default_ms });
                return error.RequestNeverCame;
            }
            std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
        }
    }
}

/// A tab on the site's page, a DevTools client attached to it (with
/// Network enabled when `network`), the page's fetches started by `source`
/// and seen by the site (`targets`), then Target.closeTarget on the page.
fn closeWithFetchesInFlight(source: []const u8, targets: []const []const u8, network: bool) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    const page_url = try site.url(&url_buffer, "/page.html");
    allocator.free(try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    var page_id: [32]u8 = undefined;
    const session = try attachPage(allocator, client, page_url, &page_id);
    defer allocator.free(session);
    if (network) {
        const enabled = try client.call("Network.enable", "{}", session);
        enabled.deinit();
    }

    const started = try host.evaluate(allocator, tab, source, .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    started.deinit(allocator);
    try awaitRequests(site, targets);

    var params_buffer: [96]u8 = undefined;
    const closed = try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{&page_id}), "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    const detached = try client.waitEvent("Target.detachedFromTarget");
    defer detached.deinit();
    try testing.expectEqualStrings(session, cdp.stringAt(detached.value, "params.sessionId").?);
}

test "#111: closing a tab with a fetch() in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("fetch('/hang?fetch').catch(() => {}); 0", &.{"/hang?fetch"}, true);
}

test "#111: closing a tab with an XMLHttpRequest in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const x = new XMLHttpRequest(); x.open('GET', '/hang?xhr'); x.send(); 0", &.{"/hang?xhr"}, true);
}

test "#111: closing a tab with an <img> load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const i = new Image(); i.src = '/hang?img'; document.body.appendChild(i); 0", &.{"/hang?img"}, true);
}

test "#111: closing a tab with a <script src> load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const s = document.createElement('script'); s.src = '/hang?script'; document.head.appendChild(s); 0", &.{"/hang?script"}, true);
}

test "#111: closing a tab with an EventSource in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("window.es = new EventSource('/hang?es'); 0", &.{"/hang?es"}, true);
}

test "#111: closing a tab with a dynamic import() in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("import('/hang?module').catch(() => {}); 0", &.{"/hang?module"}, true);
}

test "#111: closing a tab with a dedicated worker's script fetch in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("window.w = new Worker('/hang?worker-script'); 0", &.{"/hang?worker-script"}, true);
}

test "#111: closing a tab whose two dedicated workers each have a fetch in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("window.ws = ['a', 'b'].map((n) => new Worker('/worker.js?' + n, { name: n })); 0", &.{ "/hang?worker-a", "/hang?worker-b" }, true);
}

test "#111: closing a tab with a style sheet load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const l = document.createElement('link'); l.rel = 'stylesheet'; l.href = '/hang?css'; document.head.appendChild(l); 0", &.{"/hang?css"}, true);
}

test "#111: closing a tab with a CSS background image load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("document.body.insertAdjacentHTML('beforeend', '<div style=\"background-image: url(/hang?bg); width: 10px; height: 10px\"></div>'); 0", &.{"/hang?bg"}, true);
}

test "#111: closing a tab with an @font-face load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const st = document.createElement('style'); st.textContent = '@font-face { font-family: hf; src: url(/hang?fontface); } body { font-family: hf; }'; document.head.appendChild(st); document.body.append('text'); 0", &.{"/hang?fontface"}, true);
}

test "#111: closing a tab with a FontFace load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("new FontFace('f', 'url(/hang?fontapi)').load().catch(() => {}); 0", &.{"/hang?fontapi"}, true);
}

test "#111: closing a tab with an SVG <use> load in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("document.body.insertAdjacentHTML('beforeend', '<svg><use href=\"/hang?use#x\"></use></svg>'); 0", &.{"/hang?use"}, true);
}

test "#111: closing a tab with a preload in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("const l = document.createElement('link'); l.rel = 'preload'; l.as = 'image'; l.href = '/hang?preload'; document.head.appendChild(l); 0", &.{"/hang?preload"}, true);
}

test "#111: closing a tab with a sendBeacon in flight neither crashes nor leaks" {
    try closeWithFetchesInFlight("navigator.sendBeacon('/hang?beacon', 'x'); 0", &.{"/hang?beacon"}, true);
}

test "#111: closing a tab whose document is still arriving neither crashes nor leaks" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    const page_url = try site.url(&url_buffer, "/page.html");
    allocator.free(try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    var page_id: [32]u8 = undefined;
    const session = try attachPage(allocator, client, page_url, &page_id);
    defer allocator.free(session);
    const enabled = try client.call("Network.enable", "{}", session);
    enabled.deinit();

    // The document's body never ends (`/frame.html`): it commits, runs its
    // first part's fetches, and is still arriving when the tab closes.
    var frame_url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&frame_url_buffer, "/frame.html"), .{ .wait = .none }));
    try awaitRequests(site, &.{ "/frame.html", "/stream", "/hang?font-frame", "/hang?use-frame" });

    var params_buffer: [96]u8 = undefined;
    const closed = try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{&page_id}), "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    const detached = try client.waitEvent("Target.detachedFromTarget");
    detached.deinit();
}

/// Every kind at once, as a real page has them. A browser opens at most 6
/// connections to one origin (Chrome, Firefox and Crane alike), so the
/// never-answering requests go to two: this page's (six, the SVG <use> among
/// them - a cross-origin <use> is not fetched), and the same site named
/// localhost (`other`, six).
const all_kinds =
    \\const other = 'http://localhost:' + location.port;
    \\fetch('/hang?fetch').catch(() => {});
    \\const x = new XMLHttpRequest(); x.open('GET', '/hang?xhr'); x.send();
    \\window.w = new Worker('/hang?worker-script');
    \\window.ws = ['a', 'b'].map((n) => new Worker('/worker.js?' + n, { name: n }));
    \\const i = new Image(); i.src = other + '/hang?img'; document.body.appendChild(i);
    \\const s = document.createElement('script'); s.src = other + '/hang?script'; document.head.appendChild(s);
    \\window.es = new EventSource(other + '/hang?es');
    \\import(other + '/hang?module').catch(() => {});
    \\const l = document.createElement('link'); l.rel = 'stylesheet'; l.href = other + '/hang?css'; document.head.appendChild(l);
    \\document.body.insertAdjacentHTML('beforeend', '<svg><use href="/hang?use#x"></use></svg>');
    \\document.body.insertAdjacentHTML('beforeend', '<div style="background-image: url(' + other + '/hang?bg); width: 10px; height: 10px"></div>');
    \\0
;
const all_targets = [_][]const u8{ "/hang?fetch", "/hang?xhr", "/hang?worker-script", "/hang?worker-a", "/hang?worker-b", "/hang?use", "/hang?img", "/hang?script", "/hang?es", "/hang?module", "/hang?css", "/hang?bg" };

test "#111: closing a tab with every kind in flight at once, Network enabled, neither crashes nor leaks" {
    try closeWithFetchesInFlight(all_kinds, &all_targets, true);
}

test "#111: closing a tab with every kind in flight at once, Network not enabled, neither crashes nor leaks" {
    try closeWithFetchesInFlight(all_kinds, &all_targets, false);
}

test "#111: a keepalive fetch in flight when its tab closes goes on and reaches the server (Fetch 2.4: keepalive is not terminated)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    const page_url = try site.url(&url_buffer, "/page.html");
    allocator.free(try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    var page_id: [32]u8 = undefined;
    const session = try attachPage(allocator, client, page_url, &page_id);
    defer allocator.free(session);
    const enabled = try client.call("Network.enable", "{}", session);
    enabled.deinit();

    const started = try host.evaluate(allocator, tab, "fetch('/keepalive-start', { keepalive: true }).catch(() => {}); fetch('/hang?fetch').catch(() => {}); 0", .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    started.deinit(allocator);
    try awaitRequests(site, &.{ "/keepalive-start", "/hang?fetch" });

    var params_buffer: [96]u8 = undefined;
    const closed = try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{&page_id}), "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    const detached = try client.waitEvent("Target.detachedFromTarget");
    detached.deinit();
    // The tab is gone; the keepalive request's answer comes now, and its
    // redirect is followed.
    site.release();
    try awaitRequests(site, &.{"/keepalive-end"});
}

test "#111: the MCP server's close_page on a page with every kind of fetch in flight neither crashes nor leaks" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try site_mod.Site.start(h.gpa.allocator());
    defer site.stop();
    const a = h.arena.allocator();
    var url_buffer: [96]u8 = undefined;
    const opened = try h.tool("new_page", try std.fmt.allocPrint(a, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/page.html")}));
    try testing.expect(!opened.is_error);
    const function = try std.fmt.allocPrint(a, "() => {{ {s} }}", .{all_kinds});
    const r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":2,\"function\":{f}}}", .{std.json.fmt(function, .{})}));
    try testing.expect(!r.is_error);
    try awaitRequests(site, &all_targets);
    const closed = try h.tool("close_page", "{\"pageId\":2}");
    try testing.expect(!closed.is_error);
}

// ============================================================================
// Ruling cdpworker1-22: nothing a destroyed document's ended fetches queued
// runs. Ending a fetch while its realm still stands can queue a task for it:
// a body's error (PipeStream.notify), the parser's next read, or
// undelayLoadEvent's load or continuation task for an SVG <use> or a font
// load. HTML "destroy a document" step 5 removes them: "Remove any tasks
// whose document is document from any task queue (without running those
// tasks)". Each test watches for the page's own messages on a
// BroadcastChannel from another realm.
// ============================================================================

/// `source` evaluated in `tab`, its promise awaited: the remote value's JSON.
fn evaluateIn(host: *BrowserHost, allocator: std.mem.Allocator, tab: browser_mod.Browser.TabId, source: []const u8) ![]u8 {
    const result = try host.evaluate(allocator, tab, source, .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    defer result.deinit(allocator);
    return allocator.dupe(u8, result.json);
}

/// The listener's log once it holds `entry`.
const await_entry = "new Promise((r) => {{ const t = setInterval(() => {{ if (log.includes('{s}')) {{ clearInterval(t); r(0); }} }}, 5); }})";
/// Twenty more turns of the listener's event loop, then its log.
const after_turns = "new Promise((r) => { let n = 0; const tick = () => (++n >= 20 ? r(log.join(',')) : setTimeout(tick, 0)); tick(); })";

test "#111 (ruling cdpworker1-22): after a tab closes, no task of its page runs - not its streaming body's error, its font or <use> load's end, nor its load event" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    var url_buffer: [96]u8 = undefined;
    const closing = try host.createTab(.{});
    const page_url = try site.url(&url_buffer, "/page.html");
    allocator.free(try host.navigate(allocator, closing, page_url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const listener = try host.createTab(.{});
    var listener_url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, listener, try site.url(&listener_url_buffer, "/page.html?listener"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    allocator.free(try evaluateIn(host, allocator, listener, "window.log = []; window.bc = new BroadcastChannel('closetab'); bc.onmessage = (e) => log.push(e.data); 0"));

    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    var page_id: [32]u8 = undefined;
    const session = try attachPage(allocator, client, page_url, &page_id);
    defer allocator.free(session);
    const enabled = try client.call("Network.enable", "{}", session);
    enabled.deinit();

    allocator.free(try evaluateIn(host, allocator, closing, comptime site_mod.inFlightScript("page") ++ " 0"));
    var source_buffer: [192]u8 = undefined;
    allocator.free(try evaluateIn(host, allocator, listener, try std.fmt.bufPrint(&source_buffer, await_entry, .{"page first chunk"})));
    try awaitRequests(site, &.{ "/hang?font-page", "/hang?use-page" });

    var params_buffer: [96]u8 = undefined;
    const closed = try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{&page_id}), "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    const detached = try client.waitEvent("Target.detachedFromTarget");
    detached.deinit();

    const log = try evaluateIn(host, allocator, listener, after_turns);
    defer allocator.free(log);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"page first chunk\"}", log);
}

test "#111 (ruling cdpworker1-22): an iframe removed while its document still loads, with a streaming fetch body, an SVG <use> and a font load in flight, runs no task in any later turn of its parent's loop, and its load event never fires at the element" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/page.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));

    allocator.free(try evaluateIn(host, allocator, tab,
        \\window.log = []; window.bc = new BroadcastChannel('closetab'); bc.onmessage = (e) => log.push(e.data);
        \\window.f = document.createElement('iframe'); f.onload = () => log.push('iframe element load'); f.src = '/frame.html'; document.body.appendChild(f); 0
    ));
    var source_buffer: [192]u8 = undefined;
    allocator.free(try evaluateIn(host, allocator, tab, try std.fmt.bufPrint(&source_buffer, await_entry, .{"frame first chunk"})));
    try awaitRequests(site, &.{ "/hang?font-frame", "/hang?use-frame" });

    // Its Window stays referenced, so its realm stands after the removal.
    allocator.free(try evaluateIn(host, allocator, tab, "window.kept = f.contentWindow; f.remove(); 0"));
    const log = try evaluateIn(host, allocator, tab, after_turns);
    defer allocator.free(log);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"frame first chunk\"}", log);
}
