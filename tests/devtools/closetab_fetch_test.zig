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
const platform = @import("platform");
const cdp = @import("cdp_client.zig");
const site_mod = @import("closetab_site.zig");
const attachPage = @import("f3_worker_fixture.zig").Fixture.attachPage;
const Harness = @import("mcp1_harness.zig").Harness;

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// Only a failure's bound: a request that never reached the site.
const deadline_ms = 30_000;

/// Wait until the site has seen every one of `targets`.
fn awaitRequests(site: *site_mod.Site, targets: []const []const u8) !void {
    const deadline = platform.monotonicMillis() + deadline_ms;
    for (targets) |t| {
        while (site.countOf(t) == 0) {
            if (platform.monotonicMillis() >= deadline) {
                std.debug.print("no request for {s} in {d} ms\n", .{ t, deadline_ms });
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
    allocator.free(try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = 10_000 }));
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

    const started = try host.evaluate(allocator, tab, source, .{ .await_promise = true }, 20_000);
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

const all_kinds =
    \\fetch('/hang?fetch').catch(() => {});
    \\const x = new XMLHttpRequest(); x.open('GET', '/hang?xhr'); x.send();
    \\const i = new Image(); i.src = '/hang?img'; document.body.appendChild(i);
    \\const s = document.createElement('script'); s.src = '/hang?script'; document.head.appendChild(s);
    \\window.es = new EventSource('/hang?es');
    \\import('/hang?module').catch(() => {});
    \\window.w = new Worker('/hang?worker-script');
    \\window.ws = ['a', 'b'].map((n) => new Worker('/worker.js?' + n, { name: n }));
    \\0
;
const all_targets = [_][]const u8{ "/hang?fetch", "/hang?xhr", "/hang?img", "/hang?script", "/hang?es", "/hang?module", "/hang?worker-script", "/hang?worker-a", "/hang?worker-b" };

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
    allocator.free(try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = 10_000 }));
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

    const started = try host.evaluate(allocator, tab, "fetch('/keepalive-start', { keepalive: true }).catch(() => {}); fetch('/hang?fetch').catch(() => {}); 0", .{ .await_promise = true }, 20_000);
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
