//! A traversal that does not serve a page from the back/forward cache says
//! why (lane bfh1, GitHub #534, [ruling bfh1-11]): HTML "make document
//! unsalvageable" records a reason from HTML's own list (specs/whatwg/html.md,
//! "nrr-details-reason" and its user-agent specific blocking reasons), and the
//! document the traversal makes reports it through
//! PerformanceNavigationTiming.notRestoredReasons. Every exit of the
//! navigable's eligibility check (HTMLIFrameElement.mayKeepInBfcache) said
//! nothing before: an empty list, as if the page had been kept.
//!
//! The strings are Chrome's too, the shipping implementation
//! (back_forward_cache_can_store_document_result.cc,
//! NotRestoredReasonToReportString).
//!
//! Pages come from a loopback HTTP server through the Browser's proxy.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const routes = [_]http.Route{
    .{ .path = "/a.html", .content_type = "text/html", .body = "<!doctype html><title>a</title>" },
    .{ .path = "/b.html", .content_type = "text/html", .body = "<!doctype html><title>b</title>" },
    .{ .path = "/form.html", .content_type = "text/html", .body = "<!doctype html><title>form</title><form method=post action=/a.html><input name=x value=1></form>" },
    .{ .path = "/opener.html", .content_type = "text/html", .body = "<!doctype html><title>opener</title>" },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start(cache_size: ?usize) !*Fixture {
        return startWith(cache_size, "");
    }

    /// `no_proxy`: hosts reached directly, not through the test server.
    fn startWith(cache_size: ?usize, no_proxy: []const u8) !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        var config: browser_mod.BrowserConfig = .{ .snapshot_path = "", .proxy = .{ .manual = .{ .http = proxy, .no_proxy = no_proxy } } };
        if (cache_size) |size| config.back_forward_cache_size = size;
        self.browser = try Browser.init(testing.allocator, config);
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    /// Turn the loop until `bc` shows a loaded document whose URL holds
    /// `needle`.
    fn waitFor(self: *Fixture, bc: *html.BrowsingContext, needle: []const u8) !void {
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            if (activeRealm(bc)) |realm| {
                const url = try evaluateIn(realm, "document.readyState === 'complete' ? location.href : ''");
                defer testing.allocator.free(url);
                if (std.mem.indexOf(u8, url, needle) != null) {
                    _ = try self.browser.runEventLoopBlocking(20);
                    return;
                }
            }
            _ = try self.browser.runEventLoopBlocking(10);
        }
        return error.TimedOut;
    }

    /// The traversable `id` shows `first` (navigated there by `go`), then
    /// /b.html, then goes back: the reasons the document it shows again
    /// reports, as a JSON array of strings.
    fn reasonsAfterBack(self: *Fixture, id: u64, bc: *html.BrowsingContext, first_needle: []const u8) ![]u8 {
        try self.browser.navigateTraversable(id, "http://bfh1.test/b.html");
        try self.waitFor(bc, "/b.html");
        try testing.expect(try self.browser.traverseHistoryByDelta(id, -1));
        try self.waitFor(bc, first_needle);
        return evaluateIn(activeRealm(bc).?, "JSON.stringify(performance.getEntriesByType('navigation')[0].notRestoredReasons?.reasons.map((r) => r.reason) ?? null)");
    }
};

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

/// The top-level browsing context of the tab `id`.
fn tabBrowsingContext(browser: *Browser, id: u64) ?*html.BrowsingContext {
    for (browser.tabs.items) |tab| {
        const bc = tab.browsing_context orelse continue;
        if (bc.id == id) return bc;
    }
    return null;
}

fn expectReasons(got: []u8, expected: []const u8) !void {
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, expected)) std.debug.print("notRestoredReasons: expected {s}, got {s}\n", .{ expected, got });
    try testing.expectEqualStrings(expected, got);
}

test "a popup its opener holds is not kept, and says so: non-trivial-browsing-context-group" {
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const tab = try browser.createTab(.{ .url = "http://bfh1.test/opener.html" });
    const tab_bc = tabBrowsingContext(browser, tab) orelse return error.NoTab;
    try fixture.waitFor(tab_bc, "/opener.html");
    const opened = try evaluateIn(activeRealm(tab_bc).?, "String(!!(globalThis.popup = window.open('/a.html')))");
    testing.allocator.free(opened);
    // The popup: the top-level browsing context the tab's page opened.
    const navigables = dom.browser_state.navigablesOf(activeRealm(tab_bc).?) orelse return error.NoNavigables;
    var popup: ?*html.BrowsingContext = null;
    for (navigables.contexts()) |bc| {
        if (bc.parent != null or bc.orphaned or bc.is_closed or bc == tab_bc) continue;
        if (bc.opener == null) continue;
        popup = bc;
    }
    const popup_bc = popup orelse return error.NoPopup;
    try fixture.waitFor(popup_bc, "/a.html");
    try expectReasons(try fixture.reasonsAfterBack(popup_bc.id, popup_bc, "/a.html"), "[\"non-trivial-browsing-context-group\"]");
}

test "a page a POST made is not kept, and says so: request-method-not-get" {
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const tab = try browser.createTab(.{ .url = "http://bfh1.test/form.html" });
    const bc = tabBrowsingContext(browser, tab) orelse return error.NoTab;
    try fixture.waitFor(bc, "/form.html");
    const submitted = try evaluateIn(activeRealm(bc).?, "document.forms[0].submit(); 'submitted'");
    testing.allocator.free(submitted);
    try fixture.waitFor(bc, "/a.html");
    try expectReasons(try fixture.reasonsAfterBack(tab, bc, "/a.html"), "[\"request-method-not-get\"]");
}

test "a page of a data: URL is not kept, and says so: response-scheme-not-http-or-https" {
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const tab = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, tab) orelse return error.NoTab;
    try browser.navigateTraversable(tab, "data:text/html,<title>d</title>");
    try fixture.waitFor(bc, "data:");
    try expectReasons(try fixture.reasonsAfterBack(tab, bc, "data:"), "[\"response-scheme-not-http-or-https\"]");
}

test "with the Browser's back/forward cache turned off a page is not kept, and says so: masked" {
    const fixture = try Fixture.start(0);
    defer fixture.stop();
    const browser = fixture.browser;
    const tab = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, tab) orelse return error.NoTab;
    try browser.navigateTraversable(tab, "http://bfh1.test/a.html");
    try fixture.waitFor(bc, "/a.html");
    try expectReasons(try fixture.reasonsAfterBack(tab, bc, "/a.html"), "[\"masked\"]");
}

test "a failed navigation's page is not kept, and says so: navigation-failure" {
    // A port nothing listens on: a server's own, stopped - a refused
    // connection, so the navigation is a network error and its error page
    // commits (main's suggestion, 4:30 AM ET 2026-12-17).
    var url_buf: [96]u8 = undefined;
    const failing_url = failing: {
        const closed = try http.Server.start(testing.allocator, &.{});
        defer closed.stop();
        var base_buf: [64]u8 = undefined;
        const base = try closed.proxyUrl(&base_buf);
        break :failing try std.fmt.bufPrint(&url_buf, "{s}/bfh1-refused.html", .{base});
    };
    // The loopback host is reached directly, past the test server's proxy.
    const fixture = try Fixture.startWith(null, "127.0.0.1");
    defer fixture.stop();
    const browser = fixture.browser;
    const tab = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, tab) orelse return error.NoTab;
    try browser.navigateTraversable(tab, failing_url);
    try fixture.waitFor(bc, "/bfh1-refused.html");
    try expectReasons(try fixture.reasonsAfterBack(tab, bc, "/bfh1-refused.html"), "[\"navigation-failure\"]");
}
