//! HTML 8.1.7.3 steps 2.4 and 4.4 from the window event loop (lane loop1):
//! every task with a document records its start and end time (Long
//! Animation Frames §3.2.1 "record task start time" / "record task end
//! time"), so a frame's timing starts in production - lane rend1 called
//! "record task start time" only from its test, and steps 20 and 21 never
//! ran on a real page. A long frame (50 ms or more) is then completed by
//! step 21 ("mark paint timing") when a rendering update follows, or by the
//! task's end (§3.2.1 step 7) when none is coming.
//!
//! The completed frames are read from dom.frame_timing (the timeline entry
//! and its bindings are lane loaf1's).
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loop1-loaf.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn documentOf(browser: *browser_mod.Browser) !*runtime.Instance {
    const held = try browser.evaluateScript("document");
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>globalThis.done = false; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };</script>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

test "a 60 ms task with no rendering update coming completes a long animation frame at its end" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    _ = try browser.evaluateScript("setTimeout(() => { busy(60); done = true; }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    try testing.expect(dom.frame_timing.completedFrames(document).len > before);
}

test "a short task completes no frame" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    _ = try browser.evaluateScript("setTimeout(() => { done = true; }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    try testing.expectEqual(before, dom.frame_timing.completedFrames(document).len);
}

test "a 60 ms task followed by a rendering update completes its frame at the update (steps 20 and 21)" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const document = try documentOf(browser);
    const before = dom.frame_timing.completedFrames(document).len;

    // The task asks for a frame, so a rendering update is coming when it
    // ends: the frame stays open until steps 20 and 21.
    _ = try browser.evaluateScript("setTimeout(() => { requestAnimationFrame(() => { done = true; }); busy(60); }, 0);");
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "done"));
    const frames = dom.frame_timing.completedFrames(document);
    try testing.expect(frames.len > before);
    // Completed at the rendering update: it has the update's start.
    try testing.expect(frames[frames.len - 1].update_the_rendering_start_time_ns != 0);
}
