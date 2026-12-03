//! Lane queuetask1 batch 1: the scripting, lifecycle and style tasks HTML
//! queues as global or element tasks name their global (runtime.global_tasks),
//! so a task of a frame removed before it runs is dropped - "destroy a
//! document" step 5 removes the tasks whose document is the destroyed one,
//! and a task whose document is not fully active never runs (HTML 8.1.7.1).
//! Each case starts the step in a frame, then removes the frame in the same
//! task; its handler counts in the host page through a function the host
//! made. Each has a control that keeps the frame and sees the handler run.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
const page_url = "http://qt1-scripting.test/page.html";

/// A frame with no policy, and one whose Content Security Policy forbids
/// eval() (script-src without 'unsafe-eval').
const plain_frame = "<iframe id=f srcdoc='<p>frame'></iframe>";
const csp_frame = "<iframe id=f srcdoc=\"<meta http-equiv=Content-Security-Policy content=&quot;script-src 'unsafe-inline'&quot;><p>frame\"></iframe>";

fn truthy(browser: *Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn waitFor(browser: *Browser, source: []const u8) !void {
    var turns: usize = 0;
    while (turns < 1000) : (turns += 1) {
        if (try truthy(browser, source)) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

/// Load a page with `frame`, run `steps` with `f` (the iframe), `d` (its
/// document) and `w` (its window) in scope - then remove the frame in the
/// same task when `remove` - and settle: how many times the handler ran
/// ("hits", which the host page counts), 0, 1 or "more".
fn handlerRuns(comptime frame: []const u8, comptime steps: []const u8, remove: bool) !u32 {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>var hits = 0;</script>" ++ frame, .{ .base_url = page_url });
    try waitFor(browser, "document.getElementById('f').contentDocument?.readyState === 'complete' && !!document.getElementById('f').contentDocument.body");
    const script = "{ const f = document.getElementById('f'); const d = f.contentDocument; const w = f.contentWindow; " ++ steps ++ " }";
    const ran = try browser.evaluateScript(script);
    ran.release();
    if (remove) {
        const removed = try browser.evaluateScript("document.getElementById('f').remove()");
        removed.release();
    }
    try loop_settle.settle(browser);
    if (try truthy(browser, "hits === 0")) return 0;
    if (try truthy(browser, "hits === 1")) return 1;
    return 2;
}

// HTML 4.12.1.1 "prepare the script element" step 33.1: an empty src
// attribute - "queue an element task on the DOM manipulation task source
// given el to fire an event named error at el".
const script_error = "const s = d.createElement('script'); s.src = ''; s.onerror = () => { hits++; }; d.body.append(s);";

test "a script element's error event task of a removed frame is dropped" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, script_error, true));
}

test "control: a script element's error event task of a frame runs" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, script_error, false));
}

// HTML 8.1.4.7 "notify about rejected promises" step 4: "queue a global task
// on the DOM manipulation task source given global" to fire
// unhandledrejection.
const unhandled_rejection = "w.onunhandledrejection = (e) => { e.preventDefault(); hits++; }; w.eval('Promise.reject(1)');";

test "an unhandledrejection task of a removed frame is dropped" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, unhandled_rejection, true));
}

test "control: an unhandledrejection task of a frame runs" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, unhandled_rejection, false));
}

// HostLoadImportedModule (HTML 8.1.6.7.3): import() fetches a single
// imported module script, whose completion is a fetch task - a global task
// on the networking task source given the settings object's global.
const dynamic_import = "w.hit = () => { hits++; }; w.eval(\"import('data:text/javascript,hit()')\");";

test "an import() of a removed frame never evaluates its module" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, dynamic_import, true));
}

test "control: an import() of a frame evaluates its module" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, dynamic_import, false));
}

// HTML 4.12.1.1 "prepare the script element" step 36, inline module: the
// graph's completion marks the element ready from "an element task on the
// networking task source given el".
const inline_module = "w.hit = () => { hits++; }; const s = d.createElement('script'); s.type = 'module'; s.textContent = 'hit()'; d.body.append(s);";

test "an inline module script of a removed frame never runs" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, inline_module, true));
}

test "control: an inline module script of a frame runs" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, inline_module, false));
}

// HTML 13.2.7 "the end" step 11, after document.close(): "queue a global
// task on the DOM manipulation task source given the Document's relevant
// global object" to fire load at the Window.
const close_load = "d.open(); w.onload = () => { hits++; }; d.write('<p>written'); d.close();";

test "the load event task document.close() queues in a removed frame is dropped" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, close_load, true));
}

test "control: the load event task document.close() queues in a frame runs" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, close_load, false));
}

// CSSOM 6.1.2 replace(): the in-parallel steps resolve the promise from a
// global task on the DOM manipulation task source given the sheet's relevant
// global (HTML 2.1.1 "Dealing with the event loop from other specifications").
const sheet_replace = "const sheet = new w.CSSStyleSheet(); sheet.replace('p { color: green }').then(() => { hits++; });";

test "a CSSStyleSheet.replace() of a removed frame never settles" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(plain_frame, sheet_replace, true));
}

test "control: a CSSStyleSheet.replace() of a frame settles" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(plain_frame, sheet_replace, false));
}

// CSP 5.5 "report a violation" step 3: "queue a task" to fire
// securitypolicyviolation - a global task given the violation's global.
const csp_violation = "d.addEventListener('securitypolicyviolation', () => { hits++; }); try { w.eval('1'); } catch (e) {}";

test "a securitypolicyviolation task of a removed frame is dropped" {
    try testing.expectEqual(@as(u32, 0), try handlerRuns(csp_frame, csp_violation, true));
}

test "control: a securitypolicyviolation task of a frame runs" {
    try testing.expectEqual(@as(u32, 1), try handlerRuns(csp_frame, csp_violation, false));
}

// A worker's global task has no document: always runnable on its loop
// (HTML 8.1.7.1, "null for tasks that are not in a window event loop").
test "a dedicated worker's unhandledrejection task runs" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>var heard = []; const worker = new Worker(URL.createObjectURL(new Blob([\"onunhandledrejection = (e) => { e.preventDefault(); postMessage('heard'); }; Promise.reject(1);\"]))); worker.onmessage = (e) => { heard.push(e.data); };</script>", .{ .base_url = page_url });
    try waitFor(browser, "heard.length === 1");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "heard.join() === 'heard'"));
}
