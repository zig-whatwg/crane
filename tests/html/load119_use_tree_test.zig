//! GitHub #119 ([ruling load119-30] (i)): a change inside an SVG `<use>`
//! element's instance tree - the tree rebuilt when the referenced element
//! changes - left every style of the document stale: the instances match
//! the referenced element's tree's sheets (svg_use_shadow.ruleSourceOf), so
//! the invalidation returned "not modelled" for a child-list, attribute,
//! state or text change there. On nytimes.com these rebuilds were the only
//! trigger of 2 of the 13 whole-document walks before DOMContentLoaded
//! (`unhandled child+ g<#fragment`, wpt-results/lanes/load119/
//! predcl-319b1ac79).
//!
//! Blink rebuilds and restyles the instances of that use element alone
//! (SVGUseElement::InvalidateShadowTree, core/svg/svg_use_element.cc; read
//! for the design). These tests count the styles a rebuild and a geometry
//! read resolve (the realm's style serial counter).
const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

/// How many styles `source`, the event loop's turns until it is idle, and
/// a geometry read resolved.
fn resolutionsDuring(page: helpers.Page, source: []const u8) !u64 {
    const realm = documentOf(page).ctx;
    const before = dom.animations.effect_stack.nextStyleSerial(realm);
    if (before == 0) return error.NoStyleSerialCounter;
    try page.run(source);
    try page.settle();
    try page.run("$('card9').clientHeight;");
    const after = dom.animations.effect_stack.nextStyleSerial(realm);
    return after - before - 1;
}

fn useTreeRebuilds() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  body { color: rgb(1, 2, 3); }
        \\  .card { margin: 4px; transition: opacity 0.2s; }
        \\  .card .title { font-weight: bold; }
        \\  rect, circle { fill: rgb(0, 0, 9); }
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '<svg width="10" height="10"><defs><symbol id="icon"><g id="g"><rect id="r" width="4" height="4"/></g></symbol></defs><use id="u" href="#icon"/></svg>';
        \\for (let i = 0; i < 200; i++) {
        \\  html += '<div class="card" id="card' + i + '"><h3 class="title">Headline ' + i + '</h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p><div class="box"></div></div>';
        \\}
        \\document.body.innerHTML = html;
        \\$('card0').clientHeight;
    );
    try page.settle();
    try page.run("$('card0').clientHeight;");
    // The referenced symbol gains a child: the use element's instance tree
    // is rebuilt - the use element and its instances, not the document.
    for ([_][]const u8{
        "const c = document.createElementNS('http://www.w3.org/2000/svg', 'circle'); c.setAttribute('r', '2'); $('g').append(c);",
        "$('r').setAttribute('width', '6');",
        "$('g').firstChild.remove();",
    }) |change| {
        const count = try resolutionsDuring(page, change);
        if (count > 30) std.debug.print("{s} resolved {d} styles\n", .{ change, count });
        try std.testing.expect(count <= 30);
    }
}

test "a change of a use element's referenced subtree rebuilds and resolves its instance tree, not the document" {
    try helpers.onFreshThread(useTreeRebuilds);
}
