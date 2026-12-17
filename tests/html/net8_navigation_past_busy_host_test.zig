//! A top-level navigation commits although its host's six HTTP/1.1
//! connections hold hanging image loads (GH #523, [ruling net8-1]).
//!
//! A Browser opens six connections to a destination at once
//! (network_context.max_connections_per_host), Browser-wide: one tab's
//! hanging images hold them for every tab. Before this lane a navigation to
//! that host waited for one of them to end - forever, for a load that
//! hangs - as Chrome's does (its socket pool's six per group; a navigation
//! never carries LOAD_IGNORE_LIMITS). Firefox lets a top-level document
//! load open up to three more (urgent start), and Crane now does too: the
//! navigation's request takes a spare connection and the page commits while
//! the six still hang. A child navigable's navigation keeps the six, as in
//! Firefox: an iframe's request waits for a slot until an image ends.
//!
//! The hanging loads belong to another tab: a navigation aborts its own
//! page's fetches when it begins (HTML "navigate", abort a document and its
//! descendants), so a page's own images free their slots before its
//! navigation asks; another tab's - or the old page's script starting more
//! after the abort - do not.
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy, so their URLs are HTTP; the images are held at the
//! server until the test releases them. Every wait is for an event the test
//! reads - the server's counts, the page's document, the agent's count of
//! transfers waiting for a slot - bounded by give_up only to stop a test
//! whose event never comes.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const give_up = @import("give_up");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const page_url = "http://net8.test/page.html";
const holder_url = "http://net8.test/holder.html";
const next_url = "http://net8.test/next.html";

const image_paths = [_][]const u8{ "/hang1", "/hang2", "/hang3", "/hang4", "/hang5", "/hang6" };

const routes = [_]http.Route{
    // Its icon is a data: URL, which takes no connection: the default
    // /favicon.ico, fetched at the first idle point after load
    // (icon_loading.zig), would race the images for the six.
    .{ .path = "/holder.html", .content_type = "text/html", .body = "<!doctype html><title>holder</title><link rel=icon href=\"data:,\"><body>" },
    .{ .path = "/next.html", .content_type = "text/html", .body = "<!doctype html><title>next</title>" },
    .{ .path = "/frame.html", .content_type = "text/html", .body = "<!doctype html><title>frame</title>" },
    // Six images, each answered only once the test releases it: they hold
    // the host's six connections.
    .{ .path = image_paths[0], .content_type = "image/gif", .held = true },
    .{ .path = image_paths[1], .content_type = "image/gif", .held = true },
    .{ .path = image_paths[2], .content_type = "image/gif", .held = true },
    .{ .path = image_paths[3], .content_type = "image/gif", .held = true },
    .{ .path = image_paths[4], .content_type = "image/gif", .held = true },
    .{ .path = image_paths[5], .content_type = "image/gif", .held = true },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    /// The Browser's host page, which navigates.
    page: u64,
    /// The tab whose images hang, once `holdTheHostsConnections` opened it.
    holder: u64 = 0,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.* = .{ .server = undefined, .browser = undefined, .page = 0 };
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        // A data: icon, as the holder's: the page's default /favicon.ico
        // would otherwise wait for one of the six, and be counted among the
        // waiters a test reads.
        try context.loadHTML("<!doctype html><title>page</title><link rel=icon href=\"data:,\"><body>", .{ .base_url = page_url });
        self.page = self.browser.hostTraversableId() orelse return error.NoPage;
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn release(self: *Fixture) void {
        for (image_paths) |path| self.server.release(path);
    }

    fn realmOf(self: *Fixture, id: u64) !runtime.Context {
        return self.browser.traversableRealm(id) orelse error.NoRealm;
    }

    /// Run `source` in traversable `id`'s document, which must answer "ok".
    fn runIn(self: *Fixture, id: u64, source: []const u8) !void {
        const answer = try evaluateIn(try self.realmOf(id), source);
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("ok", answer);
    }

    /// Turn the loop until `done` says so.
    fn turnUntil(self: *Fixture, what: []const u8, done: *const fn (*Fixture) anyerror!bool) !void {
        const deadline = give_up.Deadline.default();
        while (!try done(self)) {
            try deadline.check(what);
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// Another tab of the Browser, on the same host, whose six images hang
    /// at the server: the host's six connections are all busy.
    fn holdTheHostsConnections(self: *Fixture) !void {
        self.holder = try self.browser.createTab(.{ .url = holder_url, .background = true });
        try self.turnUntil("the holder tab loaded", holderLoaded);
        try self.runIn(self.holder, "for (let k = 1; k <= 6; k++) { const i = new Image(); i.src = '/hang' + k; document.body.append(i); } 'ok'");
        try self.turnUntil("the six images at the server", imagesHang);
        // All six in flight, nothing waiting for one.
        try testing.expectEqual(@as(usize, 0), self.browser.agent_host.fetches.scheduler.waitingForSlot());
    }

    fn holderLoaded(self: *Fixture) anyerror!bool {
        const state = self.browser.traversableState(self.holder) orelse return false;
        if (!state.loaded) return false;
        const realm = self.browser.traversableRealm(self.holder) orelse return false;
        const url = realm.documentUrl() orelse return false;
        return std.mem.endsWith(u8, url, "/holder.html");
    }

    fn imagesHang(self: *Fixture) anyerror!bool {
        for (image_paths) |path| {
            if (self.server.count(path) != 1) return false;
        }
        return true;
    }

    fn pageShowsNext(self: *Fixture) anyerror!bool {
        const realm = self.browser.traversableRealm(self.page) orelse return false;
        const url = realm.documentUrl() orelse return false;
        return std.mem.endsWith(u8, url, "/next.html");
    }

    fn frameWaitsForASlot(self: *Fixture) anyerror!bool {
        return self.browser.agent_host.fetches.scheduler.waitingForSlot() == 1;
    }

    fn frameLoaded(self: *Fixture) anyerror!bool {
        const answer = try evaluateIn(try self.realmOf(self.page), "String(document.querySelector('iframe').contentDocument?.title)");
        defer testing.allocator.free(answer);
        return std.mem.eql(u8, answer, "frame");
    }
};

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

test "a navigation to a host whose six connections hold another tab's hanging images commits while they hang: through the browser's UI and by the page's script" {
    inline for (.{ "browser UI", "script" }) |how| {
        const fixture = try Fixture.start();
        defer fixture.stop();
        try fixture.holdTheHostsConnections();
        if (comptime std.mem.eql(u8, how, "browser UI")) {
            try fixture.browser.navigateTraversable(fixture.page, next_url);
        } else {
            try fixture.runIn(fixture.page, "location.href = '" ++ next_url ++ "'; 'ok'");
        }
        try fixture.turnUntil("the page shows next.html (navigated by " ++ how ++ ")", Fixture.pageShowsNext);
        // The six still hang: the navigation went past them.
        for (image_paths) |path| try testing.expectEqual(@as(u32, 0), fixture.server.answered(path));
    }
}

test "an iframe's navigation to that host waits for one of its six connections, and goes once an image ends" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.holdTheHostsConnections();
    try fixture.runIn(fixture.page, "const f = document.createElement('iframe'); f.src = '/frame.html'; document.body.append(f); 'ok'");
    // Its request waits for a slot: none of the spares is a child
    // navigable's, and the server never sees it.
    try fixture.turnUntil("the iframe's request waiting for a connection", Fixture.frameWaitsForASlot);
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/frame.html"));
    fixture.release();
    try fixture.turnUntil("the iframe loaded", Fixture.frameLoaded);
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/frame.html"));
}
