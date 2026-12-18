//! A keepalive request outlives the document that sent it (lane beacon1,
//! queue 235): the analytics "the user is leaving" request a page's
//! beforeunload listener starts with fetch(url, {keepalive: true}) reaches the
//! server although the navigation then aborts the page's document (HTML
//! "navigate" step 24.3, "abort a document" step 2).
//!
//! The browsers (tmp/probes/beacon1, 2026-12-05, three runs a case: Chrome
//! 157 and Firefox 161 headless, Safari 27.0.1 and its WebKit): a keepalive
//! fetch() a beforeunload listener starts is sent and answered in all three,
//! whether the browser's UI or the page's script navigates; so is a
//! sendBeacon() there, and a keepalive fetch() a pagehide or unload listener
//! starts. When the navigation leaves the page in place (a 204), the promise
//! resolves with the response in Chrome and Firefox (Safari leaves it
//! pending). A fetch() without keepalive is cancelled with the document in
//! Firefox and Safari (the integrator's ruling of 2026-11-14, which Crane
//! follows). At window.stop() the keepalive
//! request still goes on in all three, and its promise rejects with a
//! TypeError in Chrome, which Crane follows (the nav4 ruling).
//!
//! The tests make the order certain, as tests/html/flakes8_ping_outlives_
//! navigation_test.zig does: a second tab of the same Browser holds the
//! origin's six connection slots (network_context.max_connections_per_host)
//! with requests the server answers only when released, so the page's request
//! is still waiting for a slot when the navigation aborts its document.
//! Before this lane, a navigation's abort cancelled it there - the request
//! reached the server only when the network thread had sent it first (2 runs
//! in 30 of a beforeunload test of lane unload1 lost it). The destination is
//! on another host, so the navigation commits meanwhile, and the page's
//! request is waiting for its slot when its document is destroyed too.
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy. tests/html is one executable: the engine may already
//! be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const give_up = @import("give_up");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const page_url = "http://beacon1.test/page.html";
const holder_url = "http://beacon1.test/holder.html";
/// Another host: the navigation's own request takes none of the slots the
/// holder holds.
const next_url = "http://beacon1-next.test/next.html";
const nocontent_url = "http://beacon1-next.test/nocontent";

const routes = [_]http.Route{
    .{ .path = "/holder.html", .content_type = "text/html", .body = "<!doctype html><title>holder</title>" },
    .{ .path = "/next.html", .content_type = "text/html", .body = "<!doctype html><title>next</title>" },
    .{ .path = "/nocontent", .status = 204 },
    // Answered only once the test releases them: six of them hold the
    // origin's six connection slots.
    .{ .path = "/held", .content_type = "text/plain", .body = "held", .held = true },
    .{ .path = "/ka", .content_type = "text/plain", .body = "ka" },
    .{ .path = "/beacon", .content_type = "text/plain", .body = "" },
    .{ .path = "/plain", .content_type = "text/plain", .body = "plain" },
    .{ .path = "/pagehide", .content_type = "text/plain", .body = "pagehide" },
    .{ .path = "/unload", .content_type = "text/plain", .body = "unload" },
    .{ .path = "/stop", .content_type = "text/plain", .body = "stop" },
    // The response a page the navigation left in place waits for.
    .{ .path = "/stay", .content_type = "text/plain", .body = "stayed", .held = true },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    /// The page's traversable: the Browser's host page.
    page: u64,
    /// The tab whose requests hold the slots, once `holdSlots` opened it.
    holder: ?u64 = null,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.* = .{ .server = undefined, .browser = undefined, .page = 0 };
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        // No back/forward cache: this test's premise is a host page that is
        // destroyed when it is navigated away from (since GitHub #534 a host
        // page is kept as a popup's is - [ruling bfh1-16]).
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .back_forward_cache_size = 0,
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML("<!doctype html><title>page</title><p>page", .{ .base_url = page_url });
        self.page = self.browser.hostTraversableId() orelse return error.NoPage;
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn realmOf(self: *Fixture, id: u64) !runtime.Context {
        return self.browser.traversableRealm(id) orelse error.NoRealm;
    }

    /// `source` run in the page, ToString'd: owned by testing.allocator.
    fn inPage(self: *Fixture, source: []const u8) ![]u8 {
        return evaluateIn(try self.realmOf(self.page), source);
    }

    /// Run `source` in the page, which must answer "ok".
    fn runInPage(self: *Fixture, source: []const u8) !void {
        const answer = try self.inPage(source);
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("ok", answer);
    }

    /// Turn the loop until `done` says so; bounded only to stop a test whose
    /// condition never comes.
    fn turnUntil(self: *Fixture, comptime what: []const u8, done: *const fn (*Fixture) anyerror!bool) !void {
        const deadline = give_up.Deadline.default();
        while (!try done(self)) {
            if (deadline.expired()) {
                std.debug.print("beacon1: never came: {s}\n", .{what});
                return error.ConditionNeverCame;
            }
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// Turn the loop until the server has had `n` requests for `path`;
    /// bounded the same way.
    fn awaitRequests(self: *Fixture, path: []const u8, n: u32) !void {
        const deadline = give_up.Deadline.default();
        while (self.server.count(path) < n) {
            if (deadline.expired()) {
                std.debug.print("beacon1: {d} of {d} requests for {s}\n", .{ self.server.count(path), n, path });
                return error.RequestsNeverArrived;
            }
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// Open the holder tab and take the origin's six connection slots with
    /// requests the server keeps until `release`.
    fn holdSlots(self: *Fixture) !void {
        self.holder = try self.browser.createTab(.{ .url = holder_url, .background = true });
        try self.turnUntil("the holder tab loaded", holderLoaded);
        const answer = try evaluateIn(try self.realmOf(self.holder.?), "for (let k = 0; k < 6; k++) fetch('/held'); 'ok'");
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("ok", answer);
        try self.awaitRequests("/held", 6);
    }

    fn release(self: *Fixture) void {
        self.server.release("/held");
    }

    fn holderLoaded(self: *Fixture) anyerror!bool {
        const state = self.browser.traversableState(self.holder.?) orelse return false;
        if (!state.loaded) return false;
        const realm = self.browser.traversableRealm(self.holder.?) orelse return false;
        const url = realm.documentUrl() orelse return false;
        return std.mem.endsWith(u8, url, "/holder.html");
    }

    fn pageShowsNext(self: *Fixture) anyerror!bool {
        const realm = self.browser.traversableRealm(self.page) orelse return false;
        const url = realm.documentUrl() orelse return false;
        return std.mem.endsWith(u8, url, "/next.html");
    }

    /// The 204 navigation has ended and left the page in place.
    fn navigationEnded(self: *Fixture) anyerror!bool {
        if (self.server.count("/nocontent") == 0) return false;
        const state = self.browser.traversableState(self.page) orelse return false;
        return !state.navigating;
    }

    /// Every fetch of the agent is over: the holder's, the navigation's and
    /// any the page left.
    fn networkIdle(self: *Fixture) anyerror!bool {
        return self.server.answered("/held") == 6 and self.browser.agent_host.fetches.inFlight() == 0;
    }

    /// The page's `result` is no longer "pending".
    fn settled(self: *Fixture) anyerror!bool {
        const answer = try self.inPage("String(window.result)");
        defer testing.allocator.free(answer);
        return !std.mem.eql(u8, answer, "pending");
    }

    fn expectPageResult(self: *Fixture, expected: []const u8) !void {
        const answer = try self.inPage("String(window.result)");
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings(expected, answer);
    }
};

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

const How = enum { browser_ui, script };

/// The page navigates to `url`: through the browser's UI (its address bar:
/// user involvement "browser UI", the navigation's abort a queued task, 24.3)
/// or by its own script (location.href: the abort runs in the task that
/// fired beforeunload).
fn navigatePage(fixture: *Fixture, how: How, comptime url: []const u8) !void {
    switch (how) {
        .browser_ui => try fixture.browser.navigateTraversable(fixture.page, url),
        .script => try fixture.runInPage("location.href = '" ++ url ++ "'; 'ok'"),
    }
}

/// A beforeunload listener's keepalive fetch() is waiting for a connection
/// when the navigation aborts the page's document; once the slots come back
/// it must still be sent.
fn beforeunloadKeepaliveArrives(how: How) !void {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.runInPage("addEventListener('beforeunload', () => {" ++
        " fetch('/ka', {keepalive: true, method: 'POST', body: 'leaving'}).catch(() => {}); }); 'ok'");
    try fixture.holdSlots();
    try navigatePage(fixture, how, next_url);
    // The navigation committed: the page's document is aborted and gone,
    // and its request still waits for a slot.
    try fixture.turnUntil("the page shows next.html", Fixture.pageShowsNext);
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/ka"));
    fixture.release();
    try fixture.awaitRequests("/ka", 1);
}

test "a keepalive fetch() a beforeunload listener starts reaches the server after the browser's own navigation aborts its document" {
    try beforeunloadKeepaliveArrives(.browser_ui);
}

test "a keepalive fetch() a beforeunload listener starts reaches the server after the page's own navigation aborts its document" {
    try beforeunloadKeepaliveArrives(.script);
}

/// The navigation aborts the page's document, then answers 204, which makes
/// no document: the page stays, and its keepalive fetch() settles with the
/// response (Chrome and Firefox), never with the TypeError of a cancelled
/// fetch.
fn beforeunloadKeepaliveSettlesWhenThePageStays(how: How) !void {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.runInPage("window.result = 'not sent'; addEventListener('beforeunload', () => {" ++
        " window.result = 'pending';" ++
        " fetch('/stay', {keepalive: true}).then(r => r.text()).then(" ++
        "   t => { window.result = 'resolved:' + t; }," ++
        "   e => { window.result = 'rejected:' + e.name; }); }, {once: true}); 'ok'");
    try navigatePage(fixture, how, nocontent_url);
    try fixture.turnUntil("the 204 navigation ended", Fixture.navigationEnded);
    // Still the page: a 204 makes no document.
    const title = try fixture.inPage("document.title");
    defer testing.allocator.free(title);
    try testing.expectEqualStrings("page", title);
    fixture.server.release("/stay");
    try fixture.turnUntil("the page's fetch settled", Fixture.settled);
    try fixture.expectPageResult("resolved:stayed");
}

test "a keepalive fetch() a beforeunload listener starts resolves with its response when the browser's navigation leaves the page in place" {
    try beforeunloadKeepaliveSettlesWhenThePageStays(.browser_ui);
}

test "a keepalive fetch() a beforeunload listener starts resolves with its response when the page's navigation leaves it in place" {
    try beforeunloadKeepaliveSettlesWhenThePageStays(.script);
}

test "sendBeacon() in a beforeunload listener reaches the server after the navigation aborts its document" {
    inline for (.{ How.browser_ui, How.script }) |how| {
        const fixture = try Fixture.start();
        defer fixture.stop();
        try fixture.runInPage("addEventListener('beforeunload', () => {" ++
            " navigator.sendBeacon('/beacon', 'leaving'); }); 'ok'");
        try fixture.holdSlots();
        try navigatePage(fixture, how, next_url);
        try fixture.turnUntil("the page shows next.html", Fixture.pageShowsNext);
        fixture.release();
        try fixture.awaitRequests("/beacon", 1);
    }
}

test "a keepalive fetch() a pagehide or an unload listener starts reaches the server after its document is destroyed" {
    inline for (.{ How.browser_ui, How.script }) |how| {
        const fixture = try Fixture.start();
        defer fixture.stop();
        try fixture.runInPage("addEventListener('pagehide', () => {" ++
            " fetch('/pagehide', {keepalive: true, method: 'POST', body: 'x'}).catch(() => {}); });" ++
            " addEventListener('unload', () => {" ++
            " fetch('/unload', {keepalive: true, method: 'POST', body: 'x'}).catch(() => {}); }); 'ok'");
        try fixture.holdSlots();
        try navigatePage(fixture, how, next_url);
        try fixture.turnUntil("the page shows next.html", Fixture.pageShowsNext);
        fixture.release();
        try fixture.awaitRequests("/pagehide", 1);
        try fixture.awaitRequests("/unload", 1);
    }
}

test "a fetch() without keepalive that a beforeunload listener starts is cancelled with the document the navigation aborts" {
    inline for (.{ How.browser_ui, How.script }) |how| {
        const fixture = try Fixture.start();
        defer fixture.stop();
        try fixture.runInPage("addEventListener('beforeunload', () => {" ++
            " fetch('/plain', {method: 'POST', body: 'x'}).catch(() => {}); }); 'ok'");
        try fixture.holdSlots();
        try navigatePage(fixture, how, next_url);
        try fixture.turnUntil("the page shows next.html", Fixture.pageShowsNext);
        fixture.release();
        // Every fetch of the agent is over: a request still waiting would
        // have had a slot as the holder's came back.
        try fixture.turnUntil("the network went idle", Fixture.networkIdle);
        try testing.expectEqual(@as(u32, 0), fixture.server.count("/plain"));
    }
}

test "window.stop() rejects a keepalive fetch() with a TypeError, and its request still reaches the server" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.holdSlots();
    try fixture.runInPage("window.result = 'pending';" ++
        " fetch('/stop', {keepalive: true, method: 'POST', body: 'x'}).then(" ++
        "   () => { window.result = 'resolved'; }, e => { window.result = 'rejected:' + e.name; });" ++
        " window.stop(); 'ok'");
    try fixture.turnUntil("the page's fetch settled", Fixture.settled);
    try fixture.expectPageResult("rejected:TypeError");
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/stop"));
    fixture.release();
    try fixture.awaitRequests("/stop", 1);
}
