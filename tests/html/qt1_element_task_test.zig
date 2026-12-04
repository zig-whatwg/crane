//! Lane queuetask1 batch 2, [ruling queuetask1-3]: an element task names the
//! relevant global of the element's NODE DOCUMENT (dom.element_tasks), as
//! Chrome and Safari key it - Blink posts to the element's document's task
//! runner, WebKit queues on the element's document's event loop - where the
//! HTML text and Firefox name the element's own relevant global. So:
//!   - an element of a document with no browsing context (createHTMLDocument,
//!     DOMParser) has its tasks run: that document's relevant global is its
//!     creator's Window, fully active (all three browsers);
//!   - an element made in this document, moved into a frame's document, and
//!     the frame then removed, has its tasks dropped: the frame's Window is
//!     gone (Chrome and Safari; Firefox runs them);
//!   - canvas.toBlob is the exception all three browsers make: its callback
//!     runs given the canvas's own relevant global.
//! Each expectation is the browsers' answer from a probe of the same steps
//! (Chrome 157 and 158, Firefox 161, Safari 27.0; 2026-12-03).
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;
const page_url = "http://qt1-element.test/page.html";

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

/// Load a page with a srcdoc frame `f`, wait for the frame's load event (its
/// initial about:blank is complete already, and replaced), run `steps` with
/// `f` and `hit` (counts in the host page) in scope, and settle: how many
/// times `hit` ran, 0, 1 or "more".
fn hits(comptime steps: []const u8) !u32 {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>var hits = 0; var frameLoaded = false; const hit = () => { hits++; };</script><iframe id=f srcdoc='<p>frame'></iframe><script>document.getElementById('f').addEventListener('load', () => { frameLoaded = true; }, { once: true });</script>", .{ .base_url = page_url });
    try waitFor(browser, "frameLoaded && document.getElementById('f').contentDocument.URL === 'about:srcdoc'");
    const ran = try browser.evaluateScript("{ const f = document.getElementById('f'); " ++ steps ++ " }");
    ran.release();
    try loop_settle.settle(browser);
    if (try truthy(browser, "hits === 0")) return 0;
    if (try truthy(browser, "hits === 1")) return 1;
    return 2;
}

/// A document with no browsing context, made by this page.
const windowless = "const d = document.implementation.createHTMLDocument('windowless');";

// HTML 4.12.5 toBlob() step 4.2: "queue an element task on the canvas blob
// serialization task source given the canvas element" (C/F/S: 1/1/1).
test "a windowless document's canvas.toBlob() calls back" {
    try testing.expectEqual(@as(u32, 1), try hits(windowless ++ " const c = d.createElement('canvas'); c.width = c.height = 4; d.body.append(c); c.toBlob(hit);"));
}

// HTML 4.11.4 "queue a dialog toggle event task" step 2: an element task
// (C/F/S: 1/1/0).
test "a windowless document's dialog.show() fires toggle" {
    try testing.expectEqual(@as(u32, 1), try hits(windowless ++ " const g = d.createElement('dialog'); d.body.append(g); g.addEventListener('toggle', hit); g.show();"));
}

// HTML 4.11.1 "queue a details toggle event task" step 2 (C/F/S: 1/1/1).
test "a windowless document's details fires toggle" {
    try testing.expectEqual(@as(u32, 1), try hits(windowless ++ " const e = d.createElement('details'); d.body.append(e); e.addEventListener('toggle', hit); e.open = true;"));
}

// HTML 4.10.20: select() queues "an element task on the user interaction
// task source given the element to fire an event named select" (C/F/S: 0/1/1).
test "a windowless document's input.select() fires select" {
    try testing.expectEqual(@as(u32, 1), try hits(windowless ++ " const i = d.createElement('input'); i.value = 'abc'; d.body.append(i); i.addEventListener('select', hit); i.select();"));
}

/// An element made in this document and moved into the frame's: its node
/// document is the frame's, its relevant global this page's Window.
fn adopted(comptime tag: []const u8, comptime steps: []const u8) []const u8 {
    return "const e = document.createElement('" ++ tag ++ "'); f.contentDocument.body.append(e); " ++ steps ++ " f.remove();";
}

// The details toggle task of an element adopted into a frame that is then
// removed (C/F/S: 0/1/0). This and the next three adopted cases are GUARDS,
// not reds: an element task whose only effect is an event at its element
// cannot be told dropped from run by a listener, as DOM inner invoke steps
// 2.6-2.8 skip every listener when "targetGlobal" - the current target's node
// document's relevant global - is a Window whose associated Document is not
// fully active (whatwg/dom#1084; EventTarget.globalsFullyActive). Before
// [ruling queuetask1-3] Crane reached the browsers' answer there; now the
// task's document drops it first.
test "an adopted details element's toggle task is dropped with its node document's frame" {
    try testing.expectEqual(@as(u32, 0), try hits(adopted("details", "e.addEventListener('toggle', hit); e.open = true;")));
}

// (C/F/S: 0/1/0)
test "an adopted dialog's toggle task is dropped with its node document's frame" {
    try testing.expectEqual(@as(u32, 0), try hits(adopted("dialog", "e.addEventListener('toggle', hit); e.show();")));
}

// (C/F/S: 0/1/0)
test "an adopted input's select task is dropped with its node document's frame" {
    try testing.expectEqual(@as(u32, 0), try hits(adopted("input", "e.value = 'abc'; e.addEventListener('select', hit); e.select();")));
}

// The same two with the element kept by the page (a global names it): the
// element lives on after its node document's frame is removed - guards for
// the same reason (a listener sees nothing in either reading).
// Where nothing keeps the element (above), the removed frame's teardown also
// ends it, and its task finds none.
test "an adopted details element the page keeps has its toggle task dropped with its node document's frame" {
    try testing.expectEqual(@as(u32, 0), try hits(adopted("details", "globalThis.kept = e; e.addEventListener('toggle', hit); e.open = true;")));
}

test "an adopted input the page keeps has its select task dropped with its node document's frame" {
    try testing.expectEqual(@as(u32, 0), try hits(adopted("input", "globalThis.kept = e; e.value = 'abc'; e.addEventListener('select', hit); e.select();")));
}

// toBlob runs given the canvas's own relevant global, this page's Window
// (C/F/S: 1/1/1).
test "an adopted canvas's toBlob() still calls back when its node document's frame is removed" {
    try testing.expectEqual(@as(u32, 1), try hits(adopted("canvas", "e.width = e.height = 4; e.toBlob(hit);")));
}

// Tasks whose effect is no event at their element - a promise - can tell
// the two readings apart, so each payload of that kind is pinned to the
// browsers' answer (lane queuetask1's second probe, 2026-12-04):
// requestFullscreen()'s rejection (no user activation) for an element
// adopted into a frame that is then removed: Firefox 161 and Safari 27.0
// reject it, Chrome 157 drops it - queued given the element's own relevant
// global (html/fullscreen.zig).
test "an adopted element's requestFullscreen() still rejects when its node document's frame is removed (Firefox, Safari)" {
    try testing.expectEqual(@as(u32, 1), try hits(adopted("div", "globalThis.kept = e; e.requestFullscreen().then(hit, hit);")));
}

// A windowless document's element: all three reject.
test "a windowless document's element.requestFullscreen() rejects" {
    try testing.expectEqual(@as(u32, 1), try hits(windowless ++ " const e = d.createElement('div'); d.body.append(e); e.requestFullscreen().then(hit, hit);"));
}

// scrollIntoView()'s promise for an element adopted into a frame that is then
// removed: Chrome 157 - the one browser whose scrollIntoView() returns a
// promise - resolves it (dom/scroll_promises.zig).
test "an adopted element's scrollIntoView() promise still settles when its node document's frame is removed (Chrome)" {
    try testing.expectEqual(@as(u32, 1), try hits(adopted("div", "globalThis.kept = e; const p = e.scrollIntoView(); if (p) p.then(hit, hit);")));
}

// Controls: the same steps in this document.
test "control: this document's canvas.toBlob(), dialog toggle, details toggle and select run" {
    try testing.expectEqual(@as(u32, 1), try hits("const c = document.createElement('canvas'); c.width = c.height = 4; document.body.append(c); c.toBlob(hit);"));
    try testing.expectEqual(@as(u32, 1), try hits("const g = document.createElement('dialog'); document.body.append(g); g.addEventListener('toggle', hit); g.show();"));
    try testing.expectEqual(@as(u32, 1), try hits("const e = document.createElement('details'); document.body.append(e); e.addEventListener('toggle', hit); e.open = true;"));
    try testing.expectEqual(@as(u32, 1), try hits("const i = document.createElement('input'); i.value = 'abc'; document.body.append(i); i.addEventListener('select', hit); i.select();"));
}
