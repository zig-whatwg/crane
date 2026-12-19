//! Lane keepaudit1 (queue 245, [ruling keepaudit1-1]): nothing a removed
//! frame's objects hold for their pending activity outlives the frame while
//! script holds its Window.
//!
//! A removed frame's realm is detached (protocol_realms.detach, a task
//! queued at the removal) and lives on while the parent holds its
//! WindowProxy. Two ways an object of it stayed alive for that whole time,
//! though nothing reached it:
//! - LATE: its keep ended after the detach - a timer that fired, a task
//!   queued behind the detach task, a reaction or a target dropped when the
//!   collector took it. The detached cache had drawn an edge from the
//!   realm's retained store that no release withdrew (wrapper_cache.zig
//!   syncEntry, since 62092f0fd). Fixed in the wrapper cache and the node
//!   keep table: the last release withdraws the edge, as an attached cache
//!   lets the wrapper go.
//! - NEVER: its keep had no release left once the document was destroyed -
//!   its work waited for a task the destroyed document never runs, or for
//!   a script call. Fixed per type where the browsers end that work, at the
//!   context's destruction (Blink's ContextDestroyed; WebKit's stop()).
//! Blink keeps no wrapper of a destroyed context for its pending activity
//! (platform/bindings/active_script_wrappable_manager.cc
//! ScriptWrappableIsActive); WebKit's isReachableFromOpaqueRoots asks
//! `!isContextStopped()` first.
//!
//! What each test counts: live slab slots of the interface after gc, read
//! from the slab, so an object whose teardown never ran still counts; each
//! RED is live 1 at main 3e6650451 (gc_bench measurement:
//! wpt-results/lanes/keepaudit1/measure/live-base-*.log, +1 per cycle). The
//! parent holds the removed frame's Window (`fw`) throughout: its realm
//! lives, so what is collected is the object alone.
//!
//! Each test runs on a thread of its own (a Browser's agent belongs to the
//! thread that made it) and on std.testing.allocator.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

fn openPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    try loop_settle.settle(browser);
    return browser;
}

/// Live slab slots of `browser` whose interface is `name`.
fn liveOf(browser: *browser_mod.Browser, name: []const u8) usize {
    var count: usize = 0;
    var live_slots = browser.scope.slab.iterateLive();
    while (live_slots.next()) |instance| {
        if (std.mem.eql(u8, instance.vtable.name, name)) count += 1;
    }
    return count;
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(source);
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source`, evaluated in the page, ToString'd, equals `expected`.
fn expectPage(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const text = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

/// Collect, and let what a collection queues (teardowns, dropped
/// reactions) run, a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..4) |_| {
        try run(browser, "TestUtils.gc(); TestUtils.gc();");
        try loop_settle.settle(browser);
    }
}

/// A frame of the page, its Window held by the parent (`fw`) for the whole
/// test, and `w0` for the step that uses it.
const frame_script =
    "globalThis.f = document.body.appendChild(document.createElement('iframe'));" ++
    "globalThis.fw = f.contentWindow;" ++
    "globalThis.w0 = f.contentWindow;";

/// `start` runs in the parent with the frame attached (`w0`), then the
/// frame is removed in the same task; `after` runs right after the removal,
/// before its detach task has run. The loop settles (the detach task runs,
/// and what the steps queued), the collector runs, and `name` must have no
/// live object left: the parent still holds `fw`.
fn expectCollected(comptime name: []const u8, comptime start: []const u8, comptime after: []const u8) !void {
    const browser = try openPage();
    defer browser.deinit();
    try run(browser, frame_script ++ "{" ++ start ++ "}" ++ "f.remove(); f = null;" ++ "{" ++ after ++ "}" ++ "w0 = null;");
    try loop_settle.settle(browser);
    try collect(browser);
    try expectPage(browser, "fw.closed", "true");
    try testing.expectEqual(@as(usize, 0), liveOf(browser, name));
}

/// As `expectCollected`, but `late` runs in a later task, once the removed
/// frame's realm is detached: through the held `fw`.
fn expectCollectedAfterDetach(comptime name: []const u8, comptime late: []const u8) !void {
    const browser = try openPage();
    defer browser.deinit();
    try run(browser, frame_script ++ "f.remove(); f = null; w0 = null;");
    try loop_settle.settle(browser);
    try run(browser, "{" ++ late ++ "}");
    try loop_settle.settle(browser);
    try collect(browser);
    try testing.expectEqual(@as(usize, 0), liveOf(browser, name));
}

// ============================================================================
// REDs, LATE: the keep ended after the detach (the wrapper cache's fix)
// ============================================================================

test "ka1 RED: CSSStyleSheet.replace() called on a removed frame's sheet is collected - its task runs behind the detach task - live CSSStyleSheet 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // The replace task has no document (cssom.zig ReplaceTask): it
            // runs, and ends the sheet's keep, after the detach task queued
            // by the removal before it.
            try expectCollected("CSSStyleSheet", "", "new w0.CSSStyleSheet().replace('a { color: red }');");
        }
    }.f);
}

test "ka1 RED: AbortSignal.timeout() made in a detached frame realm is collected - live AbortSignal 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // Its document is gone: HTML "run steps after a timeout" waits for
            // a document fully active again, which never comes, so nothing is
            // armed and nothing holds the signal ([ruling keepaudit1-7] (a)).
            // At main a timer on the realm's own timer held it until it fired.
            try expectCollectedAfterDetach("AbortSignal", "fw.AbortSignal.timeout(0);");
        }
    }.f);
}

test "ka1 RED: AbortSignal.timeout(1e9) made in a frame just removed is collected, and the loop goes idle - live AbortSignal 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // Called after the removal destroyed the document, before its
            // realm's detach: no timer is armed, so the loop settles at once.
            try expectCollected("AbortSignal", "", "w0.AbortSignal.timeout(1e9);");
        }
    }.f);
}

test "ka1 RED: a removed frame's AbortSignal.timeout() whose timer would fire only much later is collected - live AbortSignal 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // HTML "run steps after a timeout" waits until the Window's
            // document "has been fully active for a further milliseconds": a
            // destroyed document never is, so the steps never run, and the
            // timer goes with the document (the loop settles at once).
            try expectCollected("AbortSignal", "w0.AbortSignal.timeout(1e9);", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's IntersectionObserver whose only target was collected is collected - live IntersectionObserver 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // Its keep ends when its target's teardown reaches it
            // (IntersectionObserver targetDestroyed): after the detach.
            try expectCollected("IntersectionObserver", "new w0.IntersectionObserver(() => {}).observe(w0.document.createElement('div'));", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's ReadableStream whose pull never settles is collected - live ReadableStream 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // The pull reaction's hold ends when the collector takes its
            // promise and the reaction is dropped: after the detach.
            try expectCollected("ReadableStream", "new w0.ReadableStream({ pull() { return new Promise(() => {}); } }).getReader().read();", "");
        }
    }.f);
}

test "ka1 RED: a disconnected details element of a detached frame realm whose toggle task was dropped is collected - live HTMLDetailsElement 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // A node's keep (node_wrappers' keep table): the toggle task's
            // hold, taken in the detached realm and ended when the task is
            // dropped with the gone document.
            try expectCollectedAfterDetach("HTMLDetailsElement", "const d = fw.document.createElement('details'); d.open = true;");
        }
    }.f);
}

// ============================================================================
// REDs, NEVER: no release was left once the document was destroyed
// ============================================================================

test "ka1 RED: a removed frame's FileReader with a read in flight is collected - live FileReader 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try expectCollected("FileReader", "new w0.FileReader().readAsText(new w0.Blob(['x']));", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's open RTCPeerConnection is collected - live RTCPeerConnection 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try expectCollected("RTCPeerConnection", "new w0.RTCPeerConnection();", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's ViewTransition in flight is collected - live ViewTransition 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try expectCollected("ViewTransition", "w0.document.startViewTransition(() => {});", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's ResizeObserver observing an element nothing reaches is collected - live ResizeObserver 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try expectCollected("ResizeObserver", "new w0.ResizeObserver(() => {}).observe(w0.document.createElement('div'));", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's ResizeObserver observing an element of the held frame document is collected - live ResizeObserver 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            try expectCollected("ResizeObserver", "new w0.ResizeObserver(() => {}).observe(w0.document.documentElement);", "");
        }
    }.f);
}

test "ka1 RED: a removed frame's ResizeObserver observing an element of the live parent document is collected - live ResizeObserver 0 after gc, the frame's Window held" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            // Its realm is gone: no document runs it again (the parent's
            // runs the observers of its own realm), as Blink never delivers
            // to an observer of a destroyed context.
            try expectCollected("ResizeObserver", "new w0.ResizeObserver(() => {}).observe(document.body);", "");
        }
    }.f);
}

// ============================================================================
// GUARDs: what an attached realm keeps is unchanged
// ============================================================================

test "ka1 GUARD: a live frame's open RTCPeerConnection nobody references is kept while its frame is attached" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, frame_script ++ "new w0.RTCPeerConnection(); w0 = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            // Open, it keeps itself (its pending activity) for its realm's
            // life, as Blink's does until close() or ContextDestroyed.
            try testing.expectEqual(@as(usize, 1), liveOf(browser, "RTCPeerConnection"));
        }
    }.f);
}

test "ka1 RED: a removed frame's open RTCPeerConnection the parent holds is closed by its document's unloading cleanup - signalingState and connectionState read closed" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, frame_script ++ "globalThis.pc = new w0.RTCPeerConnection(); f.remove(); f = null; w0 = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            // WebRTC "RTCPeerConnection Interface", Operation: "As one of the unloading document cleanup
            // steps ... close the connection with connection and the value
            // true" - disappear: no event fires.
            try expectPage(browser, "pc.signalingState + ' ' + pc.connectionState", "closed closed");
        }
    }.f);
}

test "ka1 RED: a removed frame's FileReader the parent holds reads done, its read ended with its document" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, frame_script ++ "globalThis.heard = 0; globalThis.reader = new w0.FileReader(); reader.onload = reader.onloadend = () => { heard++; }; reader.readAsText(new w0.Blob(['x'])); f.remove(); f = null; w0 = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            // Blink FileReader::ContextDestroyed -> Terminate (DONE) and
            // WebKit FileReader::stop() (`m_state = DONE`): the read ends
            // with its document, its result null, and no event fires.
            try expectPage(browser, "reader.readyState + ' ' + reader.result + ' ' + heard", "2 null 0");
        }
    }.f);
}

test "ka1 RED: a removed frame's document the parent holds has no active view transition once destroyed" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, frame_script ++ "globalThis.vt = w0.document.startViewTransition(() => {}); globalThis.wasActive = w0.document.activeViewTransition === vt; f.remove(); f = null; w0 = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            // Blink ViewTransition::ContextDestroyed, WebKit
            // ViewTransition::stop() and Gecko Document::Destroy() all clear
            // a destroyed document's transition.
            try expectPage(browser, "wasActive + ' ' + (fw.document.activeViewTransition === null)", "true true");
        }
    }.f);
}

test "ka1 GUARD: a worker's FileReader whose worker closes mid-read goes with the worker - live FileReader 0 after gc" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            // The read's tasks are queued on the worker's own loop, and the
            // worker closes in the same task: its end runs the unloading
            // cleanup steps on its own thread (unloading_cleanup.runWorkerEnd),
            // which reach only its own realm's readers.
            try run(browser, "globalThis.heard = 0;" ++
                "{ const src = \"new FileReader().readAsText(new Blob(['x'])); postMessage(1); close();\";" ++
                "  const w = new Worker('data:text/javascript,' + encodeURIComponent(src)); w.onmessage = () => { heard++; }; }");
            try loop_settle.settle(browser);
            try collect(browser);
            try expectPage(browser, "heard", "1");
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "FileReader"));
        }
    }.f);
}

test "ka1 GUARD: AbortSignal.timeout() in a dedicated worker still aborts" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            // A worker's global keeps its own timers (its realm's timer,
            // whose clock stands still while the worker is suspended), not a
            // Window's map: the signal still times out there.
            try run(browser, "globalThis.heard = '';" ++
                "{ const src = \"AbortSignal.timeout(10).onabort = (e) => postMessage(e.target.reason.name);\";" ++
                "  const w = new Worker('data:text/javascript,' + encodeURIComponent(src)); w.onmessage = (e) => { heard = e.data; }; globalThis.w = w; }");
            // Wait for the condition, not a time (a running worker keeps the
            // loop from going idle): bounded by loop_settle's net.
            const realm = browser.getRealm() orelse return error.NoRealm;
            var waited_ms: u64 = 0;
            while (waited_ms < loop_settle.bound_ms) : (waited_ms += 10) {
                const text = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = "heard" }, "", null, testing.allocator, .{ .report = logReporter });
                defer testing.allocator.free(text);
                if (text.len != 0) break;
                _ = try browser.runEventLoopBlocking(10);
            }
            try expectPage(browser, "heard", "TimeoutError");
            try run(browser, "w.terminate(); w = null;");
            try loop_settle.settle(browser);
        }
    }.f);
}

/// How many FileReaders `browser`'s page realm lists as reading (the realm's
/// `file_reader_reads` list, which its global's teardown walks).
fn readsListed(browser: *browser_mod.Browser) !usize {
    const page = browser.current_context orelse return error.NoPage;
    const realm = page.realm orelse return error.NoRealm;
    return realm.objects(.file_reader_reads).items.len;
}

test "ka1 RED (cost): a FileReader is on its realm's list only while a read is in flight - listed at the read, off it when the read ends, is aborted, or a reader reads again" {
    // The cost pair at 983070773 read blob.filereader-memory's instructions
    // 1.145: a reader stayed listed from its first read until its teardown,
    // so the list grew with every reader the collector had not taken yet,
    // and each teardown's forgetObject scanned it - quadratic in the readers
    // a page makes between collections. The global's teardown needs only
    // the reads in flight.
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, "globalThis.heard = 0; globalThis.readers = [0, 1, 2].map(() => { const r = new FileReader(); r.onloadend = () => { heard++; }; r.readAsText(new Blob(['x'])); return r; });");
            // Three reads in flight: their tasks are queued, none has run.
            try testing.expectEqual(@as(usize, 3), try readsListed(browser));
            try loop_settle.settle(browser);
            // Ended: the readers live on (script holds them), unlisted.
            try expectPage(browser, "heard + ' ' + readers.map((r) => r.readyState).join()", "3 2,2,2");
            try testing.expectEqual(@as(usize, 0), try readsListed(browser));
            // Read again, then abort one: listed while reading, off once aborted.
            try run(browser, "readers[0].readAsText(new Blob(['y'])); readers[1].readAsText(new Blob(['z']));");
            try testing.expectEqual(@as(usize, 2), try readsListed(browser));
            try run(browser, "readers[1].abort();");
            try testing.expectEqual(@as(usize, 1), try readsListed(browser));
            try loop_settle.settle(browser);
            try expectPage(browser, "readers[0].result + ' ' + readers[1].result", "y null");
            try testing.expectEqual(@as(usize, 0), try readsListed(browser));
        }
    }.f);
}

test "ka1 GUARD: a live frame's FileReader read runs to its end and the reader is collected" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, frame_script ++ "globalThis.heard = ''; { const r = new w0.FileReader(); r.onload = () => { heard = r.result; }; r.readAsText(new w0.Blob(['x'])); } w0 = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            try expectPage(browser, "heard", "x");
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "FileReader"));
        }
    }.f);
}

test "ka1 GUARD: a removed frame's objects nobody holds go with its realm - no Window held, nothing left and no unmatched release" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try run(browser, "globalThis.f = document.body.appendChild(document.createElement('iframe'));" ++
                "{ const w = f.contentWindow;" ++
                "  new w.FileReader().readAsText(new w.Blob(['x']));" ++
                "  new w.RTCPeerConnection();" ++
                "  w.document.startViewTransition(() => {});" ++
                "  w.AbortSignal.timeout(0);" ++
                "  new w.CSSStyleSheet().replace('a {}'); }" ++
                "f.remove(); f = null;");
            try loop_settle.settle(browser);
            try collect(browser);
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "FileReader"));
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "RTCPeerConnection"));
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "ViewTransition"));
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "AbortSignal"));
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "CSSStyleSheet"));
            // The page's own Window alone.
            try testing.expectEqual(@as(usize, 1), liveOf(browser, "Window"));
        }
    }.f);
}

// ============================================================================
// GUARD: a page the back/forward cache keeps is not destroyed
// ============================================================================
//
// [ruling keepaudit1-6]: AbortSignal.timeout()'s timer is cancelled at its
// global's end (a global teardown step), never at a document's unload - a
// page the back/forward cache keeps is not destroyed, and its timer still
// fires once it is shown again (HTML "run steps after a timeout" counts the
// document's fully active time). The fixture is bfb_cache_test.zig's: a
// noopener popup on a loopback server through the Browser's proxy, on the
// testing platform's virtual clock.

const runtime = @import("runtime");
const dom = @import("dom");
const html = @import("html");
const http = @import("module1_http_server.zig");

const bf_host_url = "http://ka1.test/host.html";

const bf_routes = [_]http.Route{
    .{ .path = "/signal.html", .content_type = "text/html", .body = "<!doctype html><title>signal</title><script>" ++
        "var aborted = 0, hidden = 0, shown = 0, armedAt = 0;" ++
        "addEventListener('pagehide', e => { if (e.persisted) hidden = performance.now(); });" ++
        "addEventListener('pageshow', e => { if (e.persisted) shown = performance.now(); });" ++
        "function arm(ms) { armedAt = performance.now(); AbortSignal.timeout(ms).onabort = () => { aborted = performance.now(); }; }" ++
        "</script>" },
    .{ .path = "/next.html", .content_type = "text/html", .body = "<!doctype html><title>next</title>" },
};

const BfFixture = struct {
    server: *http.Server,
    browser: *browser_mod.Browser,
    proxy_buf: [64]u8 = undefined,

    fn start(self: *BfFixture) !void {
        self.server = try http.Server.start(testing.allocator, &bf_routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try browser_mod.Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
            .platform = .{ .virtual_clock = true },
            .enable_test_utils = true,
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(bf_host_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML("<!doctype html><p>host", .{ .base_url = bf_host_url });
    }

    fn stop(self: *BfFixture) void {
        self.browser.deinit();
        self.server.stop();
    }

    fn turn(self: *BfFixture, ms: u64) !void {
        _ = try self.browser.runEventLoopBlocking(ms);
    }

    fn advance(self: *BfFixture, ms: u64) !void {
        const state = self.browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
        const browser_platform = state.browser orelse return error.NoPlatformState;
        @import("platform").adapter.advanceClock(browser_platform, ms * std.time.ns_per_ms);
    }

    fn cached(self: *BfFixture) usize {
        const cache = self.browser.scope.existing(browser_mod.back_forward_cache.BackForwardCache) orelse return 0;
        return cache.count();
    }

    /// The Browser's one top-level browsing context besides the host page's.
    fn popup(self: *BfFixture) ?*html.BrowsingContext {
        const realm = self.browser.getRealm() orelse return null;
        const navigables = dom.browser_state.navigablesOf(realm) orelse return null;
        const record = realm.getRealm() orelse return null;
        const host_window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
        const host_bc = dom.browser_state.browsingContextOf(host_window);
        for (navigables.contexts()) |bc| {
            if (bc.parent != null or bc.orphaned or bc.is_closed) continue;
            if (host_bc != null and bc == host_bc.?) continue;
            return bc;
        }
        return null;
    }

    fn shows(bc: *html.BrowsingContext, comptime path: []const u8) !bool {
        const realm = bfRealm(bc) orelse return false;
        const answer = try bfEval(realm, "document.readyState === 'complete' && location.pathname === '" ++ path ++ "'");
        defer testing.allocator.free(answer);
        return std.mem.eql(u8, answer, "true");
    }

    fn openPopup(self: *BfFixture, comptime path: []const u8) !*html.BrowsingContext {
        const opened = try self.browser.evaluateScript("window.open('http://ka1.test" ++ path ++ "', '_blank', 'noopener')");
        opened.release();
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            if (self.popup()) |bc| if (try shows(bc, path)) return bc;
            try self.turn(10);
        }
        return error.TimedOut;
    }

    fn goTo(self: *BfFixture, bc: *html.BrowsingContext, comptime source: []const u8, comptime path: []const u8) !void {
        const realm = bfRealm(bc) orelse return error.NoRealm;
        const ran = try bfEval(realm, source);
        testing.allocator.free(ran);
        var turns: usize = 0;
        while (turns < 500) : (turns += 1) {
            try self.turn(10);
            if (try shows(bc, path)) {
                try self.turn(20);
                return;
            }
        }
        return error.TimedOut;
    }
};

fn bfRealm(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn bfEval(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

test "ka1 GUARD: AbortSignal.timeout() in a page the back/forward cache keeps still aborts after the page is shown again" {
    // The virtual clock is the testing platform's (tests/html builds with it).
    if (comptime !std.mem.eql(u8, @import("platform").name, "testing")) return error.SkipZigTest;
    var fixture: BfFixture = undefined;
    try fixture.start();
    defer fixture.stop();
    const bc = try fixture.openPopup("/signal.html");
    const realm = bfRealm(bc).?;
    const armed = try bfEval(realm, "arm(300); String(armedAt)");
    testing.allocator.free(armed);
    // Left by a navigation: kept, not destroyed - no global teardown step ran.
    try fixture.goTo(bc, "location.href = '/next.html'", "/next.html");
    try testing.expectEqual(@as(usize, 1), fixture.cached());
    try fixture.advance(500);
    try fixture.turn(20);
    try fixture.goTo(bc, "history.back()", "/signal.html");
    try testing.expectEqual(realm, bfRealm(bc).?);
    var turns: usize = 0;
    while (turns < 5000) : (turns += 1) {
        const fired = try bfEval(realm, "String(aborted > 0)");
        defer testing.allocator.free(fired);
        if (std.mem.eql(u8, fired, "true")) break;
        try fixture.turn(10);
    }
    const timing = try bfEval(realm, "'aborted ' + (aborted > 0) + ', armed ' + armedAt + ', hidden ' + hidden + ', shown ' + shown + ', aborted at ' + aborted");
    defer testing.allocator.free(timing);
    if (!std.mem.startsWith(u8, timing, "aborted true")) {
        std.debug.print("bfcache AbortSignal.timeout: {s}\n", .{timing});
        return error.TestUnexpectedResult;
    }
    // HTML "run steps after a timeout" step 4.1: 300 ms of the document's
    // fully active time, "not necessarily consecutively" - the 500 ms it
    // spent cached do not count, and it aborted after it was shown again.
    const fully_active = try bfEval(realm, "String(shown - hidden >= 500 && aborted > shown && (hidden - armedAt) + (aborted - shown) >= 300)");
    defer testing.allocator.free(fully_active);
    if (!std.mem.eql(u8, fully_active, "true")) {
        std.debug.print("bfcache AbortSignal.timeout: {s}\n", .{timing});
        return error.TestUnexpectedResult;
    }
}
