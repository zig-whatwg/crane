//! A page the back/forward cache kept, and that a service worker step then
//! evicted, says why (GitHub #596, lane nrr2, [rulings nrr2-1, nrr2-2]):
//! the step's cause is the reason - one of HTML's user-agent specific
//! blocking reasons, as Chrome reports them (Chrome 159, measured:
//! wpt-results/lanes/nrr2/measurements/probe-results.jsonl):
//!
//! - its service worker posted it a message: "serviceworker-postmessage";
//! - Clients' claim() reached it: "serviceworker-claimed";
//! - a newer version replaced its active service worker:
//!   "serviceworker-version-activated";
//! - its active service worker's registration was unregistered and cleared:
//!   "serviceworker-unregistered".
//!
//! The reason is on the node of the document the step reached - the page's,
//! or a same-origin frame's - and "masked" on the root for a cross-origin
//! frame's, whose node stays masked (nrr1's rule, Chrome's).
//!
//! A delivery that names no cause - another page's worker installing, a
//! state change of a registration whose object the page holds - does not
//! evict it (GitHub #610): the task waits until the page is shown again
//! (HTML's runnable tasks: a task whose document is not fully active does
//! not run), and then runs, in order, so the restored page's objects show
//! what happened meanwhile and hear its events. Past a bound the page is
//! evicted ("masked") instead.
//!
//! Pages come from a loopback HTTP server through the Browser's proxy, on
//! http://localhost (a secure context, as service workers need) and
//! http://127.0.0.1 for a cross-origin frame. The pages are a host-made
//! tab's (Browser.createTab). tests/html is one executable: the engine may
//! already be started.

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
    \\function ask(worker, type) {
    \\  return new Promise(resolve => {
    \\    const on = e => { if (e.data && e.data.done === type) { navigator.serviceWorker.removeEventListener('message', on); resolve(); } };
    \\    navigator.serviceWorker.addEventListener('message', on);
    \\    worker.postMessage({ type });
    \\  });
    \\}
    \\function activated(r) {
    \\  return new Promise(resolve => {
    \\    const w = r.installing || r.waiting || r.active;
    \\    if (w.state === 'activated') return resolve(w);
    \\    w.addEventListener('statechange', () => { if (w.state === 'activated') resolve(w); });
    \\  });
    \\}
    \\function controlled() {
    \\  return new Promise(resolve => {
    \\    if (navigator.serviceWorker.controller) return resolve();
    \\    navigator.serviceWorker.addEventListener('controllerchange', () => resolve(), { once: true });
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

/// The worker: claim, store its controlled window clients, post to the
/// stored ones; each answered on the asking client with {done: type}.
const worker_body =
    \\self.addEventListener('message', event => {
    \\  const type = event.data && event.data.type;
    \\  const done = () => event.source && event.source.postMessage({ done: type });
    \\  if (type === 'claim') event.waitUntil(self.clients.claim().then(done));
    \\  else if (type === 'store') event.waitUntil(self.clients.matchAll({ type: 'window' }).then(list => { self.stored = list; done(); }));
    \\  else if (type === 'post') { for (const client of self.stored || []) client.postMessage('evict'); done(); }
    \\});
    \\
;

/// The page in the worker's scope (/app/): registered, then - by `mode` -
/// left uncontrolled ("claim"), or claimed, and its client stored ("post").
const app_page = page("app",
    \\function prepare(mode) {
    \\  return start((async () => {
    \\    const r = await navigator.serviceWorker.register('/sw.js', { scope: '/app/' });
    \\    const w = await activated(r);
    \\    if (mode === 'claim') return;
    \\    await ask(w, 'claim');
    \\    await controlled();
    \\    if (mode === 'post') await ask(w, 'store');
    \\  })());
    \\}
);

/// The page that acts while the other is kept: outside every scope.
const b_page = page("b",
    \\function act(mode) {
    \\  return start((async () => {
    \\    if (mode === 'post-cross') {
    \\      await new Promise(resolve => {
    \\        addEventListener('message', e => { if (e.data === 'posted') resolve(); });
    \\        const f = document.createElement('iframe');
    \\        f.src = 'http://127.0.0.1/app/poster.html';
    \\        document.body.appendChild(f);
    \\      });
    \\      return;
    \\    }
    \\    if (mode === 'noclient') return void await activated(await navigator.serviceWorker.register('/sw.js', { scope: '/app/' }));
    \\    if (mode === 'objects') return void await activated(await navigator.serviceWorker.register('/sw2.js', { scope: '/other/' }));
    \\    if (mode === 'objects-install') {
    \\      const r = await navigator.serviceWorker.register('/sw-stall.js', { scope: '/other/' });
    \\      if (!r.installing) throw new Error('no installing worker');
    \\      return;
    \\    }
    \\    if (mode === 'churn') {
    \\      for (let i = 0; i < 10; i++) await activated(await navigator.serviceWorker.register(i % 2 ? '/sw.js' : '/sw2.js', { scope: '/other/' }));
    \\      return;
    \\    }
    \\    const r = await navigator.serviceWorker.getRegistration('/app/');
    \\    if (mode === 'post') await ask(r.active, 'post');
    \\    else if (mode === 'claim') await ask(r.active, 'claim');
    \\    else if (mode === 'activate') await activated(await navigator.serviceWorker.register('/sw2.js', { scope: '/app/' }));
    \\    else if (mode === 'unregister') await r.unregister();
    \\  })());
    \\}
);

/// A page outside /app/ whose frame is in it; `ready` once the frame has
/// done what it does as it loads.
fn framePage(comptime title: []const u8, comptime frame_src: []const u8) []const u8 {
    return page(title, "var ready = false; addEventListener('message', e => { if (e.data === 'ready') ready = true; });") ++
        "<iframe id=f src=" ++ frame_src ++ "></iframe>";
}

/// A frame that registers the worker for /app/ and - "controlled" - is
/// claimed and stored as a client, or - "uncontrolled" - stays uncontrolled.
fn frameDoc(comptime claimed: bool) []const u8 {
    return "<!doctype html><script>" ++ helpers ++
        "(async () => { const r = await navigator.serviceWorker.register('/sw.js', { scope: '/app/' }); const w = await activated(r);" ++
        (if (claimed) " await ask(w, 'claim'); await controlled(); await ask(w, 'store');" else "") ++
        " parent.postMessage('ready', '*'); })();</script>";
}

/// A page holding the registration object of /other/, a scope it is not
/// in, and logging what it hears of it: updatefound, and each version's
/// statechange. `attributes()` is what the object shows.
const objects_page = page("objects",
    \\var events = [];
    \\var held = null;
    \\var versions = 0;
    \\function watch(worker) { const name = 'v' + (++versions); worker.addEventListener('statechange', () => events.push(name + ':' + worker.state)); }
    \\function prepare() {
    \\  return start((async () => {
    \\    held = await navigator.serviceWorker.register('/sw.js', { scope: '/other/' });
    \\    watch(await activated(held));
    \\    held.addEventListener('updatefound', () => { events.push('updatefound'); if (held.installing) watch(held.installing); });
    \\  })());
    \\}
    \\function label(w) { return w ? w.scriptURL.split('/').pop() + ':' + w.state : null; }
    \\function attributes() { return JSON.stringify({ installing: label(held.installing), waiting: label(held.waiting), active: label(held.active) }); }
);

const routes = [_]http.Route{
    .{ .path = "/sw.js", .body = worker_body },
    .{ .path = "/sw2.js", .body = "// version 2\n" ++ worker_body },
    // A version that never finishes installing.
    .{ .path = "/sw-stall.js", .body = "self.addEventListener('install', e => e.waitUntil(new Promise(() => {})));\n" ++ worker_body },
    .{ .path = "/app/a.html", .content_type = "text/html", .body = app_page },
    .{ .path = "/b.html", .content_type = "text/html", .body = b_page },
    // A page that reaches the service worker API (its helpers start the
    // client message queue: it is an environment) and never uses a worker.
    .{ .path = "/plain.html", .content_type = "text/html", .body = page("plain", "") },
    .{ .path = "/objects.html", .content_type = "text/html", .body = objects_page },
    .{ .path = "/frame-controlled.html", .content_type = "text/html", .body = framePage("frame-controlled", "/app/f.html") },
    .{ .path = "/frame-uncontrolled.html", .content_type = "text/html", .body = framePage("frame-uncontrolled", "/app/fu.html") },
    .{ .path = "/frame-cross.html", .content_type = "text/html", .body = framePage("frame-cross", "http://127.0.0.1/app/f.html") },
    .{ .path = "/app/f.html", .content_type = "text/html", .body = frameDoc(true) },
    .{ .path = "/app/fu.html", .content_type = "text/html", .body = frameDoc(false) },
    // In b's cross-origin frame: has the cross-origin frame's worker post
    // to the clients it stored.
    .{ .path = "/app/poster.html", .content_type = "text/html", .body = "<!doctype html><script>" ++ helpers ++
        "(async () => { const r = await navigator.serviceWorker.getRegistration('/app/'); await ask(r.active, 'post'); parent.postMessage('posted', '*'); })();</script>" },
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

    /// `t` shows `url`, and its page's step `call` has finished.
    fn goAndStep(self: *Fixture, t: Tab, comptime url: []const u8, comptime path: []const u8, call: []const u8) !void {
        try self.go(t, url, path);
        try self.step(activeRealm(t.bc) orelse return error.NoRealm, call);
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

/// The page `t` shows was loaded again, not restored, and reports `tree`.
fn expectReloadedWith(t: Tab, tree: []const u8) !void {
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false");
    try expectIn(realm, tree_source, tree);
}

/// The page `t` shows was restored from the cache: it reports no reasons.
fn expectRestored(t: Tab) !void {
    const realm = activeRealm(t.bc) orelse return error.NoRealm;
    try expectIn(realm, "log.join()", "pageshow:false,pagehide:true,pageshow:true");
    try expectIn(realm, tree_source, "null");
}

/// Keep `kept_url` (its page's step `prepare` done), act from /b.html with
/// `act`, and come back once the cache has let the page go.
fn keepActAndReturn(fixture: *Fixture, t: Tab, comptime kept_url: []const u8, comptime kept_path: []const u8, prepare: ?[]const u8, act: []const u8) !void {
    try fixture.go(t, kept_url, kept_path);
    const kept_realm = activeRealm(t.bc) orelse return error.NoRealm;
    if (prepare) |call| try fixture.step(kept_realm, call) else try fixture.until(kept_realm, "ready");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.step(activeRealm(t.bc) orelse return error.NoRealm, act);
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, kept_path);
}

test "nrr2: a kept page its service worker posts a message to says serviceworker-postmessage" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/app/a.html", "/app/a.html", "prepare('post')", "act('post')");
    try expectReloadedWith(t, "{\"reasons\":[\"serviceworker-postmessage\"],\"children\":[]}");
}

test "nrr2: a kept page Clients.claim() reaches says serviceworker-claimed" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/app/a.html", "/app/a.html", "prepare('claim')", "act('claim')");
    try expectReloadedWith(t, "{\"reasons\":[\"serviceworker-claimed\"],\"children\":[]}");
}

test "nrr2: a kept page whose service worker a newer version replaces says serviceworker-version-activated" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/app/a.html", "/app/a.html", "prepare('activate')", "act('activate')");
    try expectReloadedWith(t, "{\"reasons\":[\"serviceworker-version-activated\"],\"children\":[]}");
}

test "nrr2: a kept page whose service worker's registration is unregistered says serviceworker-unregistered" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/app/a.html", "/app/a.html", "prepare('unregister')", "act('unregister')");
    try expectReloadedWith(t, "{\"reasons\":[\"serviceworker-unregistered\"],\"children\":[]}");
}

test "nrr2: a message to a kept page's same-origin frame puts serviceworker-postmessage on the frame's node" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/frame-controlled.html", "/frame-controlled.html", null, "act('post')");
    try expectReloadedWith(t, "{\"reasons\":[],\"children\":[{\"reasons\":[\"serviceworker-postmessage\"],\"children\":[]}]}");
}

test "nrr2: a claim of a kept page's same-origin frame puts serviceworker-claimed on the frame's node" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/frame-uncontrolled.html", "/frame-uncontrolled.html", null, "act('claim')");
    try expectReloadedWith(t, "{\"reasons\":[],\"children\":[{\"reasons\":[\"serviceworker-claimed\"],\"children\":[]}]}");
}

test "nrr2: a message to a kept page's cross-origin frame says masked on the root, the frame's node masked" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try keepActAndReturn(fixture, t, origin ++ "/frame-cross.html", "/frame-cross.html", null, "act('post-cross')");
    try expectReloadedWith(t, "{\"reasons\":[\"masked\"],\"children\":[{\"reasons\":null,\"children\":null}]}");
}

test "nrr2 #610: a kept page that never used a service worker stays kept while another page's worker installs and activates" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.go(t, origin ++ "/plain.html", "/plain.html");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.step(activeRealm(t.bc).?, "act('noclient')");
    // Turn the loop a while: nothing evicts it.
    for (0..20) |_| _ = try fixture.browser.runEventLoopBlocking(10);
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(t, -1, "/plain.html");
    try expectRestored(t);
}

/// Two tabs on /objects.html, each holding the registration object of
/// /other/; the first tab's page is kept (it shows /b.html) while b's
/// `act` changes the registration, and the second's stays shown, hearing
/// it live. The second tab's page reaches `witness_done`.
fn keepObjectsPage(fixture: *Fixture, kept: Tab, witness: Tab, act: []const u8, witness_done: []const u8) !void {
    try fixture.goAndStep(kept, origin ++ "/objects.html", "/objects.html", "prepare()");
    try fixture.goAndStep(witness, origin ++ "/objects.html", "/objects.html", "prepare()");
    try fixture.go(kept, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.step(activeRealm(kept.bc).?, act);
    try fixture.until(activeRealm(witness.bc).?, witness_done);
    for (0..20) |_| _ = try fixture.browser.runEventLoopBlocking(10);
}

/// The kept tab, restored, has heard what the witness heard live - the same
/// events, in the same order - and its object shows what the witness's does.
fn expectSameAsWitness(fixture: *Fixture, kept: Tab, witness: Tab, kept_done: []const u8) !void {
    const realm = activeRealm(kept.bc) orelse return error.NoRealm;
    try fixture.until(realm, kept_done);
    for (0..10) |_| _ = try fixture.browser.runEventLoopBlocking(10);
    const witness_realm = activeRealm(witness.bc) orelse return error.NoRealm;
    const events = try evaluateIn(witness_realm, "events.join()");
    defer testing.allocator.free(events);
    try expectIn(realm, "events.join()", events);
    const attributes = try evaluateIn(witness_realm, "attributes()");
    defer testing.allocator.free(attributes);
    try expectIn(realm, "attributes()", attributes);
}

test "nrr2 #610: a kept page whose registration object a new version changes stays kept, and hears it all, in order, once restored" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const kept = try fixture.tab();
    const witness = try fixture.tab();
    try keepObjectsPage(fixture, kept, witness, "act('objects')", "events.includes('v2:activated')");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(kept, -1, "/objects.html");
    try expectRestored(kept);
    // While kept, it heard nothing: the held tasks run after the pageshow.
    try expectSameAsWitness(fixture, kept, witness, "events.includes('v2:activated')");
    try expectIn(activeRealm(kept.bc).?, "attributes()", "{\"installing\":null,\"waiting\":null,\"active\":\"sw2.js:activated\"}");
}

test "nrr2 #610: a kept page whose registration object a new version starts installing stays kept, and hears it once restored" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const kept = try fixture.tab();
    const witness = try fixture.tab();
    try keepObjectsPage(fixture, kept, witness, "act('objects-install')", "events.includes('updatefound')");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.traverse(kept, -1, "/objects.html");
    try expectRestored(kept);
    try expectSameAsWitness(fixture, kept, witness, "events.includes('updatefound')");
    try expectIn(activeRealm(kept.bc).?, "attributes()", "{\"installing\":\"sw-stall.js:installing\",\"waiting\":null,\"active\":\"sw.js:activated\"}");
}

test "nrr2 #610: a kept page that would hold too many service worker tasks is evicted, saying masked" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const t = try fixture.tab();
    try fixture.goAndStep(t, origin ++ "/objects.html", "/objects.html", "prepare()");
    try fixture.go(t, origin ++ "/b.html", "/b.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // Ten versions in a row, each changing the registration it holds.
    try fixture.step(activeRealm(t.bc).?, "act('churn')");
    try fixture.waitForCached(0);
    try fixture.traverse(t, -1, "/objects.html");
    try expectReloadedWith(t, "{\"reasons\":[\"masked\"],\"children\":[]}");
}

test "nrr2 #610: a Browser that ends while a kept page holds service worker tasks leaks nothing" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    const kept = try fixture.tab();
    const witness = try fixture.tab();
    try keepObjectsPage(fixture, kept, witness, "act('objects')", "events.includes('v2:activated')");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    // The fixture ends with the page kept: what it holds goes with it
    // (std.testing.allocator checks).
}
