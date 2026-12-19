//! A dedicated worker that a page the back/forward cache keeps made is a
//! service worker client of its own (GitHub #626, lane bfw1, [ruling
//! bfw1-1]). The page stays kept whatever its service worker does to that
//! worker: the worker is suspended with its page (HTML "run a worker" step
//! 8), so what reaches it waits in its event loop - HTML's runnable tasks -
//! and runs, in the order it was sent, once the page is shown again:
//!
//! - Clients' claim() makes it controlled, and it hears controllerchange;
//! - Client.postMessage's messages arrive;
//! - a newer version activating gives it the new worker, and it hears
//!   controllerchange (the kept worker keeps no version waiting);
//! - its registration's unregistration clears the registration while the
//!   page is kept, and the worker, shown again, has no controller and hears
//!   controllerchange.
//!
//! The page is evicted only when its worker would hold more than the bound,
//! saying "masked": since GitHub #633 ([ruling bfw2-4]) the one byte budget
//! every suspended worker holds to (runtime.task_sink `hold_budget_bytes`),
//! which superseded the 64-delivery count. A worker of a page that is shown
//! hears everything live, as before.
//!
//! Measured in Chrome 159, Firefox 161 and Safari 27.3
//! (wpt-results/lanes/bfw1/measurements): Chrome keeps the page but its
//! claim crashes the browser at the traversal back; Firefox evicts the page
//! for a message, a claim and an unregistration; Safari keeps the page,
//! delivers the message at the restore and drops the claim.
//!
//! Pages come from a loopback HTTP server through the Browser's proxy, on
//! http://localhost (a secure context, as service workers need). The pages
//! are a host-made tab's (Browser.createTab). tests/html is one executable:
//! the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;
const BackForwardCache = browser_mod.back_forward_cache.BackForwardCache;

/// What every page has: a log of its page transition events, and helpers to
/// drive a service worker and wait for it. `start(promise)` runs an async
/// step; the test waits for `state.done` and reads `state.error`.
const helpers =
    \\var log = [];
    \\var state = {};
    \\addEventListener('pageshow', e => log.push('pageshow:' + e.persisted));
    \\addEventListener('pagehide', e => log.push('pagehide:' + e.persisted));
    \\navigator.serviceWorker.startMessages();
    \\function ask(worker, type, extra) {
    \\  return new Promise(resolve => {
    \\    const on = e => { if (e.data && e.data.done === type) { navigator.serviceWorker.removeEventListener('message', on); resolve(); } };
    \\    navigator.serviceWorker.addEventListener('message', on);
    \\    worker.postMessage(Object.assign({ type }, extra || {}));
    \\  });
    \\}
    \\function activated(r) {
    \\  return new Promise(resolve => {
    \\    const w = r.installing || r.waiting || r.active;
    \\    if (w.state === 'activated') return resolve(w);
    \\    w.addEventListener('statechange', () => { if (w.state === 'activated') resolve(w); });
    \\  });
    \\}
    \\function start(promise) {
    \\  state = {};
    \\  promise.then(() => { state.done = true; }, e => { state.done = true; state.error = String(e); });
    \\  return 'started';
    \\}
    \\
;

fn page(comptime title: []const u8, comptime extra: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><body><script>" ++ helpers ++ extra ++ "</script>";
}

/// The service worker for /app/: answers /app/ping with its version, and
/// on a message claims, stores its controlled worker clients, or posts
/// `count` messages ("m0", "m1", ...) to the stored ones; each answered on
/// the asking client with {done: type}.
fn serviceWorker(comptime version: []const u8) []const u8 {
    return "const VERSION = '" ++ version ++ "';\n" ++
        \\self.addEventListener('fetch', e => {
        \\  if (new URL(e.request.url).pathname === '/app/ping') e.respondWith(new Response(VERSION));
        \\});
        \\self.addEventListener('message', event => {
        \\  const type = event.data && event.data.type;
        \\  const done = () => event.source && event.source.postMessage({ done: type });
        \\  if (type === 'claim') event.waitUntil(self.clients.claim().then(done));
        \\  else if (type === 'store') event.waitUntil(self.clients.matchAll({ type: 'worker' }).then(list => { self.stored = list; done(); }));
        \\  else if (type === 'post') {
        \\    const pad = 'x'.repeat(event.data.pad || 0);
        \\    for (const client of self.stored || []) for (let i = 0; i < event.data.count; i++) client.postMessage('m' + i + pad);
        \\    done();
        \\  }
        \\});
        \\
    ;
}

/// The dedicated worker, in the service worker's scope: it logs the
/// messages and controllerchange events it hears, and answers 'state' with
/// its log, its controller's script and what a fetch through it answers.
const dedicated_worker =
    \\var events = [];
    \\const name = () => navigator.serviceWorker.controller ? navigator.serviceWorker.controller.scriptURL.split('/').pop() : 'none';
    \\navigator.serviceWorker.addEventListener('message', e => events.push('message:' + e.data));
    \\navigator.serviceWorker.addEventListener('controllerchange', () => events.push('controllerchange:' + name()));
    \\navigator.serviceWorker.startMessages();
    \\onmessage = async e => {
    \\  if (e.data !== 'state') return;
    \\  let ping;
    \\  try { ping = await (await fetch('/app/ping', { cache: 'no-store' })).text(); } catch (err) { ping = 'error'; }
    \\  postMessage({ events: events.join(), controller: name(), ping });
    \\};
    \\
;

/// The page that is kept: outside the service worker's scope, so its only
/// client in it is its dedicated worker, held in `w`. `prepare(mode)`: for
/// "claim" the worker is made before the registration (it stays
/// uncontrolled); otherwise after (controlled from its start), and for
/// "post" the service worker stores it as a client. `watch(expected)` asks
/// the worker for its state until it is `expected` (JSON).
const top_page = page("top",
    \\var w = null;
    \\var workerState = null;
    \\function askWorker() {
    \\  return new Promise(resolve => {
    \\    w.onmessage = e => { workerState = JSON.stringify(e.data); resolve(); };
    \\    w.postMessage('state');
    \\  });
    \\}
    \\function prepare(mode) {
    \\  return start((async () => {
    \\    if (mode === 'claim') { w = new Worker('/app/w.js'); await askWorker(); }
    \\    const r = await navigator.serviceWorker.register('/sw.js', { scope: '/app/' });
    \\    await activated(r);
    \\    if (!w) { w = new Worker('/app/w.js'); await askWorker(); }
    \\    if (mode === 'post') await ask(r.active, 'store');
    \\  })());
    \\}
    \\function watch(expected) {
    \\  return start((async () => {
    \\    for (let i = 0; i < 300; i++) {
    \\      await askWorker();
    \\      if (workerState === expected) return;
    \\      await new Promise(r => setTimeout(r, 20));
    \\    }
    \\    throw new Error('the worker says ' + workerState);
    \\  })());
    \\}
);

/// The page that acts while the other is kept: outside the scope.
const b_page = page("b",
    \\function act(mode) {
    \\  return start((async () => {
    \\    const r = await navigator.serviceWorker.getRegistration('/app/');
    \\    if (mode === 'claim') await ask(r.active, 'claim');
    \\    else if (mode === 'post') await ask(r.active, 'post', { count: 2 });
    \\    else if (mode === 'bound') await ask(r.active, 'post', { count: 3, pad: 512 * 1024 });
    \\    else if (mode === 'activate') await activated(await navigator.serviceWorker.register('/sw2.js', { scope: '/app/' }));
    \\    else if (mode === 'unregister') { if (!(await r.unregister())) throw new Error('not unregistered'); }
    \\  })());
    \\}
);

const routes = [_]http.Route{
    .{ .path = "/sw.js", .body = serviceWorker("sw1") },
    .{ .path = "/sw2.js", .body = serviceWorker("sw2") },
    .{ .path = "/app/w.js", .body = dedicated_worker },
    .{ .path = "/app/ping", .content_type = "text/plain", .body = "net" },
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

    /// Turn the loop until `realm` answers `condition` with true.
    fn until(self: *Fixture, realm: runtime.Context, condition: []const u8) !void {
        var turns: usize = 0;
        while (turns < 1000) : (turns += 1) {
            if (try isTrue(realm, condition)) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        std.debug.print("timed out waiting for: {s}\n", .{condition});
        return error.TimedOut;
    }

    /// Run the page's async step `call` (it returns start(...)) and wait for
    /// it to finish without an error.
    fn step(self: *Fixture, realm: runtime.Context, call: []const u8) !void {
        try expectIn(realm, call, "started");
        try self.until(realm, "state.done === true");
        try expectIn(realm, "String(state.error || 'ok')", "ok");
    }

    /// Keep /top.html (its `prepare(mode)` done), act from /b.html with
    /// `act(mode)` while it is kept, and come back to it.
    fn keepActAndReturn(self: *Fixture, t: Tab, comptime prepare: []const u8, comptime act: []const u8) !void {
        try self.go(t, origin ++ "/top.html", "/top.html");
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, "prepare('" ++ prepare ++ "')");
        try self.go(t, origin ++ "/b.html", "/b.html");
        try testing.expectEqual(@as(usize, 1), self.cached());
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, "act('" ++ act ++ "')");
        // Turn the loop a while: what reached the worker waits.
        for (0..20) |_| _ = try self.browser.runEventLoopBlocking(10);
    }

    /// The restored page's worker reaches `expected` (its state as JSON).
    fn expectWorker(self: *Fixture, t: Tab, comptime expected: []const u8) !void {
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

/// The not restored reasons the shown document reports, as JSON (nrr1's
/// shape): each node's reasons and children, the root first; "null" for
/// none.
const tree_source = "(() => { const f = (n) => n ? { reasons: n.reasons ? n.reasons.map((r) => r.reason) : null, children: n.children ? n.children.map(f) : null } : null;" ++
    " return JSON.stringify(f(performance.getEntriesByType('navigation')[0].notRestoredReasons)); })()";

/// The page `t` shows was restored from the cache: it reports no reasons.
fn expectRestored(t: Tab) !void {
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try expectIn(realm, tree_source, "null");
}

test "bfw1: a kept page's worker that its service worker claims stays kept, and is controlled and hears controllerchange once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepActAndReturn(t, "claim", "claim");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    try fixture.expectWorker(t, "{\"events\":\"controllerchange:sw.js\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw1: a kept page's worker that its service worker posts messages to stays kept, and hears them in order once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepActAndReturn(t, "post", "post");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    try fixture.expectWorker(t, "{\"events\":\"message:m0,message:m1\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw1: a kept page's worker keeps no newer version waiting, and has the new one and hears controllerchange once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    // act('activate') finishes only once sw2.js is activated: the kept
    // worker it would replace does not count as using the registration.
    try fixture.keepActAndReturn(t, "controlled", "activate");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    try fixture.expectWorker(t, "{\"events\":\"controllerchange:sw2.js\",\"controller\":\"sw2.js\",\"ping\":\"sw2\"}");
}

test "bfw1: a kept page's worker whose registration is unregistered stays kept, and has no controller and hears controllerchange once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepActAndReturn(t, "controlled", "unregister");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/top.html");
    try expectRestored(t);
    // The registration was cleared while the page was kept: its worker
    // fetches from the network.
    try fixture.expectWorker(t, "{\"events\":\"controllerchange:none\",\"controller\":\"none\",\"ping\":\"net\"}");
}

test "bfw1: a kept page whose worker would hold more service worker deliveries than its hold budget is evicted, saying masked" {
    // Three messages of 512 KiB: past the 1 MiB budget, far below the 64
    // deliveries the bound counted before GitHub #633.
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepActAndReturn(t, "post", "bound");
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/top.html");
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false");
    try expectIn(realm, tree_source, "{\"reasons\":[\"masked\"],\"children\":[]}");
}

test "bfw1: the worker of a page that is shown hears a claim at once, as before" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/top.html", "/top.html");
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    // Made uncontrolled, then claimed while shown.
    try fixture.step(realm, "prepare('claim')");
    try expectIn(realm, "workerState", "{\"events\":\"\",\"controller\":\"none\",\"ping\":\"net\"}");
    try fixture.step(realm, "start(navigator.serviceWorker.getRegistration('/app/').then(r => ask(r.active, 'claim')))");
    try fixture.expectWorker(t, "{\"events\":\"controllerchange:sw.js\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw1: a Browser that ends while a kept page's worker holds service worker deliveries leaks nothing" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepActAndReturn(t, "post", "post");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // The fixture ends with the page kept and its worker suspended, two
    // messages waiting in it (std.testing.allocator checks).
}
