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
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn rejections(page: helpers.Page) !usize {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return rare.ancestor_filter_rejections;
}

/// 200 `.item` elements, one of them inside a `.zz`, a rule for `.zz .item`
/// that only that one matches, and a transition (so a geometry read runs
/// the update walk, not only the read element's lineage).
fn openItems() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.item { color: rgb(1, 2, 3); transition: opacity 0.2s } .zz .item { color: rgb(9, 9, 9) } .zz .item::before { content: "z" }</style>';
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

/// How many styles `source`, the event loop's turns until it is idle, and a
/// geometry read resolved (the realm's style serial counter).
fn resolutionsDuring(page: helpers.Page, source: []const u8) !u64 {
    const realm = page.browser.current_context.?.document_instance.?.ctx;
    const before = dom.animations.effect_stack.nextStyleSerial(realm);
    if (before == 0) return error.NoStyleSerialCounter;
    try page.run(source);
    try page.settle();
    try page.run("document.body.clientHeight;");
    const after = dom.animations.effect_stack.nextStyleSerial(realm);
    return after - before - 1;
}

fn rejectedPositionalRuleReadsNoPosition() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // `.list > li:nth-child(2n)` names an ancestor no item has (the list's
    // id is "list", its class nothing): the walk's filter rejects it for
    // every item before :nth-child is evaluated, so no item records that
    // it read its position - as Blink's SelectorFilter rejects a rule
    // before SelectorChecker sets ChildrenAffectedByForwardPositionalRules
    // (element_rule_collector.cc, selector_checker.cc; read for the
    // design). Before the filter engaged, every item read it, and a
    // prepend resolved all 300 again (stylerecalc1_forced_read_test).
    try page.run(
        \\document.head.innerHTML = '<style>.list > li:nth-child(2n) { color: rgb(0, 128, 0) } #list > li:first-child { color: rgb(1, 2, 3) } li { transition: opacity 0.2s }</style>';
        \\let items = '';
        \\for (let i = 0; i < 300; i++) items += '<li id="item' + i + '"><a><b>x</b></a><p>y</p></li>';
        \\const list = document.createElement('ul');
        \\list.id = 'list';
        \\list.innerHTML = items;
        \\document.body.append(list);
        \\document.body.clientHeight;
        \\document.documentElement.style.setProperty('--walk', '1');
        \\document.body.clientHeight;
    );
    // A new first item: it and its subtree, and the old first item's
    // (:first-child no longer matches it) - not the other 299.
    const count = try resolutionsDuring(page, "const li = document.createElement('li'); li.id = 'new'; li.innerHTML = '<a><b>n</b></a>'; document.getElementById('list').prepend(li);");
    if (count > 20) std.debug.print("a prepend under a rejected positional rule resolved {d} styles\n", .{count});
    try testing.expect(count <= 20);
    try page.run(
        \\if (getComputedStyle(document.getElementById('new')).color !== 'rgb(1, 2, 3)') throw new Error('new: ' + getComputedStyle(document.getElementById('new')).color);
        \\if (getComputedStyle(document.getElementById('item0')).color === 'rgb(1, 2, 3)') throw new Error('item0 is still first');
        \\if (getComputedStyle(document.getElementById('item1')).color === 'rgb(0, 128, 0)') throw new Error('item1 matched .list');
        \\// The list gains the class: the rule's ancestor is there, every
        \\// second item matches it.
        \\document.getElementById('list').className = 'list';
        \\document.body.clientHeight;
        \\if (getComputedStyle(document.getElementById('item0')).color !== 'rgb(0, 128, 0)') throw new Error('item0 (second child) under .list: ' + getComputedStyle(document.getElementById('item0')).color);
        \\if (getComputedStyle(document.getElementById('item1')).color === 'rgb(0, 128, 0)') throw new Error('item1 (third child) under .list');
    );
}

test "a positional rule the walk's ancestor filter rejects reads no position: a prepend resolves the new first item and the old one, not their siblings" {
    try helpers.onFreshThread(rejectedPositionalRuleReadsNoPosition);
}
