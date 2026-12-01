//! A cached style's serials are u32s (element_style.Cached: four in the 16
//! bytes two u64s took), taken from a realm-wide u64 counter. A child reuses
//! its cached style while its parent's serial is the one it was resolved
//! under; once the counter has moved by a multiple of 2^32, a parent resolved
//! again for a reason the child's own key does not see - here its animation
//! - takes the same low 32 bits, and the child kept the old inherited value
//! (lane smalls3 item 1b, ruling smalls3-2).
//!
//! Nothing may compare serials across the counter's wrap: no cached style
//! from before an epoch's end is valid after it. The test moves the counter
//! as 2^32 resolutions would - the parent's next serial lands on its
//! previous one - and reads the child.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn childFollowsItsParentAcrossTheSerialsWrap() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><div id=p><span id=c>child</span></div></body>", .{ .base_url = "about:blank" });
    const document = page.document_instance orelse return error.NoDocument;
    try page.runScript(
        \\globalThis.p = document.getElementById('p');
        \\globalThis.c = document.getElementById('c');
        \\globalThis.anim = p.animate([{ color: 'rgb(255, 0, 0)' }, { color: 'rgb(0, 0, 255)' }], { duration: 1000, fill: 'both' });
        \\anim.pause();
        \\anim.currentTime = 0;
        \\if (getComputedStyle(c).color !== 'rgb(255, 0, 0)') throw new Error('start: ' + getComputedStyle(c).color);
        \\// The parent's animation moves: only its own key changes, so the
        \\// child follows it through the parent's serial alone.
        \\anim.currentTime = 1000;
    );
    const parent = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("p"))) orelse return error.NoParent;
    const serial = dom.style.engine.cachedStyleSerialForTest(parent) orelse return error.NoCachedStyle;
    // 2^32 resolutions later, less the one the parent's next read takes.
    dom.animations.effect_stack.setStyleSerialForTest(document.ctx, @as(u64, serial) + (@as(u64, 1) << 32) - 1);
    const color = try page.evaluateScriptToString("getComputedStyle(c).color", testing.allocator);
    defer testing.allocator.free(color);
    try testing.expectEqualStrings("rgb(0, 0, 255)", color);
}

test "a child's cached style is never reused across the style serials' wrap" {
    try helpers.onFreshThread(childFollowsItsParentAcrossTheSerialsWrap);
}
