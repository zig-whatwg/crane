//! GH #456, the Window case (lane win456, [ruling win456-3]): a realm's end ends the tasks queued given
//! its Window, and with them the keeps those tasks took on the Window, BEFORE the Window's wrapper record
//! leaves its cache.
//!
//! A scroll method called on a Window (window.scroll/scrollTo/scrollBy) returns a promise that a DOM
//! manipulation task settles. That task is queued given the Window's relevant global (dom.scroll_promises,
//! [ruling codegen1-5]), so the Window names it, and it keeps the Window with a TaskHold until it runs or is
//! dropped: one pending-activity keep, counted on the Window's wrapper record. A realm that ends with that
//! task still queued - its Browser's end, or the end of a removed frame's realm - took the Window's record
//! out of its cache first (context_manager.removeContextByKey: "Remove Window from wrapper cache FIRST to
//! prevent double-free"), with its count. Only after that did Window.deinitOwn discard the tasks the Window
//! names, so the settle task's drop released a keep that no record counted any more: "releasePlatformObject
//! on Window ... with no keepPlatformObjectAlive left to end". Lane win456 traced it in a four-Browser
//! real-site mix on main 350494eee (chat3, every collection global): the Window's keep from scrollTo,
//! then the unmatched release from TaskHold.release <- ElementTask.drop <- discardDocumentTasks, at the
//! same slot generation. The Window was never freed in between: an order in the realm's end, not a stale
//! pointer.
//!
//! Neither test collects anything. A realm the collector took is a different path (each of its keeps ends
//! with its records, and keep and release there are no-ops: tests/html/wrap456_collected_realm_release_test.zig).
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html is one process.

const std = @import("std");
const testing = std.testing;
const h = @import("tl1_pending_timer_helpers.zig");

fn browserEndsWithWindowSettleTask() !void {
    const page = try h.Page.open("<!doctype html><body><p>scroll</p></body>", "http://127.0.0.1:65533/start");
    // scrollTo queues the settle task given this Window, and the task keeps the Window. The event loop
    // never turns again, so the task is still queued when the Browser's end ends the page's realm. On
    // main, that end released the Window's keep after the Window's record had left its cache. The
    // release found no keep and logged an error, and this test failed.
    try page.run("globalThis.scrolled = scrollTo(0, 0);");
    page.close();
}

fn removedFrameEndsWithWindowSettleTask() !void {
    const page = try h.Page.open(
        "<!doctype html><body><iframe srcdoc=\"<!doctype html><body><p>frame</p><script>globalThis.ready = true;</script></body>\"></iframe></body>",
        "http://127.0.0.1:65533/start",
    );
    try page.run(
        \\globalThis.state = 'pending';
        \\globalThis.poll = setInterval(() => {
        \\  const w = document.querySelector('iframe').contentWindow;
        \\  if (w && w.ready) { state = 'loaded'; clearInterval(poll); }
        \\}, 5);
    );
    try page.waitForState("loaded");
    // The frame's Window queues its settle task, and the frame is removed in the same task: its document
    // is destroyed, and its realm stays detached, uncollected, until the Browser's end ends it. That end
    // ran with the settle task still queued, and released the frame Window's keep after its record had gone.
    try page.run(
        \\{
        \\  const frame = document.querySelector('iframe');
        \\  globalThis.frameWindow = frame.contentWindow;
        \\  globalThis.scrolled = frameWindow.scrollTo(0, 0);
        \\  frame.remove();
        \\}
    );
    page.close();
}

test "win456 RED: a Browser's end ends the Window's queued scroll settle task before the Window's record goes" {
    try h.onFreshThread(browserEndsWithWindowSettleTask);
}

test "win456 RED: a removed frame's realm ends its Window's queued scroll settle task before the Window's record goes" {
    try h.onFreshThread(removedFrameEndsWithWindowSettleTask);
}
