//! A geometry read updates style first (CSSOM View; dom.style.engine.
//! updateStyleForRead): HTML update the rendering 16.2.1's "recalculate
//! styles" for the element's node document. A browser's update recalculates
//! only what is dirty: Blink's Document::UpdateStyleAndLayoutTreeForElement
//! returns at once unless NeedsLayoutTreeUpdateForNodeIncludingDisplayLocked
//! (core/dom/document.cc), and StyleEngine::ClassChangedForElement schedules
//! the invalidation sets of the changed classes only (core/css/
//! style_engine.cc); WebKit's Document::updateStyleIfNeeded returns when
//! !needsStyleRecalc(), and Style::ClassChangeInvalidation invalidates by
//! each class's MatchElement relation (Source/WebCore/style/
//! ClassChangeInvalidation.cpp, RuleFeature.cpp computeNextRelation).
//!
//! GitHub #131: every read after any mutation resolved every element of the
//! document again, and its ::before and ::after - a news page's forEach over
//! clientHeight ran for minutes. Resolutions are counted with the realm's
//! style serial counter: every resolution takes one
//! (dom.animations.effect_stack.nextStyleSerial).
//!
//! The last test is the exactness proof the cached styles need (lesson
//! architecture-a-cached-flag-is-a-shortcut-only-once-every-writer-keeps-it-
//! exact): seeded class, id, style and data-* changes over rules of every
//! relation - descendant, child, next and subsequent sibling, :has(),
//! :nth-child(of S), :not(), attribute selectors, attr(), a shadow tree's
//! :host() and ::slotted() - each followed by reads, and every element's
//! values compared with a resolution from scratch.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

fn element(page: helpers.Page, id: []const u8) !*runtime.Instance {
    return (try interfaces.Document.call_getElementById(documentOf(page), runtime.DOMString.initInterned(id))) orelse error.NoElement;
}

fn serialOf(e: *runtime.Instance) u64 {
    const state = dom.style.element_style.existingOf(e) orelse return 0;
    const cached = state.cached orelse return 0;
    return cached.serial;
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

/// A news page's shape (tests/perf/workloads/style-recalc.html): `cards`
/// cards of 12 elements, rules of several relations, ::before and ::after
/// rules, and a transition - so the document declares one and a geometry
/// read updates its style.
fn openCards(cards: usize) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    var buffer: [256]u8 = undefined;
    const build = try std.fmt.bufPrint(&buffer, "build({d});", .{cards});
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  .card { margin: 4px; border: 1px solid rgb(200, 200, 200); transition: opacity 0.2s; }
        \\  .card.active { border-color: rgb(0, 0, 200); }
        \\  .card.active .title { color: rgb(200, 0, 0); }
        \\  .card.next + .card .title { color: rgb(0, 200, 0); }
        \\  .card .title { color: rgb(10, 20, 30); }
        \\  .card .title::before { content: "> "; }
        \\  .card .meta::after { content: " *"; }
        \\  [data-kind="promo"] .title { color: rgb(0, 128, 0); }
        \\  .list > li:nth-child(2n) { background: rgb(240, 240, 240); }
        \\  .list > li + li { border-top: 1px solid rgb(230, 230, 230); }
        \\  .btn::before { content: ""; display: inline-block; }
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\globalThis.build = (n) => {
        \\  let html = '<div class="section" id="section">';
        \\  for (let i = 0; i < n; i++) {
        \\    html += '<div class="card" id="card' + i + '" data-kind="' + (i % 7 === 0 ? 'promo' : 'news') + '">' +
        \\      '<h3 class="title" id="title' + i + '"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
        \\      '<p class="meta"><span>by someone</span> <time>today</time></p>' +
        \\      '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul>' +
        \\      '</div>';
        \\  }
        \\  document.body.innerHTML = html + '</div>';
        \\};
    );
    try page.run(build);
    return page;
}

fn cleanSecondReadResolvesNothing() !void {
    const page = try openCards(50);
    defer page.close();
    // The first read resolves the document (every element, and the ::before
    // and ::after its rules style).
    const first = try resolutionsDuring(page, "$('card3').clientHeight;");
    try std.testing.expect(first > 600);
    // Nothing changed since: no getter resolves anything.
    for ([_][]const u8{ "$('card7').clientHeight;", "$('card9').getBoundingClientRect();", "$('title4').offsetWidth;", "getComputedStyle($('card11')).display;" }) |read| {
        const again = try resolutionsDuring(page, read);
        if (again != 0) std.debug.print("{s} resolved {d} styles in a clean document\n", .{ read, again });
        try std.testing.expectEqual(@as(u64, 0), again);
    }
}

test "a geometry read in a clean document resolves no style" {
    try helpers.onFreshThread(cleanSecondReadResolvesNothing);
}

fn classChangeResolvesItsSubtree() !void {
    const page = try openCards(50);
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // card0's class: the rules name `active` on the card itself and on an
    // ancestor of its title, so card0 and its subtree (12 elements, their
    // ::before and ::after, its list items' ::marker) are all a browser
    // recalculates; the other 49 cards keep their styles.
    const toggled = try resolutionsDuring(page, "$('card0').classList.toggle('active'); $('card20').clientHeight;");
    if (toggled == 0 or toggled > 48) std.debug.print("a class change and a geometry read resolved {d} styles\n", .{toggled});
    try std.testing.expect(toggled > 0);
    try std.testing.expect(toggled <= 48);
    // And the values are the new ones.
    try page.run(
        \\if (getComputedStyle($('title0')).color !== 'rgb(200, 0, 0)') throw new Error('title0: ' + getComputedStyle($('title0')).color);
        \\if (getComputedStyle($('card0')).borderTopColor !== 'rgb(0, 0, 200)') throw new Error('card0: ' + getComputedStyle($('card0')).borderTopColor);
        \\if (getComputedStyle($('title1')).color !== 'rgb(10, 20, 30)') throw new Error('title1: ' + getComputedStyle($('title1')).color);
    );
    // A class no rule names: still only card0's subtree.
    const unused = try resolutionsDuring(page, "$('card0').classList.add('no-rule-names-this'); $('card20').clientHeight;");
    try std.testing.expect(unused <= 48);
    // The style attribute: the same.
    const inline_style = try resolutionsDuring(page, "$('card0').style.marginLeft = '7px'; $('card20').clientHeight;");
    try std.testing.expect(inline_style <= 48);
    try page.run(
        \\if (getComputedStyle($('card0')).marginLeft !== '7px') throw new Error('card0 margin-left: ' + getComputedStyle($('card0')).marginLeft);
    );
    // data-*, aria-* and id: the same.
    for ([_][]const u8{
        "$('card0').dataset.state = 'open'; $('card20').clientHeight;",
        "$('card0').setAttribute('aria-expanded', 'true'); $('card20').clientHeight;",
        "$('card0').id = 'renamed'; $('card20').clientHeight;",
    }) |change| {
        const count = try resolutionsDuring(page, change);
        if (count == 0 or count > 48) std.debug.print("{s} resolved {d} styles\n", .{ change, count });
        try std.testing.expect(count > 0 and count <= 48);
    }
    // An attribute whose effects the invalidation does not model (here
    // lang, which :lang() and the inherited language read; `hidden`,
    // `disabled` and `href` are others, and a presentational hint may be):
    // every style of the document, as before. The allowlist's default is
    // the safe answer.
    const unmodelled = try resolutionsDuring(page, "$('card5').lang = 'fr'; $('card20').clientHeight;");
    try std.testing.expect(unmodelled > 600);
}

test "a class change resolves the changed element's subtree at the next geometry read" {
    try helpers.onFreshThread(classChangeResolvesItsSubtree);
}

fn allowlistedAttributesResolveTheirElement() !void {
    const page = try openCards(50);
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // Attributes whose every effect on a style is through selectors that name
    // them, attr() or (width and height of an HTML element) its own
    // presentational hint: the element's subtree only, as a class.
    for ([_][]const u8{ "title", "role", "alt", "src", "srcset", "sizes", "width", "height", "nonce", "loading", "decoding", "crossorigin", "referrerpolicy", "integrity", "async", "defer", "http-equiv" }) |name| {
        var buffer: [200]u8 = undefined;
        const script = try std.fmt.bufPrint(&buffer, "globalThis.k = (globalThis.k || 0) + 1; $('card0').setAttribute('{s}', 'v' + k); $('card20').clientHeight;", .{name});
        const count = try resolutionsDuring(page, script);
        if (count == 0 or count > 48) std.debug.print("{s}: a change resolved {d} styles\n", .{ name, count });
        try std.testing.expect(count > 0 and count <= 48);
    }
    // Not those: a meta element's content is its color-scheme (pulled by the
    // next read, which moves the generation), and an SVG element's width is
    // a presentation attribute that a use element's instance may follow.
    // Every style of the document, as before.
    const content = try resolutionsDuring(page, "$('card0').setAttribute('content', 'x'); $('card20').clientHeight;");
    try std.testing.expect(content > 600);
    try page.run("$('section').insertAdjacentHTML('beforeend', '<svg><rect id=\"rect\" width=\"1\" height=\"1\"></rect></svg>'); $('card20').clientHeight;");
    const svg_width = try resolutionsDuring(page, "$('rect').setAttribute('width', '2'); $('card20').clientHeight;");
    try std.testing.expect(svg_width > 600);
}

test "a title, role, alt, src, width or other allowlisted attribute change resolves its element's subtree only" {
    try helpers.onFreshThread(allowlistedAttributesResolveTheirElement);
}

fn subjectOnlyChangeKeepsTheSubtreeCached() !void {
    const page = try openCards(250);
    defer page.close();
    // `.quiet` names its element alone and computes what the section
    // already has; `.loud` names its element alone and changes an inherited
    // property.
    try page.run("document.head.querySelector('style').textContent += '.quiet { visibility: visible; } .loud { color: rgb(9, 8, 7); }';");
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // `.quiet` on the root of a 3,250-element subtree: the section is
    // resolved again, computes the style it had and keeps its serial, so its
    // subtree stays cached and the update walks none of it (Blink's
    // StyleRecalcChange recalculates the children only when the parent's
    // style changed).
    const quiet = try resolutionsDuring(page, "$('section').classList.add('quiet'); $('card20').clientHeight;");
    if (quiet >= 10) std.debug.print("a subject-only class that changes nothing resolved {d} styles\n", .{quiet});
    try std.testing.expect(quiet > 0 and quiet < 10);
    // Removing it again: the same.
    const back = try resolutionsDuring(page, "$('section').classList.remove('quiet'); $('card20').clientHeight;");
    try std.testing.expect(back > 0 and back < 10);
    // `.loud` changes an inherited property: the subtree inherits it and is
    // resolved.
    const loud = try resolutionsDuring(page, "$('section').classList.add('loud'); $('card20').clientHeight;");
    try std.testing.expect(loud > 3000);
    try page.run(
        \\if (getComputedStyle($('section')).color !== 'rgb(9, 8, 7)') throw new Error('section: ' + getComputedStyle($('section')).color);
        \\const time = $('card40').querySelector('time');
        \\if (getComputedStyle(time).color !== 'rgb(9, 8, 7)') throw new Error('time: ' + getComputedStyle(time).color);
    );
    // `.active` also names an ancestor (`.card.active .title`): the card's
    // subtree is resolved, and the title follows.
    const ancestor = try resolutionsDuring(page, "$('card40').classList.add('active'); $('card20').clientHeight;");
    try std.testing.expect(ancestor > 1);
    try page.run(
        \\if (getComputedStyle($('title40')).color !== 'rgb(200, 0, 0)') throw new Error('title40: ' + getComputedStyle($('title40')).color);
    );
}

test "a subject-only class change that changes nothing keeps its element's subtree cached" {
    try helpers.onFreshThread(subjectOnlyChangeKeepsTheSubtreeCached);
}

fn fullWalkResolvesPseudosOnlyWhereARuleCanMatch() !void {
    const page = try openCards(50);
    defer page.close();
    // A ::before rule with no content: it styles a ::before a read asks
    // for, and makes none.
    try page.run("document.head.querySelector('style').textContent += '.card::before { color: rgb(1, 2, 3); }';");
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // A text node: a change the invalidation leaves document-wide, so the
    // next read walks every element - 605 here - and the pseudo-elements a
    // rule can match: ::before of the 50 titles and 150 buttons, ::after of
    // the 50 bylines, ::marker of the 150 list items (about 1,005). Not
    // ::before and ::after of every element (about 1,960): a browser makes
    // a ::before or ::after only where a rule with content matched the
    // element (Blink ElementRuleCollector::DidMatchRule ->
    // SetHasPseudoElementStyle, Element::CanGeneratePseudoElement).
    const count = try resolutionsDuring(page, "document.body.append(''); $('card20').clientHeight;");
    if (count > 1040) std.debug.print("a full walk resolved {d} styles\n", .{count});
    try std.testing.expect(count <= 1040);
    const card3 = dom.style.element_style.existingOf(try element(page, "card3")) orelse return error.NoStyleState;
    try std.testing.expect(card3.pseudoCached("before") == null);
    try std.testing.expect(card3.pseudoCached("after") == null);
    const title3 = dom.style.element_style.existingOf(try element(page, "title3")) orelse return error.NoStyleState;
    try std.testing.expect(title3.pseudoCached("before") != null);
    // A read of one still resolves it, wherever it is.
    try page.run("if (getComputedStyle($('card3'), '::before').color !== 'rgb(1, 2, 3)') throw new Error('card3 ::before: ' + getComputedStyle($('card3'), '::before').color);");
    // A ::before and ::after rule without content - `*, *::before, *::after
    // { box-sizing: border-box }`, on most sites - gives no element either.
    try page.run("document.head.querySelector('style').textContent += '*, *::before, *::after { box-sizing: border-box; }'; $('card3').clientHeight;");
    const universal = try resolutionsDuring(page, "document.body.append(''); $('card20').clientHeight;");
    if (universal > 1040) std.debug.print("a full walk under *::before resolved {d} styles\n", .{universal});
    try std.testing.expect(universal <= 1040);
    try page.run("if (getComputedStyle($('card3'), '::after').boxSizing !== 'border-box') throw new Error('card3 ::after');");
}

test "a full style walk resolves ::before, ::after and ::marker only where a rule can match the element" {
    try helpers.onFreshThread(fullWalkResolvesPseudosOnlyWhereARuleCanMatch);
}

fn pseudoTransitionStartsAtTheRead() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  .x::before { content: ""; color: rgb(255, 0, 0); transition: color 10s linear; }
        \\  .x.on::before { color: rgb(0, 0, 255); }
        \\</style>`;
        \\document.body.innerHTML = '<div id="x" class="x"></div><p id="other"></p>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\$('other').clientHeight;
    );
    const x = dom.style.element_style.existingOf(try element(page, "x")) orelse return error.NoStyleState;
    const before = (x.pseudoCached("before") orelse return error.NoPseudoStyle).cached.serial;
    // The class change, then a read of another element: the update resolves
    // x and its ::before, whose transition starts there.
    try page.run("$('x').classList.add('on'); $('other').clientHeight;");
    try std.testing.expect((x.pseudoCached("before") orelse return error.NoPseudoStyle).cached.serial != before);
    try page.run(
        \\if (document.getAnimations().length !== 1) throw new Error('animations: ' + document.getAnimations().length);
    );
}

test "a class change's ::before transition starts at the geometry read that follows it" {
    try helpers.onFreshThread(pseudoTransitionStartsAtTheRead);
}

fn siblingRuleResolvesTheNextSibling() !void {
    const page = try openCards(50);
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    const title1 = try element(page, "title1");
    const title2 = try element(page, "title2");
    const before1 = serialOf(title1);
    const before2 = serialOf(title2);
    try std.testing.expect(before1 != 0 and before2 != 0);
    // `.card.next + .card .title`: the class names card1's title through a
    // next-sibling combinator, so the read also resolves card1's subtree -
    // and only that one sibling's.
    const toggled = try resolutionsDuring(page, "$('card0').classList.add('next'); $('card20').clientHeight;");
    if (toggled > 96) std.debug.print("a next-sibling class change resolved {d} styles\n", .{toggled});
    try std.testing.expect(toggled <= 96);
    try std.testing.expect(serialOf(title1) != before1);
    try std.testing.expectEqual(before2, serialOf(title2));
    try page.run(
        \\if (getComputedStyle($('title1')).color !== 'rgb(0, 200, 0)') throw new Error('title1: ' + getComputedStyle($('title1')).color);
        \\if (getComputedStyle($('title2')).color !== 'rgb(10, 20, 30)') throw new Error('title2: ' + getComputedStyle($('title2')).color);
        \\$('card0').classList.remove('next');
        \\$('card20').clientHeight;
        \\if (getComputedStyle($('title1')).color !== 'rgb(10, 20, 30)') throw new Error('title1 after: ' + getComputedStyle($('title1')).color);
    );
}

test "a class a next-sibling rule names resolves the next sibling too" {
    try helpers.onFreshThread(siblingRuleResolvesTheNextSibling);
}

fn classChangeStartsATransitionAtTheRead() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  .t { color: rgb(255, 0, 0); transition: color 10s linear; }
        \\  .t.on { color: rgb(0, 0, 255); }
        \\  .x.on + .t { color: rgb(0, 255, 0); }
        \\</style>`;
        \\document.body.innerHTML = '<div id="a" class="t"></div><div id="x" class="x"></div><div id="b" class="t"></div><p id="other"></p>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\$('other').clientHeight;
    );
    const a = try element(page, "a");
    const b = try element(page, "b");
    const a_before = serialOf(a);
    const b_before = serialOf(b);
    try std.testing.expect(a_before != 0 and b_before != 0);
    // Both changes: a's own class, and x's, which a next-sibling rule names
    // for b. The geometry read of another element - nothing reads a or b -
    // is each one's style change event: the update resolves both.
    try page.run("$('a').classList.add('on'); $('x').classList.add('on'); $('other').clientHeight;");
    try std.testing.expect(serialOf(a) != a_before);
    try std.testing.expect(serialOf(b) != b_before);
    // And each has its transition.
    try page.run(
        \\const count = (e) => e.getAnimations().length;
        \\if (count($('a')) !== 1 || count($('b')) !== 1) throw new Error('transitions: a ' + count($('a')) + ', b ' + count($('b')));
    );
}

test "a class change's transition starts at the geometry read that follows it" {
    try helpers.onFreshThread(classChangeStartsATransitionAtTheRead);
}

fn slottedElementsFollowTheirSlot() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>p { transition: color 10s linear; }</style>';
        \\document.body.innerHTML = '<div id="host"><p id="light">x</p></div><p id="other"></p>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\const root = $('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = '<style>.w { color: rgb(255, 0, 0); } .w.on { color: rgb(0, 0, 255); }</style><div class="w"><slot></slot></div>';
        \\globalThis.w = root.querySelector('.w');
        \\// Twice: the first update assigns the slot, which moves the slot
        \\// version every style is keyed on, so the second resolves all again.
        \\$('other').clientHeight;
        \\$('other').clientHeight;
    );
    const light = try element(page, "light");
    const before = serialOf(light);
    try std.testing.expect(before != 0);
    try std.testing.expectEqual(@as(u64, 0), try resolutionsDuring(page, "$('other').clientHeight;"));
    // The class is on an element of the shadow tree, above the slot: the
    // light child assigned to the slot inherits through it, though it is no
    // descendant of the element that changed. The read resolves it (and
    // only the three: the wrapper, the slot and the light child), and its
    // inherited color starts its transition there.
    const count = try resolutionsDuring(page, "w.classList.add('on'); $('other').clientHeight;");
    if (count > 8) std.debug.print("a class change above a slot resolved {d} styles\n", .{count});
    try std.testing.expect(count <= 8);
    try std.testing.expect(serialOf(light) != before);
    try page.run(
        \\if ($('light').getAnimations().length !== 1) throw new Error('light: ' + $('light').getAnimations().length);
        \\if (getComputedStyle(w).color !== 'rgb(0, 0, 255)') throw new Error('w: ' + getComputedStyle(w).color);
    );
}

test "a class change above a slot resolves the elements assigned to it at the next geometry read" {
    try helpers.onFreshThread(slottedElementsFollowTheirSlot);
}

/// Every element's values - its own, and its ::before's and ::after's
/// content and color - labelled by its data-n, the document's and each
/// shadow tree's in tree order, as one string.
const snapshot_script =
    \\(() => {
    \\  const out = [];
    \\  const visit = (root) => {
    \\    for (const e of root.querySelectorAll('*')) {
    \\      const s = getComputedStyle(e);
    \\      const b = getComputedStyle(e, '::before'), a = getComputedStyle(e, '::after');
    \\      out.push((e.dataset.n || e.localName) + ':' + s.color + '|' + s.backgroundColor + '|' + s.display + '|' +
    \\        s.borderTopColor + '|' + s.opacity + '|' + s.width + '|' + b.content + ';' + b.color + '|' + a.content + ';' + a.color);
    \\      if (e.shadowRoot) visit(e.shadowRoot);
    \\    }
    \\  };
    \\  visit(document);
    \\  return out.join('\n');
    \\})()
;

/// The exactness proof's document: rules of every relation the
/// invalidation tells apart - the element itself, its ancestors (descendant
/// and child), the next sibling (a lone `+`, and `+` before a descendant
/// combinator), the following siblings (`~`, sibling chains, :is(.x + .y)
/// before a descendant combinator), any sibling (:nth-child(of S),
/// :nth-last-child(of S)), :has() and @scope (the whole document), :not()
/// and :where() arguments, attribute selectors on data-*, aria-*, class,
/// id and style, attr() - and two shadow roots, one inside the other, whose
/// :host(), ::slotted() and sibling rules see a slot assigned to a slot, and
/// whose class rules on the wrappers above the slots change what the light
/// children assigned to them inherit (the gap b9bcabd0b had: they are no
/// descendants of the element that changed).
const exactness_fixture =
    \\document.head.innerHTML = `<style>
    \\  * { transition: outline-color 1s; }
    \\  .a { color: rgb(1, 0, 0); }
    \\  .a .b { color: rgb(2, 0, 0); }
    \\  .a > .c { background-color: rgb(3, 0, 0); }
    \\  .b + .c { color: rgb(4, 0, 0); }
    \\  .c ~ .d { background-color: rgb(5, 0, 0); }
    \\  .d + .a .b { border-top-color: rgb(6, 0, 0); }
    \\  :is(.a + .b) .d { color: rgb(7, 0, 0); }
    \\  div:has(> .e) { background-color: rgb(8, 0, 0); }
    \\  .c:has(+ .h) { border-top-color: rgb(26, 0, 0); }
    \\  :not(.a) > .e { opacity: 0.5; }
    \\  .e:not(.a .b) { border-top-color: rgb(27, 0, 0); }
    \\  li:nth-child(odd of .f) { color: rgb(9, 0, 0); }
    \\  li:nth-last-child(2 of .b) { background-color: rgb(28, 0, 0); }
    \\  [data-x="1"] { display: inline; }
    \\  [data-x] + * { border-top-color: rgb(10, 0, 0); }
    \\  #i1 .b { color: rgb(11, 0, 0); }
    \\  #i2 ~ li { background-color: rgb(12, 0, 0); }
    \\  [id="i1"] + * { opacity: 0.4; }
    \\  [aria-hidden="true"] { display: none; }
    \\  [aria-label] .g::after { color: rgb(15, 0, 0); }
    \\  .g::before { content: attr(data-x); }
    \\  .h::before { content: "h"; }
    \\  [style*="opacity"] ~ .a { color: rgb(13, 0, 0); }
    \\  .h ~ .h { color: rgb(14, 0, 0); }
    \\  .a + .b + .c { background-color: rgb(29, 0, 0); }
    \\  [class~="f"] + [class~="g"] { opacity: 0.3; }
    \\  :where(.f) > :is(.g, #i2) { border-top-color: rgb(30, 0, 0); }
    \\  @scope (.s) to (.t) { .b { background-color: rgb(16, 0, 0); } }
    \\  [title] + .a { color: rgb(35, 0, 0); }
    \\  [role="1"] .b { background-color: rgb(36, 0, 0); }
    \\  [alt] ~ .c { opacity: 0.6; }
    \\  [width="2"] { border-top-color: rgb(37, 0, 0); }
    \\  .f::after { content: "f"; color: rgb(38, 0, 0); }
    \\  [loading] .d::before { content: "l"; }
    \\  rect { color: rgb(39, 0, 0); }
    \\  .inh { color: rgb(51, 0, 0); }
    \\  .z2 .b { background-color: rgb(52, 0, 0); }
    \\  li:nth-child(even of .c) { border-top-color: rgb(53, 0, 0); }
    \\  .zz { visibility: visible; }
    \\</style>`;
    \\let n = 0;
    \\const tag = (name, extra) => '<' + name + ' data-n="' + (n++) + '"' + (extra || '') + '>';
    \\let html = '';
    \\for (let s = 0; s < 4; s++) {
    \\  html += tag('div');
    \\  for (let i = 0; i < 4; i++) html += tag('div') + tag('span') + '</span>' + tag('span') + tag('i') + 'x</i></span></div>';
    \\  html += tag('ul');
    \\  for (let i = 0; i < 6; i++) html += tag('li') + '</li>';
    \\  html += '</ul></div>';
    \\}
    \\html += tag('div', ' id="host1"') + tag('span', ' slot="s"') + 'slotted</span>' + tag('span') + 'light</span>' + tag('em') + 'more</em></div>';
    \\// An SVG element: width and height are its presentation attributes (SVG 2
    \\// 6.6), whose changes stay document-wide.
    \\html += tag('svg') + tag('rect', ' width="1" height="1"') + '</rect>' + tag('rect') + '</rect></svg>';
    \\document.body.innerHTML = html;
    \\const host1 = document.getElementById('host1');
    \\const root1 = host1.attachShadow({ mode: 'open' });
    \\root1.innerHTML = `<style>
    \\  :host(.a) .in { color: rgb(20, 0, 0); }
    \\  :host(.b) { background-color: rgb(23, 0, 0); }
    \\  ::slotted(.b) { color: rgb(21, 0, 0); }
    \\  ::slotted([data-x]) { border-top-color: rgb(24, 0, 0); }
    \\  .in + .in2 { background-color: rgb(22, 0, 0); }
    \\  .in.c ~ * { color: rgb(25, 0, 0); }
    \\  .in.a { color: rgb(41, 0, 0); }
    \\  .in.b > slot { color: rgb(42, 0, 0); }
    \\  #host2.d { color: rgb(44, 0, 0); }
    \\</style>` + tag('div', ' class="in"') + tag('slot', ' name="s"') + '</slot></div>' + tag('div', ' class="in2"') + '</div>' +
    \\  tag('div', ' id="host2"') + tag('slot') + '</slot></div>';
    \\const host2 = root1.getElementById('host2');
    \\const root2 = host2.attachShadow({ mode: 'open' });
    \\root2.innerHTML = `<style>
    \\  :host(.c) .deep { color: rgb(31, 0, 0); }
    \\  ::slotted(*) { opacity: 0.75; }
    \\  ::slotted(.d) { background-color: rgb(32, 0, 0); }
    \\  .deep + .deep2 { border-top-color: rgb(33, 0, 0); }
    \\  .deep.a ~ .deep2 { color: rgb(34, 0, 0); }
    \\  .deep.b { color: rgb(43, 0, 0); }
    \\</style>` + tag('div', ' class="deep"') + tag('slot') + '</slot></div>' + tag('div', ' class="deep2"') + '</div>';
    \\globalThis.lightTargets = Array.from(document.querySelectorAll('body *'));
    \\globalThis.shadowTargets = Array.from(root1.querySelectorAll('*:not(style)')).concat(Array.from(root2.querySelectorAll('*:not(style)')));
    \\globalThis.targets = lightTargets.concat(shadowTargets);
    \\globalThis.other = document.implementation.createHTMLDocument('');
    \\globalThis.seed = 1;
    \\globalThis.rand = (k) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % k; };
    \\globalThis.pick = (list) => list[rand(list.length)];
    \\// 'inh' changes an inherited property of its element alone, 'z2' is an
    \\// ancestor-position class, 'zz' changes nothing (its element keeps its
    \\// serial and its subtree stays cached).
    \\const names = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 's', 't', 'in', 'deep', 'inh', 'z2', 'zz'];
    \\// One modelled attribute change: class, id, data-*, aria-*, style.
    \\// The attributes the invalidation also handles (batch 2's allowlist), and
    \\// two it leaves document-wide (content; width and height off HTML).
    \\const attributes = ['title', 'role', 'alt', 'src', 'srcset', 'sizes', 'width', 'height', 'nonce', 'loading', 'decoding', 'crossorigin', 'referrerpolicy', 'integrity', 'async', 'defer', 'http-equiv', 'content'];
    \\globalThis.change = (e, classes) => {
    \\  const k = rand(8);
    \\  if (k === 7) { if (rand(2)) e.setAttribute(pick(attributes), String(rand(3))); else e.removeAttribute(pick(attributes)); return; }
    \\  if (k <= 2) e.classList.toggle(pick(classes || names));
    \\  else if (k === 3) e.id = pick(['i1', 'i2', 'x' + rand(9), '']);
    \\  else if (k === 4) { if (rand(2)) e.setAttribute('data-x', String(rand(3))); else e.removeAttribute('data-x'); }
    \\  else if (k === 5) { if (rand(2)) e.setAttribute('aria-hidden', rand(2) ? 'true' : 'false'); else e.toggleAttribute('aria-label'); }
    \\  else e.style.opacity = rand(2) ? '' : '0.25';
    \\};
    \\globalThis.mutate = () => {
    \\  // A third of the changes in the shadow trees: their wrappers and
    \\  // slots are what light children assigned to a slot inherit through.
    \\  const shadow = rand(3) === 0;
    \\  const e = shadow ? pick(shadowTargets) : pick(targets);
    \\  const k = rand(15);
    \\  if (k <= 8) { change(e, shadow ? ['a', 'b', 'c', 'd', 'inh', 'zz'] : names); return; }
    \\  // A change the invalidation does not model: the document's styles.
    \\  if (k === 9) { e.toggleAttribute(pick(['hidden', 'title', 'lang', 'dir'])); return; }
    \\  if (k === 10) { e.append('t'); return; }
    \\  if (k === 14) {
    \\    // A new element changed while out of the document, then inserted.
    \\    const fresh = document.createElement(pick(['div', 'span', 'li']));
    \\    fresh.dataset.n = String(n++);
    \\    change(fresh);
    \\    change(fresh);
    \\    const into = pick(lightTargets);
    \\    if (!into.isConnected) return;
    \\    if (rand(2)) into.append(fresh); else into.before(fresh);
    \\    lightTargets.push(fresh);
    \\    targets.push(fresh);
    \\    return;
    \\  }
    \\  // The rest move an element of the document's own tree.
    \\  const m = pick(lightTargets);
    \\  const parent = m.parentNode;
    \\  if (!parent || !m.isConnected) return;
    \\  const next = m.nextSibling;
    \\  if (k === 11) {
    \\    // Changed while out of the document, then put back.
    \\    m.remove();
    \\    change(m);
    \\    change(m);
    \\    parent.insertBefore(m, next);
    \\  } else if (k === 12) {
    \\    // Moved into another document, changed there, adopted back.
    \\    other.body.append(m);
    \\    change(m);
    \\    parent.insertBefore(m, next);
    \\  } else {
    \\    // Moved within the document.
    \\    const into = pick(lightTargets);
    \\    if (into === m || m.contains(into) || !into.isConnected) return;
    \\    if (rand(2)) into.append(m); else into.before(m);
    \\  }
    \\};
    \\globalThis.readSome = () => {
    \\  const e = pick(targets);
    \\  const k = rand(4);
    \\  if (k === 0) e.clientHeight;
    \\  else if (k === 1) e.getBoundingClientRect();
    \\  else if (k === 2) getComputedStyle(e).color;
    \\  else getComputedStyle(e, '::before').content;
    \\};
;

/// One element's values in a snapshot (`snapshot_script`): its own, its
/// ::before's and its ::after's. Slices of the snapshot's text.
const Values = struct { element: []const u8, before: []const u8, after: []const u8 };

/// A snapshot's lines by their data-n label (elements without one - html,
/// head, body, style - are left out).
fn parseSnapshot(text: []const u8) !std.StringHashMap(Values) {
    var map = std.StringHashMap(Values).init(std.testing.allocator);
    errdefer map.deinit();
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const label = line[0..colon];
        if (label.len == 0 or !std.ascii.isDigit(label[0])) continue;
        const fields = line[colon + 1 ..];
        // color|background|display|border|opacity|width|::before content;color|::after content;color
        var bars: [7]usize = undefined;
        var found: usize = 0;
        for (fields, 0..) |c, i| if (c == '|' and found < bars.len) {
            bars[found] = i;
            found += 1;
        };
        if (found != bars.len) return error.BadSnapshot;
        try map.put(label, .{ .element = fields[0..bars[5]], .before = fields[bars[5] + 1 .. bars[6]], .after = fields[bars[6] + 1 ..] });
    }
    return map;
}

/// The serials of each labelled element's cached style and of its ::before
/// and ::after (0: none cached), the document's and every shadow tree's.
const Serials = struct { element: u32, before: u32, after: u32 };

fn serialsOf(document: *runtime.Instance) !std.StringHashMap(Serials) {
    var map = std.StringHashMap(Serials).init(std.testing.allocator);
    errdefer freeSerials(&map);
    var walk = dom.tree_helpers.ShadowIncludingWalk.init(dom.instance_bridge.getNodeBase(document) orelse return error.NoDocument);
    while (walk.next()) |node| {
        if (node.node_type != dom.NodeBase.ELEMENT_NODE) continue;
        const e = node.registeredInstance() orelse continue;
        const data = dom.element_data.of(e) orelse continue;
        const n = data.findAttribute(null, "data-n") orelse continue;
        const state = dom.style.element_style.existingOf(e);
        const serials: Serials = if (state) |st| .{
            .element = if (st.cached) |c| c.serial else 0,
            .before = if (st.pseudoCached("before")) |p| p.cached.serial else 0,
            .after = if (st.pseudoCached("after")) |p| p.cached.serial else 0,
        } else .{ .element = 0, .before = 0, .after = 0 };
        const key = try std.testing.allocator.dupe(u8, n.value);
        errdefer std.testing.allocator.free(key);
        try map.put(key, serials);
    }
    return map;
}

fn freeSerials(map: *std.StringHashMap(Serials)) void {
    var it = map.keyIterator();
    while (it.next()) |key| std.testing.allocator.free(key.*);
    map.deinit();
}

/// The push path's proof (main's condition for this lane): every element,
/// ::before and ::after whose values a resolution from scratch changed
/// since `before` was resolved again by the time the forced read returned -
/// its serial moved between `serials_before` and `serials_after`, at a read
/// during the changes or at the forced read itself: each resolution whose
/// inputs moved is its style change event, so none is left for later.
fn checkPushed(seed: u32, step: usize, before: []const u8, scratch: []const u8, serials_before: *const std.StringHashMap(Serials), serials_after: *const std.StringHashMap(Serials)) !void {
    var old = try parseSnapshot(before);
    defer old.deinit();
    var new = try parseSnapshot(scratch);
    defer new.deinit();
    var failures: usize = 0;
    var it = new.iterator();
    while (it.next()) |entry| {
        const label = entry.key_ptr.*;
        const was = old.get(label) orelse continue;
        const now = entry.value_ptr.*;
        const s0 = serials_before.get(label) orelse continue;
        const s1 = serials_after.get(label) orelse continue;
        const parts = [_]struct { name: []const u8, was: []const u8, now: []const u8, s0: u32, s1: u32 }{
            .{ .name = "element", .was = was.element, .now = now.element, .s0 = s0.element, .s1 = s1.element },
            .{ .name = "::before", .was = was.before, .now = now.before, .s0 = s0.before, .s1 = s1.before },
            .{ .name = "::after", .was = was.after, .now = now.after, .s0 = s0.after, .s1 = s1.after },
        };
        for (parts, 0..) |part, index| {
            if (std.mem.eql(u8, part.was, part.now)) continue;
            // A pseudo-element with no box before or after the change (its
            // content normal or none: no rule gives it one) has no animation
            // to start or end, and a browser resolves no style for it
            // (Blink's Element::CanGeneratePseudoElement); one that had a box
            // was resolved before, so the update resolves it again.
            if (index != 0 and !generatesBox(part.was) and !generatesBox(part.now)) continue;
            // Nothing was cached before (not in the flat tree then): no
            // before-change style to keep.
            if (part.s0 == 0) continue;
            if (part.s1 != part.s0) continue;
            std.debug.print("seed {d} step {d}: data-n={s} {s} changed ({s} -> {s}) but was not resolved by the forced read\n", .{ seed, step, label, part.name, part.was, part.now });
            failures += 1;
        }
    }
    if (failures != 0) return error.NotResolvedAtTheRead;
}

/// Whether a pseudo-element's snapshot (`content;color`) is one that
/// generates a box: content neither normal nor none.
fn generatesBox(values: []const u8) bool {
    return !(std.mem.startsWith(u8, values, "normal;") or std.mem.startsWith(u8, values, "none;"));
}

/// A frame's document's values, as `snapshot_script` gives the top's.
const frame_snapshot_script =
    \\(() => {
    \\  const out = [];
    \\  for (const e of fd.querySelectorAll('*')) {
    \\    const s = fw.getComputedStyle(e);
    \\    const b = fw.getComputedStyle(e, '::before'), a = fw.getComputedStyle(e, '::after');
    \\    out.push((e.dataset.n || e.localName) + ':' + s.color + '|' + s.backgroundColor + '|' + s.display + '|' +
    \\      s.borderTopColor + '|' + s.opacity + '|' + s.width + '|' + b.content + ';' + b.color + '|' + a.content + ';' + a.color);
    \\  }
    \\  return out.join('\n');
    \\})()
;

fn frameDocumentChangedBeforeItsFirstRead() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\const f = document.createElement('iframe');
        \\f.id = 'frame';
        \\document.body.append(f);
        \\globalThis.fd = f.contentDocument;
        \\globalThis.fw = f.contentWindow;
        \\fd.head.innerHTML = `<style>
        \\  * { transition: outline-color 1s; }
        \\  .a { color: rgb(1, 0, 0); }
        \\  .a .b { color: rgb(2, 0, 0); }
        \\  .b + .c { background-color: rgb(3, 0, 0); }
        \\  .c ~ .d { opacity: 0.5; }
        \\  [data-x] > span { border-top-color: rgb(4, 0, 0); }
        \\  #i1 ~ div { color: rgb(5, 0, 0); }
        \\  .g::before { content: attr(data-x); }
        \\  div:has(> .e) { background-color: rgb(6, 0, 0); }
        \\</style>`;
        \\let html = '';
        \\for (let i = 0; i < 30; i++) html += '<div data-n="' + (2 * i) + '"><span data-n="' + (2 * i + 1) + '">x</span></div>';
        \\fd.body.innerHTML = html;
        \\globalThis.frameTargets = Array.from(fd.querySelectorAll('body *'));
        \\globalThis.seed = 7;
        \\globalThis.rand = (k) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % k; };
        \\globalThis.frameChange = () => {
        \\  const e = frameTargets[rand(frameTargets.length)];
        \\  const k = rand(5);
        \\  if (k <= 1) e.classList.toggle(['a', 'b', 'c', 'd', 'e', 'g'][rand(6)]);
        \\  else if (k === 2) e.id = ['i1', 'x', ''][rand(3)];
        \\  else if (k === 3) { if (rand(2)) e.setAttribute('data-x', String(rand(3))); else e.removeAttribute('data-x'); }
        \\  else e.style.opacity = rand(2) ? '' : '0.25';
        \\};
        \\// Changes before any style of the frame's document is read.
        \\for (let i = 0; i < 60; i++) frameChange();
    );
    const frame = try element(page, "frame");
    const frame_document = (try interfaces.HTMLIFrameElement.get_contentDocument(frame)) orelse return error.NoFrameDocument;
    const engine = dom.style.hooks.engineOf(frame_document) orelse return error.NoStyleEngine;
    // Nothing read it yet: the changes took the early return.
    try std.testing.expect(!engine.hasActiveSheets());
    var round: usize = 0;
    while (round < 12) : (round += 1) {
        const cached = try page.evaluate(frame_snapshot_script);
        defer std.testing.allocator.free(cached);
        engine.environmentChanged();
        const scratch = try page.evaluate(frame_snapshot_script);
        defer std.testing.allocator.free(scratch);
        if (!std.mem.eql(u8, cached, scratch)) {
            std.debug.print("round {d}: a cached style of the frame differs from a resolution from scratch\n", .{round});
            return error.StaleStyle;
        }
        // Read now: the next changes are handled one by one.
        try page.run("for (let i = 0; i < 1 + rand(4); i++) { frameChange(); if (rand(2)) frameTargets[rand(frameTargets.length)].clientHeight; }");
    }
}

test "changes in a document before its first style read, and after it, leave every style equal to one resolved from scratch" {
    try helpers.onFreshThread(frameDocumentChangedBeforeItsFirstRead);
}

/// Seeds `first`..`last`: from each, 24 steps of one to three changes and
/// some reads, and every second step two proofs. The pull path: every style
/// read as cached equals one resolved from scratch. The push path
/// (`checkPushed`): the step's changes, then a geometry read of the body -
/// every style the changes moved was resolved by the time it returned.
fn exactness(first: u32, last: u32) !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(exactness_fixture);
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    var seed = first;
    while (seed <= last) : (seed += 1) {
        var setup: [64]u8 = undefined;
        try page.run(try std.fmt.bufPrint(&setup, "seed = {d}; targets[0].clientHeight;", .{seed}));
        var step: usize = 0;
        while (step < 24) : (step += 1) {
            const changes = "for (let j = 0, c = 1 + rand(3); j < c; j++) { mutate(); if (rand(2)) readSome(); }";
            if (step % 2 != 1) {
                try page.run(changes);
                continue;
            }
            // Every style current, and the serials it was resolved with.
            const before = try page.evaluate(snapshot_script);
            defer std.testing.allocator.free(before);
            var serials_before = try serialsOf(document);
            defer freeSerials(&serials_before);
            try page.run(changes);
            try page.run("document.body.clientHeight;");
            var serials_after = try serialsOf(document);
            defer freeSerials(&serials_after);
            const cached = try page.evaluate(snapshot_script);
            defer std.testing.allocator.free(cached);
            // Every cached style stale: the generation each key carries
            // moves, as an environment change moves it.
            engine.environmentChanged();
            const scratch = try page.evaluate(snapshot_script);
            defer std.testing.allocator.free(scratch);
            if (!std.mem.eql(u8, cached, scratch)) {
                std.debug.print("seed {d} step {d}: a cached style differs from a resolution from scratch\n", .{ seed, step });
                var a = std.mem.splitScalar(u8, cached, '\n');
                var b = std.mem.splitScalar(u8, scratch, '\n');
                while (a.next()) |line_a| {
                    const line_b = b.next() orelse break;
                    if (!std.mem.eql(u8, line_a, line_b)) std.debug.print("  cached  {s}\n  scratch {s}\n", .{ line_a, line_b });
                }
                return error.StaleStyle;
            }
            try checkPushed(seed, step, before, scratch, &serials_before, &serials_after);
        }
    }
}

fn exactness1() !void {
    try exactness(1, 4);
}

fn exactness2() !void {
    try exactness(5, 8);
}

fn exactness3() !void {
    try exactness(9, 12);
}

fn exactness4() !void {
    try exactness(13, 16);
}

fn exactness5() !void {
    try exactness(17, 20);
}

fn exactness6() !void {
    try exactness(21, 24);
}

fn exactness7() !void {
    try exactness(25, 28);
}

fn exactness8() !void {
    try exactness(29, 32);
}

fn exactness9() !void {
    try exactness(33, 36);
}

fn exactness10() !void {
    try exactness(37, 40);
}

fn exactness11() !void {
    try exactness(41, 44);
}

fn exactness12() !void {
    try exactness(45, 48);
}

test "seeds 1-4: class, id, style, data-* and aria-* changes, moves, adoptions and new elements leave every style equal to one resolved from scratch, and resolved by the read that follows them" {
    try helpers.onFreshThread(exactness1);
}

test "seeds 5-8: the same, from other seeds" {
    try helpers.onFreshThread(exactness2);
}

test "seeds 9-12: the same, from other seeds" {
    try helpers.onFreshThread(exactness3);
}

test "seeds 13-16: the same, from other seeds" {
    try helpers.onFreshThread(exactness4);
}

test "seeds 17-20: the same, from other seeds" {
    try helpers.onFreshThread(exactness5);
}

test "seeds 21-24: the same, from other seeds" {
    try helpers.onFreshThread(exactness6);
}

test "seeds 25-28: the same, from other seeds" {
    try helpers.onFreshThread(exactness7);
}

test "seeds 29-32: the same, from other seeds" {
    try helpers.onFreshThread(exactness8);
}

test "seeds 33-36: the same, from other seeds" {
    try helpers.onFreshThread(exactness9);
}

test "seeds 37-40: the same, from other seeds" {
    try helpers.onFreshThread(exactness10);
}

test "seeds 41-44: the same, from other seeds" {
    try helpers.onFreshThread(exactness11);
}

test "seeds 45-48: the same, from other seeds" {
    try helpers.onFreshThread(exactness12);
}
