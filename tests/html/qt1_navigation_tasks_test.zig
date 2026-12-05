//! Lane queuetask1 batch 4: navigation's global tasks name the Window they
//! are given (runtime.global_tasks), so a removed frame's task is dropped
//! where the browsers drop it. Only effects that are no event can tell
//! (listeners of a removed frame never run: DOM inner invoke steps 2.6-2.8),
//! so each case reads script that ran or a promise. Every expectation is the
//! browsers' answer from a probe of the same steps (Chrome 157, Safari 27.0,
//! Firefox 161; 2026-12-04): C/S/F for the removed frame.
//!
//! The javascript: URL case is a guard, not a red: it passes at main too
//! (red run at c9f87251e), where the frame's navigation ticket goes stale
//! as well; the global task makes the drop the spec's. A
//! traverseTo() case was dropped as a test bug - navigate('#a') in a srcdoc
//! frame resolves against the parent's URL, so it was a cross-document
//! navigation, not a same-document traversal. The other navigation tasks
//! are guarded by the WPT navigation and history directories.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
const page_url = "http://qt1-navigation.test/page.html";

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

fn run(browser: *Browser, source: []const u8) !void {
    const held = try browser.evaluateScript(source);
    held.release();
}

fn start(frame: []const u8) !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(frame, .{ .base_url = page_url });
    return browser;
}

// HTML 7.4.2.2 navigate step 21.2 (a javascript: URL): "queue a global task on
// the navigation and traversal task source given navigable's active window"
// to run the URL. A frame with no src (its initial about:blank: a srcdoc
// frame would ignore src) removed in the same task: none / none / none.
fn javascriptUrlRuns(remove: bool) !bool {
    const browser = try start("<!doctype html><script>var hits = 0; globalThis.jshit = () => { hits++; };</script><iframe id=f></iframe>");
    defer browser.deinit();
    try waitFor(browser, "!!document.getElementById('f').contentDocument");
    try run(browser, "document.getElementById('f').src = 'javascript:parent.jshit()';");
    if (remove) try run(browser, "document.getElementById('f').remove()");
    try loop_settle.settle(browser);
    return truthy(browser, "hits === 1");
}

test "a javascript: URL navigation of a removed frame never runs" {
    try testing.expect(!try javascriptUrlRuns(true));
}

test "control: a javascript: URL navigation of a frame runs" {
    try testing.expect(try javascriptUrlRuns(false));
}
