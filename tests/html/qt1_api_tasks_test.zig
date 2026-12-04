//! Lane queuetask1 batch 3: the network, storage and API tasks HTML and its
//! neighbours queue as global tasks name their global (runtime.global_tasks),
//! so a removed frame's task is dropped - where the browsers drop it. Only
//! effects that are no event can tell (listeners of a removed frame never
//! run: DOM inner invoke steps 2.6-2.8), so each case reads a promise or
//! state. Every expectation is the browsers' answer from a probe of the same
//! steps (Chrome 157, Safari 27.0, Firefox 161; 2026-12-04, a secure
//! context): C/S/F for the removed frame.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
/// A secure context (localhost is potentially trustworthy): cookieStore and
/// crypto.subtle are [SecureContext].
const page_url = "http://localhost/qt1-api.html";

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

/// Load a page with a srcdoc frame `f`, wait for the frame's load event,
/// run `steps` with `f`, `w` (its window) and `hit` in scope - removing the
/// frame in the same task when `remove` - settle, and answer `check`.
fn answer(comptime steps: []const u8, remove: bool, comptime check: []const u8) !bool {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>var hits = 0; var frameLoaded = false; const hit = () => { hits++; };</script><iframe id=f srcdoc='<p>frame'></iframe><script>document.getElementById('f').addEventListener('load', () => { frameLoaded = true; }, { once: true });</script>", .{ .base_url = page_url });
    try waitFor(browser, "frameLoaded && document.getElementById('f').contentDocument.URL === 'about:srcdoc'");
    const ran = try browser.evaluateScript("{ const f = document.getElementById('f'); const w = f.contentWindow; " ++ steps ++ " }");
    ran.release();
    if (remove) {
        const removed = try browser.evaluateScript("document.getElementById('f').remove()");
        removed.release();
    }
    try loop_settle.settle(browser);
    return truthy(browser, check);
}

// File API 6.2 read operation steps 10.x: "queue a task" (a global task given
// the reader's relevant global) sets the result and fires load. Removed
// frame: result null / null / "abc" (Chrome and Safari drop the task).
const file_reader = "globalThis.reader = new w.FileReader(); reader.readAsText(new w.Blob(['abc']));";

test "a FileReader of a removed frame keeps a null result" {
    try testing.expect(try answer(file_reader, true, "reader.result === null"));
}

test "control: a FileReader of a frame reads its blob" {
    try testing.expect(try answer(file_reader, false, "reader.result === 'abc'"));
}

// Cookie Store 3.1 get(): its promise settles from in-parallel steps through
// a global task given the store's relevant global. Removed frame: none /
// resolved / none (Chrome and Firefox drop it).
const cookie_get = "w.cookieStore.get('qt1').then(hit, hit);";

test "a cookieStore.get() of a removed frame stays pending" {
    try testing.expect(try answer(cookie_get, true, "hits === 0"));
}

test "control: a cookieStore.get() of a frame settles" {
    try testing.expect(try answer(cookie_get, false, "hits === 1"));
}

// WebCrypto digest(): "queue a global task on the crypto task source given
// realm's global object" to resolve - but a removed frame's digest resolves
// in Chrome, Safari and Firefox alike, so its task names no document
// (src/webcrypto/tasks.zig states it).
const digest = "w.crypto.subtle.digest('SHA-256', new w.Uint8Array([1, 2, 3])).then(hit, hit);";

test "a crypto.subtle.digest() of a removed frame still resolves, as in Chrome, Safari and Firefox" {
    try testing.expect(try answer(digest, true, "hits === 1"));
}

test "control: a crypto.subtle.digest() of a frame resolves" {
    try testing.expect(try answer(digest, false, "hits === 1"));
}
