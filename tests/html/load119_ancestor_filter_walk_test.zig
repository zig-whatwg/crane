//! GitHub #119 ([rulings load119-31, load119-34] (iv)): the step-16
//! update walk's ancestor filter (dom.style.ancestor_filter, Blink's
//! SelectorFilter) rejects a candidate rule whose ancestor compounds name an
//! id, class or type no ancestor of the element carries, before matching
//! it. The first build of it handed the filter to the resolution of the
//! lineage's ROOT (the document element, whose cached style a walk has
//! already made) instead of the element the walk visits: it rejected
//! nothing, and the saved espn.com copy's forced whole-document walks took
//! as long as before (79.7 against 81.0 ms a walk, wpt-results/lanes/
//! load119/walkab-7047a6968).
//!
//! These tests count the candidates the filter rejected (the engine's Rare
//! `ancestor_filter_rejections`, debug builds, where every rejected
//! candidate is matched too and a rejection of a matching rule panics).
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn rejections(page: helpers.Page) !usize {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return rare.ancestor_filter_rejections;
}

/// 200 `.item` elements, one of them inside a `.zz`, and a rule for
/// `.zz .item` that only that one matches.
fn openItems() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.item { color: rgb(1, 2, 3) } .zz .item { color: rgb(9, 9, 9) } .zz .item::before { content: "z" }</style>';
        \\let html = '<div class="zz"><p><span class="item" id="inside">in</span></p></div>';
        \\for (let i = 0; i < 199; i++) html += '<div><span class="item">i' + i + '</span></div>';
        \\document.body.innerHTML = html;
        \\document.body.clientHeight;
    );
    return page;
}

fn wholeDocumentWalkRejects() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openItems();
    defer page.close();
    const before = try rejections(page);
    // A custom property on the document element: every element inherits
    // it, so the update walks the whole document.
    try page.run(
        \\document.documentElement.style.setProperty('--walk', '1');
        \\document.body.clientHeight;
    );
    const rejected = (try rejections(page)) - before;
    if (rejected < 199) std.debug.print("a whole-document walk: the ancestor filter rejected {d} candidates\n", .{rejected});
    // `.zz .item` (and its ::before) for each of the 199 items outside the
    // `.zz`.
    try testing.expect(rejected >= 199);
    // The one inside still matches it, its ::before too.
    try page.run(
        \\const inside = document.getElementById('inside');
        \\if (getComputedStyle(inside).color !== 'rgb(9, 9, 9)') throw new Error('inside: ' + getComputedStyle(inside).color);
        \\if (getComputedStyle(inside, '::before').content !== '"z"') throw new Error('inside ::before: ' + getComputedStyle(inside, '::before').content);
        \\const outside = document.querySelectorAll('.item')[5];
        \\if (getComputedStyle(outside).color !== 'rgb(1, 2, 3)') throw new Error('outside: ' + getComputedStyle(outside).color);
    );
}

test "the update walk's ancestor filter rejects a rule for the element it visits whose ancestors no ancestor carries" {
    try helpers.onFreshThread(wholeDocumentWalkRejects);
}

fn movedIntoAncestorMatches() !void {
    const page = try openItems();
    defer page.close();
    // An item moved under the `.zz`, and a class `zz` given to another
    // item's parent: the walk's filter carries each new ancestor.
    try page.run(
        \\const items = document.querySelectorAll('.item');
        \\document.querySelector('.zz p').appendChild(items[3]);
        \\items[7].parentNode.className = 'zz';
        \\document.documentElement.style.setProperty('--walk', '2');
        \\document.body.clientHeight;
        \\if (getComputedStyle(items[3]).color !== 'rgb(9, 9, 9)') throw new Error('moved: ' + getComputedStyle(items[3]).color);
        \\if (getComputedStyle(items[7]).color !== 'rgb(9, 9, 9)') throw new Error('classed parent: ' + getComputedStyle(items[7]).color);
        \\if (getComputedStyle(items[8]).color !== 'rgb(1, 2, 3)') throw new Error('untouched: ' + getComputedStyle(items[8]).color);
    );
}

test "an element moved under an ancestor, or whose parent gains the class, matches that ancestor's rule after the walk" {
    try helpers.onFreshThread(movedIntoAncestorMatches);
}
