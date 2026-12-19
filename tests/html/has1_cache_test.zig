//! GitHub #622: a :has() evaluated on an element other than the one being
//! styled - an ancestor's in `.section:has(.flag) .title`, a sibling's, one
//! inside :is() or :not() there, one :nth-child(of S) matches against each
//! sibling - was walked again for every element the rule styles. On a page
//! of 3,000 elements, toggling `.flag` cost 171 M instructions a change and
//! read against 63 M for the same restyle under `.section.zone .title`: each
//! of the 250 titles walked the section's subtree for `.flag`.
//!
//! A style update and every TreeStyleReader scope now keep the results
//! (selector_matching.HasCache, on the document's StyleEngine.Rare): one
//! walk per anchor and argument for the extent, its result and the
//! singleton states it read (focus, hover, active, target) given to every
//! later match - Blink's CheckPseudoHasCacheScope for one style recalc,
//! WebKit's SelectorMatchingState for one TreeResolver pass, Stylo's
//! RelativeSelectorCache for one traversal. Nothing survives the extent, so
//! a mutation between two updates never meets an earlier result.
//!
//! These tests count the walks (the cache's Debug `evaluations`) and the
//! answers it gave (`hits`), and check every styled element against the
//! selector's own answer (Element.matches) after each change.
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const input = @import("html").user_input;
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

const Counts = struct { evaluations: usize, hits: usize };

/// The document's :has() walks and cache answers so far (Debug builds).
fn counts(page: helpers.Page) !Counts {
    const engine = dom.style.engine.engineOf(documentOf(page)) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return .{ .evaluations = rare.has_cache.evaluations, .hits = rare.has_cache.hits };
}

/// The walks and answers `source` made.
fn countsDuring(page: helpers.Page, source: []const u8) !Counts {
    const before = try counts(page);
    try page.run(source);
    const after = try counts(page);
    return .{ .evaluations = after.evaluations - before.evaluations, .hits = after.hits - before.hits };
}

/// tests/perf/workloads/style-recalc.html's cards: `cards` cards of 12
/// elements under one `.section`, `sheet` the page's rules. `cards`,
/// `titles` and `$` are left on the global.
fn openCards(comptime cards: usize, comptime sheet: []const u8) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run("document.head.innerHTML = `<style>" ++ sheet ++ "</style>`;" ++
        \\globalThis.$ = (s) => document.querySelector(s);
        \\function card(i) {
        \\  return '<div class="card" id="card' + i + '">' +
        \\    '<h3 class="title"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
        \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul>' +
        \\    '</div>';
        \\}
        \\let html = '<div class="section" id="section">';
    ++ "for (let i = 0; i < " ++ std.fmt.comptimePrint("{d}", .{cards}) ++ "; i++) html += card(i);" ++
        \\document.body.innerHTML = html + '</div>';
        \\globalThis.cards = Array.from(document.querySelectorAll('.card'));
        \\globalThis.titles = Array.from(document.querySelectorAll('.title'));
        \\cards[0].clientHeight;
    );
    return page;
}

/// A script that throws unless every element `selector` finds has the
/// computed `property` its own match of `rule` says: `on` when
/// Element.matches(rule), else `off`.
fn expectEvery(comptime selector: []const u8, comptime rule: []const u8, comptime property: []const u8, comptime on: []const u8, comptime off: []const u8) []const u8 {
    return "for (const e of document.querySelectorAll('" ++ selector ++ "')) {" ++
        " const want = e.matches('" ++ rule ++ "') ? '" ++ on ++ "' : '" ++ off ++ "';" ++
        " const got = getComputedStyle(e)." ++ property ++ ";" ++
        " if (got !== want) throw new Error('" ++ rule ++ " on ' + (e.closest('.card') || e).id + ' ' + e.className + ': " ++ property ++ " ' + got + ', want ' + want);" ++
        " }";
}

// ---------------------------------------------------------------------------
// The #622 shape: one anchor, every title under it
// ---------------------------------------------------------------------------

const ancestor_sheet =
    \\.card { margin: 4px; transition: opacity 0.2s; }
    \\.card .title { color: rgb(10, 20, 30); }
    \\.section:has(.flag) .title { color: rgb(0, 124, 0); }
;

const title_check = expectEvery(".title", ".section:has(.flag) .title", "color", "rgb(0, 124, 0)", "rgb(10, 20, 30)");

fn ancestorAnchorEvaluatedOncePerUpdate() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openCards(100, ancestor_sheet);
    defer page.close();
    try page.run("globalThis.span = cards[7].querySelector('.meta span');");
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        // The toggle, then a geometry read: one style update restyles the
        // section's 100 titles, each matching `.section:has(.flag) .title`
        // on the same anchor.
        const during = try countsDuring(page,
            \\span.classList.toggle('flag');
            \\cards[(globalThis.k = ((globalThis.k || 0) + 7) % cards.length)].clientHeight;
        );
        if (during.evaluations != 1 or during.hits < 99)
            std.debug.print("toggle {d}: the section's :has(.flag) was walked {d} times and answered by the cache {d} times\n", .{ i, during.evaluations, during.hits });
        // One walk for the update, however many titles it styles ...
        try testing.expectEqual(@as(usize, 1), during.evaluations);
        // ... and the cache answered the other 99 (it engaged).
        try testing.expect(during.hits >= 99);
        try page.run(title_check);
    }
}

test "a :has() in an ancestor position is walked once per anchor in a style update, not once per element it styles" {
    try helpers.onFreshThread(ancestorAnchorEvaluatedOncePerUpdate);
}

// ---------------------------------------------------------------------------
// Mutations inside the anchor between updates
// ---------------------------------------------------------------------------

fn mutationsBetweenUpdates() !void {
    const page = try openCards(40, ancestor_sheet);
    defer page.close();
    const steps = [_][]const u8{
        // Deep inside the anchor, on and off.
        "cards[3].querySelector('.btn').classList.add('flag');",
        "cards[3].querySelector('.btn').classList.remove('flag');",
        // An element inserted with the class, then removed.
        "globalThis.extra = document.createElement('b'); extra.className = 'flag'; cards[20].querySelector('.meta').append(extra);",
        "extra.remove();",
        // The anchor's own class: :has() reads its descendants only.
        "$('#section').classList.add('flag');",
        "$('#section').classList.remove('flag');",
        // Two flags, one removed: the other still matches.
        "cards[1].querySelector('time').classList.add('flag'); cards[30].querySelector('li').classList.add('flag');",
        "cards[1].querySelector('time').classList.remove('flag');",
        // The last flagged element moved out of the anchor.
        "document.body.append(cards[30].querySelector('li.flag'));",
        // And back in, under another card.
        "cards[2].querySelector('.list').append($('body > li.flag'));",
        // A class attribute set whole, then the element's id changed (no :has() reads it).
        "cards[9].querySelector('span').setAttribute('class', 'x flag y');",
        "$('li.flag').remove(); cards[9].querySelector('span').id = 'renamed';",
        "cards[9].querySelector('span').className = '';",
    };
    for (steps) |step| {
        try page.run(step);
        // A geometry read, so the step's update runs before the check reads.
        try page.run("cards[11].clientHeight;");
        try page.run(title_check);
    }
}

test "the titles follow every change inside the anchor between updates: no :has() result outlives its update" {
    try helpers.onFreshThread(mutationsBetweenUpdates);
}

// ---------------------------------------------------------------------------
// Positions: subject, ancestor, inside :is() / :not() / :where(), :nth-child(of)
// ---------------------------------------------------------------------------

const positions_sheet =
    \\.card { margin: 4px; transition: opacity 0.2s; }
    \\.title, .meta, .btn { color: rgb(10, 20, 30); }
    \\.section:has(.flag) { outline-color: rgb(0, 0, 120); }
    \\.section:has(.flag) .title { color: rgb(0, 124, 0); }
    \\.section:not(:has(.off)) .meta { color: rgb(1, 2, 3); }
    \\:is(.section:has(.flag)) .btn { color: rgb(4, 5, 6); }
    \\:where(.card:has(.badge)) .title { background-color: rgb(7, 8, 9); }
    \\.card:nth-child(2 of :has(.badge)) .meta { background-color: rgb(9, 9, 9); }
;

const positions_check =
    expectEvery(".section", ".section:has(.flag)", "outlineColor", "rgb(0, 0, 120)", "rgb(0, 0, 0)") ++
    expectEvery(".title", ".section:has(.flag) .title", "color", "rgb(0, 124, 0)", "rgb(10, 20, 30)") ++
    expectEvery(".meta", ".section:not(:has(.off)) .meta", "color", "rgb(1, 2, 3)", "rgb(10, 20, 30)") ++
    expectEvery(".btn", ":is(.section:has(.flag)) .btn", "color", "rgb(4, 5, 6)", "rgb(10, 20, 30)") ++
    expectEvery(".title", ":where(.card:has(.badge)) .title", "backgroundColor", "rgb(7, 8, 9)", "rgba(0, 0, 0, 0)") ++
    expectEvery(".meta", ".card:nth-child(2 of :has(.badge)) .meta", "backgroundColor", "rgb(9, 9, 9)", "rgba(0, 0, 0, 0)");

fn positions() !void {
    const page = try openCards(30, positions_sheet);
    defer page.close();
    const steps = [_][]const u8{
        "",
        "cards[4].querySelector('time').classList.add('flag');",
        "cards[6].querySelector('li').classList.add('off');",
        "cards[2].querySelector('span').classList.add('badge'); cards[9].querySelector('.btn').classList.add('badge');",
        "cards[4].querySelector('time').classList.remove('flag'); cards[20].querySelector('li').classList.add('badge');",
        "cards[2].querySelector('span').classList.remove('badge');",
        "cards[6].querySelector('li').classList.remove('off'); cards[0].querySelector('a').classList.add('flag');",
    };
    for (steps) |step| {
        try page.run(step);
        try page.run("cards[17].clientHeight;");
        try page.run(positions_check);
    }
}

test "subject, ancestor, :is(), :not(), :where() and :nth-child(of :has()) follow every change" {
    try helpers.onFreshThread(positions);
}

fn positionsWalkEachAnchorOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const cards = 30;
    const page = try openCards(cards, positions_sheet);
    defer page.close();
    try page.run(
        \\cards[4].querySelector('time').classList.add('flag');
        \\cards[2].querySelector('span').classList.add('badge'); cards[20].querySelector('li').classList.add('badge');
        \\cards[1].clientHeight;
    );
    // A custom property on the document element: every element inherits
    // it, so the update restyles the whole document.
    const during = try countsDuring(page,
        \\document.documentElement.style.setProperty('--walk', '1');
        \\cards[1].clientHeight;
    );
    // Per update: the section for its three arguments in ancestor
    // positions and once as a subject, and each card for `:where(.card:has(
    // .badge))` and for `:nth-child(2 of :has(.badge))` (the second counts
    // every earlier card: 465 walks for 30 cards without the cache).
    const bound = 2 * cards + 4;
    if (during.evaluations > bound or during.hits == 0)
        std.debug.print("a whole-document update walked :has() arguments {d} times (bound {d}), the cache answered {d}\n", .{ during.evaluations, bound, during.hits });
    try testing.expect(during.evaluations <= bound);
    try testing.expect(during.hits > 0);
    try page.run(positions_check);
}

test "a whole-document update walks each :has() argument once per anchor, :nth-child(of :has()) included" {
    try helpers.onFreshThread(positionsWalkEachAnchorOnce);
}

// ---------------------------------------------------------------------------
// Sibling arguments
// ---------------------------------------------------------------------------

const siblings_sheet =
    \\.card { margin: 4px; transition: opacity 0.2s; }
    \\.title, .meta { color: rgb(10, 20, 30); }
    \\.card:has(+ .card .flag) .title { color: rgb(0, 124, 0); }
    \\.card:has(~ .card.hot) .meta { color: rgb(1, 2, 3); }
    \\.card:has(+ .hot) li { background-color: rgb(9, 9, 9); }
;

const siblings_check =
    expectEvery(".title", ".card:has(+ .card .flag) .title", "color", "rgb(0, 124, 0)", "rgb(10, 20, 30)") ++
    expectEvery(".meta", ".card:has(~ .card.hot) .meta", "color", "rgb(1, 2, 3)", "rgb(10, 20, 30)") ++
    expectEvery("li", ".card:has(+ .hot) li", "backgroundColor", "rgb(9, 9, 9)", "rgba(0, 0, 0, 0)");

fn siblings() !void {
    const page = try openCards(30, siblings_sheet);
    defer page.close();
    const steps = [_][]const u8{
        "",
        "cards[10].classList.add('hot');",
        "cards[5].querySelector('time').classList.add('flag');",
        "cards[10].classList.remove('hot'); cards[25].classList.add('hot');",
        "cards[5].querySelector('time').classList.remove('flag'); cards[0].querySelector('.btn').classList.add('flag');",
        "cards[25].remove(); cards[0].querySelector('.btn').classList.remove('flag');",
        "$('#section').prepend(cards[25]); cards[3].classList.add('hot');",
    };
    for (steps) |step| {
        try page.run(step);
        try page.run("document.querySelector('.card:last-child').clientHeight;");
        try page.run(siblings_check);
    }
}

test ":has(+ ...) and :has(~ ...) in ancestor positions follow every change of the siblings" {
    try helpers.onFreshThread(siblings);
}

fn siblingsWalkEachAnchorOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const cards = 30;
    const page = try openCards(cards, siblings_sheet);
    defer page.close();
    try page.run("cards[12].classList.add('hot'); cards[1].clientHeight;");
    const during = try countsDuring(page,
        \\document.documentElement.style.setProperty('--walk', '1');
        \\cards[1].clientHeight;
    );
    // Each card once per argument: `.card:has(+ .hot) li` styles three
    // items of each card, which ask the same card.
    const bound = 3 * cards;
    if (during.evaluations > bound or during.hits == 0)
        std.debug.print("a whole-document update walked sibling :has() arguments {d} times (bound {d}), the cache answered {d}\n", .{ during.evaluations, bound, during.hits });
    try testing.expect(during.evaluations <= bound);
    try testing.expect(during.hits > 0);
    try page.run(siblings_check);
}

test "a whole-document update walks each sibling :has() argument once per anchor" {
    try helpers.onFreshThread(siblingsWalkEachAnchorOnce);
}

// ---------------------------------------------------------------------------
// What the argument read is given to every later match
// ---------------------------------------------------------------------------

fn focusReadReachesEveryTitle() !void {
    const page = try openCards(20,
        \\.card { margin: 4px; transition: opacity 0.2s; }
        \\.card .title { color: rgb(10, 20, 30); }
        \\.section:has(input:focus) .title { color: rgb(0, 124, 0); }
    );
    defer page.close();
    const check = expectEvery(".title", ".section:has(input:focus) .title", "color", "rgb(0, 124, 0)", "rgb(10, 20, 30)");
    try page.run(
        \\globalThis.field = document.createElement('input');
        \\cards[3].querySelector('.meta').append(field);
        \\cards[0].clientHeight;
    );
    try page.run(check);
    // The titles' styles read :focus through the section's :has(): each of
    // them, not only the one whose match walked the argument, depends on
    // where focus is.
    try page.run("field.focus(); if (!field.matches(':focus')) throw new Error('no focus'); cards[1].clientHeight;");
    try page.run(check);
    try page.run("field.blur(); cards[1].clientHeight;");
    try page.run(check);
    try page.run("field.focus(); cards[1].clientHeight;");
    try page.run(check);
}

test "every title under `.section:has(input:focus)` follows focus, not only the first one matched" {
    try helpers.onFreshThread(focusReadReachesEveryTitle);
}

fn hoverReadReachesEveryTitle() !void {
    const page = try openCards(20,
        \\.card { margin: 4px; transition: opacity 0.2s; }
        \\.card .title { color: rgb(10, 20, 30); }
        \\.section:has(.btn:hover) .title { color: rgb(0, 124, 0); }
    );
    defer page.close();
    const check = expectEvery(".title", ".section:has(.btn:hover) .title", "color", "rgb(0, 124, 0)", "rgb(10, 20, 30)");
    try page.run(check);
    const document = documentOf(page);
    // Its card: no .btn is hovered there.
    const card = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("card5"))).?;
    var pointer: input.Pointer = .{};
    // Onto a card's first button, then off it onto its card, then back.
    try page.run("globalThis.target = cards[5].querySelector('.btn'); target.id = 'hovered';");
    const target = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("hovered"))).?;
    input.pointerMove(&pointer, target, .{});
    try page.run("if (!target.matches(':hover')) throw new Error('no hover'); cards[1].clientHeight;");
    try page.run(check);
    input.pointerMove(&pointer, card, .{});
    try page.run("if (target.matches(':hover')) throw new Error('still hovered'); cards[1].clientHeight;");
    try page.run(check);
    input.pointerMove(&pointer, target, .{});
    try page.run("cards[1].clientHeight;");
    try page.run(check);
}

test "every title under `.section:has(.btn:hover)` follows hover, not only the first one matched" {
    try helpers.onFreshThread(hoverReadReachesEveryTitle);
}

// ---------------------------------------------------------------------------
// A :has() in a shadow host's own rules, and :has() inside :has()
// ---------------------------------------------------------------------------

fn hostHas() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>.x { transition: opacity 0.2s; }</style>';
        \\globalThis.host = document.createElement('div');
        \\document.body.append(host);
        \\const shadow = host.attachShadow({ mode: 'open' });
        \\shadow.innerHTML = '<style>:host:has(.flag) .x { color: rgb(0, 124, 0); } .x { color: rgb(10, 20, 30); }</style>' +
        \\  Array.from({ length: 20 }, (_, i) => '<p><span class="x" id="x' + i + '">' + i + '</span></p>').join('');
        \\globalThis.xs = Array.from(shadow.querySelectorAll('.x'));
        \\globalThis.checkXs = (want) => { for (const x of xs) if (getComputedStyle(x).color !== want) throw new Error(x.id + ': ' + getComputedStyle(x).color + ', want ' + want); };
        \\host.clientHeight;
        \\checkXs('rgb(10, 20, 30)');
        \\xs[7].parentNode.classList.add('flag'); host.clientHeight; checkXs('rgb(0, 124, 0)');
        \\xs[7].parentNode.classList.remove('flag'); host.clientHeight; checkXs('rgb(10, 20, 30)');
        \\xs[3].classList.add('flag'); host.clientHeight; checkXs('rgb(0, 124, 0)');
    );
}

test "`:host:has(.flag) .x` follows the flag for every .x of the shadow tree" {
    try helpers.onFreshThread(hostHas);
}

fn nestedHasRejected() !void {
    const page = try openCards(5,
        \\.card { margin: 4px; transition: opacity 0.2s; }
        \\.section:has(.card:has(.flag)) .title { color: rgb(200, 0, 0); }
        \\.title { color: rgb(10, 20, 30); }
    );
    defer page.close();
    // Selectors 4 4.5: ":has() is not valid within :has()" - the rule is
    // dropped, so it never applies.
    try page.run(
        \\const rules = document.styleSheets[0].cssRules;
        \\if (rules.length !== 2) throw new Error(rules.length + ' rules: ' + Array.from(rules).map(r => r.selectorText).join(' | '));
        \\cards[2].querySelector('span').classList.add('flag');
        \\cards[0].clientHeight;
        \\for (const t of titles) if (getComputedStyle(t).color !== 'rgb(10, 20, 30)') throw new Error('title ' + getComputedStyle(t).color);
    );
}

test ":has() inside :has() is invalid, so such a rule never applies" {
    try helpers.onFreshThread(nestedHasRejected);
}

// ---------------------------------------------------------------------------
// A reader scope with no style update
// ---------------------------------------------------------------------------

fn readerScopeWalksOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    // No transition: no style update runs on a read; a whole-tree read
    // (innerText, through a TreeStyleReader scope) resolves the titles.
    const page = try openCards(100,
        \\.card { margin: 4px; }
        \\.card .title { color: rgb(10, 20, 30); }
        \\.section:has(.flag) .title { display: none; }
    );
    defer page.close();
    try page.run("globalThis.span = cards[7].querySelector('.meta span'); document.body.innerText.length;");
    var i: usize = 0;
    while (i < 2) : (i += 1) {
        const during = try countsDuring(page,
            \\span.classList.toggle('flag');
            \\globalThis.text = document.body.innerText;
        );
        if (during.evaluations != 1) std.debug.print("innerText after toggle {d}: the section's :has(.flag) was walked {d} times, answered {d}\n", .{ i, during.evaluations, during.hits });
        try testing.expectEqual(@as(usize, 1), during.evaluations);
        try testing.expect(during.hits >= 99);
        try page.run(
            \\{
            \\  const hidden = span.classList.contains('flag');
            \\  if (text.includes('Headline 42') === hidden) throw new Error('innerText with the flag ' + hidden + ': ' + text.slice(0, 80));
            \\}
        );
    }
}

test "a whole-tree read with no style update walks the section's :has() once for all its titles" {
    try helpers.onFreshThread(readerScopeWalksOnce);
}

// ---------------------------------------------------------------------------
// A layout pass with no style update
// ---------------------------------------------------------------------------

fn layoutPassWalksOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    // No transition: a geometry read runs no style update, and the layout
    // pass resolves the titles it reads, through the pass's TreeStyleReader
    // scope (dom.layout_source openPassScope; GitHub #586). Debug builds lay
    // out the whole document in the pass (kit html_layout verify.zig), so
    // it reads every title.
    const page = try openCards(100,
        \\.card { margin: 4px; }
        \\.card .title { color: rgb(10, 20, 30); }
        \\.section:has(.flag) .title { color: rgb(0, 124, 0); }
    );
    defer page.close();
    try page.run("globalThis.span = cards[7].querySelector('.meta span'); cards[3].clientHeight;");
    var i: usize = 0;
    while (i < 2) : (i += 1) {
        const during = try countsDuring(page,
            \\span.classList.toggle('flag');
            \\cards[11].clientHeight;
        );
        if (during.evaluations != 1 or during.hits < 99) std.debug.print("layout pass after toggle {d}: the section's :has(.flag) was walked {d} times, answered {d}\n", .{ i, during.evaluations, during.hits });
        try testing.expectEqual(@as(usize, 1), during.evaluations);
        try testing.expect(during.hits >= 99);
        try page.run(title_check);
    }
}

test "a layout pass with no style update walks the section's :has() once for all its titles" {
    try helpers.onFreshThread(layoutPassWalksOnce);
}
