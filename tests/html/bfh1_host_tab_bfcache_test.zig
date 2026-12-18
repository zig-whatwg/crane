//! A tab the host made keeps its pages in the back/forward cache as a page's
//! popup does (GitHub #534, lane bfh1 batch 2): the host navigates its tab to
//! /a then /b and traverses back, and /a is shown again from the cache - its
//! own realm and Window, unfetched, pageshow persisted - exactly as a noopener
//! popup's page is (tests/html/nav4_bfcache_frames_test.zig). Its pages were
//! never kept: HTMLIFrameElement.mayKeepInBfcache refused every host page,
//! a phase-B limit whose premise ("the host's own page is never unloaded by
//! a navigation") stopped holding when the host page got a traversable of
//! its own (createTab, Context.navigate, crane_tab_navigate).
//!
//! The Browser's first page - the WPT runner's and the console's - is a host
//! page as well, navigated in place (Browser.navigateInPlace).
//!
//! Pages come from a loopback HTTP server through the Browser's proxy, so
//! their URLs are HTTP and their responses 200 - what a kept page needs.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;
const BackForwardCache = browser_mod.back_forward_cache.BackForwardCache;

/// A page that logs its page transition events and popstate, and counts
/// its loads.
fn page(comptime title: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><script>" ++
        "var log = []; var loads = (globalThis.loads || 0) + 1;" ++
        "addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));" ++
        "addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));" ++
        "addEventListener('popstate', () => log.push('popstate'));" ++
        "</script>";
}

const routes = [_]http.Route{
    .{ .path = "/a.html", .content_type = "text/html", .body = page("a") },
    .{ .path = "/b.html", .content_type = "text/html", .body = page("b") },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } } });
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
};

/// The top-level browsing context of the host page `id` names: a tab the
/// host made, or the Browser's first page.
fn hostBrowsingContext(browser: *Browser, id: u64) ?*html.BrowsingContext {
    for (browser.tabs.items) |tab| {
        const bc = tab.browsing_context orelse continue;
        if (bc.id == id) return bc;
    }
    const first = browser.current_context orelse return null;
    const bc = first.browsing_context orelse return null;
    return if (bc.id == id) bc else null;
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

/// Navigate the traversable `id` to /a then /b, then back: /a is shown
/// again from the cache - the realm it had, its load not run again, and
/// pageshow persisted - and /b is kept in its turn.
fn keepsAndRestores(fixture: *Fixture, id: u64) !void {
    const browser = fixture.browser;
    const bc = hostBrowsingContext(browser, id) orelse return error.NoSuchTraversable;
    try browser.navigateTraversable(id, "http://bfh1.test/a.html");
    try fixture.waitFor(bc, "/a.html");
    const realm_a = activeRealm(bc) orelse return error.NoRealm;
    try browser.navigateTraversable(id, "http://bfh1.test/b.html");
    try fixture.waitFor(bc, "/b.html");
    // /a is kept, not destroyed.
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try expectIn(realm_a, "log.join()", "pageshow:false,pagehide:true");

    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try fixture.waitFor(bc, "/a.html");
    // The same realm, shown again: nothing fetched or run anew.
    try testing.expectEqual(realm_a, activeRealm(bc).?);
    try expectIn(realm_a, "String(loads)", "1");
    try expectIn(realm_a, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    // /b went to the cache in its turn.
    try testing.expectEqual(@as(usize, 1), fixture.cached());
}

test "a tab the host made keeps its page in the back/forward cache and shows it again on a traversal back" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const id = try fixture.browser.createTab(.{});
    try keepsAndRestores(fixture, id);
}

test "the Browser's first page, navigated in place, keeps its page in the back/forward cache too" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.browser.navigate("about:blank", .window);
    const first = fixture.browser.current_context orelse return error.NoPage;
    const bc = first.browsing_context orelse return error.NoBrowsingContext;
    try keepsAndRestores(fixture, bc.id);
}

/// Navigate the traversable `id` to /a then /b: /a is cached. Its realm.
fn cacheA(fixture: *Fixture, id: u64) !runtime.Context {
    const browser = fixture.browser;
    const bc = hostBrowsingContext(browser, id) orelse return error.NoSuchTraversable;
    try browser.navigateTraversable(id, "http://bfh1.test/a.html");
    try fixture.waitFor(bc, "/a.html");
    const realm_a = activeRealm(bc) orelse return error.NoRealm;
    try browser.navigateTraversable(id, "http://bfh1.test/b.html");
    try fixture.waitFor(bc, "/b.html");
    return realm_a;
}

test "closing one tab, or replacing the first page, leaves another tab's cached page restorable" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const browser = fixture.browser;
    try browser.navigate("about:blank", .window);
    const kept_tab = try browser.createTab(.{});
    const closed_tab = try browser.createTab(.{});
    const realm_a = try cacheA(fixture, kept_tab);
    _ = try cacheA(fixture, closed_tab);
    try testing.expectEqual(@as(usize, 2), fixture.cached());

    // The other tab closes: its own cached page goes with it, and only that.
    try browser.closeTab(closed_tab, .{});
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // The first page is replaced by a fresh one (the WPT runner's next
    // file): it had nothing cached, and the tab's page stays.
    try browser.navigate("about:blank", .window);
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    const bc = hostBrowsingContext(browser, kept_tab) orelse return error.NoSuchTraversable;
    try testing.expect(try browser.traverseHistoryByDelta(kept_tab, -1));
    try fixture.waitFor(bc, "/a.html");
    try testing.expectEqual(realm_a, activeRealm(bc).?);
    try expectIn(realm_a, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
}

/// The document of /a, kept, is shown again at the entry /a.html, not the
/// one it was left from (/a.html?p): the realm it had; its latest entry
/// becomes the target ("update document for history step application" step
/// 7: popstate) before it is reactivated (step 10: pageshow persisted); and
/// its location and URL are the entry's - not the URL it was left at
/// ([ruling bfh1-15]: Firefox 162 keeps that one; lane bfh1's probe,
/// wpt-results/lanes/bfh1/evidence/cdp-restore-probe/result-entries-webdriver-3.txt).
fn expectAShownAgain(fixture: *Fixture, bc: *html.BrowsingContext, realm_a: runtime.Context) !void {
    try fixture.waitFor(bc, "/a.html");
    try testing.expectEqual(realm_a, activeRealm(bc).?);
    try expectIn(realm_a, "String(loads)", "1");
    try expectIn(realm_a, "log.join()", "pageshow:false,pagehide:true,popstate,pageshow:true");
    try expectIn(realm_a, "location.pathname + location.search + ' ' + new URL(document.URL).pathname + new URL(document.URL).search", "/a.html /a.html");
}

test "F1: a kept document is shown again at another entry of its document, with that entry's URL - history.go(-2) past the entry it was left from" {
    // [ruling bfh1-14]: HTML's "apply the history step" reactivates the
    // target entry's document - any entry of its document state - as Firefox
    // 162 does; Chrome 157 ("ConflictingBrowsingInstance") and Safari 27.3
    // load a new document there (lane bfh1's probes,
    // wpt-results/lanes/bfh1/evidence/cdp-restore-probe/).
    const fixture = try Fixture.start();
    defer fixture.stop();
    const browser = fixture.browser;
    const id = try browser.createTab(.{});
    const bc = hostBrowsingContext(browser, id) orelse return error.NoSuchTraversable;
    try browser.navigateTraversable(id, "http://bfh1.test/a.html");
    try fixture.waitFor(bc, "/a.html");
    const realm_a = activeRealm(bc) orelse return error.NoRealm;
    try expectIn(realm_a, "history.pushState(null, '', '/a.html?p'), location.search", "?p");
    try browser.navigateTraversable(id, "http://bfh1.test/b.html");
    try fixture.waitFor(bc, "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    try testing.expect(try browser.traverseHistoryByDelta(id, -2));
    try expectAShownAgain(fixture, bc, realm_a);
}

test "F3: a kept document is shown again at its other entry after a location.replace replaced the entry it was left from, with that entry's URL" {
    // [ruling bfh1-14]: as F1; Chrome 157 ("BrowsingInstanceNotSwapped") and
    // Safari 27.3 load a new document there, Firefox 162 restores it.
    const fixture = try Fixture.start();
    defer fixture.stop();
    const browser = fixture.browser;
    const id = try browser.createTab(.{});
    const bc = hostBrowsingContext(browser, id) orelse return error.NoSuchTraversable;
    try browser.navigateTraversable(id, "http://bfh1.test/a.html");
    try fixture.waitFor(bc, "/a.html");
    const realm_a = activeRealm(bc) orelse return error.NoRealm;
    try expectIn(realm_a, "history.pushState(null, '', '/a.html?p'), location.search", "?p");
    try expectIn(realm_a, "location.replace('/b.html'), 'replacing'", "replacing");
    try fixture.waitFor(bc, "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());

    try testing.expect(try browser.traverseHistoryByDelta(id, -1));
    try expectAShownAgain(fixture, bc, realm_a);
}

test "a Browser that keeps a page in the back/forward cache is idle: the cache's time to live holds no loop run until idle" {
    // [ruling bfh1-16]: the time to live is an unreferenced timer (idle3's
    // runtime.timer setUnreferencedTimeout) - an embedder that runs the loop
    // until idle is not held for the cache's whole time to live, while a loop
    // that waits still wakes to give the pages' memory back on time
    // (clip1_async_clipboard_test waited out its bound on each load).
    const fixture = try Fixture.start();
    defer fixture.stop();
    const id = try fixture.browser.createTab(.{});
    _ = try cacheA(fixture, id);
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // The loop goes idle - the page's own work done - with the page still
    // cached: waited for as an event (the give-up limit turns a hang into a
    // failure; the time to live is far past it).
    const loop = fixture.browser.event_loop.?;
    const deadline = @import("give_up").Deadline.start(30_000);
    while (loop.hasPendingWork()) {
        try deadline.check("the event loop to go idle with a page cached");
        _ = try fixture.browser.runEventLoopBlocking(100);
    }
    try testing.expectEqual(@as(usize, 1), fixture.cached());
}
