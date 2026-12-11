//! Lazy loading without a renderer ([ruling survey1-21], the user 2026-12-10:
//! "images and iframes have capabilities beyond rendering. For example,
//! Phoenix uses an iframe to manage its live reloader."): an img or iframe
//! with loading=lazy still loads in headless Crane. The document's lazy load
//! intersection observer (dom.lazy_load_observer) keeps lane ifr1's answer -
//! a frame that is being rendered loads at the next rendering opportunity,
//! one that is not (display:none) waits - and img loads at once, display:none
//! or not. IntersectionObserver's no-box answer (GitHub #320: with no renderer
//! no target has a box, so none intersects) must not reach it: a script's
//! IntersectionObserver on the same frame reports it as not intersecting
//! while the frame loads.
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
    // The frame loaded, and the script's observer says no box.
    try expectValue(page, "String(entries[0].isIntersecting) + ' ' + entries[0].intersectionRatio", "false 0");
}

test "a rendered loading=lazy iframe loads without a renderer though IntersectionObserver reports it not intersecting" {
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
