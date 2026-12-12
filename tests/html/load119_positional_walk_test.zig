//! GitHub #119 ([rulings load119-22], F2c): a child inserted into or removed
//! from <body> re-resolved the whole document on nytimes.com. One rule,
//! `.g-infobox:first-of-type .g-infobox_inner`, puts a positional
//! pseudo-class in an ancestor position, and a child-list change under a
//! parent whose children positional rules read marked every child of that
//! parent as a non-subject: #app's 6,000 elements resolved again at each
//! script an ad loop put into body and took out - 71 of 77 whole-document
//! walks in one round, 35 s, its load at 52 s
//! (wpt-results/lanes/load119/hs-trace-7d6066400).
//!
//! Blink invalidates every child there as a subject and, below them, only
//! the elements that carry a feature of those rules' subjects: the
//! NthSiblingInvalidationSet matches every sibling and holds the features
//! right of the positional compound in its sibling-descendant set
//! (RuleInvalidationDataVisitor::AddFeaturesToInvalidationSetsForSimpleSelector,
//! core/css/invalidation/rule_invalidation_data_visitor.cc;
//! StyleInvalidator::SiblingData::MatchCurrentInvalidationSets, which pushes
//! that set; scheduled by ContainerNode::CheckForSiblingStyleChanges ->
//! StyleEngine::ScheduleNthPseudoInvalidations). :first-child and
//! :last-child get the same treatment through their own pseudo invalidation
//! sets (Element::PseudoStateChanged(kPseudoFirstChild), ...LastChild).
//! These tests count the styles one insertion or removal and a geometry
//! read resolve (the realm's style serial counter), and check the values
//! the positions change.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

/// How many styles (elements and pseudo-elements) `source` resolved.
fn resolutionsDuring(page: helpers.Page, source: []const u8) !u64 {
    const realm = documentOf(page).ctx;
    const before = dom.animations.effect_stack.nextStyleSerial(realm);
    if (before == 0) return error.NoStyleSerialCounter;
    try page.run(source);
    const after = dom.animations.effect_stack.nextStyleSerial(realm);
    return after - before - 1;
}

fn expectFew(page: helpers.Page, what: []const u8, source: []const u8) !void {
    const count = try resolutionsDuring(page, source);
    if (count > 20) std.debug.print("{s} resolved {d} styles\n", .{ what, count });
    // The changed children, #app as a subject, the one element the rule's
    // subject names - not #app's 1,200 descendants.
    try std.testing.expect(count <= 20);
}

/// <body> holding #app (class `panel`, 300 cards of 4 elements and one
/// `.lead`) under `rules`, read once.
fn openApp(comptime rules: []const u8) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  body { color: rgb(1, 2, 3); }
        \\  .card { margin: 4px; transition: opacity 0.2s; }
        \\
    ++ rules ++
        \\
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '<div id="app" class="panel"><p class="lead" id="lead">lead</p>';
        \\for (let i = 0; i < 300; i++) html += '<div class="card"><h3 class="title">Headline ' + i + '</h3><p class="meta"><span>by someone</span></p></div>';
        \\document.body.innerHTML = html + '</div>';
        \\$('lead').clientHeight;
    );
    return page;
}

fn expectLead(page: helpers.Page, comptime color: []const u8, comptime what: []const u8) !void {
    try page.run("if (getComputedStyle($('lead')).color !== '" ++ color ++ "') throw new Error('" ++ what ++ ": .lead reads ' + getComputedStyle($('lead')).color);");
}

fn firstOfTypeInAncestorPosition() !void {
    const page = try openApp(".panel:first-of-type .lead { color: rgb(200, 0, 0); }");
    defer page.close();
    try expectLead(page, "rgb(200, 0, 0)", "#app first of its type");
    try expectFew(page, "a script appended to body", "globalThis.s = document.createElement('script'); document.body.append(s); $('lead').clientHeight;");
    try expectFew(page, "the script removed", "s.remove(); $('lead').clientHeight;");
    // A div put first: #app is no longer the first div, and .lead follows.
    try expectFew(page, "a div put first in body", "globalThis.d = document.createElement('div'); document.body.prepend(d); $('lead').clientHeight;");
    try expectLead(page, "rgb(1, 2, 3)", "#app second of its type");
    try expectFew(page, "the div removed", "d.remove(); $('lead').clientHeight;");
    try expectLead(page, "rgb(200, 0, 0)", "#app first of its type again");
}

test "a child inserted into or removed from a parent whose children :first-of-type reads in an ancestor position resolves the children and the rule's subjects, not their subtrees" {
    try helpers.onFreshThread(firstOfTypeInAncestorPosition);
}

fn nthLastChildInAncestorPosition() !void {
    const page = try openApp(".panel:nth-last-child(1) .lead { color: rgb(200, 0, 0); }");
    defer page.close();
    try expectLead(page, "rgb(200, 0, 0)", "#app the last child");
    // An element appended after #app: #app is no longer the last child.
    try expectFew(page, "an element appended to body", "globalThis.i = document.createElement('i'); document.body.append(i); $('lead').clientHeight;");
    try expectLead(page, "rgb(1, 2, 3)", "#app before an appended element");
    try expectFew(page, "the element removed", "i.remove(); $('lead').clientHeight;");
    try expectLead(page, "rgb(200, 0, 0)", "#app the last child again");
}

test "a child inserted into or removed from a parent whose children :nth-last-child() reads in an ancestor position resolves the children and the rule's subjects, not their subtrees" {
    try helpers.onFreshThread(nthLastChildInAncestorPosition);
}

fn firstChildInAncestorPosition() !void {
    const page = try openApp(".panel:first-child .lead { color: rgb(200, 0, 0); }");
    defer page.close();
    try expectLead(page, "rgb(200, 0, 0)", "#app the first child");
    try expectFew(page, "an element put first in body", "globalThis.i = document.createElement('i'); document.body.prepend(i); $('lead').clientHeight;");
    try expectLead(page, "rgb(1, 2, 3)", "#app after a prepended element");
    try expectFew(page, "the element removed", "i.remove(); $('lead').clientHeight;");
    try expectLead(page, "rgb(200, 0, 0)", "#app the first child again");
}

test "an element put first in or taken first from a parent whose children :first-child reads in an ancestor position resolves the old first child and the rule's subjects, not its subtree" {
    try helpers.onFreshThread(firstChildInAncestorPosition);
}

fn lastChildInAncestorPosition() !void {
    const page = try openApp(".panel:last-child .lead { color: rgb(200, 0, 0); }");
    defer page.close();
    try expectLead(page, "rgb(200, 0, 0)", "#app the last child");
    try expectFew(page, "a script appended to body", "globalThis.s = document.createElement('script'); document.body.append(s); $('lead').clientHeight;");
    try expectLead(page, "rgb(1, 2, 3)", "#app before an appended script");
    try expectFew(page, "the script removed", "s.remove(); $('lead').clientHeight;");
    try expectLead(page, "rgb(200, 0, 0)", "#app the last child again");
}

test "an element appended to or taken last from a parent whose children :last-child reads in an ancestor position resolves the old last child and the rule's subjects, not its subtree" {
    try helpers.onFreshThread(lastChildInAncestorPosition);
}

fn positionalLeftOfSiblingCombinator() !void {
    const page = try openApp(".panel:first-of-type ~ .after { color: rgb(200, 0, 0); }");
    defer page.close();
    try page.run("globalThis.a = document.createElement('p'); a.className = 'after'; a.id = 'after'; document.body.append(a); $('lead').clientHeight;");
    try page.run("if (getComputedStyle($('after')).color !== 'rgb(200, 0, 0)') throw new Error('.after: ' + getComputedStyle($('after')).color);");
    // Every child of body is resolved again; the reads reach the siblings,
    // and no sibling's descendants.
    // A div put first: #app is no longer the first div, and .after follows.
    try expectFew(page, "a div put first in body", "globalThis.d = document.createElement('div'); document.body.prepend(d); $('lead').clientHeight;");
    try page.run("if (getComputedStyle($('after')).color !== 'rgb(1, 2, 3)') throw new Error('.after after a div put first: ' + getComputedStyle($('after')).color);");
    try expectFew(page, "the div removed", "d.remove(); $('lead').clientHeight;");
    try page.run("if (getComputedStyle($('after')).color !== 'rgb(200, 0, 0)') throw new Error('.after after the div removed: ' + getComputedStyle($('after')).color);");
}

test "a child inserted into a parent whose children a positional pseudo-class left of ~ reads resolves the children, not their subtrees" {
    try helpers.onFreshThread(positionalLeftOfSiblingCombinator);
}
