//! Long Animation Frames §3.2.1 for the tasks the user agent runs that name
//! a document (lane loaf1):
//! - An input event is a task of its own on the user interaction task
//!   source, its document the hit target's node document: "record task
//!   start time" before it and "record task end time" after it (HTML
//!   8.1.7.3 steps 2.4 and 4.4), so its time is one of its frame's task
//!   durations even while an earlier task's frame waits for its rendering
//!   update - where the fire-an-event pseudo-task (start recording task time
//!   if needed step 3) records nothing. Blink brackets every main-thread
//!   task the same way (AnimationFrameTimingMonitor::WillProcessTask /
//!   OnTaskCompleted).
//! - requestIdleCallback's task is "a global task on the idle-task task
//!   source given window": its document is the window's associated
//!   Document, so a frame that ends with it (record task end time step 8.4)
//!   is that document's entry, whichever realm made the callback.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const platform = @import("platform");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loaf1-input.test/page.html";

const busy_script =
    \\<script>globalThis.done = false; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };</script>
;

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn platformObject(browser: *browser_mod.Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

fn loadPage(browser: *browser_mod.Browser, body: []const u8) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    const markup = try std.mem.concat(testing.allocator, u8, &.{ "<!doctype html>", busy_script, body });
    defer testing.allocator.free(markup);
    try context.loadHTML(markup, .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

/// Fails showing what `source` evaluated to when it is not `expected`.
fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

/// The completed frame since `before`, queued to `document`, with an
/// event-listener script named `name`, if there is one.
fn frameWithListener(document: *runtime.Instance, before: usize, name: []const u8) ?dom.frame_timing.CompletedFrame {
    const frames = dom.frame_timing.completedFrames(document);
    for (frames[@min(before, frames.len)..]) |frame| {
        if (!frame.document.isLive() or frame.document.instance != document) continue;
        for (frame.scripts) |script| {
            if (script.invoker_type == .event_listener and std.mem.eql(u8, script.attribution.source_function_name, name)) return frame;
        }
    }
    return null;
}

test "a click dispatched while an earlier task's frame waits for its rendering update is a task of its own: its time blocks the frame" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<button id=b>go</button>");
    const document = try platformObject(browser, "document");
    const button = try platformObject(browser, "document.getElementById('b')");
    _ = try browser.evaluateScript(
        \\document.getElementById("b").addEventListener("click", function long_click() { busy(60); done = true; });
    );
    const before = dom.frame_timing.completedFrames(document).len;

    // An earlier task of the document's ended with a rendering update coming,
    // so its frame is open, and no task is (record task end time step 8
    // leaves the frame to the rendering update).
    const opened: i64 = @intCast(platform.monotonicNow().ns);
    dom.frame_timing.recordTaskStartTime(document, opened);
    dom.frame_timing.recordTaskEndTime(document, opened + std.time.ns_per_ms, true);
    try testing.expect(dom.frame_timing.hasActiveFrameTimingInfo(document));

    // The input, as the WebDriver remote end and CDP's Input domain hand it
    // to the user agent: one task per input event.
    var pointer = html.user_input.Pointer{};
    html.user_input.pointerMove(&pointer, button, .{});
    html.user_input.pointerDown(&pointer, 0, .{});
    html.user_input.pointerUp(&pointer, 0, .{});
    try testing.expect(try truthy(browser, "done"));

    // The frame ends with a last, short task and no rendering update.
    const closing: i64 = @intCast(platform.monotonicNow().ns);
    dom.frame_timing.recordTaskStartTime(document, closing);
    dom.frame_timing.recordTaskEndTime(document, closing, false);
    try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));

    const frame = frameWithListener(document, before, "long_click") orelse return error.NoFrame;
    // blockingDuration: the click's task (60 ms and more) less 50; the
    // other tasks were too short to block.
    try testing.expect(frame.blocking_duration_ms >= 9);
}

test "an idle callback a parent window made runs in the iframe's idle task: the iframe's frame entry, the script ancestor-attributed" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<iframe srcdoc='<p>child</p>'></iframe>");
    try testing.expect(try truthy(browser, "frames.length === 1 && frames[0].document.readyState === 'complete'"));

    // loaf-script-window-attribution.html's "ancestor" case: the callback
    // is the page's function, the idle task the frame's window's. The frame
    // has no rendering update coming, so the long frame ends with the task
    // and is queued to the task's document - the iframe's (record task end
    // time step 8.4) - whose timeline the observer reads.
    _ = try browser.evaluateScript(
        \\window.seen = "none";
        \\new frames[0].PerformanceObserver(list => {
        \\  for (const entry of list.getEntries()) {
        \\    const script = entry.scripts.find(s => s.invoker === "IdleRequestCallback");
        \\    if (script) seen = script.windowAttribution + ":" + (script.window === window);
        \\  }
        \\}).observe({ type: "long-animation-frame" });
        \\frames[0].requestIdleCallback(function parent_idle() { busy(60); done = true; });
    );
    // Bounded: with the entry queued elsewhere, `seen` never changes.
    var turns: usize = 0;
    while (!try truthy(browser, "done && seen !== 'none'") and turns < 50) : (turns += 1) try loop_settle.settle(browser);
    // "false:none" would be an idle period that never came; "true:none"
    // the entry queued to the page instead.
    try expectString(browser, "done + ':' + seen", "true:ancestor:true");
}

fn yesNo(b: bool) []const u8 {
    return if (b) "yes" else "no";
}

test "an input task in a same-origin iframe that asks for no rendering ends its frame there: the iframe's entry, not its parent's" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<iframe srcdoc='<body>child</body>'></iframe>");
    try testing.expect(try truthy(browser, "frames.length === 1 && frames[0].document.readyState === 'complete'"));

    // loaf-pointer-without-render-iframe.html's frame, its own listener long,
    // the iframe focused by the page (which would not arm the parent's
    // frame: the answers below say so).
    _ = try browser.evaluateScript(
        \\frames[0].eval("document.body.addEventListener('pointerdown', function frame_pointerdown() { parent.busy(60); }); 0");
        \\document.querySelector("iframe").focus();
    );
    try loop_settle.settle(browser);
    const top = try platformObject(browser, "document");
    const inner = try platformObject(browser, "frames[0].document");
    const body = try platformObject(browser, "frames[0].document.body");
    const top_before = dom.frame_timing.completedFrames(top).len;
    const inner_before = dom.frame_timing.completedFrames(inner).len;

    // Record task end time step 8: no rendering update is coming after any
    // of the input tasks, so the pointerdown's long frame ends with its task
    // and is queued to the task's document, the iframe's (step 8.4) - the
    // root's frame timing info, the parent's, is the one it used. The answer
    // after each input task is recorded for the iframe's document (and, for
    // the failure message, the parent's).
    var pointer = html.user_input.Pointer{};
    var buffer: [256]u8 = undefined;
    var parent_answers: [3]bool = undefined;
    var inner_answers: [3]bool = undefined;
    html.user_input.pointerMove(&pointer, body, .{});
    inner_answers[0] = dom.update_the_rendering.renderingExpected(inner);
    parent_answers[0] = dom.update_the_rendering.renderingExpected(top);
    html.user_input.pointerDown(&pointer, 0, .{});
    inner_answers[1] = dom.update_the_rendering.renderingExpected(inner);
    parent_answers[1] = dom.update_the_rendering.renderingExpected(top);
    html.user_input.pointerUp(&pointer, 0, .{});
    inner_answers[2] = dom.update_the_rendering.renderingExpected(inner);
    parent_answers[2] = dom.update_the_rendering.renderingExpected(top);
    var turns: usize = 0;
    while ((dom.frame_timing.hasActiveFrameTimingInfo(top) or dom.frame_timing.hasActiveFrameTimingInfo(inner)) and turns < 50) : (turns += 1) try loop_settle.settle(browser);

    const got = try std.fmt.bufPrint(&buffer, "iframe expects a render: move {s}, down {s}, up {s}; entry in iframe {s}, in parent {s}", .{
        yesNo(inner_answers[0]),                                                    yesNo(inner_answers[1]),                                                yesNo(inner_answers[2]),
        yesNo(frameWithListener(inner, inner_before, "frame_pointerdown") != null), yesNo(frameWithListener(top, top_before, "frame_pointerdown") != null),
    });
    const expected = "iframe expects a render: move no, down no, up no; entry in iframe yes, in parent no";
    if (!std.mem.eql(u8, got, expected)) std.debug.print("parent expects a render: move {s}, down {s}, up {s}\n", .{ yesNo(parent_answers[0]), yesNo(parent_answers[1]), yesNo(parent_answers[2]) });
    try testing.expectEqualStrings(expected, got);
}

test "the frame timing state is the Browser scope's frame_timing table, made at the first task and freed with the scope" {
    // testing.allocator: whatever the state holds and does not free at the
    // scope's end fails the test.
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const scope = runtime.BrowserScope.ofInstance(document);

    // A frame with a script, so the state holds something of its own.
    _ = try browser.evaluateScript("setTimeout(function timed() { busy(60); done = true; }, 0);");
    var turns: usize = 0;
    while (!try truthy(browser, "done") and turns < 50) : (turns += 1) try loop_settle.settle(browser);
    try testing.expect(scope.existingTable(.frame_timing, dom.frame_timing.State) != null);
    // Reached through the table, one load, not a supplement found by name.
    try testing.expect(scope.existing(dom.frame_timing.State) == null);
    try testing.expect(dom.frame_timing.completedFrames(document).len > 0);
}
