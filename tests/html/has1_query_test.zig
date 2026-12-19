//! GitHub #622, [ruling has1-3]: a DOM query has the style update's
//! quadratic cost too - `querySelectorAll('.section:has(.flag) .title')`
//! asks the section's :has(.flag) for every title it tries, each a walk of
//! the section's subtree. Blink (a CheckPseudoHasCacheScope in
//! SelectorQuery's QueryAll, QueryFirst, Closest and Matches), WebKit (a
//! SelectorMatchingState per SelectorDataList execution and closest) and
//! Stylo (SelectorCaches per dom_apis call) keep the results for the query.
//!
//! querySelector, querySelectorAll and closest now keep them for the call
//! (selector_matching.HasCache) when their list has a :has() evaluated on
//! other elements than the candidates - left of a combinator, or inside
//! :nth-child(of S); a list without one makes no cache. These tests count
//! the walks and the kept answers (the document's HasCache counters, which
//! Debug builds add each query's to) and check each answer against
//! Element.matches(), which keeps none.
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

const Counts = struct { evaluations: usize, hits: usize };

fn counts(page: helpers.Page) !Counts {
    const engine = dom.style.engine.engineOf(documentOf(page)) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return .{ .evaluations = rare.has_cache.evaluations, .hits = rare.has_cache.hits };
}

fn countsDuring(page: helpers.Page, source: []const u8) !Counts {
    const before = try counts(page);
    try page.run(source);
    const after = try counts(page);
    return .{ .evaluations = after.evaluations - before.evaluations, .hits = after.hits - before.hits };
}

/// 100 cards of 12 elements under one `.section`, one `.flag` in card 7's
/// byline; `cards` and `titles` on the global. A whole-tree read made the
/// document's style state (the counters live there).
fn openCards() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\function card(i) {
        \\  return '<div class="card" id="card' + i + '">' +
        \\    '<h3 class="title"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
        \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul>' +
        \\    '</div>';
        \\}
        \\let html = '<div class="section" id="section">';
        \\for (let i = 0; i < 100; i++) html += card(i);
        \\document.body.innerHTML = html + '</div>';
        \\globalThis.cards = Array.from(document.querySelectorAll('.card'));
        \\globalThis.titles = Array.from(document.querySelectorAll('.title'));
        \\cards[7].querySelector('.meta span').classList.add('flag');
        \\cards[2].querySelector('time').classList.add('badge');
        \\cards[40].querySelector('li').classList.add('badge');
        \\document.body.innerText.length;
        \\globalThis.same = (got, selector) => {
        \\  const want = Array.from(document.querySelectorAll('*')).filter(e => e.matches(selector));
        \\  if (got.length !== want.length || got.some((e, i) => e !== want[i])) throw new Error(selector + ': ' + got.length + ' found, ' + want.length + ' match');
        \\};
    );
    return page;
}

fn querySelectorAllWalksOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openCards();
    defer page.close();
    const during = try countsDuring(page,
        \\globalThis.found = document.querySelectorAll('.section:has(.flag) .title');
    );
    if (during.evaluations != 1 or during.hits < 99) std.debug.print("querySelectorAll: the section's :has(.flag) walked {d} times, kept answers {d}\n", .{ during.evaluations, during.hits });
    try testing.expectEqual(@as(usize, 1), during.evaluations);
    try testing.expect(during.hits >= 99);
    try page.run("same(Array.from(found), '.section:has(.flag) .title'); if (found.length !== 100) throw new Error(found.length + ' titles');");
    // The flag removed: the next query walks again, and finds none.
    const after = try countsDuring(page,
        \\cards[7].querySelector('.flag').classList.remove('flag');
        \\globalThis.found = document.querySelectorAll('.section:has(.flag) .title');
    );
    try testing.expectEqual(@as(usize, 1), after.evaluations);
    try page.run("if (found.length !== 0) throw new Error(found.length + ' titles after the flag went');");
}

test "querySelectorAll walks an ancestor's :has() once for the call, not once per candidate" {
    try helpers.onFreshThread(querySelectorAllWalksOnce);
}

fn querySelectorAndClosestWalkOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openCards();
    defer page.close();
    // No title matches: querySelector tries all 100.
    const first = try countsDuring(page,
        \\globalThis.found = document.querySelector('.section:has(.nope) .title');
    );
    try testing.expectEqual(@as(usize, 1), first.evaluations);
    try testing.expect(first.hits >= 99);
    try page.run("if (found !== null) throw new Error('found ' + found.id);");
    // closest from a button: the button, its li, ul and card each try the
    // section's :has() through `*`, none matches.
    const nearest = try countsDuring(page,
        \\globalThis.found = cards[50].querySelector('.btn').closest('.section:has(.nope) *');
    );
    try testing.expectEqual(@as(usize, 1), nearest.evaluations);
    try testing.expect(nearest.hits >= 3);
    try page.run(
        \\if (found !== null) throw new Error('closest found ' + found.tagName);
        \\const near = cards[50].querySelector('.btn').closest('.section:has(.flag) li');
        \\if (near !== cards[50].querySelector('li')) throw new Error('closest with the flag: ' + (near && near.tagName));
    );
}

test "querySelector and closest walk an ancestor's :has() once for the call" {
    try helpers.onFreshThread(querySelectorAndClosestWalkOnce);
}

fn nthOfAndSiblingsWalkOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openCards();
    defer page.close();
    // :nth-child(of :has()) counts the earlier cards that match for every
    // card it tries: 4,950 walks for 100 cards without kept answers.
    const nth = try countsDuring(page,
        \\globalThis.found = document.querySelectorAll('.card:nth-child(2 of :has(.badge)) .title, .card:nth-last-child(1 of :has(.badge)) .meta');
    );
    if (nth.evaluations > 200) std.debug.print(":nth-child(of :has()): {d} walks, {d} kept answers\n", .{ nth.evaluations, nth.hits });
    try testing.expect(nth.evaluations <= 200);
    try testing.expect(nth.hits > 0);
    try page.run("same(Array.from(found), '.card:nth-child(2 of :has(.badge)) .title, .card:nth-last-child(1 of :has(.badge)) .meta'); if (found.length !== 2) throw new Error(found.length + ' found');");
    // Sibling arguments: each card asked once per argument.
    const siblings = try countsDuring(page,
        \\cards[30].classList.add('hot');
        \\globalThis.found = document.querySelectorAll('.card:has(~ .hot) li, .card:has(+ .card .badge) .btn');
    );
    try testing.expect(siblings.evaluations <= 200);
    try testing.expect(siblings.hits > 0);
    try page.run("same(Array.from(found), '.card:has(~ .hot) li, .card:has(+ .card .badge) .btn'); if (found.length !== 96) throw new Error(found.length + ' found');");
}

test ":nth-child(of :has()) and sibling :has() arguments in a query walk once per anchor" {
    try helpers.onFreshThread(nthOfAndSiblingsWalkOnce);
}

fn plainQueriesMakeNoCache() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openCards();
    defer page.close();
    // A :has() only in the subject compound - each candidate asked once -
    // and lists with no :has() at all make no cache: nothing counted.
    const during = try countsDuring(page,
        \\globalThis.a = document.querySelectorAll('.card:has(.badge)');
        \\globalThis.b = document.querySelectorAll(':is(.card:has(.flag), .meta:has(.badge))');
        \\globalThis.c = document.querySelectorAll('.section .card .title');
        \\globalThis.d = document.querySelector('#card9 .btn:not(.x)');
        \\globalThis.e = cards[3].querySelector('.btn').closest('.card');
    );
    try testing.expectEqual(@as(usize, 0), during.evaluations);
    try testing.expectEqual(@as(usize, 0), during.hits);
    try page.run(
        \\same(Array.from(a), '.card:has(.badge)'); if (a.length !== 2) throw new Error('a ' + a.length);
        \\same(Array.from(b), ':is(.card:has(.flag), .meta:has(.badge))'); if (b.length !== 2) throw new Error('b ' + b.length);
        \\if (c.length !== 100 || d !== cards[9].querySelector('.btn') || e !== cards[3]) throw new Error('plain queries');
    );
}

test "a query whose :has() is only in its subject compound, or has none, makes no cache" {
    try helpers.onFreshThread(plainQueriesMakeNoCache);
}
