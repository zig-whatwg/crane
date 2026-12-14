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
    // lang, which :lang() and the inherited language read: the element's
    // subtree, not the document ([ruling stylerecalc1-13]'s reader table:
    // Blink's PseudoStateChangedForThisAndDescendants(kPseudoLang)).
    const lang = try resolutionsDuring(page, "$('card5').lang = 'fr'; $('card20').clientHeight;");
    if (lang == 0 or lang > 48) std.debug.print("lang resolved {d} styles\n", .{lang});
    try std.testing.expect(lang > 0 and lang <= 48);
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
    // Since [ruling stylerecalc1-13] the same for content on anything but a
    // color-scheme meta, and for an SVG presentation attribute (its own
    // element's style; a use element's instance follows the referenced
    // element by rebuilding its shadow tree: svg_use_shadow.attributeChanged).
    const content = try resolutionsDuring(page, "$('card0').setAttribute('content', 'x'); $('card20').clientHeight;");
    try std.testing.expect(content > 0 and content <= 48);
    try page.run("$('section').insertAdjacentHTML('beforeend', '<svg><rect id=\"rect\" width=\"1\" height=\"1\"></rect></svg>'); $('card20').clientHeight;");
    const svg_width = try resolutionsDuring(page, "$('rect').setAttribute('width', '2'); $('card20').clientHeight;");
    try std.testing.expect(svg_width > 0 and svg_width <= 48);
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

// ---------------------------------------------------------------------------
// Child-list and text changes (queue 211): Blink's ContainerNode::
// CheckForSiblingStyleChanges and Element::CheckForEmptyStyleChange, WebKit's
// Style::ChildChangeInvalidation - a change resolves what its position can
// change, not the document.
// ---------------------------------------------------------------------------

fn appendResolvesTheNewElement() !void {
    const page = try openCards(250);
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // A new paragraph after the last card: it, and nothing the cards' rules
    // relate to it (`.card.next + .card .title` reads a previous sibling,
    // which the last card's is not).
    const count = try resolutionsDuring(page, "const p = document.createElement('p'); p.textContent = 'x'; p.id = 'added'; $('section').append(p); $('card20').clientHeight;");
    if (count == 0 or count > 10) std.debug.print("an append and a geometry read resolved {d} styles\n", .{count});
    try std.testing.expect(count > 0 and count <= 10);
    try std.testing.expect(serialOf(try element(page, "added")) != 0);
    // Markup parsed into a card: the same.
    const parsed = try resolutionsDuring(page, "$('card5').insertAdjacentHTML('beforeend', '<p class=\"meta\" id=\"parsed\">y</p>'); $('card20').clientHeight;");
    if (parsed == 0 or parsed > 10) std.debug.print("insertAdjacentHTML and a geometry read resolved {d} styles\n", .{parsed});
    try std.testing.expect(parsed > 0 and parsed <= 10);
    try page.run(
        \\if (getComputedStyle($('parsed'), '::after').content !== '" *"') throw new Error('parsed ::after: ' + getComputedStyle($('parsed'), '::after').content);
    );
    // A text node appended to a card: no element's style reads it.
    const text = try resolutionsDuring(page, "$('card7').append('z'); $('card20').clientHeight;");
    if (text > 2) std.debug.print("a text append resolved {d} styles\n", .{text});
    try std.testing.expect(text <= 2);
    // Removing a card: nothing relates to it but its next sibling (the
    // `+` rule), and that sibling's subtree.
    const removed = try resolutionsDuring(page, "$('card9').remove(); $('card20').clientHeight;");
    if (removed > 40) std.debug.print("a removal resolved {d} styles\n", .{removed});
    try std.testing.expect(removed <= 40);
}

test "an inserted element, markup, text or a removal resolves what its position can change, not the document" {
    try helpers.onFreshThread(appendResolvesTheNewElement);
}

fn queriesRecordNoStructure() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>li { color: rgb(1, 2, 3); }</style>';
        \\document.body.innerHTML = '<ul id="q"><li id="q1"></li><li id="q2">x</li><li id="q3"><b></b></li></ul>';
        \\document.getElementById('q2').clientHeight;
    );
    // Selectors run by a query read the same structure as a style's - and
    // record none of it: only style matching sets the flags the child-list
    // invalidation reads (Blink's SelectorChecker sets them in its
    // kResolvingStyle mode alone).
    try page.run(
        \\const found = document.querySelectorAll(':nth-child(2), :first-child, :last-child, :only-child, li + li, li ~ li, :empty, :nth-last-child(1), :first-of-type, :last-of-type, :only-of-type, :nth-of-type(2), :nth-last-of-type(1)');
        \\if (found.length === 0) throw new Error('the query matched nothing');
        \\document.getElementById('q').matches(':first-child');
        \\document.getElementById('q3').closest('ul:nth-child(1)');
    );
    for ([_][]const u8{ "q", "q1", "q2", "q3" }) |id| {
        const state = dom.style.element_style.existingOf(try element(page, id)) orelse continue;
        if (state.structure.any()) std.debug.print("{s}: a query recorded {any}\n", .{ id, state.structure });
        try std.testing.expect(!state.structure.any());
    }
}

test "a query over :nth-child, :first-child, :empty, + and ~ records no structural flag" {
    try helpers.onFreshThread(queriesRecordNoStructure);
}

fn adoptionIntoANeverReadDocument() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>.k { color: rgb(1, 2, 3); } .k.on { color: rgb(4, 5, 6); } p + p { background-color: rgb(7, 8, 9); }</style>';
        \\document.body.innerHTML = '<div id="host"><p id="a" class="k">a</p><p id="b">b</p></div>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\globalThis.a = $('a');
        \\if (getComputedStyle($('b')).backgroundColor !== 'rgb(7, 8, 9)') throw new Error('b: ' + getComputedStyle($('b')).backgroundColor);
    );
    const a = try element(page, "a");
    const first = dom.instance_bridge.getNodeBase(a).?.getNodeDocument().?;
    try std.testing.expect(first.documentBits().styles_read);
    // A document whose style was never read: the element adopted into it
    // and changed there, where every hook returns at the clear bit.
    try page.run(
        \\globalThis.other = document.implementation.createHTMLDocument('');
        \\other.head.innerHTML = '<style>.k { color: rgb(10, 11, 12); } .k.on { color: rgb(13, 14, 15); }</style>';
        \\other.body.append(a);
        \\a.classList.add('on');
        \\a.append('more');
        \\a.id = 'moved';
    );
    const second = dom.instance_bridge.getNodeBase(a).?.getNodeDocument().?;
    try std.testing.expect(second != first);
    try std.testing.expect(!second.documentBits().styles_read);
    try page.run(
        \\// Read in the first document: the adoption removed a, so b is the
        \\// first p, and `p + p` no longer matches it.
        \\if (getComputedStyle($('b')).backgroundColor !== 'rgba(0, 0, 0, 0)') throw new Error('b after: ' + getComputedStyle($('b')).backgroundColor);
        \\// Read in the second, which has no browsing context: CSSOM's
        \\// getComputedStyle gives no declarations there.
        \\if (getComputedStyle(a).color !== '') throw new Error('a in the other document: ' + getComputedStyle(a).color);
        \\// Back into the first document and changed again: exact there.
        \\$('host').prepend(a);
        \\a.classList.remove('on');
        \\document.body.clientHeight;
        \\if (getComputedStyle(a).color !== 'rgb(1, 2, 3)') throw new Error('a back: ' + getComputedStyle(a).color);
        \\if (getComputedStyle($('b')).backgroundColor !== 'rgb(7, 8, 9)') throw new Error('b back: ' + getComputedStyle($('b')).backgroundColor);
    );
    // The bit is the document's own: adoption carried nothing into the
    // second, and left the first's set.
    try std.testing.expect(!second.documentBits().styles_read);
    try std.testing.expect(first.documentBits().styles_read);
}

test "an element adopted from a read document into a never-read one, changed there and adopted back, reads exact styles in both" {
    try helpers.onFreshThread(adoptionIntoANeverReadDocument);
}

/// `cards` cards (openCards) and a list of 300 items of nine elements each
/// (an item and its eight descendants), under `rules`.
fn openList(cards: usize, rules: []const u8) !helpers.Page {
    const page = try openCards(cards);
    errdefer page.close();
    var buffer: [512]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer, "document.head.querySelector('style').textContent += '{s}';", .{rules}));
    try page.run(
        \\let items = '';
        \\for (let i = 0; i < 300; i++) items += '<li id="item' + i + '"><a><b>x</b><i>y</i></a><p><span>a</span><span>b</span><em>c</em></p><u>z</u></li>';
        \\const list = document.createElement('ul');
        \\list.id = 'list';
        \\list.innerHTML = items;
        \\document.body.append(list);
    );
    return page;
}

fn prependResolvesTheItemsOnly() !void {
    // `#list > li:nth-child(n+1000)` matches no item, but evaluating it
    // reads every item's position. The cards' `.list > li:nth-child(2n)`
    // read it too until the update walk's ancestor filter engaged (GitHub
    // #119, [ruling load119-37]). That filter rejects the cards' rule for
    // these items, whose parent has no class "list", before :nth-child is
    // evaluated, as Blink's ElementRuleCollector runs SelectorFilter's
    // FastRejectSelector before SelectorChecker sets
    // ChildrenAffectedByForwardPositionalRules (element_rule_collector.cc,
    // selector_checker.cc; read for the design). This rule names the list's
    // id, so the filter lets it through.
    const page = try openList(100, "#list > li:first-child { color: rgb(1, 2, 3); } #list > li:nth-child(n+1000) { outline-color: red; }");
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    const deep = try element(page, "item5");
    const deep_b = (try interfaces.Element.call_querySelector(deep, runtime.DOMString.initInterned("b"))) orelse return error.NoElement;
    const deep_serial = serialOf(deep_b);
    try std.testing.expect(deep_serial != 0);
    // An item before the first: every item's position moved (the
    // `#list > li:nth-child(n+1000)` rule read it), but only the first item's
    // state (:first-child) changed its style - the others resolve again with
    // their ::marker, compute the style they had, and keep their subtrees
    // cached: about 600 of the document's 4,600 styles.
    const count = try resolutionsDuring(page, "const li = document.createElement('li'); li.id = 'new'; li.innerHTML = '<a><b>n</b></a>'; $('list').prepend(li); $('card20').clientHeight;");
    if (count < 300 or count > 700) std.debug.print("a prepend under :first-child resolved {d} styles\n", .{count});
    try std.testing.expect(count >= 300 and count <= 700);
    try std.testing.expectEqual(deep_serial, serialOf(deep_b));
    try page.run(
        \\if (getComputedStyle($('new')).color !== 'rgb(1, 2, 3)') throw new Error('new: ' + getComputedStyle($('new')).color);
        \\if (getComputedStyle($('item0')).color === 'rgb(1, 2, 3)') throw new Error('item0 is still first');
        \\if (getComputedStyle($('item0').querySelector('b')).color === 'rgb(1, 2, 3)') throw new Error('item0 b');
    );
    // The last item removed under :last-child: the new last item and its
    // subtree (nine), nothing else.
    try page.run("document.head.querySelector('style').textContent += '#list > li:last-child { color: rgb(4, 5, 6); }'; $('card3').clientHeight;");
    const last = try resolutionsDuring(page, "$('item299').remove(); $('card20').clientHeight;");
    if (last > 15) std.debug.print("removing the last item resolved {d} styles\n", .{last});
    try std.testing.expect(last <= 15);
    try page.run(
        \\if (getComputedStyle($('item298').querySelector('em')).color !== 'rgb(4, 5, 6)') throw new Error('item298 em: ' + getComputedStyle($('item298').querySelector('em')).color);
    );
}

test "an item put first in a list resolves the items, and only the ones whose position changed their style resolve their subtrees" {
    try helpers.onFreshThread(prependResolvesTheItemsOnly);
}

fn nthChildPrependResolvesTheListOnly() !void {
    const page = try openList(250, "#list > li:nth-child(odd) { background-color: rgb(1, 2, 3); }");
    defer page.close();
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // Every item's parity flips, and its background with it: the items
    // resolve, and their subtrees keep their styles - a background is no
    // value a child reads (batch 7, the serial chain) - while the cards
    // (3,250 elements and their pseudo-elements) do not.
    const count = try resolutionsDuring(page, "const li = document.createElement('li'); li.id = 'new'; $('list').prepend(li); $('card20').clientHeight;");
    if (count < 250 or count > 400) std.debug.print("a prepend under :nth-child(odd) resolved {d} styles\n", .{count});
    try std.testing.expect(count >= 250 and count <= 400);
    try page.run(
        \\if (getComputedStyle($('item0')).backgroundColor === 'rgb(1, 2, 3)') throw new Error('item0 still odd');
        \\if (getComputedStyle($('item1')).backgroundColor !== 'rgb(1, 2, 3)') throw new Error('item1 not odd');
    );
}

test "an item put first in a list under :nth-child resolves the list, not the document" {
    try helpers.onFreshThread(nthChildPrependResolvesTheListOnly);
}

fn textChangesResolveWhatReadsText() !void {
    const page = try openCards(100);
    defer page.close();
    try page.run(
        \\document.head.querySelector('style').textContent += 'textarea:placeholder-shown { color: rgb(4, 5, 6); } div.box:empty { color: rgb(7, 8, 9); }';
        \\document.body.insertAdjacentHTML('beforeend', '<div dir="auto" id="auto">abc<span id="autospan">s</span></div><textarea id="ta" placeholder="p"></textarea><div class="box" id="box"><span></span></div>');
    );
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // A title's text: nothing reads it.
    const title = try resolutionsDuring(page, "$('title4').firstChild.firstChild.data = 'changed'; $('card20').clientHeight;");
    if (title > 2) std.debug.print("a text change resolved {d} styles\n", .{title});
    try std.testing.expect(title <= 2);
    // A dir=auto element's text turns right-to-left: its direction, and its
    // descendants' (:dir()).
    const auto = try resolutionsDuring(page, "$('auto').firstChild.data = '\\u05d0\\u05d1'; $('card20').clientHeight;");
    if (auto == 0 or auto > 6) std.debug.print("a dir=auto text change resolved {d} styles\n", .{auto});
    try std.testing.expect(auto > 0 and auto <= 6);
    try page.run(
        \\if (getComputedStyle($('autospan')).direction !== 'rtl') throw new Error('autospan: ' + getComputedStyle($('autospan')).direction);
    );
    // A textarea's text: its value, so :placeholder-shown.
    const textarea = try resolutionsDuring(page, "$('ta').append('typed'); $('card20').clientHeight;");
    if (textarea == 0 or textarea > 4) std.debug.print("a textarea text change resolved {d} styles\n", .{textarea});
    try std.testing.expect(textarea > 0 and textarea <= 4);
    try page.run(
        \\if (getComputedStyle($('ta')).color === 'rgb(4, 5, 6)') throw new Error('textarea still shows its placeholder');
    );
    // The box's only child removed: :empty.
    const empty = try resolutionsDuring(page, "$('box').firstChild.remove(); $('card20').clientHeight;");
    if (empty == 0 or empty > 3) std.debug.print("an :empty change resolved {d} styles\n", .{empty});
    try std.testing.expect(empty > 0 and empty <= 3);
    try page.run(
        \\if (getComputedStyle($('box')).color !== 'rgb(7, 8, 9)') throw new Error('box: ' + getComputedStyle($('box')).color);
    );
}

test "a text change resolves only what reads text: a dir=auto element's subtree, a textarea, an element :empty reads" {
    try helpers.onFreshThread(textChangesResolveWhatReadsText);
}

fn insertedAnimationStartsAtTheRead() !void {
    const page = try openCards(50);
    defer page.close();
    try page.run("document.head.querySelector('style').textContent += '@keyframes fade { from { opacity: 0; } to { opacity: 1; } } .spin { animation: fade 10s; }';");
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // A new element whose rule runs a CSS animation: the update that
    // follows its insertion resolves it - as a browser's frame does - so its
    // animation runs with no read of its own.
    try page.run(
        \\const d = document.createElement('div');
        \\d.className = 'spin';
        \\$('card7').append(d);
        \\$('card20').clientHeight;
        \\if (document.getAnimations().length !== 1) throw new Error('animations: ' + document.getAnimations().length);
    );
}

test "an inserted element's CSS animation starts at the geometry read that follows its insertion" {
    try helpers.onFreshThread(insertedAnimationStartsAtTheRead);
}

// ---------------------------------------------------------------------------
// :has() (queue 219): a change reaches the :has() anchors on its path - the
// ancestors whose :has() a style match evaluated, and the earlier siblings
// under a parent whose children's :has() reads their later siblings - and
// only when the changed element carries a class, id, attribute or tag a
// :has() argument names (Blink's StyleEngine::
// ScheduleInvalidationsForHasPseudoAffectedByInsertion and
// InvalidateAncestorsOrSiblingsAffectedByHas, core/css/style_engine.cc;
// WebKit's Style::ChildChangeInvalidation::invalidateForChangedElement and
// Invalidator::invalidateStyleWithMatchElement's :has() walks).
// ---------------------------------------------------------------------------

/// openCards(250) - about 3,250 elements and their pseudo-elements - with
/// `rules` added (a card's opacity transitions: its rules here set other
/// properties, which a read sees at once), a `#feed` container after the cards, and `extra` markup
/// appended to the body; read once.
fn openHasCards(rules: []const u8, extra: []const u8) !helpers.Page {
    const page = try openCards(250);
    errdefer page.close();
    var buffer: [2048]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer, "document.head.querySelector('style').textContent += `{s}`; document.body.insertAdjacentHTML('beforeend', '<div id=\"feed\"></div>{s}');", .{ rules, extra }));
    const first = try resolutionsDuring(page, "$('card3').clientHeight;");
    try std.testing.expect(first > 3000);
    return page;
}

/// The styles `source` (a change and a geometry read) resolved: `least` to `most`.
fn expectResolutions(page: helpers.Page, what: []const u8, source: []const u8, least: u64, most: u64) !void {
    const count = try resolutionsDuring(page, source);
    if (count < least or count > most) std.debug.print("{s} resolved {d} styles (expected {d}..{d})\n", .{ what, count, least, most });
    try std.testing.expect(count >= least and count <= most);
}

fn hasArgumentsReachTheirAnchors() !void {
    const page = try openHasCards(
        \\.card:has(.badge) { border-top-color: rgb(1, 2, 3); }
        \\ul:has(> li.sel) { color: rgb(4, 5, 6); }
        \\.card:has([data-state="on"]) { background-color: rgb(7, 7, 7); }
    , "");
    defer page.close();
    // A news page's churn (apnews): rows no :has() argument names, appended
    // and removed - the rows, not the document.
    try expectResolutions(page, "50 appended rows",
        \\for (let i = 0; i < 50; i++) { const r = document.createElement('div'); r.className = 'row'; r.innerHTML = '<span>r</span>'; $('feed').append(r); }
        \\$('card20').clientHeight;
    , 100, 120);
    try expectResolutions(page, "50 removed rows", "for (const r of Array.from($('feed').children)) r.remove(); $('card20').clientHeight;", 0, 5);
    // An element a :has() argument names, inserted: its anchor (card5) and
    // what follows it through its new serial - card5's subtree - only.
    try expectResolutions(page, "a .badge inserted",
        \\const b = document.createElement('span'); b.className = 'badge'; b.id = 'badge'; $('card5').querySelector('.meta').append(b);
        \\$('card20').clientHeight;
    , 1, 40);
    try page.run(
        \\if (getComputedStyle($('card5')).borderTopColor !== 'rgb(1, 2, 3)') throw new Error('card5: ' + getComputedStyle($('card5')).borderTopColor);
        \\if (getComputedStyle($('card6')).borderTopColor === 'rgb(1, 2, 3)') throw new Error('card6 matched');
    );
    try expectResolutions(page, "a .badge removed", "$('badge').remove(); $('card20').clientHeight;", 1, 40);
    try page.run(
        \\if (getComputedStyle($('card5')).borderTopColor === 'rgb(1, 2, 3)') throw new Error('card5 still has a badge');
    );
    // A class, an attribute a :has() argument names, set on an element:
    // the anchors above it.
    try expectResolutions(page, "class badge added", "$('title7').classList.add('badge'); $('card20').clientHeight;", 1, 40);
    try expectResolutions(page, "data-state set", "$('title9').setAttribute('data-state', 'on'); $('card20').clientHeight;", 1, 40);
    try expectResolutions(page, "a li given class sel", "$('card11').querySelector('li').classList.add('sel'); $('card20').clientHeight;", 1, 40);
    try page.run(
        \\if (getComputedStyle($('card7')).borderTopColor !== 'rgb(1, 2, 3)') throw new Error('card7: ' + getComputedStyle($('card7')).borderTopColor);
        \\if (getComputedStyle($('card9')).backgroundColor !== 'rgb(7, 7, 7)') throw new Error('card9: ' + getComputedStyle($('card9')).backgroundColor);
        \\if (getComputedStyle($('card11').querySelector('ul')).color !== 'rgb(4, 5, 6)') throw new Error('card11 ul: ' + getComputedStyle($('card11').querySelector('ul')).color);
        \\if (getComputedStyle($('card12').querySelector('ul')).color === 'rgb(4, 5, 6)') throw new Error('card12 ul matched');
    );
    // A class no :has() argument names: the element and its subtree.
    try expectResolutions(page, "class other added", "$('title8').classList.add('other'); $('card20').clientHeight;", 1, 15);
}

test "under sheets that use :has(), a change reaches only the :has() anchors above it, and only when a :has() argument names what changed" {
    try helpers.onFreshThread(hasArgumentsReachTheirAnchors);
}

fn hasSiblingAnchors() !void {
    const page = try openHasCards(
        \\.label:has(+ .error) { color: rgb(7, 8, 9); }
        \\.h:has(~ .x) { background-color: rgb(9, 8, 7); }
        \\.tab:has(~ .panel .active) { opacity: 0.25; }
    ,
        \\<div id="sib"><b class="label" id="label"></b><b id="mid"></b><b class="h" id="h"></b><b></b><b></b><b id="far"></b><b class="tab" id="tab"></b><div class="panel"><p><span id="inner"></span></p></div></div>
    );
    defer page.close();
    // `+`: the element right before the change.
    try expectResolutions(page, "an .error after the label", "const e = document.createElement('b'); e.className = 'error'; e.id = 'error'; $('label').after(e); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\if (getComputedStyle($('label')).color !== 'rgb(7, 8, 9)') throw new Error('label: ' + getComputedStyle($('label')).color);
    );
    // An element no argument names, put between: the label is no longer
    // right before the .error.
    try expectResolutions(page, "a u between", "$('label').after(document.createElement('u')); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\if (getComputedStyle($('label')).color === 'rgb(7, 8, 9)') throw new Error('label still matches');
    );
    // `~`: an earlier sibling, however far.
    try expectResolutions(page, "class x on a far sibling", "$('far').classList.add('x'); $('card20').clientHeight;", 1, 20);
    // `~` then a descendant: an earlier sibling of an ancestor.
    try expectResolutions(page, "class active deep in a later sibling", "$('inner').classList.add('active'); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\if (getComputedStyle($('h')).backgroundColor !== 'rgb(9, 8, 7)') throw new Error('h: ' + getComputedStyle($('h')).backgroundColor);
        \\if (getComputedStyle($('tab')).opacity !== '0.25') throw new Error('tab: ' + getComputedStyle($('tab')).opacity);
    );
    try expectResolutions(page, "the far sibling removed", "$('far').remove(); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\if (getComputedStyle($('h')).backgroundColor === 'rgb(9, 8, 7)') throw new Error('h still matches');
    );
}

test "a :has() whose argument starts with + or ~ is reached through the earlier siblings of the change and of its ancestors" {
    try helpers.onFreshThread(hasSiblingAnchors);
}

fn hasNonSubjectAndStructural() !void {
    const page = try openHasCards(
        \\.card:has(.flag) .title { color: rgb(11, 12, 13); }
        \\.card:has(.flag) + .card { background-color: rgb(8, 8, 8); }
        \\ul:has(> li:first-child.sel) { background-color: rgb(14, 15, 16); }
    , "");
    defer page.close();
    // A :has() left of a descendant and of a `+` combinator: the anchor's
    // subtree and its next sibling's, not the document.
    try expectResolutions(page, "class flag set", "$('card5').querySelector('.meta').classList.add('flag'); $('card20').clientHeight;", 1, 70);
    try page.run(
        \\if (getComputedStyle($('title5')).color !== 'rgb(11, 12, 13)') throw new Error('title5: ' + getComputedStyle($('title5')).color);
        \\if (getComputedStyle($('card6')).backgroundColor !== 'rgb(8, 8, 8)') throw new Error('card6: ' + getComputedStyle($('card6')).backgroundColor);
        \\if (getComputedStyle($('title6')).color === 'rgb(11, 12, 13)') throw new Error('title6 matched');
    );
    // A position a :has() argument reads: the first li given the class, then
    // a new first li before it.
    try expectResolutions(page, "the first li given class sel", "$('card9').querySelector('li').classList.add('sel'); $('card20').clientHeight;", 1, 70);
    try page.run(
        \\if (getComputedStyle($('card9').querySelector('ul')).backgroundColor !== 'rgb(14, 15, 16)') throw new Error('card9 ul: ' + getComputedStyle($('card9').querySelector('ul')).backgroundColor);
    );
    try expectResolutions(page, "a li put first", "$('card9').querySelector('ul').prepend(document.createElement('li')); $('card20').clientHeight;", 1, 80);
    try page.run(
        \\if (getComputedStyle($('card9').querySelector('ul')).backgroundColor === 'rgb(14, 15, 16)') throw new Error('card9 ul still matches');
    );
    // Rows appended elsewhere: a position read inside :has() makes every
    // child-list change walk up for anchors, and there are none above the
    // feed.
    try expectResolutions(page, "50 appended rows",
        \\for (let i = 0; i < 50; i++) { const r = document.createElement('div'); r.className = 'row'; r.innerHTML = '<span>r</span>'; $('feed').append(r); }
        \\$('card20').clientHeight;
    , 100, 120);
}

test "a :has() left of a combinator reaches its anchor's subtree and siblings, and a position read in a :has() argument its anchor" {
    try helpers.onFreshThread(hasNonSubjectAndStructural);
}

fn hasNotAndOpaqueArguments() !void {
    {
        const page = try openHasCards(".box:has(> :not(.hidden)) { color: rgb(17, 18, 19); }",
            \\<div class="box" id="box"><i class="hidden" id="hidden"></i></div>
        );
        defer page.close();
        try expectResolutions(page, "a b appended to the box", "const b = document.createElement('b'); b.id = 'boxb'; $('box').append(b); $('card20').clientHeight;", 1, 10);
        try page.run(
            \\if (getComputedStyle($('box')).color !== 'rgb(17, 18, 19)') throw new Error('box: ' + getComputedStyle($('box')).color);
        );
        try expectResolutions(page, "class hidden set", "$('boxb').classList.add('hidden'); $('card20').clientHeight;", 1, 10);
        try page.run(
            \\if (getComputedStyle($('box')).color === 'rgb(17, 18, 19)') throw new Error('box still matches');
        );
        // :not() in an argument matches any element: every insertion walks
        // up for anchors - and finds none above the feed.
        try expectResolutions(page, "50 appended rows",
            \\for (let i = 0; i < 50; i++) { const r = document.createElement('div'); r.className = 'row'; r.innerHTML = '<span>r</span>'; $('feed').append(r); }
            \\$('card20').clientHeight;
        , 100, 120);
    }
    {
        // A complex selector inside :is() in an argument can match above the
        // anchor (Blink's AffectedByLogicalCombinationsInHas; WebKit's
        // scope-breaking fallback): such a document's changes stay the
        // whole document's, and its values exact.
        const page = try openHasCards(".card:has(:is(.zone .badge)) { border-top-color: rgb(20, 21, 22); }", "");
        defer page.close();
        try expectResolutions(page, "a row appended under an opaque :has()", "$('feed').append(document.createElement('div')); $('card20').clientHeight;", 3000, 100000);
        try page.run(
            \\const b = document.createElement('span'); b.className = 'badge'; $('card5').append(b);
            \\$('card20').clientHeight;
            \\if (getComputedStyle($('card5')).borderTopColor === 'rgb(20, 21, 22)') throw new Error('card5 matched without .zone');
            \\$('section').classList.add('zone');
            \\$('card20').clientHeight;
            \\if (getComputedStyle($('card5')).borderTopColor !== 'rgb(20, 21, 22)') throw new Error('card5: ' + getComputedStyle($('card5')).borderTopColor);
        );
    }
}

test "a :not() in a :has() argument walks up on every insertion, and a complex :is() in one leaves the document's changes document-wide" {
    try helpers.onFreshThread(hasNotAndOpaqueArguments);
}

fn hasShadowHostAnchor() !void {
    const page = try openHasCards("", "<div id=\"host\"></div>");
    defer page.close();
    try page.run(
        \\const root = $('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = '<style>:host:has(.in.on) { background-color: rgb(23, 24, 25); }</style><div id="wrap"><div class="in" id="in"><span></span></div><p></p></div>';
        \\globalThis.shadowIn = root.getElementById('in');
    );
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    try expectResolutions(page, "class on in the shadow tree", "shadowIn.classList.add('on'); $('card20').clientHeight;", 1, 10);
    try page.run(
        \\if (getComputedStyle($('host')).backgroundColor !== 'rgb(23, 24, 25)') throw new Error('host: ' + getComputedStyle($('host')).backgroundColor);
    );
    try expectResolutions(page, "the .in removed", "shadowIn.remove(); $('card20').clientHeight;", 1, 10);
    try page.run(
        \\if (getComputedStyle($('host')).backgroundColor === 'rgb(23, 24, 25)') throw new Error('host still matches');
    );
}

test "a shadow host's :host:has() is reached from a change in its shadow tree" {
    try helpers.onFreshThread(hasShadowHostAnchor);
}

// ---------------------------------------------------------------------------
// Descendant invalidation sets (queue 233): a name in an ancestor position
// reaches the descendants its rules' subject compounds can match, not the
// subtree (Blink's descendant InvalidationSet, core/css/invalidation/
// rule_invalidation_data_visitor.cc UpdateInvalidationSetsForComplex and
// core/css/style_invalidator.cc; WebKit's Invalidator::
// invalidateStyleForDescendants); siblings a subject compound's
// :nth-child(of S) reads keep their subtrees; and an attribute set to the
// value it had reaches no style (Blink's Element::AttributeChanged and
// WillModifyAttribute).
// ---------------------------------------------------------------------------

fn ancestorNamesReachTheirSubjects() !void {
    const page = try openHasCards(
        \\.section.zone .title { color: rgb(30, 31, 32); }
        \\.section.zone2 * { background-color: rgb(36, 37, 38); }
        \\.card:nth-child(odd of .flag) { background-color: rgb(40, 41, 42); }
        \\.card:has(.flag2) .title { color: rgb(50, 51, 52); }
    , "");
    defer page.close();
    // A class the subject `.title` is under: the section and the 250
    // titles (with their ::before, and their links through the titles' new
    // serials) - not the section's 3,250 elements.
    try expectResolutions(page, "class zone on the section", "$('section').classList.add('zone'); $('card20').clientHeight;", 250, 1000);
    try page.run(
        \\if (getComputedStyle($('title7')).color !== 'rgb(30, 31, 32)') throw new Error('title7: ' + getComputedStyle($('title7')).color);
        \\if (getComputedStyle($('card7').querySelector('.meta')).color === 'rgb(30, 31, 32)') throw new Error('meta matched');
    );
    // A subject naming nothing (`*`): the whole subtree, as before.
    try expectResolutions(page, "class zone2 on the section", "$('section').classList.add('zone2'); $('card20').clientHeight;", 3000, 100000);
    // A class in :nth-child(of S) in the subject compound: the cards, each
    // keeping its subtree when its own style is unchanged.
    try expectResolutions(page, "class flag on a card", "$('card5').classList.add('flag'); $('card20').clientHeight;", 1, 400);
    try page.run(
        \\if (getComputedStyle($('card5')).backgroundColor !== 'rgb(40, 41, 42)') throw new Error('card5: ' + getComputedStyle($('card5')).backgroundColor);
    );
    // A non-subject :has() anchor: the card and its title, not its subtree.
    try expectResolutions(page, "class flag2 in a card", "$('card9').querySelector('.meta span').classList.add('flag2'); $('card20').clientHeight;", 1, 10);
    try page.run(
        \\if (getComputedStyle($('title9')).color !== 'rgb(50, 51, 52)') throw new Error('title9: ' + getComputedStyle($('title9')).color);
    );
}

test "a class in an ancestor position reaches the descendants its rules' subjects name, siblings :nth-child(of S) reads keep their subtrees, and a non-subject :has() reaches its subjects" {
    try helpers.onFreshThread(ancestorNamesReachTheirSubjects);
}

fn hostArgumentReachesItsSubjects() !void {
    const page = try openHasCards("", "<div id=\"host\"></div>");
    defer page.close();
    try page.run(
        \\const root = $('host').attachShadow({ mode: 'open' });
        \\let inner = '<style>:host(.hot) .x { color: rgb(60, 61, 62); }</style>';
        \\for (let i = 0; i < 50; i++) inner += '<div' + (i % 10 === 0 ? ' class="x"' : '') + '><span>s</span></div>';
        \\root.innerHTML = inner;
        \\globalThis.shadowX = root.querySelector('.x');
    );
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // A shadow host keeps no subtree across its own change (a ::part
    // rule's attr() reads the host: engine.attributeOrigin): its shadow
    // tree resolves, and the values are exact.
    try expectResolutions(page, "class hot on the host", "$('host').classList.add('hot'); $('card20').clientHeight;", 1, 300);
    try page.run(
        \\if (getComputedStyle(shadowX).color !== 'rgb(60, 61, 62)') throw new Error('x: ' + getComputedStyle(shadowX).color);
    );
}

test "a class in a :host() argument restyles the host's shadow tree to exact values, not the document" {
    try helpers.onFreshThread(hostArgumentReachesItsSubjects);
}

/// A descendant set's walk reads, of each element, only the kinds of name
/// its subjects hold (Blink's InvalidationSet::InvalidatesElement), and one
/// name alone is compared rather than hashed: an id, an attribute name, a
/// local name and two kinds together each reach exactly their subjects.
fn subjectKindsReachTheirElements() !void {
    const page = try openHasCards(
        \\.zone4 #title7 { color: rgb(70, 71, 72); }
        \\.zone5 [href] { color: rgb(73, 74, 75); }
        \\.zone6 time { color: rgb(76, 77, 78); }
        \\.zone7 .meta, .zone7 time { background-color: rgb(79, 80, 81); }
    , "");
    defer page.close();
    // An id: the section and title7 (its ::before, and its link through its
    // new serial).
    try expectResolutions(page, "class zone4 on the section", "$('section').classList.add('zone4'); $('card20').clientHeight;", 2, 10);
    try page.run(
        \\if (getComputedStyle($('title7')).color !== 'rgb(70, 71, 72)') throw new Error('title7: ' + getComputedStyle($('title7')).color);
        \\if (getComputedStyle($('title8')).color === 'rgb(70, 71, 72)') throw new Error('title8 matched');
    );
    // An attribute name: the 250 headline links, not the buttons.
    try expectResolutions(page, "class zone5 on the section", "$('section').classList.add('zone5'); $('card20').clientHeight;", 250, 600);
    try page.run(
        \\if (getComputedStyle($('title9').firstChild).color !== 'rgb(73, 74, 75)') throw new Error('link9: ' + getComputedStyle($('title9').firstChild).color);
        \\if (getComputedStyle($('card9').querySelector('.btn')).color === 'rgb(73, 74, 75)') throw new Error('btn matched');
    );
    // A local name: the 250 times.
    try expectResolutions(page, "class zone6 on the section", "$('section').classList.add('zone6'); $('card20').clientHeight;", 250, 600);
    try page.run(
        \\if (getComputedStyle($('card11').querySelector('time')).color !== 'rgb(76, 77, 78)') throw new Error('time11: ' + getComputedStyle($('card11').querySelector('time')).color);
    );
    // A class and a local name in one set: the 250 metas and their times.
    try expectResolutions(page, "class zone7 on the section", "$('section').classList.add('zone7'); $('card20').clientHeight;", 500, 1500);
    try page.run(
        \\if (getComputedStyle($('card13').querySelector('.meta')).backgroundColor !== 'rgb(79, 80, 81)') throw new Error('meta13: ' + getComputedStyle($('card13').querySelector('.meta')).backgroundColor);
        \\if (getComputedStyle($('card13').querySelector('time')).backgroundColor !== 'rgb(79, 80, 81)') throw new Error('time13: ' + getComputedStyle($('card13').querySelector('time')).backgroundColor);
        \\if (getComputedStyle($('card13').querySelector('span')).backgroundColor === 'rgb(79, 80, 81)') throw new Error('span13 matched');
    );
}

test "a descendant set reaches its subjects by id, attribute name, local name and two kinds at once, to exact values" {
    try helpers.onFreshThread(subjectKindsReachTheirElements);
}

/// Class lists split on every ASCII whitespace byte (Infra's "split on ASCII
/// whitespace"): the changed element's old and new lists, and each
/// descendant's list the walk reads.
fn classListsSplitOnAsciiWhitespace() !void {
    const page = try openHasCards(".zone8 .lead { color: rgb(82, 83, 84); }", "");
    defer page.close();
    try page.run("$('title12').setAttribute('class', '\\ttitle\\f lead\\r\\n');");
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    try expectResolutions(page, "class zone8 among tabs and form feeds", "$('section').setAttribute('class', '\\nsection\\tzone8\\f'); $('card20').clientHeight;", 2, 10);
    try page.run(
        \\if (getComputedStyle($('title12')).color !== 'rgb(82, 83, 84)') throw new Error('title12: ' + getComputedStyle($('title12')).color);
        \\if (getComputedStyle($('title13')).color === 'rgb(82, 83, 84)') throw new Error('title13 matched');
    );
    try expectResolutions(page, "class zone8 removed", "$('section').setAttribute('class', 'section\\r'); $('card20').clientHeight;", 2, 10);
    try page.run(
        \\if (getComputedStyle($('title12')).color !== 'rgb(10, 20, 30)') throw new Error('title12 after: ' + getComputedStyle($('title12')).color);
    );
}

test "class lists split on tabs, newlines, form feeds and carriage returns, on the changed element and on each descendant a set's walk reads" {
    try helpers.onFreshThread(classListsSplitOnAsciiWhitespace);
}

/// Batch 6 (E): a change under a parent whose style was never resolved -
/// an element inserted and then filled before any read, as scripts build
/// content - reaches no cached style: a cached style under the parent would
/// have resolved the parent first (the lineage), and the parent records no
/// structure until it is matched (Blink's ContainerNode::ChildrenChanged
/// checks the ChildrenAffectedBy* flags style recalc sets).
fn unstyledParentsChangeLocally() !void {
    const page = try openHasCards("p:empty { outline-color: rgb(1, 2, 3); } .fresh p > span:first-child { color: rgb(4, 5, 6); }", "");
    defer page.close();
    // Neither the inserted root nor the paragraph inside it has a style
    // state until the update or a read resolves them ([ruling
    // stylerecalc1-18]).
    try expectResolutions(page, "an inserted subtree's inner element filled before any read",
        \\globalThis.fresh = document.createElement('div');
        \\fresh.className = 'fresh';
        \\fresh.innerHTML = '<p><b>a</b></p>';
        \\$('feed').append(fresh);
        \\globalThis.para = fresh.firstChild;
        \\para.textContent = 'x';
        \\para.append(document.createElement('span'));
        \\para.prepend(document.createElement('span'));
        \\$('card20').clientHeight;
    , 1, 12);
    try page.run(
        \\if (getComputedStyle(para).outlineColor === 'rgb(1, 2, 3)') throw new Error('para matched :empty');
        \\if (getComputedStyle(para.firstElementChild).color !== 'rgb(4, 5, 6)') throw new Error('first span: ' + getComputedStyle(para.firstElementChild).color);
        \\if (getComputedStyle(para.lastElementChild).color === 'rgb(4, 5, 6)') throw new Error('last span matched :first-child');
    );
}

test "a change under a parent whose style was never resolved reaches no cached style, to exact values" {
    try helpers.onFreshThread(unstyledParentsChangeLocally);
}

/// [ruling stylerecalc1-18]: an insertion marks only the ancestors that
/// already have a style state - it makes no ElementStyle, not for the
/// inserted element nor for an ancestor never styled. A control's first
/// ElementStyle is its first style (its style-state-created hook;
/// font_loading.controlValueChanged reads it, and
/// tests/html/style_font_set_state_test.zig pins it). The next update
/// still resolves what was inserted: the marked update takes a state-less
/// element it reaches under a marked ancestor as a whole subtree (Blink:
/// the inserted node's own NeedsStyleRecalc flag, Node::SetNeedsStyleRecalc,
/// and Node::MarkAncestorsWithChildNeedsStyleRecalc on its ancestors - a
/// flag, no ComputedStyle).
fn insertionMakesNoStyleState() !void {
    const page = try openHasCards("", "");
    defer page.close();
    try page.run(
        \\globalThis.bare = document.createElement('div');
        \\bare.id = 'bare';
        \\bare.innerHTML = '<p id="inner"></p>';
        \\$('feed').append(bare);
        \\globalThis.control = document.createElement('input');
        \\control.id = 'control';
        \\$('feed').append(control);
        \\globalThis.deep = document.createElement('i');
        \\deep.id = 'deep';
        \\$('inner').append(deep);
    );
    const ids = [_][]const u8{ "bare", "inner", "control", "deep" };
    for (ids) |id| {
        if (dom.style.element_style.existingOf(try element(page, id)) != null) {
            std.debug.print("insertion made a style state for #{s}\n", .{id});
            return error.StyleStateAtInsertion;
        }
    }
    // An inserted element whose inline style script then sets has a style
    // state with no style in it, and no mark (its declaration block lives
    // there): the update resolves it too - an animation set so starts at
    // the next update (WPT's dom/events/Event-dispatch-on-disabled-
    // elements.html appends a control and sets style.animation, reading
    // nothing).
    try page.run(
        \\globalThis.inline = document.createElement('b');
        \\inline.id = 'inline';
        \\$('feed').append(inline);
        \\inline.style.color = 'rgb(1, 2, 3)';
    );
    // The update resolves the five, and nothing else.
    try expectResolutions(page, "five inserted elements at the next update", "$('card20').clientHeight;", 5, 10);
    const all = ids ++ [_][]const u8{"inline"};
    for (all) |id| {
        const state = dom.style.element_style.existingOf(try element(page, id)) orelse return error.NotResolvedByTheUpdate;
        if (state.cached == null) return error.NotResolvedByTheUpdate;
    }
}

test "an insertion makes no style state - the next update resolves what was inserted" {
    try helpers.onFreshThread(insertionMakesNoStyleState);
}

/// Batch 6 (D): a shadow root's children change - an element prepended or
/// removed - reaching the positions and sibling relations of the shadow
/// root's other children, not the document. The shadow root records no
/// structure (it is no element), so every structural relation of its
/// children is taken as read.
fn shadowRootChildrenChangeLocally() !void {
    const page = try openHasCards("", "<div id=\"host\"></div>");
    defer page.close();
    try page.run(
        \\globalThis.shadow = $('host').attachShadow({ mode: 'open' });
        \\shadow.innerHTML = '<div class="in" id="a"></div><div class="in" id="b"></div><style>.in:first-child { color: rgb(7, 8, 9); } .in + .in { background-color: rgb(10, 11, 12); } .in:nth-child(3) { opacity: 0.5; }</style>';
    );
    _ = try resolutionsDuring(page, "$('card3').clientHeight; getComputedStyle(shadow.getElementById('b')).color;");
    try expectResolutions(page, "an element prepended to a shadow root", "globalThis.fresh = document.createElement('div'); fresh.className = 'in'; shadow.prepend(fresh); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\{
        \\const a = shadow.getElementById('a'), b = shadow.getElementById('b');
        \\if (getComputedStyle(fresh).color !== 'rgb(7, 8, 9)') throw new Error('fresh: ' + getComputedStyle(fresh).color);
        \\if (getComputedStyle(a).color === 'rgb(7, 8, 9)') throw new Error('a still first');
        \\if (getComputedStyle(a).backgroundColor !== 'rgb(10, 11, 12)') throw new Error('a not after an .in: ' + getComputedStyle(a).backgroundColor);
        \\if (getComputedStyle(b).opacity !== '0.5') throw new Error('b not third: ' + getComputedStyle(b).opacity);
        \\}
    );
    try expectResolutions(page, "an element removed from a shadow root", "fresh.remove(); $('card20').clientHeight;", 1, 20);
    try page.run(
        \\{
        \\  const a = shadow.getElementById('a'), b = shadow.getElementById('b');
        \\  if (getComputedStyle(a).color !== 'rgb(7, 8, 9)') throw new Error('a not first again: ' + getComputedStyle(a).color);
        \\  if (getComputedStyle(b).opacity === '0.5') throw new Error('b still third');
        \\}
    );
}

test "a shadow root's children inserted and removed reach the positions of its other children, not the document, to exact values" {
    try helpers.onFreshThread(shadowRootChildrenChangeLocally);
}

/// Batch 6 (B): form controls and metas inserted or removed reach their own
/// subtree unless something reads their presence elsewhere: a form's or
/// fieldset's :valid/:invalid, a :default button, a radio group's
/// :indeterminate (each only when the sheets use them), a legend (a
/// fieldset's disabled descendants), a meta that sets the content language
/// or the color schemes.
fn formAndMetaInsertionsAreLocal() !void {
    const page = try openHasCards("", "");
    defer page.close();
    try expectResolutions(page, "a subtree with a button and an input inserted", "globalThis.box = document.createElement('div'); box.innerHTML = '<button>b</button><input>'; $('feed').append(box); $('card20').clientHeight;", 1, 20);
    try expectResolutions(page, "a meta inserted", "const m = document.createElement('meta'); m.name = 'description'; m.content = 'x'; document.head.append(m); $('card20').clientHeight;", 0, 5);
    try expectResolutions(page, "the subtree removed", "box.remove(); $('card20').clientHeight;", 0, 5);
}

test "form controls and metas inserted or removed reach their own subtree when nothing reads their presence elsewhere" {
    try helpers.onFreshThread(formAndMetaInsertionsAreLocal);
}

/// The same with :default in the sheets: a submit button inserted before a
/// form's default button takes :default from it.
fn defaultButtonFollowsInsertion() !void {
    const page = try openHasCards("button:default { color: rgb(1, 2, 3); }", "<form id=\"fm\"><button id=\"b1\">1</button></form>");
    defer page.close();
    try page.run(
        \\if (getComputedStyle($('b1')).color !== 'rgb(1, 2, 3)') throw new Error('b1 not default: ' + getComputedStyle($('b1')).color);
        \\globalThis.b0 = document.createElement('button');
        \\$('fm').prepend(b0);
        \\if (getComputedStyle(b0).color !== 'rgb(1, 2, 3)') throw new Error('b0 not default: ' + getComputedStyle(b0).color);
        \\if (getComputedStyle($('b1')).color === 'rgb(1, 2, 3)') throw new Error('b1 still default');
        \\b0.remove();
        \\if (getComputedStyle($('b1')).color !== 'rgb(1, 2, 3)') throw new Error('b1 not default again: ' + getComputedStyle($('b1')).color);
    );
}

test "a button inserted before a form's default button takes :default from it, to exact values" {
    try helpers.onFreshThread(defaultButtonFollowsInsertion);
}

/// Batch 6 (F): an element that anchors only :has() in subject compounds
/// (`body:has(.flag)`) is itself what a change of an argument reaches - not
/// its subtree - even when the sheets' other :has() rules are non-subject
/// with a featureless subject (`.card:has(.flag2) > *`): Blink's
/// AffectedBySubjectHas vs AffectedByNonSubjectHas, per element.
fn subjectHasAnchorsChangeAlone() !void {
    const page = try openHasCards("body:has(.flag) { outline-color: rgb(1, 2, 3); } .card:has(.flag2) > * { color: rgb(4, 5, 6); }", "");
    defer page.close();
    // The first .flag flips body's match: its style changes, and with it
    // every style under it (the serial chain). A second leaves the match as
    // it was: body alone, keeping its subtree - not body's subtree, as a
    // non-subject anchor's would be.
    _ = try resolutionsDuring(page, "$('card5').querySelector('.meta span').classList.add('flag'); $('card20').clientHeight;");
    try expectResolutions(page, "a second argument class under a subject anchor", "$('card8').querySelector('.meta span').classList.add('flag'); $('card20').clientHeight;", 1, 60);
    try page.run(
        \\if (getComputedStyle(document.body).outlineColor !== 'rgb(1, 2, 3)') throw new Error('body: ' + getComputedStyle(document.body).outlineColor);
        \\$('card8').querySelector('.meta span').classList.remove('flag');
        \\if (getComputedStyle(document.body).outlineColor !== 'rgb(1, 2, 3)') throw new Error('body lost its match');
        \\$('card5').querySelector('.meta span').classList.remove('flag');
        \\if (getComputedStyle(document.body).outlineColor === 'rgb(1, 2, 3)') throw new Error('body still matches');
        \\$('card6').querySelector('.meta span').classList.add('flag2');
        \\if (getComputedStyle($('title6')).color !== 'rgb(4, 5, 6)') throw new Error('title6: ' + getComputedStyle($('title6')).color);
        \\if (getComputedStyle($('title7')).color === 'rgb(4, 5, 6)') throw new Error('title7 matched');
    );
}

test "an element anchoring only subject :has() is what a change of an argument reaches, not its subtree, to exact values" {
    try helpers.onFreshThread(subjectHasAnchorsChangeAlone);
}

/// Batch 6 (F): a subject compound naming nothing itself but an :is() whose
/// every argument names a class gives the descendant set those classes
/// (Blink's ExtractInvalidationSetFeaturesFromSelectorList: NarrowToFeatures).
fn isSubjectsNarrowTheirSets() !void {
    const page = try openHasCards(".zone9 :is(.title, .meta) { background-color: rgb(7, 8, 9); }", "");
    defer page.close();
    try expectResolutions(page, "class zone9 on the section", "$('section').classList.add('zone9'); $('card20').clientHeight;", 250, 2000);
    try page.run(
        \\if (getComputedStyle($('title11')).backgroundColor !== 'rgb(7, 8, 9)') throw new Error('title11: ' + getComputedStyle($('title11')).backgroundColor);
        \\if (getComputedStyle($('card11').querySelector('.meta')).backgroundColor !== 'rgb(7, 8, 9)') throw new Error('meta11');
        \\if (getComputedStyle($('card11').querySelector('.list')).backgroundColor === 'rgb(7, 8, 9)') throw new Error('list11 matched');
    );
}

test "an :is() subject whose every argument names a class narrows the descendant set to those classes, to exact values" {
    try helpers.onFreshThread(isSubjectsNarrowTheirSets);
}

/// Batch 6 (A): an attribute nothing but selectors reads - tabindex, an
/// author-defined name, an attribute in the XMLNS or XML namespace, an SVG
/// presentation attribute (its own element's style) - reaches the element
/// and what selectors naming it reach, not the document ([ruling
/// stylerecalc1-13]: the audited reader table; Blink's
/// StyleEngine::AttributeChangedForElement keys every attribute by its
/// local name).
fn attributesReachTheirReaders() !void {
    const page = try openHasCards("", "<svg id=\"sv\"><path id=\"pt\" d=\"M0 0\"></path></svg><a id=\"ln\" href=\"#x\"><span>l</span></a>");
    defer page.close();
    try expectResolutions(page, "tabindex set", "$('card5').setAttribute('tabindex', '0'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "an author attribute set", "$('card5').setAttribute('ad-label-text', 'x'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "xmlns:xlink set on an svg", "$('sv').setAttributeNS('http://www.w3.org/2000/xmlns/', 'xmlns:xlink', 'http://www.w3.org/1999/xlink'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "xml:space set on a path", "$('pt').setAttributeNS('http://www.w3.org/XML/1998/namespace', 'xml:space', 'preserve'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "an svg path's d changed", "$('pt').setAttribute('d', 'M1 1'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "a link's href changed", "$('ln').setAttribute('href', '#y'); $('card20').clientHeight;", 1, 4);
}

test "an attribute nothing but selectors reads reaches its element and the selectors naming it, not the document" {
    try helpers.onFreshThread(attributesReachTheirReaders);
}

/// [ruling stylerecalc1-13]'s exactness oracle for the audited reader
/// table: every attribute name of HTML's attribute index (less those that
/// load or navigate), the obsolete presentational attributes the rendering
/// section maps, the SVG presentation attributes, the namespaced ones
/// (xmlns, xmlns:xlink, xlink:href, xlink:title, xml:lang, xml:space) and
/// author names, each set, changed and removed on the elements it applies
/// to (and on generic and SVG elements), and after each, every element's
/// cached style compared with a full recompute. Every attribute the table
/// has a row for runs every time; of the rest - read only by the selectors
/// naming them, the table's default - one pair in sixteen, picked by the
/// launcher's seed (std.testing.random_seed), so a run stays short enough
/// for verify's repeats and the seeds cover the rest over runs. The full set -
/// every pair, both variants, every element's ::before - runs in the eight
/// "full set" tests, skipped unless CRANE_ORACLE_FULL=1:
///   CRANE_ORACLE_FULL=1 zig build test -j2 -Dspec=html -Dlaunch-seed=random \
///     -Dtest-file=tests/html/stylerecalc1_forced_read_test.zig
/// (a full run reports them PASS, a routine one SKIP). Run it after any
/// change to the reader table ([ruling stylerecalc1-13], main 12-09). A mismatch names the
/// attribute: the table lacks a reader, and gets the row. Each row is
/// exercised where the element's own style stays as it was (else the
/// serial chain re-resolves its subtree whatever the row says), and in a
/// second variant whose sheets read no form-owner state, so the form
/// attributes take their own rows. Rows past the element's subtree have a
/// place only they reach: a link's and a dir change's next sibling
/// (`:link + map`, `:dir(rtl) + span`) and a dir change's dir=auto
/// ancestor (#o-auto, whose direction its child's strong character sets
/// until the child takes a dir); and the :has() anchors above an element
/// whose state an attribute moves - its parent, and the element itself
/// for the states its descendants take from it (`:has(> :lang(ar)) +
/// span` on #o-div's children; `:has(> :in-range)` on the number input's
/// fieldset, which readonly and disabled bar from validation, and `~ i`
/// past its next sibling, which :read-only's `+` reaches anyway; no
/// :read-write rule sits in a :has(), whose walk would re-resolve the
/// fieldset and every control in it whatever readonly's row says). Each
/// :has() names its anchor's type (div, fieldset): an untyped one makes
/// every element an anchor, the form among them, and its walk re-resolved
/// the form whatever the form-owner row said (the drop-one probe a-form
/// passed). Crane has
/// no cellpadding hint yet (GitHub #238): the table rows' cellpadding has
/// no reader to find.
const attribute_oracle_setup =
    \\const oracleCases = [["abbr",null,["th"],"a","b"],["accept",null,["input"],"a","b"],["accept-charset",null,["form"],"a","b"],["accesskey",null,["*"],"a","b"],["action",null,["form"],"a","b"],["alpha",null,["input"],"a","b"],["alt",null,["area"],"a","b"],["autocapitalize",null,["*"],"a","b"],["autocomplete",null,["form","input"],"a","b"],["autocorrect",null,["*"],"a","b"],["autofocus",null,["*"],"a","b"],["checked",null,["input"],"","x"],["cite",null,["blockquote"],"a","b"],["class",null,["*"],"k1","k2"],["closedby",null,["dialog"],"a","b"],["colorspace",null,["input"],"a","b"],["cols",null,["textarea"],"3","9"],["colspan",null,["td"],"2","3"],["command",null,["button"],"a","b"],["commandfor",null,["button"],"a","b"],["content",null,["meta"],"dark","light"],["contenteditable",null,["*"],"true","false"],["coords",null,["area"],"a","b"],["datetime",null,["del","time"],"a","b"],["dir",null,["*","bdo"],"rtl","auto"],["dirname",null,["input"],"a","b"],["disabled",null,["button","fieldset"],"","x"],["draggable",null,["*"],"a","b"],["enctype",null,["form"],"a","b"],["enterkeyhint",null,["*"],"a","b"],["for",null,["label","output"],"in-text","nope"],["form",null,["button","fieldset"],"fm","nope"],["formaction",null,["button"],"a","b"],["formenctype",null,["button"],"a","b"],["formmethod",null,["button"],"a","b"],["formnovalidate",null,["button"],"","x"],["formtarget",null,["button"],"a","b"],["headers",null,["td"],"th1","nope"],["headingoffset",null,["*"],"1","3"],["headingreset",null,["*"],"","x"],["height",null,["canvas"],"10","20"],["hidden",null,["*"],"","until-found"],["high",null,["meter"],"8","2"],["href",null,["a"],"#a","#b"],["http-equiv",null,["meta"],"content-language","refresh"],["id",null,["*"],"i1","i2"],["inert",null,["*"],"","x"],["inputmode",null,["*"],"a","b"],["itemid",null,["*"],"a","b"],["itemprop",null,["*"],"a","b"],["itemref",null,["*"],"a","b"],["itemscope",null,["*"],"a","b"],["itemtype",null,["*"],"a","b"],["label",null,["optgroup"],"l",""],["lang",null,["*"],"fr","ar"],["list",null,["input"],"dl1","nope"],["low",null,["meter"],"2","8"],["max",null,["input","meter"],"4","1"],["maxlength",null,["input"],"1","9"],["method",null,["form"],"a","b"],["min",null,["input","meter"],"3","10"],["minlength",null,["input"],"3","0"],["multiple",null,["input"],"","x"],["name",null,["button","details","fieldset","form"],"g1","g2"],["nonce",null,["*"],"a","b"],["novalidate",null,["form"],"","x"],["open",null,["details","dialog"],"","x"],["optimum",null,["meter"],"5","1"],["pattern",null,["input"],"[0-9]+","x"],["placeholder",null,["input"],"p",""],["popover",null,["*"],"auto","manual"],["popovertarget",null,["button"],"a","b"],["popovertargetaction",null,["button"],"a","b"],["readonly",null,["input"],"","x"],["required",null,["input"],"","x"],["reversed",null,["ol"],"","x"],["rows",null,["textarea"],"3","9"],["rowspan",null,["td"],"2","3"],["scope",null,["th"],"row","col"],["selected",null,["option"],"","x"],["shape",null,["area"],"a","b"],["size",null,["input","select"],"3","1"],["slot",null,["*"],"s1","s2"],["span",null,["col","colgroup"],"2","3"],["spellcheck",null,["*"],"a","b"],["start",null,["ol"],"3","7"],["step",null,["input"],"2","any"],["style",null,["*"],"color: rgb(9, 9, 9)","opacity: 0.5"],["switch",null,["input"],"","x"],["tabindex",null,["*"],"0","-1"],["target",null,["a","form"],"a","b"],["title",null,["*","abbr","dfn","input"],"a","b"],["translate",null,["*"],"no","yes"],["value",null,["button","data","input","li"],"5","x"],["width",null,["canvas"],"10","20"],["wrap",null,["textarea"],"hard","soft"],["writingsuggestions",null,["*"],"a","b"],["name",null,["meta"],"color-scheme","description"],["content",null,["meta"],"dark","light"],["align",null,["div","p","td","table"],"center","right"],["valign",null,["td","tr","tbody"],"top","bottom"],["bgcolor",null,["body","table","td","tr"],"red","blue"],["background",null,["body","td"],"#a","#b"],["border",null,["table","img"],"1","3"],["cellpadding",null,["table"],"5","10"],["cellspacing",null,["table"],"4","8"],["rules",null,["table"],"all","cols"],["frame",null,["table"],"box","void"],["nowrap",null,["td"],"","x"],["text",null,["body"],"red","blue"],["link",null,["body"],"red","blue"],["vlink",null,["body"],"red","blue"],["alink",null,["body"],"red","blue"],["face",null,["font"],"serif","monospace"],["color",null,["font","hr"],"red","blue"],["size",null,["font","hr"],"3","5"],["noshade",null,["hr"],"","x"],["clear",null,["br"],"","x"],["compact",null,["ol","ul"],"","x"],["type",null,["ol","ul","li","input"],"checkbox","radio"],["hspace",null,["img"],"5","9"],["vspace",null,["img"],"5","9"],["char",null,["td"],"","x"],["charoff",null,["td"],"","x"],["abbr",null,["td"],"","x"],["axis",null,["td"],"","x"],["marginwidth",null,["body"],"5","9"],["marginheight",null,["body"],"5","9"],["leftmargin",null,["body"],"5","9"],["topmargin",null,["body"],"5","9"],["value",null,["li"],"5","9"],["alignment-baseline",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["baseline-shift",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["clip",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["clip-path",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["clip-rule",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["color",null,["svg:rect","svg:text","svg:g","svg:a"],"red","blue"],["color-interpolation",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["color-interpolation-filters",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["color-rendering",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["cursor",null,["svg:rect","svg:text","svg:g","svg:a"],"pointer","auto"],["cx",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["cy",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["d",null,["svg:rect","svg:text","svg:g","svg:a"],"M0 0 L5 5","M1 1"],["direction",null,["svg:rect","svg:text","svg:g","svg:a"],"rtl","ltr"],["display",null,["svg:rect","svg:text","svg:g","svg:a"],"none","inline"],["dominant-baseline",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["fill",null,["svg:rect","svg:text","svg:g","svg:a"],"red","blue"],["fill-opacity",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["fill-rule",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["filter",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["flood-color",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["flood-opacity",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-family",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-size",null,["svg:rect","svg:text","svg:g","svg:a"],"20","9"],["font-size-adjust",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-stretch",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-style",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-variant",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["font-weight",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["glyph-orientation-horizontal",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["glyph-orientation-vertical",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["height",null,["svg:rect","svg:text","svg:g","svg:a"],"10","20"],["image-rendering",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["letter-spacing",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["lighting-color",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["marker-end",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["marker-mid",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["marker-start",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["mask",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["mask-type",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["opacity",null,["svg:rect","svg:text","svg:g","svg:a"],"0.5","1"],["overflow",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["paint-order",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["pointer-events",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["r",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["rx",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["ry",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["shape-rendering",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stop-color",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stop-opacity",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke",null,["svg:rect","svg:text","svg:g","svg:a"],"red","blue"],["stroke-dasharray",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-dashoffset",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-linecap",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-linejoin",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-miterlimit",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-opacity",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["stroke-width",null,["svg:rect","svg:text","svg:g","svg:a"],"2","5"],["text-anchor",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["text-decoration",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["text-overflow",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["text-rendering",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["transform",null,["svg:rect","svg:text","svg:g","svg:a"],"translate(1)","scale(2)"],["transform-origin",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["unicode-bidi",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["vector-effect",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["visibility",null,["svg:rect","svg:text","svg:g","svg:a"],"hidden","visible"],["white-space",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["width",null,["svg:rect","svg:text","svg:g","svg:a"],"10","20"],["word-spacing",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["writing-mode",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["x",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["y",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["href",null,["svg:rect","svg:text","svg:g","svg:a"],"#a","#b"],["class",null,["svg:rect","svg:text","svg:g","svg:a"],"k1","k2"],["style",null,["svg:rect","svg:text","svg:g","svg:a"],"fill: red","opacity: 0.5"],["viewBox",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["preserveAspectRatio",null,["svg:rect","svg:text","svg:g","svg:a"],"1","2"],["lang",null,["svg:rect","svg:text","svg:g","svg:a"],"fr","ar"],["xmlns","http://www.w3.org/2000/xmlns/",["svg:svg"],"http://www.w3.org/2000/svg","x"],["xmlns:xlink","http://www.w3.org/2000/xmlns/",["svg:svg","svg:g"],"http://www.w3.org/1999/xlink","x"],["xlink:href","http://www.w3.org/1999/xlink",["svg:a","svg:use"],"#a","#b"],["xlink:title","http://www.w3.org/1999/xlink",["svg:a"],"t","u"],["xml:lang","http://www.w3.org/XML/1998/namespace",["svg:g","svg:text","div"],"fr","ar"],["xml:space","http://www.w3.org/XML/1998/namespace",["svg:text"],"preserve","default"],["slot",null,["host-child"],"s2","s1"],["name",null,["slot"],"s2","s3"],["disabled",null,["input","select","textarea","optgroup"],"","x"],["ad-label-text",null,["*"],"x","y"],["data-k",null,["*"],"1","2"],["aria-hidden",null,["*"],"true","false"],["x-y",null,["*","svg:rect"],"a","b"],["foo",null,["*","input"],"a","b"]];
    \\globalThis.oracleCases = oracleCases;
    \\const oracleHead = `<meta name="color-scheme" content="light"><meta name="description" content="d"><style>
    \\@namespace xml url(http://www.w3.org/XML/1998/namespace);
    \\@namespace xl url(http://www.w3.org/1999/xlink);
    \\.t { transition: opacity 1s; }
    \\:link { color: rgb(1, 0, 0); } :link span { background-color: rgb(1, 0, 0); } :any-link > b { color: rgb(2, 0, 0); } :link + map { outline-color: rgb(1, 2, 0); }
    \\:visited { outline-color: rgb(1, 1, 0); }
    \\input:disabled, button:disabled { color: rgb(3, 0, 0); } :disabled ~ span { color: rgb(3, 1, 0); } fieldset:disabled span { background-color: rgb(3, 2, 0); }
    \\:enabled + i { color: rgb(4, 0, 0); } option:disabled { color: rgb(4, 1, 0); }
    \\:checked { color: rgb(5, 0, 0); } :checked + span { color: rgb(5, 1, 0); }
    \\:default { outline-color: rgb(6, 0, 0); } :default ~ i { color: rgb(6, 1, 0); }
    \\:indeterminate { color: rgb(7, 0, 0); } :indeterminate + span { color: rgb(7, 1, 0); }
    \\:required { color: rgb(8, 0, 0); } :optional + span { color: rgb(8, 1, 0); }
    \\:read-only + b { color: rgb(9, 0, 0); } :read-write span { color: rgb(9, 1, 0); } :read-write { background-color: rgb(9, 2, 0); }
    \\:placeholder-shown ~ span { color: rgb(10, 0, 0); } :placeholder-shown { background-color: rgb(10, 1, 0); }
    \\:valid { color: rgb(11, 0, 0); } form:invalid span { color: rgb(11, 1, 0); } fieldset:valid b { color: rgb(11, 2, 0); } :invalid { background-color: rgb(11, 3, 0); }
    \\:in-range + span { color: rgb(12, 0, 0); } :out-of-range { color: rgb(12, 1, 0); } :in-range ~ i { padding-top: 1px; }
    \\:open > span { color: rgb(13, 0, 0); } details:open summary { color: rgb(13, 1, 0); } dialog:open { background-color: rgb(13, 2, 0); }
    \\:lang(fr) span { color: rgb(14, 0, 0); } :lang(ar) { color: rgb(14, 1, 0); }
    \\:dir(rtl) span { color: rgb(15, 0, 0); } :dir(ltr) > b { color: rgb(15, 1, 0); } :dir(rtl) + span { outline-color: rgb(15, 2, 0); }
    \\:popover-open { color: rgb(16, 0, 0); } :modal { color: rgb(16, 1, 0); }
    \\:heading(2) { border-bottom-color: rgb(17, 0, 0); } div:has(> :heading(2)) + span { margin-bottom: 1px; }
    \\fieldset:has(> :disabled) { order: 1; } fieldset:has(> :disabled) + * { z-index: 2; } fieldset:has(> :required) { orphans: 3; } fieldset:has(> :in-range) { text-indent: 1px; }
    \\fieldset:has(> :out-of-range) { widows: 3; } div:has(> :lang(ar)) + span { margin-left: 1px; } div:has(> :dir(rtl)) + span { margin-right: 1px; }
    \\div[xml|lang] { outline-color: rgb(20, 0, 0); } :lang(fr) rect { stroke-width: 3px; } :lang(ar) path { stroke-width: 4px; } [xl|href] > * { outline-color: rgb(20, 1, 0); }
    \\[ad-label-text] span { color: rgb(21, 0, 0); } [tabindex] > b { color: rgb(21, 1, 0); } [lang|=fr] i { color: rgb(21, 2, 0); }
    \\[dir=rtl] b { outline-color: rgb(21, 3, 0); } [type=checkbox] + span { outline-color: rgb(21, 4, 0); } [hidden] + span { outline-color: rgb(21, 5, 0); }
    \\[name] ~ i { outline-color: rgb(21, 6, 0); } [slot] { outline-color: rgb(21, 7, 0); } [inert] span { outline-color: rgb(21, 8, 0); }
    \\:empty { border-top-color: rgb(22, 0, 0); } li:first-child { border-top-color: rgb(22, 1, 0); } td + td { border-top-color: rgb(22, 2, 0); }
    \\::part(p1) { color: rgb(23, 0, 0); } ::slotted(span) { color: rgb(23, 1, 0); } :defined { border-bottom-color: rgb(24, 0, 0); }
    \\rect, text, g, path, use { fill: rgb(25, 0, 0); } a text { stroke: rgb(25, 1, 0); }
    \\</style>`;
    \\// The table hints: Crane has no cellpadding hint yet (GitHub #238), so the table rows' cellpadding has no reader to find.
    \\// Variant 1: no rule reads a form owner's or radio group's state, and no :disabled in an ancestor position,
    \\// so the form attributes take their own rows (Features.reads_form_aggregate stays false).
    \\document.head.innerHTML = globalThis.oracleVariant === 1
    \\  ? oracleHead.split('\n').map((line) => (line.includes('{') && !line.startsWith('@') && !line.includes('<') ? (line.match(/[^{}]+\{[^}]*\}/g) || []).filter((rule) => !/:valid|:invalid|:default|:indeterminate|fieldset:disabled/.test(rule)).join(' ') : line)).join('\n')
    \\  : oracleHead;
    \\document.body.className = 't';
    \\document.body.innerHTML = `
    \\<div id="o-div" class="t"><span>s</span><b>b</b><i>i</i><h1>h</h1></div><span id="o-span"><span>s</span><b>b</b></span>
    \\<p lang="fr"><span>s</span><i>i</i><b dir="rtl">x</b></p>
    \\<div dir="auto" id="o-auto"><span id="o-in">&#x5d0;</span></div>
    \\<a href="#x"><span>s</span><b>b</b></a><map name="m"><area href="#y" alt="a"></map>
    \\<blockquote><q><span>q</span></q></blockquote><del><span>d</span></del><ins><b>i</b></ins><data value="1">d</data><time>t</time><abbr>ab</abbr>
    \\<form id="fm"><fieldset><legend>l<span>s</span></legend><input id="in-text"><span>s</span><i>i</i>
    \\<input type="checkbox"><span>s</span><input type="radio" name="g1"><span>s</span><input type="radio" name="g1"><span>s</span>
    \\<input type="number" min="1" max="9" value="5"><span>s</span><input type="submit"><i>i</i><button>b<b>b</b></button>
    \\<select><option>a</option><optgroup label="g"><option>b</option></optgroup></select><textarea>t</textarea><span>s</span>
    \\<output>o</output><meter value="0.5">m</meter><progress value="1" max="2">p</progress><label for="in-text">l<span>s</span></label></fieldset>
    \\<datalist id="dl1"><option value="v"></option></datalist></form>
    \\<details><summary>s</summary><span>d</span></details><dialog><span>d</span></dialog>
    \\<ol><li><span>a</span></li><li>b</li></ol><ul><li>c</li></ul><dl><dt>t</dt><dd>d</dd></dl>
    \\<table><caption>c</caption><colgroup><col></colgroup><tbody><tr><th id="th1">h</th><td>a<span>s</span></td><td>b</td></tr></tbody></table>
    \\<font>f<span>s</span></font><hr><br><canvas>c</canvas><pre>p</pre>
    \\<div contenteditable="false"><span>e</span><b>b</b></div><div popover><span>p</span></div>
    \\<div id="host"></div>
    \\<svg id="sv"><g><rect width="5" height="5"></rect><text>t</text><path d="M0 0"></path></g><a href="#z"><text>l</text></a><use href="#g"></use></svg>`;
    \\const root = document.getElementById('host').attachShadow({ mode: 'open' });
    \\root.innerHTML = '<style>slot[name=s1] { color: rgb(30, 0, 0); } slot:not([name]) { color: rgb(30, 1, 0); }</style><slot name="s1"><i>fallback</i></slot><slot></slot><b part="p1">p</b><span exportparts="p1">e</span>';
    \\document.getElementById('host').innerHTML = '<span slot="s1">a</span><span>b</span>';
    \\globalThis.oraclePairs = [];
    \\// The attributes the reader table has a row for (readersOf), and the form controls.
    \\const oracleRows = new Set(['lang', 'xml:lang', 'dir', 'href', 'xlink:href', 'slot', 'name', 'link', 'vlink', 'alink', 'content', 'http-equiv',
    \\  'border', 'cellpadding', 'cellspacing', 'rules', 'frame', 'contenteditable', 'exportparts', 'open', 'popover', 'disabled', 'type', 'checked',
    \\  'selected', 'value', 'required', 'readonly', 'placeholder', 'min', 'max', 'step', 'pattern', 'minlength', 'maxlength', 'low', 'high', 'optimum',
    \\  'multiple', 'size', 'form', 'novalidate', 'formnovalidate', 'label', 'list', 'headingoffset', 'headingreset', 'class', 'id', 'style']);
    \\const oracleFormTags = new Set(['input', 'button', 'select', 'option', 'optgroup', 'textarea', 'output', 'meter', 'progress', 'fieldset', 'form', 'label']);
    \\const oracleMix = (x) => { x = Math.imul(x ^ (x >>> 16), 0x45d9f3b); x = Math.imul(x ^ (x >>> 16), 0x45d9f3b); return (x ^ (x >>> 16)) >>> 0; };
    \\let tail = 0;
    \\for (let c = 0; c < oracleCases.length; c++) {
    \\  for (const tag of oracleCases[c][2]) {
    \\    let targets;
    \\    if (tag === '*') targets = [document.getElementById('o-div'), document.getElementById('o-span')].concat(oracleCases[c][0] === 'dir' ? [document.getElementById('o-in')] : []);
    \\    else if (tag.startsWith('svg:')) targets = [tag === 'svg:svg' ? document.getElementById('sv') : document.querySelector('#sv ' + tag.slice(4))];
    \\    else if (tag === 'meta') targets = [document.head.querySelector('meta')];
    \\    else if (tag === 'body') targets = [document.body];
    \\    else if (tag === 'slot') targets = [root.querySelector('slot')];
    \\    else if (tag === 'host-child') targets = [document.getElementById('host').firstElementChild];
    \\    else if (tag === 'input') targets = [document.body.querySelector('input'), document.body.querySelector('input[type=number]')];
    \\    else targets = [document.body.querySelector(tag)];
    \\    for (const t of targets) {
    \\      if (!t) continue;
    \\      const row = oracleRows.has(oracleCases[c][0]);
    \\      // Variant 1 is for the form rows: their attributes on form controls.
    \\      if (globalThis.oracleVariant === 1) { if (oracleFull || (row && oracleFormTags.has(t.localName))) oraclePairs.push([c, t]); continue; }
    \\      // Every row's attributes, every run; of the rest (read by the selectors naming them
    \\      // alone), one in sixteen, picked by the launcher's seed.
    \\      if (row || oracleFull || oracleMix((tail++) ^ oracleSeed) % 16 === 0) oraclePairs.push([c, t]);
    \\    }
    \\  }
    \\}
    \\globalThis.oracleCount = () => oraclePairs.length;
    \\globalThis.oracleApply = (i, step) => {
    \\  const [c, target] = oraclePairs[i];
    \\  const [name, ns, , v1, v2] = oracleCases[c];
    \\  try {
    \\    if (step === 2) { if (ns) target.removeAttributeNS(ns, name.includes(':') ? name.split(':')[1] : name); else target.removeAttribute(name); return; }
    \\    const value = step === 0 ? v1 : v2;
    \\    if (ns) target.setAttributeNS(ns, name, value); else target.setAttribute(name, value);
    \\  } catch (e) {}
    \\};
    \\globalThis.oracleDescribe = (i, step) => {
    \\  const [c, target] = oraclePairs[i];
    \\  const [name, ns, , v1, v2] = oracleCases[c];
    \\  return (ns ? '{' + ns + '}' : '') + name + ' on <' + target.localName + '> ' + ['set to "' + v1 + '"', 'changed to "' + v2 + '"', 'removed'][step];
    \\};
    \\const props = ['color', 'backgroundColor', 'outlineColor', 'borderTopColor', 'borderBottomColor', 'display', 'opacity', 'visibility', 'paddingTop',
    \\  'borderTopWidth', 'textAlign', 'verticalAlign', 'direction', 'fontFamily', 'fontSize', 'fontWeight', 'whiteSpace', 'width', 'height', 'fill', 'stroke',
    \\  'strokeWidth', 'cursor', 'pointerEvents', 'userSelect', 'marginTop', 'listStyleType', 'textDecorationLine', 'order', 'zIndex', 'orphans', 'widows',
    \\  'textIndent', 'marginLeft', 'marginRight', 'marginBottom'];
    \\globalThis.oracleSnapshot = () => {
    \\  const out = [];
    \\  let n = 0;
    \\  const visit = (scope) => {
    \\    for (const e of scope.querySelectorAll('*')) {
    \\      const s = getComputedStyle(e);
    \\      out.push((n++) + ' ' + e.localName + ': ' + props.map((p) => s[p]).join('|') + (oracleFull || e.localName === 'q' ? '|' + getComputedStyle(e, '::before').content : ''));
    \\      if (e.shadowRoot) visit(e.shadowRoot);
    \\    }
    \\  };
    \\  visit(document);
    \\  return out.join('\n');
    \\};
;

const oracle_groups = 8;

fn attributeOracle(group: usize, variant: u8, full: bool) !void {
    const page = try helpers.Page.open();
    defer page.close();
    var set_variant: [128]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&set_variant, "globalThis.oracleVariant = {d}; globalThis.oracleSeed = {d}; globalThis.oracleFull = {};", .{ variant, @as(u32, @truncate(std.testing.random_seed)), full }));
    try page.run(attribute_oracle_setup);
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    const warm = try page.evaluate("String(oracleSnapshot().length)");
    std.testing.allocator.free(warm);
    const total_text = try page.evaluate("String(oracleCount())");
    defer std.testing.allocator.free(total_text);
    const total = try std.fmt.parseInt(usize, total_text, 10);
    // Every mismatch is named before the test fails: the full recompute
    // after each step leaves every style current, so one missing reader
    // hides no other.
    var stale: usize = 0;
    var index: usize = group;
    while (index < total) : (index += oracle_groups) {
        var step: usize = 0;
        while (step < 3) : (step += 1) {
            var source: [96]u8 = undefined;
            try page.run(try std.fmt.bufPrint(&source, "oracleApply({d}, {d}); document.body.clientHeight;", .{ index, step }));
            const cached = try page.evaluate("oracleSnapshot()");
            defer std.testing.allocator.free(cached);
            engine.environmentChanged();
            const scratch = try page.evaluate("oracleSnapshot()");
            defer std.testing.allocator.free(scratch);
            if (!std.mem.eql(u8, cached, scratch)) {
                const what = try page.evaluate(try std.fmt.bufPrint(&source, "oracleDescribe({d}, {d})", .{ index, step }));
                defer std.testing.allocator.free(what);
                var cached_lines = std.mem.splitScalar(u8, cached, '\n');
                var scratch_lines = std.mem.splitScalar(u8, scratch, '\n');
                while (cached_lines.next()) |a| {
                    const b = scratch_lines.next() orelse "";
                    if (std.mem.eql(u8, a, b)) continue;
                    std.debug.print("attribute oracle: {s}: a cached style differs from a full recompute\n  cached:  {s}\n  scratch: {s}\n", .{ what, a, b });
                    break;
                }
                stale += 1;
            }
        }
    }
    if (stale != 0) return error.StaleStyle;
}

fn attributeOracle1() !void {
    try attributeOracle(0, 0, false);
}

fn attributeOracleNoFormOwner1() !void {
    try attributeOracle(0, 1, false);
}

test "attribute oracle 1 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner1);
}

test "attribute oracle 1 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle1);
}

fn attributeOracle2() !void {
    try attributeOracle(1, 0, false);
}

fn attributeOracleNoFormOwner2() !void {
    try attributeOracle(1, 1, false);
}

test "attribute oracle 2 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner2);
}

test "attribute oracle 2 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle2);
}

fn attributeOracle3() !void {
    try attributeOracle(2, 0, false);
}

fn attributeOracleNoFormOwner3() !void {
    try attributeOracle(2, 1, false);
}

test "attribute oracle 3 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner3);
}

test "attribute oracle 3 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle3);
}

fn attributeOracle4() !void {
    try attributeOracle(3, 0, false);
}

fn attributeOracleNoFormOwner4() !void {
    try attributeOracle(3, 1, false);
}

test "attribute oracle 4 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner4);
}

test "attribute oracle 4 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle4);
}

fn attributeOracle5() !void {
    try attributeOracle(4, 0, false);
}

fn attributeOracleNoFormOwner5() !void {
    try attributeOracle(4, 1, false);
}

test "attribute oracle 5 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner5);
}

test "attribute oracle 5 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle5);
}

fn attributeOracle6() !void {
    try attributeOracle(5, 0, false);
}

fn attributeOracleNoFormOwner6() !void {
    try attributeOracle(5, 1, false);
}

test "attribute oracle 6 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner6);
}

test "attribute oracle 6 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle6);
}

fn attributeOracle7() !void {
    try attributeOracle(6, 0, false);
}

fn attributeOracleNoFormOwner7() !void {
    try attributeOracle(6, 1, false);
}

test "attribute oracle 7 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner7);
}

test "attribute oracle 7 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle7);
}

fn attributeOracle8() !void {
    try attributeOracle(7, 0, false);
}

fn attributeOracleNoFormOwner8() !void {
    try attributeOracle(7, 1, false);
}

test "attribute oracle 8 of 8, with no rule reading a form owner's state: the same" {
    try helpers.onFreshThread(attributeOracleNoFormOwner8);
}

test "attribute oracle 8 of 8: every attribute set, changed and removed leaves every cached style equal to a full recompute" {
    try helpers.onFreshThread(attributeOracle8);
}

/// Whether the full oracle set runs (`attribute_oracle_setup`'s doc).
fn oracleFull() bool {
    const value = std.testing.environ.getPosix("CRANE_ORACLE_FULL") orelse return false;
    return std.mem.eql(u8, value, "1");
}

fn attributeOracleFull(group: usize) !void {
    try attributeOracle(group, 0, true);
    try attributeOracle(group, 1, true);
}

fn attributeOracleFull1() !void {
    try attributeOracleFull(0);
}

test "attribute oracle, full set 1 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull1);
}

fn attributeOracleFull2() !void {
    try attributeOracleFull(1);
}

test "attribute oracle, full set 2 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull2);
}

fn attributeOracleFull3() !void {
    try attributeOracleFull(2);
}

test "attribute oracle, full set 3 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull3);
}

fn attributeOracleFull4() !void {
    try attributeOracleFull(3);
}

test "attribute oracle, full set 4 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull4);
}

fn attributeOracleFull5() !void {
    try attributeOracleFull(4);
}

test "attribute oracle, full set 5 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull5);
}

fn attributeOracleFull6() !void {
    try attributeOracleFull(5);
}

test "attribute oracle, full set 6 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull6);
}

fn attributeOracleFull7() !void {
    try attributeOracleFull(6);
}

test "attribute oracle, full set 7 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull7);
}

fn attributeOracleFull8() !void {
    try attributeOracleFull(7);
}

test "attribute oracle, full set 8 of 8 (CRANE_ORACLE_FULL=1): every pair of every attribute, both variants" {
    if (!oracleFull()) return error.SkipZigTest;
    try helpers.onFreshThread(attributeOracleFull8);
}

/// Batch 7 part 2 ([ruling stylerecalc1-23]): an element whose style
/// changes only in values its children do not read keeps its serial, so its
/// descendants keep their caches - Blink's ComputedStyle::
/// ComputeDifferenceIgnoringInheritedFirstLineStyle (kNonInherited) and
/// ApplyComputedStyleDiff (element.cc): children recalc on an inherited
/// change, not on a non-inherited one unless a child explicitly inherits it.
fn nonInheritedChangesStayOnTheirElement() !void {
    const page = try openHasCards(".bgc { background-color: rgb(1, 2, 3); }", "");
    defer page.close();
    _ = try resolutionsDuring(page, "document.body.classList.add('bgc'); $('card20').clientHeight;");
    try expectResolutions(page, "a background-only class toggle on the body", "document.body.classList.toggle('bgc'); $('card20').clientHeight;", 1, 3);
    try expectResolutions(page, "and back", "document.body.classList.toggle('bgc'); $('card20').clientHeight;", 1, 3);
}

test "a change of an element's non-inherited values alone leaves its descendants' styles cached" {
    try helpers.onFreshThread(nonInheritedChangesStayOnTheirElement);
}

/// Batch 7 part 2: the readers of a parent's non-inherited values the FULL
/// A/B at 91ffbe50f found sameForChildren missing, as WPT's
/// css/css-align/parsing/justify-items-computed.html ("justify-items legacy
/// depends on inherited value") and web-animations/responsive/*.html
/// exercise them: a parent's inline style changed between two reads of a
/// child whose lone `legacy` justify-items, or whose paused animation's
/// `inherit` keyframe, takes the parent's value.
fn parentReadsFollowTheParent() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.body.innerHTML = '<div id="container"><div id="target"></div><div id="child"></div></div>';
        \\const container = document.getElementById('container'), target = document.getElementById('target'), child = document.getElementById('child');
        \\target.style.justifyItems = 'legacy';
        \\container.style.justifyItems = 'legacy left';
        \\if (getComputedStyle(target).justifyItems !== 'legacy left') throw new Error('legacy left: ' + getComputedStyle(target).justifyItems);
        \\container.style.justifyItems = 'legacy right';
        \\if (getComputedStyle(target).justifyItems !== 'legacy right') throw new Error('legacy right: ' + getComputedStyle(target).justifyItems);
        \\container.style.opacity = '1';
        \\const player = child.animate([{ opacity: 'inherit' }, { opacity: '0.5' }], 10);
        \\player.pause();
        \\player.currentTime = 5;
        \\if (getComputedStyle(child).opacity !== '0.75') throw new Error('opacity at 1: ' + getComputedStyle(child).opacity);
        \\container.style.opacity = '0.25';
        \\if (getComputedStyle(child).opacity !== '0.375') throw new Error('opacity at 0.25: ' + getComputedStyle(child).opacity);
        \\container.style.columnRuleColor = 'rgb(170, 70, 70)';
        \\const rule = child.animate([{ columnRuleColor: 'inherit' }, { columnRuleColor: 'rgb(70, 70, 170)' }], 10);
        \\rule.pause();
        \\rule.currentTime = 5;
        \\if (getComputedStyle(child).columnRuleColor !== 'rgb(120, 70, 120)') throw new Error('rule 1: ' + getComputedStyle(child).columnRuleColor);
        \\container.style.columnRuleColor = 'rgb(70, 170, 70)';
        \\if (getComputedStyle(child).columnRuleColor !== 'rgb(70, 120, 120)') throw new Error('rule 2: ' + getComputedStyle(child).columnRuleColor);
    );
}

test "a child's lone legacy justify-items and an inherit keyframe follow the parent's non-inherited changes" {
    try helpers.onFreshThread(parentReadsFollowTheParent);
}

/// Batch 7 part 2's exactness oracle: the ways a child reads its parent's
/// non-inherited values - the parent's display blockifying it (a flex or
/// grid parent, Display 3 2.7; the cascade's blockifiesChildren), `inherit`
/// of a non-inherited longhand or of an `inherits: false` registered custom
/// property (Blink ChildHasExplicitInheritance; children that hit the
/// matched-properties cache among them: several siblings match alike), a
/// container's name and type and its custom properties (@container
/// queries), a lone `legacy` justify-items taking its parent's (Align 3
/// 7.1), and an animation's `inherit` keyframe (WPT's
/// web-animations/responsive/*); and every other case batch 7's design
/// lists from Blink's ComputeDifferenceIgnoringInheritedFirstLineStyle -
/// text decoration (propagated, Text Decoration 3 §2), the color scheme
/// (a system color child), inherited custom properties (a var() child),
/// display: list-item, zoom - beside inherited and purely non-inherited
/// changes. Seeded
/// class toggles on the parents; after each, every element's cached style
/// compared with a full recompute.
const chain_oracle_setup =
    \\document.head.innerHTML = `<style>
    \\@property --y { syntax: '<color>'; inherits: false; initial-value: rgb(0, 0, 0); }
    \\.p.flex { display: flex; } .p.grid { display: grid; } .p.none { display: none; } .p.contents { display: contents; }
    \\.p.bd { border-top-color: rgb(1, 1, 1); border-top-style: solid; } .p.bg { background-color: rgb(2, 2, 2); }
    \\.p.c { color: rgb(3, 3, 3); } .p.y { --y: rgb(4, 4, 4); } .p.k { --k: 1; } .p.ol { outline-color: rgb(5, 5, 5); }
    \\.p.cq { container-type: inline-size; container-name: c1; } .p.cn { container-name: c2; }
    \\.p.ji { justify-items: legacy center; } .p.op { opacity: 0.2; } .p.fo { flood-opacity: 0.3; }
    \\.p.td { text-decoration-line: underline; } .p.cs { color-scheme: dark; } .p.li { display: list-item; } .p.zm { zoom: 2; } .p.kk { --k: 2; }
    \\.kv { padding-left: calc(var(--k, 0) * 2px); } .sys { color: CanvasText; } .wz { width: 10px; }
    \\.inh { border-top-color: inherit; outline-color: inherit; } .yi { --y: inherit; color: var(--y); }
    \\@container c1 style(--k: 1) { .q { background-color: rgb(6, 6, 6); } }
    \\@container c2 { .q { border-bottom-color: rgb(7, 7, 7); } }
    \\</style>`;
    \\document.body.innerHTML = '';
    \\for (let i = 0; i < 6; i++) {
    \\  const p = document.createElement('div');
    \\  p.className = 'p';
    \\  // Half the parents have children that inherit non-inherited values explicitly (which keeps
    \\  // them from ever keeping their serial); the other half only the readers that need no flag,
    \\  // so a missing reader there shows.
    \\  p.innerHTML = i % 2
    \\    ? '<span>s</span><span class="inh">a</span><span class="inh">b</span><span class="inh">c</span><b class="yi">y</b><i class="yi">z</i><em class="q">q</em><div class="p"><span class="inh">d</span><em class="q">r</em></div>'
    \\    : '<span>s</span><em class="q">q</em><div class="wz kv">w</div><small class="sys">c</small><i>j</i><div class="p"><span>d</span><em class="q">r</em><b>k</b></div>';
    \\  document.body.append(p);
    \\}
    \\// A paused animation whose first keyframe inherits non-inherited values: its value follows the parent's.
    \\for (const p of document.querySelectorAll('.p')) { const a = p.querySelector('em').animate([{ opacity: 'inherit', floodOpacity: 'inherit' }, { opacity: '0.5', floodOpacity: '0.5' }], 1000000); a.pause(); a.currentTime = 500000; }
    \\globalThis.chainClasses = ['flex', 'grid', 'none', 'contents', 'bd', 'bg', 'c', 'y', 'k', 'ol', 'cq', 'cn', 'ji', 'op', 'fo', 'td', 'cs', 'li', 'zm', 'kk'];
    \\globalThis.chainParents = [...document.querySelectorAll('.p')];
    \\globalThis.chainApply = (r) => { const p = chainParents[r % chainParents.length]; p.classList.toggle(chainClasses[(r >>> 8) % chainClasses.length]); };
    \\const chainProps = ['display', 'color', 'backgroundColor', 'outlineColor', 'borderTopColor', 'borderBottomColor', 'borderTopStyle', 'justifyItems', 'opacity', 'floodOpacity', 'textDecorationLine', 'paddingLeft', 'width', 'zoom'];
    \\globalThis.chainSnapshot = () => [...document.querySelectorAll('*')].map((e, n) => n + ' ' + e.localName + ': ' + chainProps.map((p) => getComputedStyle(e)[p]).join('|') + '|' + getComputedStyle(e).getPropertyValue('--y')).join('\n');
;

fn chainOracle(seed: u64) !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(chain_oracle_setup);
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    const warm = try page.evaluate("String(chainSnapshot().length)");
    std.testing.allocator.free(warm);
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var stale: usize = 0;
    var step: usize = 0;
    while (step < 120) : (step += 1) {
        var source: [96]u8 = undefined;
        const r = random.int(u32);
        try page.run(try std.fmt.bufPrint(&source, "chainApply({d}); document.body.clientHeight;", .{r}));
        const cached = try page.evaluate("chainSnapshot()");
        defer std.testing.allocator.free(cached);
        engine.environmentChanged();
        const scratch = try page.evaluate("chainSnapshot()");
        defer std.testing.allocator.free(scratch);
        if (!std.mem.eql(u8, cached, scratch)) {
            const what = try page.evaluate(try std.fmt.bufPrint(&source, "'step {d}: ' + chainParents[{d} % chainParents.length].className", .{ step, r }));
            defer std.testing.allocator.free(what);
            var cached_lines = std.mem.splitScalar(u8, cached, '\n');
            var scratch_lines = std.mem.splitScalar(u8, scratch, '\n');
            while (cached_lines.next()) |a| {
                const b = scratch_lines.next() orelse "";
                if (std.mem.eql(u8, a, b)) continue;
                std.debug.print("chain oracle (seed {d}) {s}: a cached style differs from a full recompute\n  cached:  {s}\n  scratch: {s}\n", .{ seed, what, a, b });
                break;
            }
            stale += 1;
        }
    }
    if (stale != 0) return error.StaleStyle;
}

fn chainOracle1() !void {
    try chainOracle(std.testing.random_seed);
}

fn chainOracle2() !void {
    try chainOracle(std.testing.random_seed +% 0x9e3779b9);
}

test "chain oracle 1 of 2: parents' class toggles leave every child's cached style equal to a full recompute" {
    try helpers.onFreshThread(chainOracle1);
}

test "chain oracle 2 of 2: the same, from another seed" {
    try helpers.onFreshThread(chainOracle2);
}

/// Batch 7 part 1 ([ruling stylerecalc1-23]): a dynamic state change -
/// a form control's value, checkedness, validity or picker, a custom
/// element's definition or custom states, a media element's muted state -
/// reaches the elements whose styles read it, not the document.
fn stateChangesStayLocal() !void {
    const page = try openHasCards(
        \\:checked + span { color: rgb(1, 2, 3); } :invalid { outline-color: rgb(4, 5, 6); } :defined { border-top-color: rgb(7, 8, 9); }
        \\:state(on) { background-color: rgb(1, 1, 1); } x-el:not(:defined) { color: rgb(2, 2, 2); }
    , "<input id=\"box\" type=\"checkbox\"><span>s</span><input id=\"num\" type=\"number\" min=\"1\" max=\"9\"><x-el id=\"xel\">x</x-el><x-st id=\"xst\">y</x-st>");
    defer page.close();
    try page.run(
        \\customElements.define('x-st', class extends HTMLElement { constructor() { super(); this.internals = this.attachInternals(); } });
        \\$('card20').clientHeight;
    );
    try expectResolutions(page, "a checkbox checked", "$('box').checked = true; $('card20').clientHeight;", 1, 4);
    try expectResolutions(page, "a number input's value set", "$('num').value = '12'; $('card20').clientHeight;", 1, 4);
    try expectResolutions(page, "a custom element defined", "customElements.define('x-el', class extends HTMLElement {}); $('card20').clientHeight;", 1, 4);
    try expectResolutions(page, "a custom state added", "$('xst').internals.states.add('on'); $('card20').clientHeight;", 1, 4);
}

test "a dynamic state change reaches the elements reading it, not the document" {
    try helpers.onFreshThread(stateChangesStayLocal);
}

/// Batch 7 part 1's exactness oracle: seeded dynamic state changes - a
/// checkbox's and a radio group's checkedness, a text and a number input's
/// value, indeterminate, setCustomValidity, a select's option, a custom
/// element's definition (one per step, fresh names) and custom states, a
/// video's muted - under rules reading each state as a subject, from a
/// sibling, from an ancestor, in typed :has() anchors, and through a form's
/// and a fieldset's validity; after each, every element's cached style
/// compared with a full recompute.
const state_oracle_setup =
    \\document.head.innerHTML = `<style>
    \\:checked + span { color: rgb(1, 0, 0); } :checked { outline-color: rgb(1, 1, 0); } :indeterminate ~ i { color: rgb(2, 0, 0); }
    \\:valid + b { color: rgb(3, 0, 0); } :invalid { outline-color: rgb(3, 1, 0); } form:invalid span { background-color: rgb(3, 2, 0); }
    \\fieldset:valid > i { border-top-color: rgb(3, 3, 0); } :user-invalid { border-bottom-color: rgb(3, 4, 0); }
    \\:in-range ~ b { border-top-color: rgb(4, 0, 0); } :out-of-range { color: rgb(4, 1, 0); } :placeholder-shown + span { color: rgb(5, 0, 0); }
    \\option:checked { color: rgb(6, 0, 0); } select:valid + span { color: rgb(6, 1, 0); }
    \\:defined > span { color: rgb(7, 0, 0); } :not(:defined) { outline-color: rgb(7, 1, 0); } :state(on) + i { color: rgb(8, 0, 0); } :state(on) span { background-color: rgb(8, 1, 0); }
    \\:muted + span { color: rgb(9, 0, 0); } div:has(> :checked) + p { color: rgb(10, 0, 0); } div:has(> :state(on)) + p { background-color: rgb(10, 1, 0); }
    \\div:has(> :invalid) + p { outline-color: rgb(10, 2, 0); } div:has(> :defined) + p { border-top-color: rgb(10, 3, 0); }
    \\</style>`;
    \\document.body.innerHTML = `
    \\<form id="f"><fieldset id="fs"><input id="cb" type="checkbox"><span>s</span><i>i</i>
    \\<input type="radio" name="g" id="r1" required><span>s</span><input type="radio" name="g" id="r2"><span>s</span><b>b</b>
    \\<input id="tx" required placeholder="p"><span>s</span><b>b</b><input id="nm" type="number" min="1" max="9" value="5"><span>s</span><b>b</b>
    \\<select id="sl" required><option value="">-</option><option>a</option><option>b</option></select><span>s</span><i>i</i></fieldset><span>s</span></form>
    \\<div id="d1"><input id="cb2" type="checkbox"><x-a id="xa"><span>a</span></x-a><span>s</span></div><p>p</p>
    \\<div id="d2"><x-s id="xs"><span>s</span></x-s><i>i</i><input id="tx2" required></div><p>p</p>
    \\<div id="d3"><video id="vd"></video><span>s</span><x-b id="xb"><span>b</span></x-b></div><p>p</p>`;
    \\customElements.define('x-s', class extends HTMLElement { constructor() { super(); this.internals = this.attachInternals(); } });
    \\globalThis.stateDefined = 0;
    \\globalThis.stateApply = (r) => {
    \\  const k = r % 14, v = (r >>> 4) & 1;
    \\  const $ = (id) => document.getElementById(id);
    \\  switch (k) {
    \\    case 0: $('cb').checked = !$('cb').checked; break;
    \\    case 1: $('cb').indeterminate = !$('cb').indeterminate; break;
    \\    case 2: (v ? $('r1') : $('r2')).checked = true; break;
    \\    case 3: $('tx').value = v ? '' : 'x'; break;
    \\    case 4: $('nm').value = v ? '12' : '5'; break;
    \\    case 5: $('tx').setCustomValidity(v ? 'bad' : ''); break;
    \\    case 6: $('sl').selectedIndex = (r >>> 5) % 3; break;
    \\    case 7: if (globalThis.stateDefined < 2) { customElements.define(globalThis.stateDefined ? 'x-b' : 'x-a', class extends HTMLElement {}); globalThis.stateDefined++; } break;
    \\    case 8: v ? $('xs').internals.states.add('on') : $('xs').internals.states.delete('on'); break;
    \\    case 9: $('vd').muted = !$('vd').muted; break;
    \\    case 10: $('cb2').checked = !$('cb2').checked; break;
    \\    case 11: $('tx2').value = v ? '' : 'y'; break;
    \\    case 12: $('nm').value = v ? '0' : '7'; break;
    \\    case 13: $('tx').reportValidity(); break;
    \\  }
    \\};
    \\const stateProps = ['color', 'backgroundColor', 'outlineColor', 'borderTopColor', 'borderBottomColor'];
    \\globalThis.stateSnapshot = () => [...document.querySelectorAll('*')].map((e, n) => n + ' ' + e.localName + ': ' + stateProps.map((p) => getComputedStyle(e)[p]).join('|')).join('\n');
;

fn stateOracle(seed: u64) !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(state_oracle_setup);
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    const warm = try page.evaluate("String(stateSnapshot().length)");
    std.testing.allocator.free(warm);
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var stale: usize = 0;
    var step: usize = 0;
    while (step < 150) : (step += 1) {
        var source: [96]u8 = undefined;
        const r = random.int(u32);
        try page.run(try std.fmt.bufPrint(&source, "stateApply({d}); document.body.clientHeight;", .{r}));
        const cached = try page.evaluate("stateSnapshot()");
        defer std.testing.allocator.free(cached);
        engine.environmentChanged();
        const scratch = try page.evaluate("stateSnapshot()");
        defer std.testing.allocator.free(scratch);
        if (!std.mem.eql(u8, cached, scratch)) {
            var cached_lines = std.mem.splitScalar(u8, cached, '\n');
            var scratch_lines = std.mem.splitScalar(u8, scratch, '\n');
            while (cached_lines.next()) |a| {
                const b = scratch_lines.next() orelse "";
                if (std.mem.eql(u8, a, b)) continue;
                std.debug.print("state oracle (seed {d}) step {d}, change {d}: a cached style differs from a full recompute\n  cached:  {s}\n  scratch: {s}\n", .{ seed, step, r % 14, a, b });
                break;
            }
            stale += 1;
        }
    }
    if (stale != 0) return error.StaleStyle;
}

fn stateOracle1() !void {
    try stateOracle(std.testing.random_seed);
}

fn stateOracle2() !void {
    try stateOracle(std.testing.random_seed +% 0x9e3779b9);
}

test "state oracle 1 of 2: dynamic state changes leave every cached style equal to a full recompute" {
    try helpers.onFreshThread(stateOracle1);
}

test "state oracle 2 of 2: the same, from another seed" {
    try helpers.onFreshThread(stateOracle2);
}

fn unchangedValuesReachNoStyle() !void {
    const page = try openHasCards("[data-flag] .title { color: rgb(33, 34, 35); }", "");
    defer page.close();
    try page.run(
        \\$('card5').setAttribute('style', 'outline-color: red');
        \\$('card6').setAttribute('data-flag', '1');
        \\globalThis.records = [];
        \\globalThis.observer = new MutationObserver((list) => records.push(...list));
        \\observer.observe($('card5'), { attributes: true, attributeOldValue: true });
        \\globalThis.callbacks = 0;
        \\customElements.define('sr-same', class extends HTMLElement { static get observedAttributes() { return ['class']; } attributeChangedCallback() { callbacks++; } });
        \\$('card7').append(document.createElement('sr-same'));
        \\globalThis.same = $('card7').querySelector('sr-same');
        \\same.className = 'a';
        \\callbacks = 0;
    );
    _ = try resolutionsDuring(page, "$('card3').clientHeight;");
    // The class, id and a data-* attribute set to the values they have: no
    // style, but the mutation record and the custom element's callback all
    // the same (DOM "change an attribute").
    try expectResolutions(page, "unchanged values",
        \\$('card5').className = $('card5').className;
        \\$('card5').id = 'card5';
        \\$('card5').setAttribute('data-kind', $('card5').getAttribute('data-kind'));
        \\same.className = 'a';
        \\$('card20').clientHeight;
    , 0, 0);
    // The style attribute set to the value it has is parsed again (CSSOM's
    // attribute change steps; Blink's Element::StyleAttributeChanged and
    // WebKit's StyledElement::styleAttributeChanged reparse it and
    // invalidate the element): its relative URLs may resolve against
    // another base. Its element alone, keeping its subtree.
    try expectResolutions(page, "an unchanged style attribute", "$('card5').setAttribute('style', 'outline-color: red'); $('card20').clientHeight;", 1, 3);
    try page.run(
        \\if (records.length + observer.takeRecords().length !== 4) throw new Error('records: ' + records.length);
        \\if (callbacks !== 1) throw new Error('callbacks: ' + callbacks);
    );
    // An attribute a selector reads by its presence, removed and added back
    // with the same value in one task: a removal and an addition, each a
    // change.
    try expectResolutions(page, "data-flag removed and added back", "$('card6').removeAttribute('data-flag'); $('card6').setAttribute('data-flag', '1'); $('card20').clientHeight;", 1, 100000);
    try page.run(
        \\if (getComputedStyle($('title6')).color !== 'rgb(33, 34, 35)') throw new Error('title6: ' + getComputedStyle($('title6')).color);
        \\$('card6').removeAttribute('data-flag');
        \\if (getComputedStyle($('title6')).color === 'rgb(33, 34, 35)') throw new Error('title6 still matches');
        \\$('card6').setAttribute('data-flag', '1');
        \\if (getComputedStyle($('title6')).color !== 'rgb(33, 34, 35)') throw new Error('title6 lost its match');
    );
}

test "an attribute set to the value it has reaches no style but still queues its mutation record and custom element callback, and a removal and addition back are each a change" {
    try helpers.onFreshThread(unchangedValuesReachNoStyle);
}

/// The descendant walks (invalidation.Features.descendant_walks) the
/// document's changes made so far.
fn descendantWalks(page: helpers.Page) !u64 {
    const engine = dom.style.hooks.engineOf(documentOf(page)) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return 0;
    const features = rare.invalidation.features orelse return 0;
    return features.descendant_walks;
}

fn expectWalks(page: helpers.Page, what: []const u8, source: []const u8, expected: u64) !void {
    const before = try descendantWalks(page);
    try page.run(source);
    const walks = try descendantWalks(page) - before;
    if (walks != expected) std.debug.print("{s}: {d} descendant walks (expected {d})\n", .{ what, walks, expected });
    try std.testing.expectEqual(expected, walks);
}

fn repeatedChangesWalkOncePerUpdate() !void {
    const page = try openHasCards(".card.hot .title { color: rgb(70, 71, 72); }", "");
    defer page.close();
    // A class toggled 20 times on one card between reads of other cards,
    // which never resolve that card's subtree: one walk (Blink schedules the
    // sets and walks once at the next update - PendingInvalidations).
    try expectWalks(page, "20 toggles on one root", "for (let i = 0; i < 20; i++) { $('card0').classList.toggle('hot'); getComputedStyle($('card' + (5 + i))).display; }", 1);
    try page.run(
        \\$('card20').clientHeight;
        \\if (getComputedStyle($('title0')).color === 'rgb(70, 71, 72)') throw new Error('title0 still hot');
    );
    // After a style update the memo is gone: the next change walks.
    try expectWalks(page, "a toggle after an update", "$('card0').classList.add('hot'); getComputedStyle($('card9')).display;", 1);
    try page.run(
        \\$('card20').clientHeight;
        \\if (getComputedStyle($('title0')).color !== 'rgb(70, 71, 72)') throw new Error('title0: ' + getComputedStyle($('title0')).color);
    );
    // Two roots alternating: one walk each.
    try expectWalks(page, "20 toggles alternating two roots", "for (let i = 0; i < 20; i++) { $(i % 2 ? 'card1' : 'card2').classList.toggle('hot'); getComputedStyle($('card' + (5 + i))).display; }", 2);
    // A read of a descendant resolves the root first: the next change walks
    // again, and the values are exact.
    try expectWalks(page, "a toggle, a read of a descendant, a toggle", "$('card3').classList.add('hot'); getComputedStyle($('title3')).color; $('card3').classList.remove('hot'); getComputedStyle($('card9')).display;", 2);
    try page.run(
        \\if (getComputedStyle($('title3')).color === 'rgb(70, 71, 72)') throw new Error('title3 still hot');
    );
    // A removal of an element no memo names, or of none of their ancestors,
    // keeps the memos: no walked root left the tree.
    try expectWalks(page, "a toggle, another card removed, a toggle", "$('card4').classList.add('hot'); $('card30').remove(); $('card4').classList.remove('hot'); getComputedStyle($('card9')).display;", 1);
    // A removal of a walked root, or of an ancestor of one, forgets every
    // memo before that root can be freed and its address reused: the next
    // change walks.
    try expectWalks(page, "a toggle, the root removed and put back, a toggle", "$('card6').classList.add('hot'); { const c = $('card6'), n = c.nextSibling, p = c.parentNode; c.remove(); p.insertBefore(c, n); } $('card6').classList.remove('hot'); getComputedStyle($('card9')).display;", 2);
    try expectWalks(page, "a toggle, the root's parent removed and put back, a toggle", "$('card7').classList.add('hot'); { const s = $('section'), p = s.parentNode, n = s.nextSibling; s.remove(); p.insertBefore(s, n); } $('card7').classList.remove('hot'); getComputedStyle($('card9')).display;", 2);
    try page.run(
        \\$('card20').clientHeight;
        \\if (getComputedStyle($('title4')).color === 'rgb(70, 71, 72)') throw new Error('title4 still hot');
        \\if (getComputedStyle($('title6')).color === 'rgb(70, 71, 72)') throw new Error('title6 still hot');
        \\if (getComputedStyle($('title7')).color === 'rgb(70, 71, 72)') throw new Error('title7 still hot');
        \\if (getComputedStyle($('title1')).color === 'rgb(70, 71, 72)') throw new Error('title1 hot');
        \\if (getComputedStyle($('title2')).color === 'rgb(70, 71, 72)') throw new Error('title2 hot');
    );
}

test "changes of an ancestor-position class walk each root's descendants once while no style is resolved, and a descendant read, a style update or the removal of a walked root makes the next change walk again" {
    try helpers.onFreshThread(repeatedChangesWalkOncePerUpdate);
}

/// A non-subject :has() anchor's descendants, walked for its subjects, are
/// walked once while no style is resolved, however many insertions and
/// removals under it reach the anchor (Blink schedules the anchor's :has()
/// invalidation sets and walks them at the next update). As
/// css/selectors/invalidation/has-complexity.html: a document declaring no
/// transition, so no read runs a step-16 update: every element read once
/// (as the page's first rendering would resolve them), then a read of the
/// subject between the loops, which resolves the anchor through the
/// lineage.
fn hasAnchorWalksOncePerUpdate() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>main:has(span) .subject { color: rgb(90, 91, 92); } main:has(span) span { color: rgb(93, 94, 95); }</style>';
        \\document.body.innerHTML = '<main id="m"><div id="box"><span></span></div><div id="subj" class="subject"></div></main>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\for (const e of document.querySelectorAll('*')) getComputedStyle(e).color;
        \\if (getComputedStyle($('subj')).color !== 'rgb(90, 91, 92)') throw new Error('before: ' + getComputedStyle($('subj')).color);
    );
    try expectWalks(page, "200 spans appended under the anchor", "for (let i = 0; i < 200; i++) $('box').append(document.createElement('span'));", 1);
    try page.run(
        \\if (getComputedStyle($('subj')).color !== 'rgb(90, 91, 92)') throw new Error('subject: ' + getComputedStyle($('subj')).color);
    );
    try expectWalks(page, "200 more after a read of the subject", "for (let i = 0; i < 200; i++) $('box').append(document.createElement('span'));", 1);
    try page.run(
        \\if (getComputedStyle($('box').lastChild).color !== 'rgb(93, 94, 95)') throw new Error('last span: ' + getComputedStyle($('box').lastChild).color);
        \\if (getComputedStyle($('box').firstChild).color !== 'rgb(93, 94, 95)') throw new Error('first span: ' + getComputedStyle($('box').firstChild).color);
    );
    try expectWalks(page, "100 spans removed one by one under the anchor", "for (let i = 0; i < 100; i++) $('box').lastChild.remove();", 1);
    try page.run(
        \\$('box').replaceChildren();
        \\if (getComputedStyle($('subj')).color === 'rgb(90, 91, 92)') throw new Error('subject still matches');
    );
}

test "a non-subject :has() anchor's descendants are walked once while no style is resolved, however many insertions and removals under it reach it, to exact values" {
    try helpers.onFreshThread(hasAnchorWalksOncePerUpdate);
}

/// The style attribute set to its own text is parsed again, and so is a
/// CSSOM change that serializes to the text it had: a relative URL resolves
/// against the base URL in force (css/cssom/css-style-attr-decl-block.html,
/// "Changes to CSS declaration block after a base URL change").
fn styleAttributeReparsesItsText() !void {
    const page = try openHasCards("", "");
    defer page.close();
    // As the WPT file: an unrelated CSSOM change first, so the attribute
    // holds the block's serialization; then, after each base URL change,
    // a change that leaves that text as it was.
    const got = try page.evaluate(
        \\(() => {
        \\  const base = document.createElement('base');
        \\  base.href = 'https://example.com/one/';
        \\  document.head.append(base);
        \\  const el = document.createElement('div');
        \\  el.setAttribute('style', 'background-image: url(./a.png);');
        \\  $('card4').append(el);
        \\  const image = () => getComputedStyle(el).backgroundImage;
        \\  const out = [image()];
        \\  el.style.setProperty('background-color', 'green');
        \\  const text = el.getAttribute('style');
        \\  base.href = 'https://example.com/two/';
        \\  out.push(image());
        \\  el.style.setProperty('background-image', 'url(./a.png)');
        \\  out.push(el.getAttribute('style') === text ? 'same text' : 'text ' + el.getAttribute('style'));
        \\  out.push(image());
        \\  base.href = 'https://example.com/three/';
        \\  el.setAttribute('style', el.getAttribute('style'));
        \\  out.push(image());
        \\  return out.join(' | ');
        \\})()
    );
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings(
        \\url("https://example.com/one/a.png") | url("https://example.com/one/a.png") | same text | url("https://example.com/two/a.png") | url("https://example.com/three/a.png")
    , got);
}

test "the style attribute set to its own text, or a CSSOM change that serializes to it, is parsed again against the base URL in force" {
    try helpers.onFreshThread(styleAttributeReparsesItsText);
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
/// :nth-last-child(of S)), :has() (its anchors: `has_rules_a` and
/// `has_rules_b`), @scope (the whole document), :not()
/// and :where() arguments, attribute selectors on data-*, aria-*, class,
/// id and style, attr() - and two shadow roots, one inside the other, whose
/// :host(), ::slotted() and sibling rules see a slot assigned to a slot, and
/// whose class rules on the wrappers above the slots change what the light
/// children assigned to them inherit (the gap b9bcabd0b had: they are no
/// descendants of the element that changed). Two rules for queue 233's
/// descendant sets: `[aria-label] > *`, whose subject names nothing (the
/// whole subtree), and `div:nth-child(odd of .c) i`, whose sibling compound
/// has descendants matching on it (the siblings' subtrees); and `anc`, a
/// class only ancestor-position rules name, whose subjects are local names
/// (its descendant set alone decides what its change reaches).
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
    \\  ${globalThis.hasRules || ''}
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
    \\  li:first-child { color: rgb(60, 0, 0); }
    \\  li:last-child { background-color: rgb(61, 0, 0); }
    \\  em:only-child { color: rgb(62, 0, 0); }
    \\  li:nth-child(3n+1) { border-top-color: rgb(63, 0, 0); }
    \\  li:nth-last-child(2) { opacity: 0.65; }
    \\  span:first-of-type { background-color: rgb(64, 0, 0); }
    \\  span:last-of-type { border-top-color: rgb(65, 0, 0); }
    \\  div:empty { opacity: 0.55; }
    \\  span + span { color: rgb(66, 0, 0); }
    \\  .x ~ span { background-color: rgb(67, 0, 0); }
    \\  div:nth-child(2) i { color: rgb(68, 0, 0); }
    \\  li { width: calc(sibling-index() * 1px); }
    \\  :dir(rtl) { border-top-color: rgb(69, 0, 0); }
    \\  textarea:placeholder-shown { color: rgb(70, 0, 0); }
    \\  form:invalid { background-color: rgb(71, 0, 0); }
    \\  :default { opacity: 0.45; }
    \\  b + u { color: rgb(80, 0, 0); }
    \\  u ~ b { background-color: rgb(81, 0, 0); }
    \\  u + u i { color: rgb(82, 0, 0); }
    \\  .x + b { border-top-color: rgb(83, 0, 0); }
    \\  b + u + b i { color: rgb(84, 0, 0); }
    \\  s + q + s i { color: rgb(85, 0, 0); }
    \\  s + q { background-color: rgb(86, 0, 0); }
    \\  [aria-label] > * { opacity: 0.95; }
    \\  div:nth-child(odd of .c) i { color: rgb(97, 0, 0); }
    \\  .anc span { border-top-color: rgb(98, 0, 0); }
    \\  .anc em { color: rgb(99, 0, 0); }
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
    \\// Text the styles read: a dir=auto element's direction (its :dir() and
    \\// its descendants'), a textarea's value (:placeholder-shown), a form's
    \\// validity and default button, and an element :empty reads.
    \\html += tag('div', ' dir="auto"') + 'abc' + tag('span') + 'def</span></div>';
    \\html += tag('textarea', ' placeholder="p"') + '</textarea>';
    \\html += tag('form') + tag('input', ' required') + tag('button') + 'go</button></form>';
    \\html += tag('div', ' class="e"') + '</div>';
    \\// Siblings only `+` and `~` relate (no positional rule reads a b or a u,
    \\// and nothing else is put in it): the adjacency invalidation alone.
    \\// Siblings only `+` rules relate, one a run of two: no `~` reads them,
    \\// so the next element and the one its run reaches are all the
    \\// invalidation has.
    \\html += tag('p', ' id="chain"') + tag('s') + '</s>' + tag('q') + '</q>' + tag('s') + tag('i') + 'i</i></s>' + tag('q') + '</q>' + tag('s') + tag('i') + 'i</i></s></p>';
    \\html += tag('p', ' id="adjacent"') + tag('b') + '</b>' + tag('u') + tag('i') + 'i</i></u>' + tag('b') + tag('i') + 'i</i></b>' + tag('u') + '</u>' + tag('b') + tag('i') + 'i</i></b></p>';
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
    \\  ${globalThis.hostHasRules || ''}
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
    \\globalThis.lightTargets = Array.from(document.querySelectorAll('body *:not(#adjacent, #adjacent *, #chain, #chain *)'));
    \\globalThis.shadowTargets = Array.from(root1.querySelectorAll('*:not(style)')).concat(Array.from(root2.querySelectorAll('*:not(style)')));
    \\globalThis.targets = lightTargets.concat(shadowTargets);
    \\globalThis.other = document.implementation.createHTMLDocument('');
    \\globalThis.seed = 1;
    \\globalThis.rand = (k) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 65536) % k; };
    \\globalThis.pick = (list) => list[rand(list.length)];
    \\// 'inh' changes an inherited property of its element alone, 'z2' is an
    \\// ancestor-position class, 'zz' changes nothing (its element keeps its
    \\// serial and its subtree stays cached).
    \\const names = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 's', 't', 'in', 'deep', 'inh', 'z2', 'zz', 'x', 'anc', 'anc'];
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
    \\  const k = rand(32);
    \\  // 'anc' on an element with spans under it: a class only ancestor-position
    \\  // rules name, whose change reaches its descendant set alone.
    \\  if (k === 31) {
    \\    const holders = lightTargets.filter((h) => h.isConnected && h.querySelector('span, em'));
    \\    if (holders.length) pick(holders).classList.toggle('anc');
    \\    return;
    \\  }
    \\  if (k <= 8) { change(e, shadow ? ['a', 'b', 'c', 'd', 'inh', 'zz'] : names); return; }
    \\  if (k >= 15) { structural(k); return; }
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
    \\    // Styled, removed, changed while out of the document (its class,
    \\    // id, attributes - read or not in between), then put back, where it
    \\    // was or elsewhere: its old style must not survive, and the
    \\    // siblings a `+` or `~` rule relates to it follow it.
    \\    getComputedStyle(m).color;
    \\    m.remove();
    \\    change(m);
    \\    if (rand(2)) document.body.clientHeight;
    \\    change(m);
    \\    const into = rand(2) ? null : pick(lightTargets);
    \\    if (into && into.isConnected && into !== m && !m.contains(into)) into.before(m);
    \\    else parent.insertBefore(m, next && next.parentNode === parent ? next : null);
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
    \\// The document's text nodes (the shadow trees' left out: their styles
    \\// read no text), in tree order.
    \\const texts = () => {
    \\  const out = [];
    \\  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    \\  while (walker.nextNode()) out.push(walker.currentNode);
    \\  return out;
    \\};
    \\const data = ['', 'x', 'ab', '\u05d0', ' '];
    \\// Child-list and text changes at every position: removals, insertions
    \\// first, last and between, text edits (data, splitText, normalize) - in
    \\// a dir=auto element, a textarea, a form - and a new element or text.
    \\globalThis.structural = (k) => {
    \\  const m = pick(lightTargets);
    \\  if (!m.isConnected || m === document.body) return;
    \\  if (k === 15) { m.remove(); return; }
    \\  if (k === 16 || k === 17) {
    \\    const list = texts();
    \\    if (list.length === 0) return;
    \\    const t = pick(list);
    \\    if (k === 16) t.data = pick(data);
    \\    else if (t.length > 0) t.splitText(rand(t.length + 1));
    \\    return;
    \\  }
    \\  if (k === 18) { m.normalize(); return; }
    \\  if (k === 19 || k === 20) {
    \\    // A new element, made where its position decides its style.
    \\    const fresh = document.createElement(pick(['div', 'span', 'li', 'em', 'i']));
    \\    fresh.dataset.n = String(n++);
    \\    if (rand(3) === 0) fresh.className = pick(names);
    \\    if (rand(2)) fresh.append(pick(data));
    \\    const at = rand(4);
    \\    if (at === 0) m.prepend(fresh); else if (at === 1) m.append(fresh); else if (at === 2) m.before(fresh); else m.after(fresh);
    \\    lightTargets.push(fresh);
    \\    targets.push(fresh);
    \\    return;
    \\  }
    \\  if (k === 21) {
    \\    // A text node or a comment, where :empty and a textarea's value read it.
    \\    const node = rand(4) === 0 ? document.createComment('c') : document.createTextNode(pick(data));
    \\    const at = rand(3);
    \\    if (at === 0) m.prepend(node); else if (at === 1) m.append(node); else m.after(node);
    \\    return;
    \\  }
    \\  if (k === 22) {
    \\    // The form: a control added or removed (its validity, its default button).
    \\    const form = document.querySelector('form');
    \\    if (!form) return;
    \\    if (rand(2) && form.lastElementChild) { form.lastElementChild.remove(); return; }
    \\    const control = document.createElement(rand(2) ? 'input' : 'button');
    \\    control.dataset.n = String(n++);
    \\    if (control.localName === 'input' && rand(2)) control.required = true;
    \\    if (rand(2)) form.prepend(control); else form.append(control);
    \\    lightTargets.push(control);
    \\    targets.push(control);
    \\    return;
    \\  }
    \\  if (k === 29 || k === 30) {
    \\    // The dir=auto element's first text: its first strong character
    \\    // decides its direction, and its descendants' :dir().
    \\    const auto = document.querySelector('[dir="auto"]');
    \\    if (!auto) return;
    \\    const first = auto.firstChild;
    \\    if (first && first.nodeType === 3 && rand(3)) first.data = pick(['abc', '\u05d0', '', '1']);
    \\    else if (rand(2)) auto.prepend(pick(['abc', '\u05d0'])); else if (first) first.remove();
    \\    return;
    \\  }
    \\  if (k >= 25 && k <= 28) {
    \\    // The b and u siblings (`+` and `~`), or the s and q siblings (`+`
    \\    // alone): one inserted at any position (with an i in it, or
    \\    // classed), removed, or its class toggled.
    \\    const chain = k >= 27;
    \\    const holder = document.getElementById(chain ? 'chain' : 'adjacent');
    \\    const kids = Array.from(holder.children);
    \\    const op = rand(4);
    \\    if (op === 0 && kids.length) { pick(kids).remove(); return; }
    \\    if (op === 1 && kids.length) { pick(kids).classList.toggle('x'); return; }
    \\    const fresh = document.createElement(chain ? (rand(2) ? 's' : 'q') : (rand(2) ? 'b' : 'u'));
    \\    fresh.dataset.n = String(n++);
    \\    if (rand(2)) { const i = document.createElement('i'); i.dataset.n = String(n++); fresh.append(i); }
    \\    if (rand(3) === 0) fresh.className = 'x';
    \\    const ref = kids.length ? pick(kids.concat([null])) : null;
    \\    holder.insertBefore(fresh, ref);
    \\    return;
    \\  }
    \\  if (k === 24) {
    \\    // A fragment of a few elements, their classes, ids and attributes
    \\    // changed while detached - siblings to each other, under `+`, `~`
    \\    // and :nth-child rules - then inserted at once.
    \\    const fragment = document.createDocumentFragment();
    \\    for (let c = 1 + rand(4); c > 0; c--) {
    \\      const fresh = document.createElement(pick(['div', 'span', 'li', 'em']));
    \\      fresh.dataset.n = String(n++);
    \\      fragment.append(fresh);
    \\      if (rand(2)) fragment.append(pick(data));
    \\      lightTargets.push(fresh);
    \\      targets.push(fresh);
    \\    }
    \\    for (const child of fragment.children) { change(child); if (rand(2)) change(child); }
    \\    const at = rand(3);
    \\    if (at === 0) m.prepend(fragment); else if (at === 1) m.after(fragment); else m.before(fragment);
    \\    return;
    \\  }
    \\  // The textarea's text, or the dir=auto element's.
    \\  const holder = document.querySelector(rand(2) ? 'textarea' : '[dir="auto"]');
    \\  if (!holder) return;
    \\  if (rand(2)) holder.append(pick(data)); else if (holder.firstChild) holder.firstChild.remove();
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

/// What tells one resolution of a cached style from the next: its serial
/// (every resolution but one that keeps it for its children - batch 7, the
/// serial chain: a style whose new values no child reads) and its base
/// serial (every style change event, those included).
fn resolution(c: dom.style.element_style.Cached) u32 {
    return c.serial +% c.base_serial *% 0x9e3779b1;
}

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
            .element = if (st.cached) |c| resolution(c) else 0,
            .before = if (st.pseudoCached("before")) |p| resolution(p.cached) else 0,
            .after = if (st.pseudoCached("after")) |p| resolution(p.cached) else 0,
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

/// The :has() shapes whose changes walk up for anchors only when a :has()
/// argument names what changed (a class, an id, an attribute, a tag): a
/// child and a descendant argument, `~` and `~` before a descendant, :has()
/// left of a descendant combinator alone (the anchor's subjects through its
/// descendant set, queue 233), and a :host() whose argument's :has() reads
/// the host's light children, left of a descendant combinator in the shadow
/// tree. The
/// `~` shapes are also on #adjacent's children, which the seeds insert,
/// remove and class there often (the general targets meet them by chance).
const has_rules_a =
    \\globalThis.hasRules = `
    \\  div:has(> .e) { background-color: rgb(8, 0, 0); }
    \\  li:has(~ .h) { border-top-color: rgb(26, 0, 0); }
    \\  .d:has(~ .a .b) { opacity: 0.35; }
    \\  div:has(.g) span { color: rgb(90, 0, 0); }
    \\  div:has(> span[data-x="2"]) { color: rgb(91, 0, 0); }
    \\  div:has(> em) { opacity: 0.85; }
    \\  div:has(#i2) { border-top-color: rgb(92, 0, 0); }
    \\  u:has(~ .x) { opacity: 0.7; }
    \\  b:has(~ u > i) { opacity: 0.6; }`;
    \\globalThis.hostHasRules = ':host(:has(> .b)) .in2 { color: rgb(47, 0, 0); }';
;

/// The :has() shapes that read positions and so walk up on every
/// child-list change - a `+` argument (also on #chain's children, where the
/// seeds insert plain elements between an s and its .x), a position
/// (:first-child; :nth-child(2) on #chain's and #adjacent's children, whose
/// every insertion or removal at the front moves it, the element moved
/// carrying no name an argument reads) and a sibling combinator inside an
/// argument - all in subject position, so an anchor whose style the change
/// leaves equal keeps its subtree cached; and a featureless shadow host's
/// :host:has(), which reads the host's shadow tree.
const has_rules_b =
    \\globalThis.hasRules = `
    \\  div:has(> .e) { background-color: rgb(8, 0, 0); }
    \\  .c:has(+ .h) { border-top-color: rgb(26, 0, 0); }
    \\  ul:has(> li:first-child.c) { background-color: rgb(93, 0, 0); }
    \\  div:has(.b + .c) { opacity: 0.9; }
    \\  s:has(+ .x) { opacity: 0.6; }
    \\  p:has(> .x:nth-child(2)) { border-top-color: rgb(95, 0, 0); }`;
    \\globalThis.hostHasRules = ':host:has(.in.c) { background-color: rgb(46, 0, 0); }';
;

/// An argument matching any element (:not()), which walks up on every
/// insertion and removal whatever it carries, beside a child argument, in
/// subject position; a :has() left of a `+` combinator (the anchor's next
/// sibling); and the featureless host's :host:has().
const has_rules_c =
    \\globalThis.hasRules = `
    \\  div:has(> .e) { background-color: rgb(8, 0, 0); }
    \\  p:has(> :not(b, u, s, q)) { color: rgb(94, 0, 0); }
    \\  li:has(> :not(.a)) { opacity: 0.8; }
    \\  div:has(> span[data-x="2"]) + div { color: rgb(91, 0, 0); }`;
    \\globalThis.hostHasRules = ':host:has(.in.c) { background-color: rgb(46, 0, 0); }';
;

/// Seeds `first`..`last`: from each, 24 steps of one to three changes and
/// some reads, and every second step two proofs. The pull path: every style
/// read as cached equals one resolved from scratch. The push path
/// (`checkPushed`): the step's changes, then a geometry read of the body -
/// every style the changes moved was resolved by the time it returned.
fn exactness(first: u32, last: u32) !void {
    const page = try helpers.Page.open();
    defer page.close();
    // A quarter of the tests' sheets use no :has(); a quarter the :has()
    // shapes whose changes walk up only when a :has() argument names what
    // changed (`has_rules_a`), a quarter those that read positions
    // (`has_rules_b`), a quarter one that matches any element
    // (`has_rules_c`) - so each drop-one probe of the walk has seeds that
    // only its part reaches.
    try page.run(switch ((first / 4) % 4) {
        0 => has_rules_a,
        1 => "globalThis.hasRules = ''; globalThis.hostHasRules = '';",
        2 => has_rules_b,
        else => has_rules_c,
    });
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

test "seeds 1-4: class, id, style, data-* and aria-* changes, child-list and text changes at every position, moves, adoptions and new elements leave every style equal to one resolved from scratch, and resolved by the read that follows them" {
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
