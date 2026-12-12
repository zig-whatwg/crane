//! GitHub #119 ([rulings nyt1-1, load119-17]): an element marked by
//! subject-only changes, whose style a read then resolved again with the
//! serial kept, still made the next step-16 update walk its whole subtree:
//! the read left its cache valid (`invalidated` clear), and the update kept
//! only an element whose cache was still invalidated
//! (engine.updateInvalidated's keep candidate). The read could keep the
//! serial only because every change that marked it reached it as a subject
//! alone (Cached.keep_serial, resolvedStyle's keep_eligible), so its
//! descendants' caches hold that serial and stand - the same reasoning as
//! PR #412's (a kept serial is the one they hold). nytimes.com's <body>
//! marks were all subject-only (load119's F2 trace, wpt-results/lanes/
//! load119/f2-trace-e0f84d2db), each followed by script's reads.
//!
//! Blink recalcs a child only when its parent's style changed
//! (StyleRecalcChange, core/css/style_recalc_change.h): a parent recalculated
//! early, by a read, to the style it had, leaves the children alone.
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

fn openBox() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.box { color: rgb(1, 2, 3); transition: opacity 0.2s } .box.on { color: rgb(1, 2, 3) } .box p { margin: 1px } .box.deep p { margin: 2px }</style>';
        \\let html = '<div class="box" id="box">';
        \\for (let i = 0; i < 400; i++) html += '<p><span>s' + i + '</span></p>';
        \\document.body.innerHTML = html + '</div><div id="other">o</div>';
        \\document.getElementById('other').clientHeight;
    );
    return page;
}

fn readThenUpdate() !void {
    const page = try openBox();
    defer page.close();
    // A subject-only mark, then a read that resolves the box again to the
    // style it had: no second mark before the update.
    try page.run(
        \\const box = document.getElementById('box');
        \\box.classList.add('on');
        \\if (getComputedStyle(box).color !== 'rgb(1, 2, 3)') throw new Error('box: ' + getComputedStyle(box).color);
    );
    const before = try walkVisits(page);
    try page.run("document.getElementById('other').clientHeight;");
    const walked = (try walkVisits(page)) - before;
    if (walked > 10) std.debug.print("a mark and a read that kept the serial: the update walked {d} elements\n", .{walked});
    try testing.expect(walked <= 10);
}

test "an update after a read that kept a subject-only mark's serial walks none of its subtree" {
    try helpers.onFreshThread(readThenUpdate);
}

fn subjectOnlyMarkAfterRead() !void {
    const page = try openBox();
    defer page.close();
    // A read that kept the serial, then another subject-only mark: still a
    // keep (the mark is the cache's own again, keep_serial set).
    try page.run(
        \\const box = document.getElementById('box');
        \\box.classList.add('on');
        \\getComputedStyle(box).color;
        \\box.classList.remove('on');
    );
    const before = try walkVisits(page);
    try page.run("document.getElementById('other').clientHeight;");
    const walked = (try walkVisits(page)) - before;
    if (walked > 10) std.debug.print("a read that kept the serial, then a subject-only mark: the update walked {d} elements\n", .{walked});
    try testing.expect(walked <= 10);
}

test "a subject-only mark after a read that kept the serial is still a keep" {
    try helpers.onFreshThread(subjectOnlyMarkAfterRead);
}

fn descendantMarkAfterRead() !void {
    const page = try openBox();
    defer page.close();
    // A read that kept the serial, then a mark descendant rules read
    // (`.box.deep p`): the update walks the subtree and the <p>s change.
    try page.run(
        \\const box = document.getElementById('box');
        \\box.classList.add('on');
        \\getComputedStyle(box).color;
        \\box.classList.add('deep');
    );
    const before = try walkVisits(page);
    try page.run("document.getElementById('other').clientHeight;");
    const walked = (try walkVisits(page)) - before;
    if (walked < 400) std.debug.print("a mark descendant rules read, after a read that kept the serial: the update walked only {d} elements\n", .{walked});
    try testing.expect(walked >= 400);
    try page.run(
        \\const p = document.getElementById('box').querySelector('p');
        \\if (getComputedStyle(p).marginTop !== '2px') throw new Error('p under .deep: ' + getComputedStyle(p).marginTop);
        \\document.getElementById('box').classList.remove('deep');
        \\getComputedStyle(document.getElementById('box')).color;
        \\document.getElementById('other').clientHeight;
        \\if (getComputedStyle(p).marginTop !== '1px') throw new Error('p back: ' + getComputedStyle(p).marginTop);
    );
}

test "a mark descendant rules read, after a read that kept the serial, walks the subtree and updates it" {
    try helpers.onFreshThread(descendantMarkAfterRead);
}
