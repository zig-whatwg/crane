//! Intersection Observer 3.2.10 "run the update intersection observations
//! steps", steps 5 and 6: with an explicit root, a target in another
//! document, or one that is not a descendant of the root in the containing
//! block chain, is not intersecting - isIntersecting false, ratio 0, zero
//! rects - as all three browsers report it (Blink
//! IntersectionGeometry::RootAndTarget / ComputeRelationship, Gecko
//! DOMIntersectionObserver::Intersect, WebKit
//! IntersectionObserver::computeIntersectionState; user ruling 2026-11-28).
//! The chain is read from computed style (src/dom/containing_block.zig):
//! static, relative and sticky boxes have their parent box as container,
//! absolute ones the nearest box that contains absolute descendants, fixed
//! ones the nearest that contains fixed descendants, else the viewport.
//! intersection-observer/explicit-root-different-document.html and
//! not-in-containing-block-chain.html (lane io2, queue 12).
//!
//! A target in the chain intersects its root: "true 1". Only t16 has a
//! box with an area: `<b>x</b>` in an inline root, whose root intersection
//! rectangle is the root's bounding box (Intersection Observer 3.2.4, an
//! element root with no content clip) - one glyph of the UA's 16px serif,
//! 8x17, with the HTML headless renderer's layout (#511); 0x0 built without
//! layout.
const std = @import("std");
const platform = @import("platform");
const testing = std.testing;
const Browser = @import("browser").Browser;

const page_url = "https://io2-containment.test/page.html";

const markup =
    \\<!doctype html><body>
    \\<div id=r1><div id=t1></div></div>
    \\<div id=r2></div><div id=t2></div>
    \\<div id=r3><div id=t3 style="position:absolute"></div></div>
    \\<div id=r4 style="position:relative"><div id=t4 style="position:absolute"></div></div>
    \\<div id=r5><div style="position:relative"><div id=t5 style="position:absolute"></div></div></div>
    \\<div id=r6><div id=t6 style="position:fixed"></div></div>
    \\<div id=r7 style="transform:translateX(0)"><div id=t7 style="position:fixed"></div></div>
    \\<div id=r8 style="filter:blur(1px)"><div id=t8 style="position:fixed"></div></div>
    \\<div id=r9 style="contain:paint"><div id=t9 style="position:fixed"></div></div>
    \\<span id=r10 style="transform:translateX(0)"><span id=t10 style="position:fixed"></span></span>
    \\<div id=r11 style="will-change:transform"><div id=t11 style="position:fixed"></div></div>
    \\<div id=r12 style="position:relative"><div id=t12 style="position:fixed"></div></div>
    \\<div id=r13><div id=t13 style="display:none"></div></div>
    \\<div id=r14 style="display:contents"><div id=t14></div></div>
    \\<div id=r15><div style="display:contents"><div id=t15></div></div></div>
    \\<span id=r16><b id=t16>x</b></span>
    \\<div id=r17 style="position:absolute"><div style="position:relative"><div id=t17 style="position:fixed"></div></div></div>
    \\<div id=r18 style="will-change:position"><div id=t18 style="position:absolute"></div></div>
    \\
;

const setup =
    \\globalThis.results = {};
    \\globalThis.watch = (name, target, root) => new IntersectionObserver((entries) => {
    \\  const e = entries[entries.length - 1];
    \\  const i = e.intersectionRect;
    \\  results[name] = e.isIntersecting + ' ' + e.intersectionRatio + ' ' + i.width + 'x' + i.height;
    \\}, { root }).observe(target);
    \\for (let n = 1; n <= 18; n++) watch('t' + n, document.getElementById('t' + n), document.getElementById('r' + n));
    \\globalThis.other = document.implementation.createHTMLDocument('');
    \\other.body.appendChild(other.createElement('div'));
    \\watch('other-doc', other.body.firstChild, document.getElementById('r1'));
    \\watch('other-doc-document-root', other.body.firstChild, document);
    \\watch('document-root', document.getElementById('t1'), document);
    \\watch('self', document.getElementById('r1'), document.getElementById('r1'));
    \\true
;

const Page = struct {
    browser: *Browser,

    fn open() !Page {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML(markup, .{ .base_url = page_url });
        _ = try browser.runEventLoopBlocking(10);
        return .{ .browser = browser };
    }

    fn expect(self: Page, source: []const u8, want: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        const got = try page.evaluateScriptToString(source, testing.allocator);
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
        try testing.expectEqualStrings(want, got);
    }
};

test "explicit-root targets outside the root's document or containing block chain are not intersecting" {
    const page = try Page.open();
    defer page.browser.deinit();
    const ctx = page.browser.current_context orelse return error.NoPage;
    const ran = try ctx.evaluateScriptToString(setup, testing.allocator);
    testing.allocator.free(ran);
    for (0..20) |_| _ = try page.browser.runEventLoopBlocking(10);

    // Step 5: another document (explicit-root-different-document.html),
    // also with the Document itself as the root.
    try page.expect("results['other-doc']", "false 0 0x0");
    try page.expect("results['other-doc-document-root']", "false 0 0x0");
    // Step 6 applies to an Element root only.
    try page.expect("results['document-root']", "true 1 0x0");
    // The root is no descendant of itself.
    try page.expect("results.self", "false 0 0x0");

    // In the chain: a static child; a static child of an inline root; a
    // child through display:contents; an absolute box whose container is a
    // positioned box below the root.
    try page.expect("results.t1", "true 1 0x0");
    try page.expect("results.t16", if (platform.capabilities.layout == .unsupported) "true 1 0x0" else "true 1 8x17");
    try page.expect("results.t15", "true 1 0x0");
    try page.expect("results.t5", "true 1 0x0");
    // A sibling (not-in-containing-block-chain.html).
    try page.expect("results.t2", "false 0 0x0");
    // Absolute: a static root is skipped; a positioned one, or one with
    // will-change: position (Will Change 1 3), contains it.
    try page.expect("results.t3", "false 0 0x0");
    try page.expect("results.t4", "true 1 0x0");
    try page.expect("results.t18", "true 1 0x0");
    // Fixed: only a fixed-position containing block holds it - transform,
    // filter, paint containment, will-change: transform - not a static or
    // relatively positioned root, and not a transform on a non-replaced
    // inline box (which is not transformable).
    try page.expect("results.t6", "false 0 0x0");
    try page.expect("results.t7", "true 1 0x0");
    try page.expect("results.t8", "true 1 0x0");
    try page.expect("results.t9", "true 1 0x0");
    try page.expect("results.t11", "true 1 0x0");
    try page.expect("results.t12", "false 0 0x0");
    try page.expect("results.t10", "false 0 0x0");
    // A fixed box inside a relative one inside an absolute root: the
    // relative box is skipped, and so is the root.
    try page.expect("results.t17", "false 0 0x0");
    // No box: a display:none target; a display:contents root.
    try page.expect("results.t13", "false 0 0x0");
    try page.expect("results.t14", "false 0 0x0");
}
