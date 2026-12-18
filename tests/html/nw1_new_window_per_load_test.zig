//! A load that replaces a page's loaded document gives the new document a new
//! Window (lane newwin1, B3): HTML "create and initialize a Document object"
//! step 7 - "create a new realm" whose global object is a new Window and whose
//! global this binding is the browsing context's WindowProxy. Step 6 keeps the
//! active window only for the initial about:blank document's successor. The
//! WindowProxy keeps its identity (engine.createWindowRealm .window_proxy_of),
//! and the old page's globals, window listeners and timers end with its
//! Window instead of carrying into the next page (the newdoc lane's
//! follow-up, NEW WINDOW PER REPLACING LOAD).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const dom = @import("dom");
const engine = @import("engine");
const runtime = @import("runtime");
const loop_settle = @import("loop_settle.zig");

/// Run `body` on a thread of its own: each test starts its own Browser, and a
/// test directory is one process (AGENTS.md "A test directory is one
/// executable").
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn startBrowser() !*browser_mod.Browser {
    // No snapshot: the startup path JavaScriptCore runs on.
    // No back/forward cache: this test's premise is a host page that is
    // destroyed when it is navigated away from (since GitHub #534 a host
    // page is kept as a popup's is - [ruling bfh1-16]).
    return browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .back_forward_cache_size = 0 });
}

fn expectEval(page: *browser_mod.Context, source: []const u8, expected: []const u8) !void {
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    try testing.expectEqualStrings(expected, got);
}

/// Run the page's tasks until its document has loaded (bounded at 5 s).
fn untilLoaded(browser: *browser_mod.Browser, page: *browser_mod.Context) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const state = try page.evaluateScriptToString("document.readyState", testing.allocator);
        defer testing.allocator.free(state);
        if (std.mem.eql(u8, state, "complete")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.PageNeverLoaded;
}

/// Page one leaves a timer pending when it is replaced: its pagehide
/// listener - run by the replacing navigation itself ("unload a document"),
/// in page one's realm, with no task of page one after it - arms a 0 ms
/// timer, and records in window.name (the browsing context's name, which
/// outlives the Window: HTML 7.2.2.1) that it was armed. Lane flakes4 (queue
/// 88): the timer was armed when page one loaded, 400 ms before it fired,
/// and a loaded Linux suite took longer than that to load page one and
/// replace it, so the timer fired, legitimately, before the replacement.
const page_one =
    \\<!doctype html><title>one</title><script>
    \\globalThis.pageOneGlobal = 1;
    \\addEventListener('ping', () => { document.title = 'heard by page one'; });
    \\addEventListener('pagehide', () => {
    \\  if (setTimeout(() => { window.name += 'page one timer;'; }, 0) > 0) window.name += 'armed;';
    \\});
    \\</script>
;

fn replacingLoad() !void {
    const browser = try startBrowser();
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(page_one, .{ .base_url = "http://example.test/one" });
    try untilLoaded(browser, page);
    const first_window = page.window_instance orelse return error.NoWindow;
    const first_realm = page.realm orelse return error.NoRealm;
    // What the first page's realm holds of its `window`: the WindowProxy.
    const proxy = try page.evaluateScript("window");
    defer proxy.release();

    try page.loadHTML("<!doctype html><title>two</title><body>two</body>", .{ .base_url = "http://example.test/two" });
    // Step 7: a new Window, in a new realm.
    try testing.expect(page.window_instance.? != first_window);
    try testing.expect(page.realm.? != first_realm);
    // The WindowProxy is the same object: what the first page held of it
    // reaches the new Window and its document.
    const realm = page.realm.?;
    const global = try engine.getProperty(realm, .{ .instance = page.window_instance.? }, "window");
    defer global.release();
    try engine.setProperty(realm, global.value, "heldProxy", proxy.value);
    try expectEval(page, "[heldProxy === window, heldProxy === self, heldProxy.document.title].join()", "true,true,two");
    // The first page's globals, window listeners and timers went with its
    // Window.
    try expectEval(page, "typeof pageOneGlobal", "undefined");
    try page.runScript("dispatchEvent(new Event('ping'));");
    try expectEval(page, "document.title", "two");
    // The timer page one armed as it was replaced ended with its Window: the
    // loop goes idle - a pending timer is pending work - and it never ran.
    try loop_settle.settle(browser);
    try expectEval(page, "window.name", "armed;");
}

test "a load that replaces a loaded page gives it a new Window behind the same WindowProxy" {
    try onFreshThread(replacingLoad);
}

fn firstLoadGetsItsOwnWindow() !void {
    const browser = try startBrowser();
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript("globalThis.injected = 7;");
    const window = page.window_instance orelse return error.NoWindow;
    try page.loadHTML("<!doctype html><script>globalThis.sawInjected = globalThis.injected;</script>", .{ .base_url = "http://example.test/first" });
    // Step 6 keeps the initial about:blank's Window only for a document same
    // origin-domain with it, and an embedder's traversable's initial
    // about:blank is of a new opaque origin ("create a new browsing context
    // and document" step 7, no creator): the first page has a Window of its
    // own, as in Chrome, Firefox and Safari. (Lane loadpath1: it kept the
    // initial one, through an embedder-only load path no browser has.)
    try testing.expect(window != page.window_instance.?);
    try expectEval(page, "typeof sawInjected", "undefined");
}

test "a fresh page's first load gets a Window of its own: the initial about:blank is opaque" {
    try onFreshThread(firstLoadGetsItsOwnWindow);
}

fn unloadThenNewWindow() !void {
    const browser = try startBrowser();
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(
        \\<!doctype html><script>
        \\addEventListener('beforeunload', () => { window.opener_log = (window.opener_log || '') + 'b'; });
        \\addEventListener('pagehide', () => { window.name += 'pagehide@' + document.URL + ';'; });
        \\addEventListener('unload', () => { window.name += 'unload;'; });
        \\</script>
    , .{ .base_url = "http://example.test/one" });
    try untilLoaded(browser, page);
    // The old page's unload handlers ran in its own realm, with `window`
    // still its own Window; the name they set is the browsing context's
    // (HTML 7.2.2.1: window.name is the navigable's target name), which the
    // new Window reports - and its script ran after them.
    try page.loadHTML("<!doctype html><script>globalThis.seen = window.name;</script>", .{ .base_url = "http://example.test/two" });
    try expectEval(page, "seen", "pagehide@http://example.test/one;unload;");
}

test "the replaced page unloads in its own Window before the new page's script runs" {
    try onFreshThread(unloadThenNewWindow);
}

fn initialDocumentWithDomain() !void {
    const browser = try startBrowser();
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><iframe></iframe></body>", .{ .base_url = "http://example.test/top" });
    // The frame's initial about:blank document is the top page's origin. A
    // marker on its Window shows whether the frame's first document keeps
    // that Window (step 6) or gets a new one (step 7).
    try page.runScript(
        \\globalThis.pending = 1;
        \\const f = document.querySelector('iframe');
        \\f.onload = () => { pending = 0; };
        \\frames[0].marker = 'initial window';
        \\// Same origin, no domain set: step 6 keeps the initial Window.
        \\f.srcdoc = '<p>one</p>';
    );
    var waited: usize = 0;
    while (waited < 3_000) : (waited += 10) {
        _ = try browser.runEventLoopBlocking(10);
        const done = try page.evaluateScriptToString("String(pending === 0)", testing.allocator);
        defer testing.allocator.free(done);
        if (std.mem.eql(u8, done, "true")) break;
    }
    try expectEval(page, "String(frames[0].marker)", "initial window");
}

test "a frame's first same-origin document keeps its initial about:blank document's Window" {
    try onFreshThread(initialDocumentWithDomain);
}

fn initialDocumentDomainSet() !void {
    const browser = try startBrowser();
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><iframe></iframe></body>", .{ .base_url = "http://example.test/top" });
    // document.domain set on the initial about:blank document: its origin is
    // no longer same origin-DOMAIN with the next document's (whose domain is
    // null), so step 6 does not reuse its Window - Blink's
    // ShouldReuseDOMWindow asks SecurityOrigin::CanAccess, which compares
    // the domains, and WebKit's canAccessAgentCluster.
    try page.runScript(
        \\globalThis.pending = 1;
        \\const f = document.querySelector('iframe');
        \\f.onload = () => { pending = 0; };
        \\frames[0].document.domain = 'example.test';
        \\frames[0].marker = 'initial window';
        \\f.srcdoc = '<p>one</p>';
    );
    var waited: usize = 0;
    while (waited < 3_000) : (waited += 10) {
        _ = try browser.runEventLoopBlocking(10);
        const done = try page.evaluateScriptToString("String(pending === 0)", testing.allocator);
        defer testing.allocator.free(done);
        if (std.mem.eql(u8, done, "true")) break;
    }
    try expectEval(page, "[typeof frames[0].marker, frames[0].document.body.textContent].join()", "undefined,one");
}

test "a frame's first document gets a new Window when its initial about:blank document set document.domain" {
    try onFreshThread(initialDocumentDomainSet);
}
