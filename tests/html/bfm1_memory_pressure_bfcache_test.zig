//! The back/forward cache gives its pages back under memory pressure (GitHub
//! #590, lane bfm1, [ruling bfm1-1]). The Browser's cache keeps the
//! platform's last memory-pressure level as state:
//!
//! - critical: every cached page is evicted at once, and none is kept while
//!   the level lasts - a page left then is not kept (pagehide persisted
//!   false) and its not restored reasons say "masked", Chrome's string for
//!   kCacheLimitPrunedOnCriticalMemoryPressure;
//! - warning (Chrome's moderate): the oldest pages are evicted down to
//!   min(size, 3), and at most that many are kept while it lasts;
//! - normal: the cap lifts.
//!
//! Chrome holds the cache at its pressure target while the level lasts
//! (content/browser/back_forward_cache/back_forward_cache_impl.cc,
//! GetTargetCacheSize; stateful memory pressure, on by default on desktop),
//! WebKit caches nothing while critical (history/BackForwardCache.cpp
//! canCache) and Firefox evicts every cached page at each low-memory
//! notification, which it repeats while the level lasts (docshell/shistory/
//! nsSHistory.cpp, xpcom/base/AvailableMemoryWatcherMac.cpp).
//!
//! The pressure is injected as an embedder or the platform's observer gives
//! it: Browser.notifyMemoryPressure, the platform's own memory_pressure
//! event. Pages come from a loopback HTTP server through the Browser's
//! proxy, so their URLs are HTTP and their responses 200 - what a kept page
//! needs.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;
const BackForwardCache = browser_mod.back_forward_cache.BackForwardCache;

/// A page that logs its page transition events.
fn page(comptime title: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><script>" ++
        "var log = [];" ++
        "addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));" ++
        "addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));" ++
        "</script>";
}

const routes = [_]http.Route{
    .{ .path = "/a.html", .content_type = "text/html", .body = page("a") },
    .{ .path = "/b.html", .content_type = "text/html", .body = page("b") },
    .{ .path = "/c.html", .content_type = "text/html", .body = page("c") },
    .{ .path = "/d.html", .content_type = "text/html", .body = page("d") },
    .{ .path = "/e.html", .content_type = "text/html", .body = page("e") },
    .{ .path = "/f.html", .content_type = "text/html", .body = page("f") },
    .{ .path = "/g.html", .content_type = "text/html", .body = page("g") },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start(cache_size: ?usize) !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        var config: browser_mod.BrowserConfig = .{ .snapshot_path = "", .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } } };
        if (cache_size) |size| config.back_forward_cache_size = size;
        self.browser = try Browser.init(testing.allocator, config);
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn cached(self: *Fixture) usize {
        const c = self.browser.scope.existing(BackForwardCache) orelse return 0;
        return c.count();
    }

    /// Turn the loop until the cache holds `n` pages (those queued to leave
    /// included, as `count` reads them).
    fn waitForCached(self: *Fixture, n: usize) !void {
        var turns: usize = 0;
        while (turns < 300) : (turns += 1) {
            if (self.cached() == n) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        std.debug.print("the cache holds {d} pages, not {d}\n", .{ self.cached(), n });
        return error.TimedOut;
    }

    /// Give the loop a few turns: the tasks a notification posted run.
    fn settle(self: *Fixture) !void {
        var turns: usize = 0;
        while (turns < 5) : (turns += 1) _ = try self.browser.runEventLoopBlocking(10);
    }

    /// Turn the loop until `bc` shows `path`, loaded.
    fn waitFor(self: *Fixture, bc: *html.BrowsingContext, comptime path: []const u8) !void {
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            if (try shows(bc, path)) {
                _ = try self.browser.runEventLoopBlocking(20);
                return;
            }
            _ = try self.browser.runEventLoopBlocking(10);
        }
        return error.TimedOut;
    }

    /// Navigate the traversable `id` to `path` and wait for it.
    fn go(self: *Fixture, id: u64, bc: *html.BrowsingContext, comptime path: []const u8) !void {
        try self.browser.navigateTraversable(id, "http://bfm1.test" ++ path);
        try self.waitFor(bc, path);
    }
};

/// The top-level browsing context of the tab `id`.
fn tabBrowsingContext(browser: *Browser, id: u64) ?*html.BrowsingContext {
    for (browser.tabs.items) |tab| {
        const bc = tab.browsing_context orelse continue;
        if (bc.id == id) return bc;
    }
    return null;
}

fn activeRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn shows(bc: *html.BrowsingContext, comptime path: []const u8) !bool {
    const realm = activeRealm(bc) orelse return false;
    return isTrue(realm, "document.readyState === 'complete' && location.pathname === '" ++ path ++ "'");
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

fn isTrue(realm: runtime.Context, source: []const u8) !bool {
    const answer = try evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    return std.mem.eql(u8, answer, "true");
}

fn expectIn(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const answer = try evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    if (!std.mem.eql(u8, answer, expected)) std.debug.print("{s}\n  expected {s}, got {s}\n", .{ source, expected, answer });
    try testing.expectEqualStrings(expected, answer);
}

/// The not restored reasons the document `bc` shows reports, as a JSON
/// array of strings (null when it has none: it was restored).
const reasons_source = "JSON.stringify(performance.getEntriesByType('navigation')[0].notRestoredReasons?.reasons.map((r) => r.reason) ?? null)";

test "critical memory pressure gives every cached page back at once, keeps none while it lasts, and normal lifts the cap" {
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const id = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, id) orelse return error.NoTab;
    try fixture.go(id, bc, "/a.html");
    try fixture.go(id, bc, "/b.html");
    try fixture.go(id, bc, "/c.html");
    try testing.expectEqual(@as(usize, 2), fixture.cached());

    // Normal is no pressure: nothing leaves.
    browser.notifyMemoryPressure(.normal);
    try fixture.settle();
    try testing.expectEqual(@as(usize, 2), fixture.cached());

    // Critical: both pages leave, at once.
    browser.notifyMemoryPressure(.critical);
    try fixture.waitForCached(0);

    // While it lasts, a page left is not kept: /c is destroyed when /d
    // commits, and a traversal back loads it again.
    try fixture.go(id, bc, "/d.html");
    try fixture.settle();
    try testing.expectEqual(@as(usize, 0), fixture.cached());
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/c.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/c.html"));
    const realm_c = activeRealm(bc) orelse return error.NoRealm;
    try expectIn(realm_c, "log.join()", "pageshow:false");
    // It says why: "masked", as Chrome reports a page its cache would not
    // keep under memory pressure.
    try expectIn(realm_c, reasons_source, "[\"masked\"]");
    // /d, left while critical, was not kept either.
    try testing.expectEqual(@as(usize, 0), fixture.cached());

    // Normal: the cap lifts, and the page left next is kept again. Forward
    // to /d leaves /c - kept - and loads /d anew (it was not kept: masked).
    browser.notifyMemoryPressure(.normal);
    try fixture.settle();
    try testing.expect(try browser.traverseHistoryByDelta(id, 1));
    try fixture.waitFor(bc, "/d.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/d.html"));
    try expectIn(activeRealm(bc).?, reasons_source, "[\"masked\"]");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/c.html");
    try testing.expectEqual(realm_c, activeRealm(bc).?);
    try expectIn(realm_c, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
}

test "warning memory pressure evicts the oldest pages down to 3, keeps at most 3 while it lasts, and the newest still restore" {
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const id = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, id) orelse return error.NoTab;
    try fixture.go(id, bc, "/a.html");
    try fixture.go(id, bc, "/b.html");
    try fixture.go(id, bc, "/c.html");
    try fixture.go(id, bc, "/d.html");
    try fixture.go(id, bc, "/e.html");
    try fixture.go(id, bc, "/f.html");
    // a, b, c, d and e are kept.
    try testing.expectEqual(@as(usize, 5), fixture.cached());

    // Warning (Chrome's moderate): a and b leave - the oldest first.
    browser.notifyMemoryPressure(.warning);
    try fixture.waitForCached(3);

    // While it lasts, at most 3: leaving /f keeps it and lets /c go.
    const realm_f = activeRealm(bc) orelse return error.NoRealm;
    try fixture.go(id, bc, "/g.html");
    try fixture.waitForCached(3);

    // The newest are still restorable: /f, then /e.
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/f.html");
    try testing.expectEqual(realm_f, activeRealm(bc).?);
    try expectIn(realm_f, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/e.html");
    try expectIn(activeRealm(bc).?, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/e.html"));

    // /b was given back: a traversal to it loads it again.
    try testing.expect(try browser.traverseHistoryByDelta(id, -3));
    try fixture.waitFor(bc, "/b.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/b.html"));
    try expectIn(activeRealm(bc).?, "log.join()", "pageshow:false");
}

test "warning memory pressure keeps a smaller configured cache as it is: min(size, 3)" {
    const fixture = try Fixture.start(2);
    defer fixture.stop();
    const browser = fixture.browser;
    const id = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, id) orelse return error.NoTab;
    try fixture.go(id, bc, "/a.html");
    try fixture.go(id, bc, "/b.html");
    try fixture.go(id, bc, "/c.html");
    try testing.expectEqual(@as(usize, 2), fixture.cached());
    browser.notifyMemoryPressure(.warning);
    try fixture.settle();
    try testing.expectEqual(@as(usize, 2), fixture.cached());
    try testing.expect(try browser.traverseHistoryByDelta(id, -2));
    try fixture.waitFor(bc, "/a.html");
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/a.html"));
}

test "the memory a Browser gives back when its last tab closes is no memory pressure: its next tab keeps pages" {
    // Browser.releaseIfNoTabLeft gives a closed tab's memory back as the
    // OS's critical pressure has it given back (GH #138) - with no level:
    // the Browser is not left under pressure for the tabs it opens after.
    const fixture = try Fixture.start(null);
    defer fixture.stop();
    const browser = fixture.browser;
    const first = try browser.createTab(.{});
    try browser.closeTab(first, .{});
    if (browser.hostTraversableId()) |host_page| try browser.closeTab(host_page, .{});
    try fixture.settle();

    const id = try browser.createTab(.{});
    const bc = tabBrowsingContext(browser, id) orelse return error.NoTab;
    try fixture.go(id, bc, "/a.html");
    try fixture.go(id, bc, "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/a.html");
    try expectIn(activeRealm(bc).?, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
}
