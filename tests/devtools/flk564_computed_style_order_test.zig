//! CSS.computedStyleUpdated comes after the CSS.styleSheetChanged events of
//! the change that caused it, whatever the event loop's schedule (GitHub
//! #564; the cdp2a_css_chrome_trace_test "trackForNode-change" step failed
//! on a loaded host with the two in the other order).
//!
//! Chrome's order, for a tracked element whose inline style script changes:
//! - styleSheetChanged at the mutation (probe::DidInvalidateStyleAttr ->
//!   InspectorCSSAgent::DidInvalidateStyleAttr ->
//!   InspectorStyleSheetForInlineStyle::DidModifyElementAttribute);
//! - styleSheetChanged again from the DOM agent's revalidation task
//!   (InspectorDOMAgent::DidInvalidateStyleAttr schedules
//!   InspectorRevalidateDOMTask, a zero-delay timer on the DOM manipulation
//!   task runner; its StyleAttributeInvalidated -> NotifyDidModifyDOMAttr ->
//!   InspectorCSSAgent::DidModifyDOMAttr);
//! - computedStyleUpdated from a task posted 50 ms after the style recalc
//!   saw the change (InspectorCSSAgent::DidUpdateComputedStyle ->
//!   NotifyComputedStyleUpdatedForNode;
//!   third_party/blink/renderer/core/inspector/inspector_css_agent.cc,
//!   Chromium e6e90a6468bf).
//!
//! Crane sees the change at the rendering update's style step. Each test
//! forces one schedule that put the computed-style check ahead of the
//! revalidation task, and both must keep Chrome's order:
//! - the rendering task runs ahead of the page's tasks because 100 ms passed
//!   since the last frame (the loop's starvation rule, Chromium's
//!   kRenderingStarved: tests/html/loop1_rendering_task_test.zig);
//! - far more than 50 ms pass inside the rendering task after its style
//!   step, before the revalidation task the same frame queued can run.
//! Each test waits for the computedStyleUpdated, settles, and then checks
//! the order of everything since the change (an event the Browser thread
//! sends on its own schedule is checked by its order, not by its absence).

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;

/// No quotes: the harness puts the URL into its JSON as it is.
const page = "data:text/html,<body><p id=t style=color:red>t</p></body>";

/// The tracked element and its inline style sheet.
const Tracked = struct { node_id: i64, sheet_id: []const u8 };

/// Load the page, enable DOM and CSS, bind the paragraph's inline style
/// sheet (getInlineStylesForNode) and track its computed style.
fn trackParagraph(h: *Harness) !Tracked {
    try harness.setUp(h, page, null);
    _ = try h.call("CSS.enable", "{}");
    const found = try h.call("DOM.querySelector", "{\"nodeId\":1,\"selector\":\"#t\"}");
    const node_id = found.object.get("nodeId").?.integer;
    const params = try std.fmt.allocPrint(h.arena(), "{{\"nodeId\":{d}}}", .{node_id});
    const inline_styles = try h.call("CSS.getInlineStylesForNode", params);
    const sheet_id = try h.arena().dupe(u8, inline_styles.object.get("inlineStyle").?.object.get("styleSheetId").?.string);
    _ = try h.call("CSS.trackComputedStyleUpdatesForNode", params);
    try h.settle();
    return .{ .node_id = node_id, .sheet_id = sheet_id };
}

/// Session 0's CSS.* events from index `from` of `seen`, one line each: the
/// paragraph's inline sheet as `inline`, the paragraph as `p`.
fn cssEvents(h: *Harness, from: usize, tracked: Tracked, out: *std.ArrayList(u8)) !void {
    h.drain();
    for (h.seen.items[from..]) |parsed| {
        const object = parsed.value.object;
        const method = (object.get("method") orelse continue).string;
        if (!std.mem.startsWith(u8, method, "CSS.")) continue;
        try out.appendSlice(testing.allocator, method["CSS.".len..]);
        const params = (object.get("params") orelse .null);
        if (params == .object) {
            if (params.object.get("styleSheetId")) |id| {
                const name = if (std.mem.eql(u8, id.string, tracked.sheet_id)) "inline" else id.string;
                try out.print(testing.allocator, " {s}", .{name});
            }
            if (params.object.get("nodeId")) |id| {
                if (id.integer == tracked.node_id) try out.appendSlice(testing.allocator, " p") else try out.print(testing.allocator, " {d}", .{id.integer});
            }
        }
        try out.append(testing.allocator, '\n');
    }
}

/// Wait for the change's computedStyleUpdated, settle, and check the CSS
/// events since `from`.
fn expectChromeOrder(h: *Harness, from: usize, tracked: Tracked) !void {
    _ = try h.waitEvent("CSS.computedStyleUpdated", from);
    try h.settle();
    var lines: std.ArrayList(u8) = .empty;
    defer lines.deinit(testing.allocator);
    try cssEvents(h, from, tracked, &lines);
    try testing.expectEqualStrings(
        \\styleSheetChanged inline
        \\styleSheetChanged inline
        \\computedStyleUpdated p
        \\
    , lines.items);
}

test "computedStyleUpdated follows both styleSheetChanged events when a starved rendering task runs ahead of the revalidation task" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const tracked = try trackParagraph(&h);

    const from = h.seen.items.len;
    // The change queues the DOM agent's revalidation task; the frame's
    // rendering task is queued after it, and the 150 ms this task holds the
    // loop starve the frame (100 ms since the last), so it runs first.
    try h.run(
        \\const p = document.getElementById('t');
        \\p.style.color = 'navy';
        \\getComputedStyle(p).color;
        \\requestAnimationFrame(() => {});
        \\// wall-clock: lower bound: 100 ms since the last frame must pass inside this task, which load only lengthens
        \\const start = performance.now(); while (performance.now() - start < 150) {}
    );
    try expectChromeOrder(&h, from, tracked);
}

test "computedStyleUpdated follows both styleSheetChanged events when far more than 50 ms pass after the style step, before the revalidation task runs" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    const tracked = try trackParagraph(&h);

    const from = h.seen.items.len;
    // The frame's animation frame callback (step 14) changes the style,
    // which queues the revalidation task behind the rendering task; its
    // style step (16) sees the change; then the ResizeObserver's first
    // delivery (16, after the style step, in the same task) holds the loop
    // 150 ms, so the 50 ms are long over before the revalidation task can
    // run.
    try h.run(
        \\const p = document.getElementById('t');
        \\requestAnimationFrame(() => { p.style.color = 'navy'; });
        \\new ResizeObserver(() => {
        \\  // wall-clock: lower bound: the notice's 50 ms must pass inside the rendering task, which load only lengthens
        \\  const start = performance.now(); while (performance.now() - start < 150) {}
        \\}).observe(p);
    );
    try expectChromeOrder(&h, from, tracked);
}
