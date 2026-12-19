//! One bound over everything that reaches a worker its page's back/forward
//! cache keeps suspended (GitHub #633, lane bfw2, [rulings bfw2-3, -4]):
//! a byte budget per suspended worker (runtime.task_sink
//! `hold_budget_bytes`, 1 MiB), each held item charged `hold_item_bytes`
//! (256) plus its payload - a BroadcastChannel message, a message on a
//! MessagePort, a service worker's delivery, any task another thread posts.
//! Past it the page is evicted, saying "masked": a dedicated worker's page,
//! or every owner page of a shared worker whose owners are all cached.
//!
//! Below it nothing changes: the worker is suspended with its page (HTML
//! "run a worker" step 8) and what reached it runs, in order, once the page
//! is shown again - the case of Chrome's tentative
//! back-forward-cache/broadcastchannel/dedicatedworker.tentative.window.js.
//!
//! Measured 2026-12-19 (wpt-results/lanes/bfw2/measurements): Chrome 159,
//! Firefox 161 and Safari 27.3 bound none of it - 10,000 x 1,000 B and
//! 2 x 16 MiB, over BroadcastChannel and over a MessagePort, to a cached
//! page's dedicated or shared worker, were all delivered at the restore.
//! Crane's bound is a stated departure (docs/deviations.md).
//!
//! Pages come from a loopback HTTP server through the Browser's proxy, on
//! http://localhost. The pages are a host-made tab's (Browser.createTab).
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

const helpers =
    \\var log = [];
    \\var state = {};
    \\addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));
    \\addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));
    \\function start(promise) {
    \\  state = {};
    \\  promise.then(() => { state.done = true; }, e => { state.done = true; state.error = String(e); });
    \\  return 'started';
    \\}
    \\function waitKind(port, kind) {
    \\  return new Promise(resolve => {
    \\    port.addEventListener('message', function on(e) {
    \\      if (!e.data || e.data.kind !== kind) return;
    \\      port.removeEventListener('message', on);
    \\      resolve(e.data);
    \\    });
    \\    if (port.start) port.start();
    \\  });
    \\}
    \\
;

fn page(comptime title: []const u8, comptime extra: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><body><script>" ++ helpers ++ extra ++ "</script>";
}

/// Every worker's body - the dedicated /w.js, the shared /x.js: it counts
/// the messages on BroadcastChannel 'bfw2' and on a port its page hands it,
/// and answers 'state' with the counts.
const worker_body =
    \\var bc = 0, port = 0;
    \\new BroadcastChannel('bfw2').onmessage = () => { bc++; };
    \\function handler(reply) {
    \\  return e => {
    \\    if (e.data === 'state') reply.postMessage({ kind: 'state', counts: JSON.stringify({ bc, port }) });
    \\    else if (e.data === 'port') { e.ports[0].onmessage = () => { port++; }; reply.postMessage({ kind: 'port-ready' }); }
    \\  };
    \\}
    \\if (typeof onconnect !== 'undefined') onconnect = e => { e.ports[0].onmessage = handler(e.ports[0]); };
    \\else onmessage = handler(self);
    \\
;

/// A shared worker that holds a port its first page gives it, and floods it
/// when another page asks.
const relay =
    \\var held = null;
    \\onconnect = e => {
    \\  const p = e.ports[0];
    \\  p.onmessage = m => {
    \\    if (m.data && m.data.type === 'hold') { held = m.ports[0]; p.postMessage({ kind: 'held' }); }
    \\    else if (m.data && m.data.type === 'flood') {
    \\      const payload = 'x'.repeat(m.data.size);
    \\      for (let i = 0; i < m.data.n; i++) held.postMessage(payload);
    \\      p.postMessage({ kind: 'flooded' });
    \\    }
    \\  };
    \\};
    \\
;

/// The page that is kept. `prepare(mode)`: "dedicated" makes the worker
/// `w`; "port" also gives it a port whose other end the relay holds;
/// "shared" makes the shared worker `s` (this page its only owner).
/// `watch(expected)` asks the worker for its counts until they are
/// `expected` (JSON).
const top_page = page("top",
    \\var w = null, s = null, relay = null, counts = null;
    \\function target() { return w || s.port; }
    \\function askWorker() {
    \\  const t = target();
    \\  const answer = waitKind(t, 'state').then(d => { counts = d.counts; });
    \\  t.postMessage('state');
    \\  return answer;
    \\}
    \\function prepare(mode) {
    \\  return start((async () => {
    \\    if (mode === 'shared') s = new SharedWorker('/x.js'); else w = new Worker('/w.js');
    \\    await askWorker();
    \\    if (mode === 'port') {
    \\      relay = new SharedWorker('/relay.js');
    \\      const mc = new MessageChannel();
    \\      const ready = waitKind(w, 'port-ready');
    \\      w.postMessage('port', [mc.port1]);
    \\      await ready;
    \\      const held = waitKind(relay.port, 'held');
    \\      relay.port.postMessage({ type: 'hold' }, [mc.port2]);
    \\      await held;
    \\    }
    \\  })());
    \\}
    \\function watch(expected) {
    \\  return start((async () => {
    \\    for (let i = 0; i < 300; i++) {
    \\      await askWorker();
    \\      if (counts === expected) return;
    \\      await new Promise(r => setTimeout(r, 20));
    \\    }
    \\    throw new Error('the worker counts ' + counts);
    \\  })());
    \\}
);

/// The page that acts while the other is kept: `flood(kind, n, size)` sends
/// `n` messages of `size` characters over BroadcastChannel 'bfw2' ("bc"),
/// or has the relay send them on its port ("port").
const b_page = page("b",
    \\function flood(kind, n, size) {
    \\  return start((async () => {
    \\    if (kind === 'bc') {
    \\      const channel = new BroadcastChannel('bfw2');
    \\      const payload = 'x'.repeat(size);
    \\      for (let i = 0; i < n; i++) channel.postMessage(payload);
    \\    } else {
    \\      const r = new SharedWorker('/relay.js');
    \\      const done = waitKind(r.port, 'flooded');
    \\      r.port.postMessage({ type: 'flood', n, size });
    \\      await done;
    \\    }
    \\  })());
    \\}
);

const routes = [_]http.Route{
    .{ .path = "/w.js", .body = worker_body },
    .{ .path = "/x.js", .body = worker_body },
    .{ .path = "/relay.js", .body = relay },
    .{ .path = "/top.html", .content_type = "text/html", .body = top_page },
    .{ .path = "/b.html", .content_type = "text/html", .body = b_page },
};

const origin = "http://localhost";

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
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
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

    fn tab(self: *Fixture) !Tab {
        const id = try self.browser.createTab(.{});
        return .{ .id = id, .bc = tabBrowsingContext(self.browser, id) orelse return error.NoTab };
    }

    /// Turn the loop until the cache holds `n` pages.
    fn waitForCached(self: *Fixture, n: usize) !void {
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            if (self.cached() == n) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        std.debug.print("the cache holds {d} pages, not {d}\n", .{ self.cached(), n });
        return error.TimedOut;
    }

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

    fn go(self: *Fixture, t: Tab, comptime url: []const u8, comptime path: []const u8) !void {
        try self.browser.navigateTraversable(t.id, url);
        try self.waitFor(t.bc, path);
    }

    fn traverse(self: *Fixture, t: Tab, delta: i32, comptime path: []const u8) !void {
        try testing.expect(try self.browser.traverseHistoryByDelta(t.id, delta));
        try self.waitFor(t.bc, path);
    }

    fn until(self: *Fixture, realm: runtime.Context, condition: []const u8) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            if (try isTrue(realm, condition)) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        std.debug.print("timed out waiting for: {s}\n", .{condition});
        return error.TimedOut;
    }

    fn step(self: *Fixture, realm: runtime.Context, call: []const u8) !void {
        try expectIn(realm, call, "started");
        try self.until(realm, "state.done === true");
        try expectIn(realm, "String(state.error || 'ok')", "ok");
    }

    /// Keep /top.html (its `prepare(mode)` done), run `act` in /b.html
    /// while it is kept, and turn the loop a while.
    fn keepAndAct(self: *Fixture, t: Tab, comptime prepare: []const u8, comptime act: []const u8) !void {
        try self.go(t, origin ++ "/top.html", "/top.html");
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, "prepare('" ++ prepare ++ "')");
        try self.go(t, origin ++ "/b.html", "/b.html");
        try testing.expectEqual(@as(usize, 1), self.cached());
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, act);
        for (0..20) |_| _ = try self.browser.runEventLoopBlocking(10);
    }

    /// The restored page's worker reaches `expected` counts (JSON).
    fn expectCounts(self: *Fixture, t: Tab, comptime expected: []const u8) !void {
        const realm = activeRealm(t.bc) orelse return error.NoRealm;
        try self.step(realm, "watch('" ++ expected ++ "')");
    }
};

const Tab = struct { id: u64, bc: *html.BrowsingContext };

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

const tree_source = "(() => { const f = (n) => n ? { reasons: n.reasons ? n.reasons.map((r) => r.reason) : null, children: n.children ? n.children.map(f) : null } : null;" ++
    " return JSON.stringify(f(performance.getEntriesByType('navigation')[0].notRestoredReasons)); })()";

fn expectRestored(t: Tab) !void {
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try expectIn(realm, tree_source, "null");
}

/// The kept page was evicted while `b` was shown, and the traversal back
/// loaded it again, its not restored reasons saying "masked".
fn expectEvictedMasked(fixture: *Fixture, t: Tab) !void {
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/top.html");
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false");
    try expectIn(realm, tree_source, "{\"reasons\":[\"masked\"],\"children\":[]}");
}

test "bfw2: a few BroadcastChannel messages to a kept page's worker wait, and are delivered once the page is shown again" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "dedicated", "flood('bc', 3, 100)");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    try fixture.expectCounts(t, "{\"bc\":3,\"port\":0}");
}

test "bfw2: a BroadcastChannel flood past the budget evicts the kept page, saying masked - small messages count their item cost" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    // 5,000 x 100 B: under 1 MiB of payload, past it with 256 B an item.
    try fixture.keepAndAct(t, "dedicated", "flood('bc', 5000, 100)");
    try expectEvictedMasked(fixture, t);
}

test "bfw2: a few port messages to a kept page's worker wait, and are delivered once the page is shown again" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "port", "flood('port', 3, 100)");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    try fixture.expectCounts(t, "{\"bc\":0,\"port\":3}");
}

test "bfw2: a port flood past the budget evicts the kept page, saying masked" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    // Two messages: one "has messages" task, the bytes waiting in the
    // channel's queue.
    try fixture.keepAndAct(t, "port", "flood('port', 2, 600 * 1024)");
    try expectEvictedMasked(fixture, t);
}

test "bfw2: a flood past the budget to a shared worker whose only owner is kept evicts that owner, saying masked" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "shared", "flood('bc', 2, 600 * 1024)");
    try expectEvictedMasked(fixture, t);
}

test "bfw2: a Browser that ends while a kept page's worker holds messages leaks nothing" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "port", "flood('port', 3, 100)");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // The fixture ends with the page kept and its worker suspended, a
    // port's messages waiting for it (std.testing.allocator checks).
}
