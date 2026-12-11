//! Lazy loading without a renderer ([ruling survey1-21], the user 2026-12-10:
//! "images and iframes have capabilities beyond rendering. For example,
//! Phoenix uses an iframe to manage its live reloader."): an img or iframe
//! with loading=lazy still loads in headless Crane. The document's lazy load
//! intersection observer (dom.lazy_load_observer) keeps lane ifr1's answer -
//! a frame that is being rendered loads at the next rendering opportunity,
//! one that is not (display:none) waits - and img loads at once, display:none
//! or not. IntersectionObserver answers the same way for script ([ruling
//! survey1-23]): without a renderer a target that is being rendered
//! intersects, and one with no box (display:none, display:contents,
//! disconnected) does not (GitHub #320).
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

fn pumpUntil(page: helpers.Page, condition: []const u8, turns: usize) !void {
    var turn: usize = 0;
    while (turn < turns) : (turn += 1) {
        _ = try page.browser.runEventLoopBlocking(5);
        const value = try page.evaluate(condition);
        defer std.testing.allocator.free(value);
        if (std.mem.eql(u8, value, "true")) return;
    }
    const value = try page.evaluate(condition);
    defer std.testing.allocator.free(value);
    std.debug.print("condition never held: {s} -> {s}\n", .{ condition, value });
    return error.ConditionNeverHeld;
}

fn expectValue(page: helpers.Page, source: []const u8, expected: []const u8) !void {
    const value = try page.evaluate(source);
    defer std.testing.allocator.free(value);
    try std.testing.expectEqualStrings(expected, value);
}

fn renderedLazyFrameLoads() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.loads = 0;
        \\globalThis.entries = [];
        \\globalThis.frame = document.createElement('iframe');
        \\frame.loading = 'lazy';
        \\frame.srcdoc = '<p id=p>lazy</p>';
        \\frame.onload = () => loads++;
        \\document.body.appendChild(frame);
        \\new IntersectionObserver(list => entries.push(...list)).observe(frame);
    );
    try pumpUntil(page, "loads === 1 && frame.contentDocument.getElementById('p') !== null && entries.length === 1", 400);
    // The frame loaded, and the script's observer sees it intersecting:
    // rendered stands in for visible without a renderer.
    try expectValue(page, "String(entries[0].isIntersecting) + ' ' + entries[0].intersectionRatio", "true 1");
}

test "a rendered loading=lazy iframe loads without a renderer, and IntersectionObserver reports it intersecting" {
    try helpers.onFreshThread(renderedLazyFrameLoads);
}

const one_pixel_png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";

fn lazyImagesLoadAtOnce() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.loaded = [];
        \\for (const [id, style] of [['shown', ''], ['none', 'display:none']]) {
        \\  const img = document.createElement('img');
        \\  img.id = id;
        \\  img.loading = 'lazy';
        \\  img.style.cssText = style;
        \\  img.onload = () => loaded.push(id);
        \\  img.onerror = () => loaded.push(id + '-error');
        \\  img.src = '
    ++ one_pixel_png ++
        \\';
        \\  document.body.appendChild(img);
        \\}
    );
    try pumpUntil(page, "loaded.length === 2", 400);
    try expectValue(page, "loaded.slice().sort().join()", "none,shown");
}

test "loading=lazy images load at once without a renderer, a display:none one too" {
    try helpers.onFreshThread(lazyImagesLoadAtOnce);
}

fn unrenderedLazyFramesWait() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.loads = { none: 0, hidden: 0 };
        \\globalThis.frames_ = {};
        \\for (const id of ['none', 'hidden']) {
        \\  const frame = document.createElement('iframe');
        \\  frame.loading = 'lazy';
        \\  if (id === 'none') frame.style.display = 'none'; else frame.hidden = true;
        \\  frame.srcdoc = '<p id=p>lazy</p>';
        \\  frame.onload = () => loads[id]++;
        \\  frames_[id] = frame;
        \\  document.body.appendChild(frame);
        \\}
    );
    var turn: usize = 0;
    while (turn < 40) : (turn += 1) _ = try page.browser.runEventLoopBlocking(5);
    try expectValue(page, "loads.none + ' ' + loads.hidden", "0 0");
    try expectValue(page, "String(frames_.none.contentDocument.getElementById('p')) + ' ' + String(frames_.hidden.contentDocument.getElementById('p'))", "null null");
}

// [ruling survey1-22]: a display:none or hidden loading=lazy iframe is not
// being rendered, so it waits (lane ifr1) - as Chrome 157, Firefox 161 and
// Safari 27.0 all leave it unloaded (probe 2026-12-10,
// wpt-results/lanes/survey1-d/repro/probe-lazy-browsers-crane-82b20a82a.jsonl).
test "a display:none or hidden loading=lazy iframe waits, as all three browsers leave it" {
    try helpers.onFreshThread(unrenderedLazyFramesWait);
}

fn hiddenEagerFrameRunsItsScript() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.messages = [];
        \\addEventListener('message', event => messages.push(event.data));
        \\globalThis.loads = 0;
        \\const frame = document.createElement('iframe');
        \\frame.hidden = true;
        \\frame.width = '0';
        \\frame.height = '0';
        \\frame.onload = () => loads++;
        \\frame.src = 'data:text/html,<script>parent.postMessage("ran", "*")<\/script>';
        \\document.body.appendChild(frame);
    );
    try pumpUntil(page, "loads === 1 && messages.includes('ran')", 400);
}

// The user's point ([ruling survey1-21]): Phoenix's live reloader is a hidden,
// zero-size iframe with no loading attribute - it loads and runs its script
// without a renderer.
test "a hidden zero-size iframe with no loading attribute loads and runs its script (the live-reload shape)" {
    try helpers.onFreshThread(hiddenEagerFrameRunsItsScript);
}
