//! A page the back/forward cache kept and then evicted says why it was not
//! restored (GitHub #592, lane nrr1, [ruling nrr1-1]). Every eviction
//! records its reason when it is decided, into the evicted document's own
//! document state, so the document a later traversal loads for that entry
//! reports it through performance.getEntriesByType('navigation')[0]
//! .notRestoredReasons:
//!
//! - over the cache's size, past its time to live, memory pressure at
//!   warning or critical: "masked" (HTML "destroy a document and its
//!   descendants" step 1.1 - no user-agent specific reason applies - and
//!   Chrome's kCacheLimit, kTimeout and kCacheLimitPrunedOn*MemoryPressure);
//! - a BroadcastChannel message: "broadcastchannel-message", on the node of
//!   the document whose channel it reached - the page's, or a same-origin
//!   frame's - and "masked" on the root for a cross-origin frame's, whose
//!   node stays masked (Chrome 159, measured: wpt-results/lanes/nrr1/
//!   measurements/probe-results.jsonl);
//! - Web Lock contention: "weblocks-contention".
//!
//! A page restored from the cache reports what its own navigation reported:
//! nothing for an ordinary one.
//!
//! Pages come from a loopback HTTP server through the Browser's proxy, so
//! their URLs are HTTP and their responses 200 - what a kept page needs. The
//! pages are a host-made tab's (Browser.createTab), kept since GitHub #534.
//! tests/html is one executable: the engine may already be started.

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
fn page(comptime title: []const u8, comptime extra: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><script>" ++
        "var log = [];" ++
        "addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));" ++
        "addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));" ++
        extra ++ "</script>";
}

/// A document that listens on the BroadcastChannel 'nrr1'.
const listen = "var heard = 0; new BroadcastChannel('nrr1').onmessage = () => { heard++; };";

const routes = [_]http.Route{
    .{ .path = "/a.html", .content_type = "text/html", .body = page("a", "") },
    .{ .path = "/b.html", .content_type = "text/html", .body = page("b", "") },
    .{ .path = "/c.html", .content_type = "text/html", .body = page("c", "") },
    .{ .path = "/d.html", .content_type = "text/html", .body = page("d", "") },
    .{ .path = "/e.html", .content_type = "text/html", .body = page("e", "") },
    // A page whose own document listens on the channel.
    .{ .path = "/channel.html", .content_type = "text/html", .body = page("channel", listen) },
    // A page whose same-origin frame listens on the channel, and one whose
    // cross-origin frame does.
    .{ .path = "/frame-same.html", .content_type = "text/html", .body = page("frame-same", "") ++ "<iframe id=f src=/channel-frame.html></iframe>" },
    .{ .path = "/frame-cross.html", .content_type = "text/html", .body = page("frame-cross", "") ++ "<iframe id=f src=http://other.nrr1.test/channel-frame.html></iframe>" },
    .{ .path = "/channel-frame.html", .content_type = "text/html", .body = "<!doctype html><title>frame</title><script>" ++ listen ++ "</script>" },
    // A page that, on post(), adds a cross-origin frame that posts to the
    // channel as it loads: the poster has the kept frame's origin and the
    // same top-level site, so its storage key is the kept frame's whether
    // channels are keyed by origin alone or partitioned by top-level site.
    .{ .path = "/post-cross.html", .content_type = "text/html", .body = page("post-cross", "function post() { const f = document.createElement('iframe'); f.src = 'http://other.nrr1.test/post.html'; document.body.appendChild(f); }") },
    .{ .path = "/post.html", .content_type = "text/html", .body = "<!doctype html><script>new BroadcastChannel('nrr1').postMessage('hi');</script>" },
    // A page that holds a Web Lock until it is destroyed (on localhost: a
    // secure context).
    .{ .path = "/lock.html", .content_type = "text/html", .body = page("lock", "var held = false; navigator.locks.request('nrr1-lock', () => { held = true; return new Promise(() => {}); });") },
};

const origin = "http://nrr1.test";

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start(config: browser_mod.BrowserConfig) !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        var with_proxy = config;
        with_proxy.snapshot_path = "";
        with_proxy.proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } };
        self.browser = try Browser.init(testing.allocator, with_proxy);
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

    /// A new tab: its id and its top-level browsing context.
    fn tab(self: *Fixture) !Tab {
        const id = try self.browser.createTab(.{});
        return .{ .id = id, .bc = tabBrowsingContext(self.browser, id) orelse return error.NoTab };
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

    /// Spin the loop until the cache keeps no page: its time to live is an
    /// unreferenced timer ([rulings bfh1-16, bfh1-17]), which a loop run
    /// until idle does not wait for and a host spinning for a goal does.
    fn awaitEmptyCache(self: *Fixture) !void {
        const Goal = struct {
            fn met(context: *anyopaque) bool {
                const fixture: *Fixture = @ptrCast(@alignCast(context));
                return fixture.cached() == 0;
            }
        };
        const outcome = try self.browser.spinEventLoopUntil(.{ .context = self, .met = Goal.met }, @import("give_up").default_ms);
        try testing.expectEqual(.met, outcome);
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

    /// Navigate `t` to `url` - browser UI's navigation - and wait for `path`.
    fn go(self: *Fixture, t: Tab, comptime url: []const u8, comptime path: []const u8) !void {
        try self.browser.navigateTraversable(t.id, url);
        try self.waitFor(t.bc, path);
    }

    /// Traverse `t` by `delta` and wait for it to show `path`.
    fn traverse(self: *Fixture, t: Tab, delta: i32, comptime path: []const u8) !void {
        try testing.expect(try self.browser.traverseHistoryByDelta(t.id, delta));
        try self.waitFor(t.bc, path);
    }

    /// Turn the loop until `realm` answers `condition` with true.
    fn until(self: *Fixture, realm: runtime.Context, condition: []const u8) !void {
        var turns: usize = 0;
        while (turns < 300) : (turns += 1) {
            if (try isTrue(realm, condition)) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        return error.TimedOut;
    }
};

const Tab = struct { id: u64, bc: *html.BrowsingContext };

/// The top-level browsing context of the tab `id`.
fn tabBrowsingContext(browser: *Browser, id: u64) ?*html.BrowsingContext {
    for (browser.tabs.items) |t| {
        const bc = t.browsing_context orelse continue;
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

/// The not restored reasons the document `bc` shows reports, as JSON: each
/// node's reasons and children (null for a masked node's), the root first;
/// "null" when it has none (an ordinary navigation, or a restore).
const tree_source = "(() => { const f = (n) => n ? { reasons: n.reasons ? n.reasons.map((r) => r.reason) : null, children: n.children ? n.children.map(f) : null } : null;" ++
    " return JSON.stringify(f(performance.getEntriesByType('navigation')[0].notRestoredReasons)); })()";

/// Expect the page `t` shows - loaded again, not restored - to report
/// `tree`.
fn expectReloadedWith(t: Tab, tree: []const u8) !void {
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false");
    try expectIn(realm, tree_source, tree);
}

const masked_root = "{\"reasons\":[\"masked\"],\"children\":[]}";

test "a page evicted because the cache is over its size says masked" {
    const fixture = try Fixture.start(.{ .back_forward_cache_size = 1 });
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/a.html", "/a.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try fixture.go(t, origin ++ "/c.html", "/c.html");
    // Keeping /b put the cache over its size: /a left it.
    try fixture.waitForCached(1);
    try fixture.traverse(t, -2, "/a.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/a.html"));
    try expectReloadedWith(t, masked_root);
}

test "a page evicted by its time to live says masked" {
    // On the virtual clock: the time to live is a timer on the Browser's
    // clock, which a loop spinning for a goal moves to.
    const fixture = try Fixture.start(.{ .back_forward_cache_ttl_seconds = 1, .platform = .{ .virtual_clock = true } });
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/a.html", "/a.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.awaitEmptyCache();
    try fixture.traverse(t, -1, "/a.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/a.html"));
    try expectReloadedWith(t, masked_root);
}

test "pages evicted by critical memory pressure say masked" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/a.html", "/a.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try fixture.go(t, origin ++ "/c.html", "/c.html");
    try testing.expectEqual(@as(usize, 2), fixture.cached());
    fixture.browser.notifyMemoryPressure(.critical);
    try fixture.waitForCached(0);
    fixture.browser.notifyMemoryPressure(.normal);
    try fixture.traverse(t, -1, "/b.html");
    try expectReloadedWith(t, masked_root);
    try fixture.traverse(t, -1, "/a.html");
    try expectReloadedWith(t, masked_root);
}

test "a page evicted by warning memory pressure says masked, and a page still kept is restored with none" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/a.html", "/a.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try fixture.go(t, origin ++ "/c.html", "/c.html");
    try fixture.go(t, origin ++ "/d.html", "/d.html");
    try fixture.go(t, origin ++ "/e.html", "/e.html");
    try testing.expectEqual(@as(usize, 4), fixture.cached());
    // Warning keeps 3: /a, the oldest, leaves.
    fixture.browser.notifyMemoryPressure(.warning);
    try fixture.waitForCached(3);
    // /d is still kept: restored, it reports what its own navigation did.
    try fixture.traverse(t, -1, "/d.html");
    const realm_d = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm_d, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try expectIn(realm_d, tree_source, "null");
    try fixture.traverse(t, -3, "/a.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/a.html"));
    try expectReloadedWith(t, masked_root);
}

test "a page a BroadcastChannel message evicted says broadcastchannel-message" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/channel.html", "/channel.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    const posted = try evaluateIn(activeRealm(t.bc).?, "new BroadcastChannel('nrr1').postMessage('hi'); 'posted'");
    testing.allocator.free(posted);
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/channel.html");
    try testing.expectEqual(@as(u32, 2), fixture.server.count("/channel.html"));
    try expectReloadedWith(t, "{\"reasons\":[\"broadcastchannel-message\"],\"children\":[]}");
}

test "a message to a kept page's same-origin frame puts broadcastchannel-message on the frame's node" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/frame-same.html", "/frame-same.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    const posted = try evaluateIn(activeRealm(t.bc).?, "new BroadcastChannel('nrr1').postMessage('hi'); 'posted'");
    testing.allocator.free(posted);
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/frame-same.html");
    try expectReloadedWith(t, "{\"reasons\":[],\"children\":[{\"reasons\":[\"broadcastchannel-message\"],\"children\":[]}]}");
}

test "a message to a kept page's cross-origin frame says masked on the root, the frame's node masked" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/frame-cross.html", "/frame-cross.html");
    try fixture.go(t, origin ++ "/post-cross.html", "/post-cross.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try expectIn(activeRealm(t.bc).?, "post(); 'posting'", "posting");
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/frame-cross.html");
    // The cross-origin frame's own reason is not exposed.
    try expectReloadedWith(t, "{\"reasons\":[\"masked\"],\"children\":[{\"reasons\":null,\"children\":null}]}");
}

test "a page evicted because another page contends for its Web Lock says weblocks-contention" {
    const fixture = try Fixture.start(.{});
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, "http://localhost/lock.html", "/lock.html");
    try fixture.until(activeRealm(t.bc).?, "held");
    try fixture.go(t, "http://localhost/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    const realm_b = activeRealm(t.bc).?;
    try expectIn(realm_b, "var got = 'waiting'; navigator.locks.request('nrr1-lock', () => { got = 'granted'; }); 'asked'", "asked");
    try fixture.until(realm_b, "got === 'granted'");
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/lock.html");
    try expectReloadedWith(t, "{\"reasons\":[\"weblocks-contention\"],\"children\":[]}");
}

test "a page restored from the cache reports none" {
    const fixture = try Fixture.start(.{ .back_forward_cache_size = 1 });
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/a.html", "/a.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    // Restored: the same document, its navigation entry its ordinary
    // navigation's - no reasons.
    try fixture.traverse(t, -1, "/a.html");
    const realm_a = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm_a, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try expectIn(realm_a, tree_source, "null");
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/a.html"));
}
