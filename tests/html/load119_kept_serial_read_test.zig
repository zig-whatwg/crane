//! GitHub #119 / PR #412 ([ruling load119-17]): a style read that resolved
//! an invalidated element again set its Walk.resolved even when the
//! resolution kept the element's serial, and the next step-16 update then
//! walked the element's whole subtree: its descendants "may hold the serial
//! it had before that resolution" (engine.updateInvalidated) - but a kept
//! serial is the one they hold. nytimes.com's whole-document updates after
//! script inserted elements under <body> were this: every <body> mark there
//! was subject-only (load119's F2 trace, wpt-results/lanes/load119/
//! f2-trace-e0f84d2db), and a read between the mark and the update made the
//! update walk the document. Blink recalcs a child only when its parent's
//! style changed (StyleRecalcChange; core/css/style_recalc_change.h).
//!
//! These tests count the elements the update walks (the engine's Rare
//! `update_walk_visits`, debug builds) after a mark, a read that keeps the
//! serial, and a second mark; and check that a read which moves the serial
//! still reaches the descendants.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn walkVisits(page: helpers.Page) !usize {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return rare.update_walk_visits;
}

/// A box of 800 elements whose `on` class changes nothing its descendants
/// read, and a transition (so a geometry read updates style).
fn openBox() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.box { color: rgb(1, 2, 3); transition: opacity 0.2s } .box.on { color: rgb(1, 2, 3) } .box.moved { color: rgb(9, 9, 9) } .box p { margin: 1px }</style>';
        \\let html = '<div class="box" id="box">';
        \\for (let i = 0; i < 400; i++) html += '<p><span>s' + i + '</span></p>';
        \\document.body.innerHTML = html + '</div><div id="other">o</div>';
        \\document.getElementById('other').clientHeight;
    );
    return page;
}

fn keptSerialReadThenMark() !void {
    const page = try openBox();
    defer page.close();
    // A mark (a subject-only class), a read that resolves the box again and
    // keeps its serial (its style is the one it had), and a second mark.
    try page.run(
        \\const box = document.getElementById('box');
        \\box.classList.add('on');
        \\if (getComputedStyle(box).color !== 'rgb(1, 2, 3)') throw new Error('box: ' + getComputedStyle(box).color);
        \\box.classList.remove('on');
    );
    const before = try walkVisits(page);
    try page.run("document.getElementById('other').clientHeight;");
    const walked = (try walkVisits(page)) - before;
    if (walked > 10) std.debug.print("a mark, a read that kept the serial and a mark: the update walked {d} elements\n", .{walked});
    // The box (its serial kept, its descendants' caches stand) - not its
    // 800 descendants.
    try testing.expect(walked <= 10);
}

test "a read that keeps an invalidated element's serial leaves its subtree out of the next update" {
    try helpers.onFreshThread(keptSerialReadThenMark);
}

fn movedSerialReadReachesDescendants() !void {
    const page = try openBox();
    defer page.close();
    // A read that moves the box's serial (its colour changes): its
    // descendants inherit the new colour, and back again after the next mark.
    try page.run(
        \\const box = document.getElementById('box');
        \\const span = box.querySelector('span');
        \\box.classList.add('moved');
        \\if (getComputedStyle(box).color !== 'rgb(9, 9, 9)') throw new Error('box moved: ' + getComputedStyle(box).color);
        \\box.classList.add('on');
        \\document.getElementById('other').clientHeight;
        \\if (getComputedStyle(span).color !== 'rgb(9, 9, 9)') throw new Error('span after the move: ' + getComputedStyle(span).color);
        \\box.classList.remove('moved');
        \\if (getComputedStyle(box).color !== 'rgb(1, 2, 3)') throw new Error('box back: ' + getComputedStyle(box).color);
        \\box.classList.remove('on');
        \\document.getElementById('other').clientHeight;
        \\if (getComputedStyle(span).color !== 'rgb(1, 2, 3)') throw new Error('span back: ' + getComputedStyle(span).color);
    );
}

test "a read that moves an invalidated element's serial still reaches its descendants" {
    try helpers.onFreshThread(movedSerialReadReachesDescendants);
}
