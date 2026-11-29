//! Event Timing (w3c/event-timing, specs/w3c/event-timing.md): the
//! processing model behind performance.eventCounts, performance.
//! interactionCount and the "event" / "first-input" entries (lane bindfix2
//! batch 2, [ruling bindfix2-3], [ruling bindfix2-5]).
//!
//! Each trusted event of a 1.4 type gets a PerformanceEventTiming when its
//! dispatch starts (3.7 "initialize event timing"); the dispatch's end
//! finalizes it (3.8): a pointerdown or keydown waits as pending until its
//! pointerup or keyup, which 3.6 "compute interactionId" gives an
//! interaction, the rest wait in the Window's entries to be queued. The next
//! rendering update, after mark paint timing, dispatches them (3.9): each
//! gets its duration, the counts go up, those of 16 ms or more are queued,
//! the first with an interaction becomes the "first-input" entry. Untrusted
//! events are never considered (1.4 step 1).
//!
//! The input comes the way a user's does, through html.user_input (the
//! pointer and the keyboard the embedder owns), so each event is trusted.

const std = @import("std");
const testing = std.testing;
const html = @import("html");
const dom = @import("dom");
const runtime = @import("runtime");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

/// PENDING USER RULING (eventCounts timing), the one expectation the ruling
/// moves: whether a pointerdown still waiting for its pointerup is counted
/// at a rendering update. Firefox and Safari count an entry once, when it is
/// queued (false); Chrome counts at dispatch, and the spec's "set event
/// timing entry duration" step 5 counts a pending pointerdown at the first
/// frame after it (true). Provisionally the Firefox + Safari majority
/// (src/dom/event_timing.zig `countWhenQueued`).
const pending_pointerdown_counted = false;

const event_types = [_][]const u8{
    "auxclick",          "click",             "contextmenu",        "dblclick",
    "mousedown",         "mouseenter",        "mouseleave",         "mouseout",
    "mouseover",         "mouseup",           "pointerover",        "pointerenter",
    "pointerdown",       "pointerup",         "pointercancel",      "pointerout",
    "pointerleave",      "gotpointercapture", "lostpointercapture", "touchstart",
    "touchend",          "touchcancel",       "keydown",            "keypress",
    "keyup",             "beforeinput",       "input",              "compositionstart",
    "compositionupdate", "compositionend",    "dragstart",          "dragend",
    "dragenter",         "dragleave",         "dragover",           "drop",
};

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

fn countsStartAtZero() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try expect(page, "String(performance.eventCounts instanceof EventCounts) + ':' + String(performance.eventCounts === performance.eventCounts)", "true:true");
    // Each 1.4 type, at 0, and nothing else.
    var script: std.ArrayList(u8) = .empty;
    defer script.deinit(testing.allocator);
    try script.appendSlice(testing.allocator, "[");
    inline for (event_types, 0..) |name, i| {
        if (i > 0) try script.appendSlice(testing.allocator, ",");
        try script.appendSlice(testing.allocator, "'" ++ name ++ "'");
    }
    try script.appendSlice(testing.allocator, "].filter(type => performance.eventCounts.get(type) !== 0).join(',') + ':' + performance.eventCounts.size");
    try expect(page, script.items, std.fmt.comptimePrint(":{d}", .{event_types.len}));
    try expect(page, "String(performance.interactionCount)", "0");
}

test "performance.eventCounts is one EventCounts holding 0 for each of the 36 Event Timing types; interactionCount is 0" {
    try helpers.onFreshThread(countsStartAtZero);
}

fn trustedClickCounts() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<div id=t>t</div>';");
    const document = try documentOf(page);
    const target = try element(document, "#t");

    // An untrusted event of a counted type is never considered.
    try page.run("t.dispatchEvent(new MouseEvent('click', { bubbles: true }));");
    try page.settle();
    try expect(page, "String(performance.eventCounts.get('click'))", "0");

    click(target);
    // Counted by the rendering update that dispatches the entries.
    try page.settle();
    try expect(page, "['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].map(type => performance.eventCounts.get(type)).join(',')", "1,1,1,1,1");
    // One interaction: the pointerup gave the pointerdown, the pointerup and
    // the click the same interactionId.
    try expect(page, "String(performance.interactionCount)", "1");

    click(target);
    try page.settle();
    try expect(page, "['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].map(type => performance.eventCounts.get(type)).join(',')", "2,2,2,2,2");
    try expect(page, "String(performance.interactionCount)", "2");
}

test "a trusted click counts each of its events once at the next rendering update, and is one interaction; an untrusted one is not counted" {
    try helpers.onFreshThread(trustedClickCounts);
}

fn pendingPointerDown() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<div id=t>t</div>';");
    const document = try documentOf(page);
    const target = try element(document, "#t");
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    user_input.pointerDown(&pointer, 0, .{});
    // A rendering update while the pointerdown waits for its pointerup.
    try page.run("requestAnimationFrame(() => {});");
    try page.settle();
    try expect(page, "String(performance.eventCounts.get('pointerdown'))", if (pending_pointerdown_counted) "1" else "0");
    try expect(page, "String(performance.interactionCount)", "0");
    user_input.pointerUp(&pointer, 0, .{});
    try page.settle();
    // Counted exactly once either way.
    try expect(page, "String(performance.eventCounts.get('pointerdown'))", "1");
    try expect(page, "String(performance.interactionCount)", "1");
}

test "a pointerdown waiting for its pointerup across a rendering update is counted once (PENDING USER RULING: when)" {
    try helpers.onFreshThread(pendingPointerDown);
}

fn keyPress() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<input id=i>'; i.focus();");
    const document = try documentOf(page);
    var keyboard = user_input.Keyboard{};
    const key: user_input.Key = .{ .key = "a", .code = "KeyA", .key_code = 65, .text = "a" };
    user_input.keyDown(&keyboard, document, key, .{});
    user_input.keyUp(&keyboard, document, key, .{});
    try page.settle();
    try expect(page, "['keydown', 'keyup'].map(type => performance.eventCounts.get(type)).join(',')", "1,1");
    // The keyup matched its keydown: one interaction.
    try expect(page, "String(performance.interactionCount)", "1");
}

test "a key press counts its keydown and keyup and is one interaction" {
    try helpers.onFreshThread(keyPress);
}

fn slowEventEntries() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.body.innerHTML = '<div id=t>t</div>';
        \\globalThis.observed = [];
        \\new PerformanceObserver(list => {
        \\  for (const entry of list.getEntries()) observed.push(entry.entryType + ':' + entry.name);
        \\}).observe({ type: 'event', durationThreshold: 16 });
        \\t.addEventListener('pointerdown', () => {
        \\  const start = performance.now();
        \\  while (performance.now() - start < 120);
        \\}, { once: true });
    );
    try expect(page, "['event', 'first-input'].map(type => PerformanceObserver.supportedEntryTypes.includes(type)).join(',')", "true,true");
    const document = try documentOf(page);
    const target = try element(document, "#t");
    click(target);
    try page.settle();
    // The pointerdown took 120 ms: an "event" entry the observer sees, and,
    // being the first event with an interaction, the "first-input" entry.
    try expect(page, "String(observed.includes('event:pointerdown'))", "true");
    try expect(page,
        \\(() => {
        \\  const [entry] = performance.getEntriesByType('event').filter(e => e.name === 'pointerdown');
        \\  const [first] = performance.getEntriesByType('first-input');
        \\  return [entry.duration >= 120, entry.duration % 8 === 0, entry.processingStart >= entry.startTime,
        \\          entry.processingEnd >= entry.processingStart + 120, entry.interactionId > 0, entry.cancelable,
        \\          entry.target === t, entry.targetSelector, first.name, first.duration === entry.duration,
        \\          first.interactionId === entry.interactionId, performance.getEntriesByType('first-input').length].join(',');
        \\})()
    , "true,true,true,true,true,true,true,DIV#t,pointerdown,true,true,1");
}

test "an event of 16 ms or more is queued as an event entry, and the first one with an interaction as first-input" {
    try helpers.onFreshThread(slowEventEntries);
}
