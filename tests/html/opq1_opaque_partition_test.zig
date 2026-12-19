//! An opaque top-level origin keys its own network state (GitHub #627,
//! [ruling opq1-1]). Fetch 2.7 "determine the network partition key": the
//! top-level origin "obtained as a site" - and HTML "obtain a site" returns
//! an opaque origin itself - so a page whose top-level origin is opaque has a
//! key of its own, unique to that origin. Its connections (2.6 "obtain a
//! connection", net11's keyed pools) and its HTTP cache partition (2.8, "the
//! unique HTTP cache associated with key") are its own: never another opaque
//! page's, never a request's with no client (whose key is null), never its
//! site's.
//!
//! Before, Crane gave such a page no key at all: its requests went out in
//! the null pool beside every other opaque page's and every client-less
//! request's, and bypassed the HTTP cache.
//!
//! Measured 2026-12-19 (wpt-results/lanes/opq1/probes: a CSP-sandboxed
//! top-level page fetching a fresh CORS resource twice, a second one and a
//! plain page of the same site after it): Firefox 161 keys each opaque page
//! apart, connections and cache (its second fetch a hit, the other pages'
//! misses); Chrome 159 keeps their connections apart and caches nothing for
//! them; Safari 27.3 puts every opaque page in one shared partition and one
//! set of connections. Crane follows the spec and Firefox ([ruling opq1-a]).
//!
//! The pages are popups the host page opens, each showing a response with
//! `Content-Security-Policy: sandbox allow-scripts` - so each is a top-level
//! traversable whose document's origin is a new opaque origin
//! (opq1_conn_server.zig). The server numbers its connections; the signals
//! are its answers, never a clock.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const fetch = @import("fetch");
const browser_mod = @import("browser");
const conn = @import("opq1_conn_server.zig");

const Browser = browser_mod.Browser;
const BrowsingContext = html.BrowsingContext;
const host_url = conn.host ++ "/host.html";

const Harness = struct {
    server: *conn.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Harness {
        const self = try testing.allocator.create(Harness);
        errdefer testing.allocator.destroy(self);
        self.server = try conn.Server.start(testing.allocator);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(host_url, .window, .{ .skip_load = true });
        const page = self.browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body>", .{ .base_url = host_url });
        return self;
    }

    /// The Browser first - its connections close - then the server.
    fn stop(self: *Harness) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn turn(self: *Harness) !void {
        _ = try self.browser.runEventLoopBlocking(10);
    }

    fn hostTab(self: *Harness) !*BrowsingContext {
        const realm = self.browser.getRealm() orelse return error.NoPage;
        const record = realm.getRealm() orelse return error.NoPage;
        const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return error.NoPage));
        return dom.browser_state.browsingContextOf(window) orelse error.NoPage;
    }

    /// The host page opens `/opaque.html<query>` in a popup; the popup's tab
    /// once its document has loaded. Its origin is opaque (its response's CSP
    /// sandbox), and it is a top-level traversable: its top-level origin is
    /// that opaque origin.
    fn openOpaque(self: *Harness, comptime query: []const u8) !*BrowsingContext {
        var before: [16]u64 = undefined;
        const count_before = self.browser.traversableIds(&before);
        try self.run(try self.hostTab(), "window.open('/opaque.html" ++ query ++ "'); true");
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            var now: [16]u64 = undefined;
            const count = self.browser.traversableIds(&now);
            for (now[0..@min(count, now.len)]) |id| {
                if (std.mem.indexOfScalar(u64, before[0..@min(count_before, before.len)], id) != null) continue;
                const navigables = dom.browser_state.existingNavigablesIn(self.browser.scope) orelse continue;
                const bc = navigables.byId(id) orelse continue;
                if (bc.parent != null or bc.is_closed) continue;
                const realm = activeRealm(bc) orelse continue;
                if (try isTrue(realm, "document.readyState === 'complete' && location.search === '" ++ query ++ "' && self.origin === 'null'")) return bc;
            }
            try self.turn();
        }
        return error.TimedOut;
    }

    fn run(self: *Harness, bc: *BrowsingContext, source: []const u8) !void {
        _ = self;
        const answer = try evaluateIn(activeRealm(bc) orelse return error.NoRealm, source);
        testing.allocator.free(answer);
    }

    /// `expression`'s settled value in tab `bc`, a promise's awaited: OWNED.
    fn ask(self: *Harness, bc: *BrowsingContext, comptime expression: []const u8) ![]u8 {
        try self.run(bc, "globalThis.answer = 'pending'; Promise.resolve().then(() => " ++ expression ++ ").then(v => { answer = String(v); }, e => { answer = 'threw:' + e; }); true");
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            const answer = try evaluateIn(activeRealm(bc) orelse return error.NoRealm, "answer");
            if (!std.mem.eql(u8, answer, "pending")) return answer;
            testing.allocator.free(answer);
            try self.turn();
        }
        return error.TimedOut;
    }
};

fn activeRealm(bc: *BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn logReporter(_: ?*anyopaque, info: *const engine.ErrorInfo) void {
    std.debug.print("uncaught: {s}\n", .{info.message});
}

fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

fn isTrue(realm: runtime.Context, source: []const u8) !bool {
    const answer = try evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    return std.mem.eql(u8, answer, "true");
}

/// The number of the connection a fetch of `/conn` went out on.
const conn_fetch = "fetch('/conn').then(r => r.text())";
/// A fresh response's serial: the same one twice means an HTTP cache
/// answered the second fetch.
const cached_fetch = "fetch('/cached').then(r => r.text())";

test "two opaque top-level pages never share a connection, and each reuses its own" {
    const h = try Harness.start();
    defer h.stop();
    const a = try h.openOpaque("?a");
    const b = try h.openOpaque("?b");

    const a1 = try h.ask(a, conn_fetch);
    defer testing.allocator.free(a1);
    const a2 = try h.ask(a, conn_fetch);
    defer testing.allocator.free(a2);
    // Its own connection, kept and reused within its key (2.6 "obtain a
    // connection" step 1.3) - so a fresh one below is the key's doing.
    try testing.expectEqualStrings(a1, a2);

    // Page b's key is its own opaque origin: a's idle connection is not
    // its to take.
    const b1 = try h.ask(b, conn_fetch);
    defer testing.allocator.free(b1);
    if (std.mem.eql(u8, a1, b1)) std.debug.print("page b reused page a's connection {s}\n", .{a1});
    try testing.expect(!std.mem.eql(u8, a1, b1));
    const b2 = try h.ask(b, conn_fetch);
    defer testing.allocator.free(b2);
    try testing.expectEqualStrings(b1, b2);

    // Nor is either the site's: the host page, a tuple origin of the same
    // site, fetching without credentials as the opaque pages do.
    const site = try h.ask(try h.hostTab(), "fetch('/conn', {credentials: 'omit'}).then(r => r.text())");
    defer testing.allocator.free(site);
    try testing.expect(!std.mem.eql(u8, site, a1) and !std.mem.eql(u8, site, b1));
}

/// What a client-less request's completion saw: the connection number the
/// server answered.
const Outcome = struct {
    calls: usize = 0,
    failed: bool = false,
    body: [16]u8 = undefined,
    body_len: usize = 0,

    fn record(context: ?*anyopaque, result: fetch.network.NetworkError!fetch.network.NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch {
            self.failed = true;
            return;
        };
        defer response.deinit();
        const body = response.body orelse "";
        self.body_len = @min(body.len, self.body.len);
        @memcpy(self.body[0..self.body_len], body[0..self.body_len]);
    }
};

test "an opaque top-level page's connections are never a request's with no client" {
    const h = try Harness.start();
    defer h.stop();
    const a = try h.openOpaque("?a");
    const b = try h.openOpaque("?b");
    const a1 = try h.ask(a, conn_fetch);
    defer testing.allocator.free(a1);
    const b1 = try h.ask(b, conn_fetch);
    defer testing.allocator.free(b1);

    // A request with no client - no network partition key (Fetch 2.7 step 3
    // gives it null) and no credentials - through the Browser's own network,
    // to the same URL, with the pages' connections idle.
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const context = try h.browser.scope.of(fetch.network.NetworkContext);
    var scheduler = fetch.network.NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    const url = conn.host ++ "/conn";
    const request: fetch.network.NetworkRequest = .{
        .url = url,
        .method = "GET",
        .headers = &.{},
        .body = null,
        .network = context,
        .proxy = context.proxyFor(url),
    };
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &outcome);
    var turns: usize = 0;
    while (outcome.calls == 0) : (turns += 1) {
        if (turns >= 5_000) return error.TimedOut;
        _ = scheduler.pump();
        try h.turn();
    }
    try testing.expect(!outcome.failed);
    const clientless = outcome.body[0..outcome.body_len];
    if (std.mem.eql(u8, clientless, a1) or std.mem.eql(u8, clientless, b1)) std.debug.print("the request with no client reused connection {s} (a {s}, b {s})\n", .{ clientless, a1, b1 });
    try testing.expect(!std.mem.eql(u8, clientless, a1));
    try testing.expect(!std.mem.eql(u8, clientless, b1));
}

test "an opaque top-level page's HTTP cache partition is its own: its second fetch is a hit, no other page's" {
    const h = try Harness.start();
    defer h.stop();
    const a = try h.openOpaque("?a");
    const b = try h.openOpaque("?b");

    // Fetch 2.8: the page's key names an HTTP cache of its own, which
    // answers its second fetch of a fresh response.
    const first = try h.ask(a, cached_fetch);
    defer testing.allocator.free(first);
    const again = try h.ask(a, cached_fetch);
    defer testing.allocator.free(again);
    try testing.expectEqualStrings("1", first);
    if (!std.mem.eql(u8, again, first)) std.debug.print("page a's second fetch went to the network (serial {s})\n", .{again});
    try testing.expectEqualStrings(first, again);

    // Another opaque page's partition is not that one: its fetch goes to the
    // network (Safari's one shared opaque partition would answer it).
    const other = try h.ask(b, cached_fetch);
    defer testing.allocator.free(other);
    try testing.expectEqualStrings("2", other);

    // Nor the site's: the host page's uncredentialed fetch misses both.
    const site = try h.ask(try h.hostTab(), "fetch('/cached', {credentials: 'omit'}).then(r => r.text())");
    defer testing.allocator.free(site);
    try testing.expectEqualStrings("3", site);
}
