//! An input whose events have no visible effect still has its Event Timing
//! entries dispatched ([ruling bindfix2-7], option B; lane bindfix2 batch
//! 2): "dispatch pending Event Timing entries" runs in update the rendering
//! (Event Timing 3.2), which a browser always has - its compositor produces
//! frames whether or not script changed anything. Crane has no compositor
//! and renders only when a document asks, so the Window's pending entries
//! ask for an "event timing work only" rendering opportunity: at the next
//! refresh moment it runs that one step for the tab's documents, and nothing
//! else of update the rendering (no animation frame callbacks, no style
//! update, no Resize Observer, no Long Animation Frames rendering record).
//! It is not a rendering update the user agent expects for the document
//! (Long Animation Frames §3.2.1 "record task end time" step 7): a frame the
//! input's task opened ends with that task, as Chrome reports it
//! (tests/html/loaf1_input_task_test.zig, whose answers stay "no").
//!
//! The input comes the way a user's does, through html.user_input.

const std = @import("std");
const testing = std.testing;
const html = @import("html");
const dom = @import("dom");
const runtime = @import("runtime");
const platform = @import("platform");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

fn documentOf(page: helpers.Page) !*runtime.Instance {
    const context = page.browser.current_context orelse return error.NoPage;
    return context.document_instance orelse error.NoDocument;
}

fn element(document: *runtime.Instance, selector: []const u8) !*runtime.Instance {
    return (try dom.selector_matching.querySelector(document, selector)) orelse error.NoElement;
}

fn expect(page: helpers.Page, source: []const u8, want: []const u8) !void {
    const got = try page.evaluate(source);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
    try testing.expectEqualStrings(want, got);
}

/// A click on `target`: the pointer moves there, presses and releases.
fn click(target: *runtime.Instance) void {
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    user_input.pointerDown(&pointer, 0, .{});
    user_input.pointerUp(&pointer, 0, .{});
}

fn nowNs() i64 {
    return @intCast(platform.monotonicNow().ns);
}

fn clickWithNoVisibleEffect() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.body.innerHTML = '<div id=t>t</div>';
        \\globalThis.observed = [];
        \\new PerformanceObserver(list => {
        \\  for (const entry of list.getEntries()) observed.push(entry.name);
        \\}).observe({ type: 'event', durationThreshold: 16 });
        \\t.addEventListener('click', () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 40);
        \\});
    );
    try page.settle();
    const document = try documentOf(page);
    const target = try element(document, "#t");
    // Nothing armed before the input (else the answer below says nothing).
    try testing.expect(!dom.update_the_rendering.renderingExpected(document));

    click(target);
    // The listener changed nothing on screen: no rendering update is
    // expected for the document, though its entries wait for one.
    try testing.expect(!dom.update_the_rendering.renderingExpected(document));

    try page.settle();
    // Dispatched all the same: counted ([ruling bindfix2-6]: when queued)
    // and, at 40 ms, queued to the observer.
    try expect(page, "['pointerdown', 'pointerup', 'click'].map(type => performance.eventCounts.get(type)).join(',')", "1,1,1");
    try expect(page, "String(observed.includes('click'))", "true");
}

test "a click with no visible effect is counted and its PerformanceEventTiming entry dispatched, with no rendering update expected for it" {
    try helpers.onFreshThread(clickWithNoVisibleEffect);
}

fn eventTimingOnlyOpportunity() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<div id=t>t</div>';");
    try page.settle();
    const document = try documentOf(page);
    const target = try element(document, "#t");

    click(target);
    // A frame left open the way an earlier task leaves it when a rendering
    // update is coming (Long Animation Frames §3.2.1 record task end time
    // step 8): only update the rendering ends it - step 20 "record rendering
    // time" or step 21 "mark paint timing" - so it says whether one ran.
    const opened = nowNs();
    dom.frame_timing.recordTaskStartTime(document, opened);
    dom.frame_timing.recordTaskEndTime(document, opened + std.time.ns_per_ms, true);
    try testing.expect(dom.frame_timing.hasActiveFrameTimingInfo(document));

    try page.settle();
    // Read before any script runs: a script's end is a task end of its own.
    const still_open = dom.frame_timing.hasActiveFrameTimingInfo(document);
    // The click's entries were dispatched...
    try expect(page, "['pointerdown', 'pointerup', 'click'].map(type => performance.eventCounts.get(type)).join(',')", "1,1,1");
    // ...by an opportunity that ran no other rendering step.
    try testing.expect(still_open);

    // The frame ends with a task that expects no rendering update.
    if (dom.frame_timing.hasActiveFrameTimingInfo(document)) {
        const closing = nowNs();
        dom.frame_timing.recordTaskStartTime(document, closing);
        dom.frame_timing.recordTaskEndTime(document, closing, false);
    }
    try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));
}

test "an event-timing-only rendering opportunity dispatches the pending entries and runs no other step of update the rendering" {
    try helpers.onFreshThread(eventTimingOnlyOpportunity);
}

fn visibleWorkStillRenders() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.body.innerHTML = '<div id=t>t</div>';
        \\globalThis.frames_run = 0;
        \\t.addEventListener('click', () => { requestAnimationFrame(() => { frames_run += 1; }); });
    );
    try page.settle();
    const document = try documentOf(page);
    const target = try element(document, "#t");

    click(target);
    // The listener asked for an animation frame: a whole rendering update,
    // which dispatches the entries too.
    try testing.expect(dom.update_the_rendering.renderingExpected(document));
    try page.settle();
    try expect(page, "String(frames_run) + ':' + performance.eventCounts.get('click')", "1:1");
}

test "an input whose listener asks for a frame gets a whole rendering update, which dispatches its entries" {
    try helpers.onFreshThread(visibleWorkStillRenders);
}
