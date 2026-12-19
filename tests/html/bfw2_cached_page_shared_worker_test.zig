//! A shared worker whose owners are all in the back/forward cache is
//! suspended (HTML "run a worker" step 8), and from its suspension to its
//! resumption its service worker client is kept, as a cached page's
//! dedicated workers are (GitHub #632, lane bfw2, [ruling bfw2-2]; GitHub
//! #626 for dedicated workers):
//!
//! - it uses no registration while kept: a newer version activates, and an
//!   unregistered registration is cleared, without waiting for its pages;
//!   so does a dedicated worker it made;
//! - clients.claim() claims it, and Client.postMessage reaches it: what that
//!   posts waits in its suspended loop and runs, in order, once a page that
//!   owns it is shown again;
//! - nothing evicts its pages for it.
//!
//! Not kept: a shared worker that a shown page also owns - it runs, and
//! hears everything live - and one in its extended lifetime, which runs
//! until the extended lifetime shared worker timeout has passed with no
//! owner fully active, and only then is suspended.
//!
//! Measured 2026-12-19 (wpt-results/lanes/bfw2/measurements): Safari 27.3
//! activates the newer version while the page is cached (its suspended
//! worker leaves its service worker server); Chrome 159 and Firefox 161
//! keep it waiting. None of the three evicts the page for a claim, a
//! message, an activation or an unregistration.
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
    \\// The shared worker's state, through `port`, as JSON.
    \\function sharedState(port) {
    \\  return new Promise(resolve => {
    \\    port.onmessage = e => { if (e.data && e.data.kind === 'state') resolve(e.data.state); };
    \\    port.postMessage('state');
    \\  });
    \\}
    \\
;

fn page(comptime title: []const u8, comptime extra: []const u8) []const u8 {
    return "<!doctype html><title>" ++ title ++ "</title><body><script>" ++ helpers ++ extra ++ "</script>";
}

/// The service worker for /app/: answers /app/ping with its version, and
/// on a message claims, stores its controlled shared worker clients, or
/// posts `count` messages ("m0", "m1", ...) to the stored ones; each
/// answered on the asking client with {done: type}.
fn serviceWorker(comptime version: []const u8) []const u8 {
    return "const VERSION = '" ++ version ++ "';\n" ++
        \\self.addEventListener('fetch', e => {
        \\  if (new URL(e.request.url).pathname === '/app/ping') e.respondWith(new Response(VERSION));
        \\});
        \\self.addEventListener('message', event => {
        \\  const type = event.data && event.data.type;
        \\  const done = () => event.source && event.source.postMessage({ done: type });
        \\  if (type === 'claim') event.waitUntil(self.clients.claim().then(done));
        \\  else if (type === 'store') event.waitUntil(self.clients.matchAll({ type: 'sharedworker' }).then(list => { self.stored = list; done(); }));
        \\  else if (type === 'post') {
        \\    for (const client of self.stored || []) for (let i = 0; i < event.data.count; i++) client.postMessage('m' + i);
        \\    done();
        \\  }
        \\});
        \\
    ;
}

/// What a worker in /app/ reports: the messages and controllerchange events
/// it heard, its controller's script and what a fetch through it answers.
const worker_common =
    \\var events = [];
    \\const name = () => navigator.serviceWorker.controller ? navigator.serviceWorker.controller.scriptURL.split('/').pop() : 'none';
    \\navigator.serviceWorker.addEventListener('message', e => events.push('message:' + e.data));
    \\navigator.serviceWorker.addEventListener('controllerchange', () => events.push('controllerchange:' + name()));
    \\navigator.serviceWorker.startMessages();
    \\async function own() {
    \\  let ping;
    \\  try { ping = await (await fetch('/app/ping', { cache: 'no-store' })).text(); } catch (err) { ping = 'error'; }
    \\  return { events: events.join(), controller: name(), ping };
    \\}
    \\
;

/// The shared worker /app/s.js: 'state' answers its own state (and its
/// dedicated worker's, once 'nest' made one) as JSON.
const shared_worker = worker_common ++
    \\var nested = null;
    \\function nestedState() {
    \\  return new Promise(resolve => { nested.onmessage = e => resolve(e.data); nested.postMessage('state'); });
    \\}
    \\onconnect = e => {
    \\  const port = e.ports[0];
    \\  port.onmessage = async m => {
    \\    if (m.data === 'nest') { nested = new Worker('/app/w.js'); await nestedState(); port.postMessage({ kind: 'nested' }); return; }
    \\    if (m.data !== 'state') return;
    \\    const out = await own();
    \\    if (nested) out.nested = await nestedState();
    \\    port.postMessage({ kind: 'state', state: JSON.stringify(out) });
    \\  };
    \\};
    \\
;

/// The dedicated worker /app/w.js the shared worker makes.
const dedicated_worker = worker_common ++
    \\onmessage = async e => { if (e.data === 'state') postMessage(await own()); };
    \\
;

/// The page that is kept: outside the scope, so its only client in it is
/// its shared worker `s` (and what that makes). `prepare(mode)`: "claim"
/// makes the worker before the registration (it stays uncontrolled);
/// otherwise after (controlled from its start) - "extended" with
/// extendedLifetime; "post" has the service worker store it; "nested" has
/// it make a dedicated worker. `watch(expected)` asks the worker for its
/// state until it is `expected` (JSON).
const top_page = page("top",
    \\var s = null;
    \\var workerState = null;
    \\function askWorker() { return sharedState(s.port).then(v => { workerState = v; }); }
    \\function make(extended) { s = new SharedWorker('/app/s.js', extended ? { extendedLifetime: true } : {}); }
    \\function prepare(mode) {
    \\  return start((async () => {
    \\    if (mode === 'claim') { make(false); await askWorker(); }
    \\    const r = await navigator.serviceWorker.register('/sw.js', { scope: '/app/' });
    \\    await activated(r);
    \\    if (!s) { make(mode === 'extended'); await askWorker(); }
    \\    if (mode === 'post') await ask(r.active, 'store');
    \\    if (mode === 'nested') await new Promise(resolve => { s.port.onmessage = e => { if (e.data.kind === 'nested') resolve(); }; s.port.postMessage('nest'); });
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
/// `act('extended')` checks that the newer version still waits half a
/// second in, then waits for it to activate. `act('mixed')` joins the
/// shared worker's owner set, has the service worker claim, and waits until
/// the worker - running - heard it.
const b_page = page("b",
    \\function act(mode) {
    \\  return start((async () => {
    \\    const r = await navigator.serviceWorker.getRegistration('/app/');
    \\    if (mode === 'claim') await ask(r.active, 'claim');
    \\    else if (mode === 'post') await ask(r.active, 'post', { count: 2 });
    \\    else if (mode === 'activate') await activated(await navigator.serviceWorker.register('/sw2.js', { scope: '/app/' }));
    \\    else if (mode === 'unregister') { if (!(await r.unregister())) throw new Error('not unregistered'); }
    \\    else if (mode === 'extended') {
    \\      const r2 = await navigator.serviceWorker.register('/sw2.js', { scope: '/app/' });
    \\      await new Promise(res => setTimeout(res, 500));
    \\      if (!r2.waiting) throw new Error('the newer version did not wait for a worker in its extended lifetime');
    \\      await activated(r2);
    \\    } else if (mode === 'mixed') {
    \\      const s2 = new SharedWorker('/app/s.js');
    \\      await sharedState(s2.port);
    \\      await ask(r.active, 'claim');
    \\      for (let i = 0; i < 300; i++) {
    \\        if (JSON.parse(await sharedState(s2.port)).events === 'controllerchange:sw.js') return;
    \\        await new Promise(res => setTimeout(res, 20));
    \\      }
    \\      throw new Error('the shared worker did not hear the claim');
    \\    }
    \\  })());
    \\}
);

const routes = [_]http.Route{
    .{ .path = "/sw.js", .body = serviceWorker("sw1") },
    .{ .path = "/sw2.js", .body = serviceWorker("sw2") },
    .{ .path = "/app/s.js", .body = shared_worker },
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

    /// Turn the loop until `realm` answers `condition` with true, for at
    /// most `turns` turns of up to 10 ms.
    fn until(self: *Fixture, realm: runtime.Context, condition: []const u8, turns: usize) !void {
        var turn: usize = 0;
        while (turn < turns) : (turn += 1) {
            if (try isTrue(realm, condition)) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        std.debug.print("timed out waiting for: {s}\n", .{condition});
        return error.TimedOut;
    }

    fn step(self: *Fixture, realm: runtime.Context, call: []const u8) !void {
        return self.longStep(realm, call, 1000);
    }

    fn longStep(self: *Fixture, realm: runtime.Context, call: []const u8, turns: usize) !void {
        try expectIn(realm, call, "started");
        try self.until(realm, "state.done === true", turns);
        try expectIn(realm, "String(state.error || 'ok')", "ok");
    }

    /// Keep /top.html (its `prepare(mode)` done), act from /b.html with
    /// `act(mode)` while it is kept, and come back to it.
    fn keepAndAct(self: *Fixture, t: Tab, comptime prepare: []const u8, comptime act: []const u8, act_turns: usize) !void {
        try self.go(t, origin ++ "/top.html", "/top.html");
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, "prepare('" ++ prepare ++ "')");
        try self.go(t, origin ++ "/b.html", "/b.html");
        try testing.expectEqual(@as(usize, 1), self.cached());
        try self.longStep(activeRealm(t.bc) orelse return error.NoRealm, "act('" ++ act ++ "')", act_turns);
        // Turn the loop a while: what reached the worker waits.
        for (0..20) |_| _ = try self.browser.runEventLoopBlocking(10);
        try testing.expectEqual(@as(usize, 1), self.cached());
    }

    /// Back to the kept page, restored; its shared worker reaches
    /// `expected` (its state as JSON).
    fn backAndExpect(self: *Fixture, t: Tab, comptime expected: []const u8) !void {
        try self.traverse(t, -1, "/top.html");
        try expectRestored(t);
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

test "bfw2: a kept page's shared worker keeps no newer version waiting; shown again it has the new one and hears controllerchange" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    // act('activate') finishes only once sw2.js is activated.
    try fixture.keepAndAct(t, "controlled", "activate", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:sw2.js\",\"controller\":\"sw2.js\",\"ping\":\"sw2\"}");
}

test "bfw2: a kept page's shared worker whose registration is unregistered: cleared while kept, and shown again it has no controller and hears controllerchange" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "controlled", "unregister", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:none\",\"controller\":\"none\",\"ping\":\"net\"}");
}

test "bfw2: a kept page's shared worker that its service worker claims stays kept, and is controlled and hears controllerchange once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "claim", "claim", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:sw.js\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw2: a kept page's shared worker that its service worker posts messages to stays kept, and hears them in order once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "post", "post", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"message:m0,message:m1\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw2: a dedicated worker a kept shared worker made is kept with it: a newer version waits for neither, and both have it once shown" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "nested", "activate", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:sw2.js\",\"controller\":\"sw2.js\",\"ping\":\"sw2\"," ++
        "\"nested\":{\"events\":\"controllerchange:sw2.js\",\"controller\":\"sw2.js\",\"ping\":\"sw2\"}}");
}

test "bfw2: a shared worker that a shown page also owns runs: it is claimed and hears it while its other owner is kept, and that page is restored" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.keepAndAct(t, "claim", "mixed", 1000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:sw.js\",\"controller\":\"sw.js\",\"ping\":\"sw1\"}");
}

test "bfw2: a kept page's shared worker in its extended lifetime is not kept until the timeout passes: a newer version waits, then activates" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    // The extended lifetime shared worker timeout is 10 s
    // (SharedWorkerManager.extended_lifetime_timeout_ms): allow 20.
    try fixture.keepAndAct(t, "extended", "extended", 2000);
    try fixture.backAndExpect(t, "{\"events\":\"controllerchange:sw2.js\",\"controller\":\"sw2.js\",\"ping\":\"sw2\"}");
}
