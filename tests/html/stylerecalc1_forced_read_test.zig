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
    const inline_style = try resolutionsDuring(page, "$('card0').style.opacity = '0.5'; $('card20').clientHeight;");
    try std.testing.expect(inline_style <= 48);
    try page.run(
        \\if (getComputedStyle($('card0')).opacity !== '0.5') throw new Error('card0 opacity: ' + getComputedStyle($('card0')).opacity);
    );
}

test "a class change resolves the changed element's subtree at the next geometry read" {
    try helpers.onFreshThread(classChangeResolvesItsSubtree);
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
        \\const $ = (id) => document.getElementById(id);
        \\const a = $('a'), b = $('b'), x = $('x'), other = $('other');
        \\globalThis.runs = [];
        \\for (const id of ['a', 'b']) document.getElementById(id).addEventListener('transitionrun', () => runs.push(id));
        \\other.clientHeight;
        \\// Both changes: a's own class, and x's, which a sibling rule names
        \\// for b. The geometry read is each one's style change event.
        \\a.classList.add('on');
        \\x.classList.add('on');
        \\other.clientHeight;
        \\// Back before any other read: a transition that started at the
        \\// read above reverses, so each still has exactly one.
        \\a.classList.remove('on');
        \\x.classList.remove('on');
        \\other.clientHeight;
        \\const count = (e) => e.getAnimations().length;
        \\if (count(a) !== 1 || count(b) !== 1) throw new Error('transitions: a ' + count(a) + ', b ' + count(b));
    );
}

test "a class change's transition starts at the geometry read that follows it" {
    try helpers.onFreshThread(classChangeStartsATransitionAtTheRead);
}

/// Every element's values, and its ::before's content, as one string.
const snapshot_script =
    \\(() => {
    \\  const out = [];
    \\  const visit = (root) => {
    \\    for (const e of root.querySelectorAll('*')) {
    \\      const s = getComputedStyle(e);
    \\      out.push(e.id + ':' + s.color + '|' + s.backgroundColor + '|' + s.display + '|' + s.borderTopColor + '|' + s.opacity + '|' + getComputedStyle(e, '::before').content);
    \\      if (e.shadowRoot) visit(e.shadowRoot);
    \\    }
    \\  };
    \\  visit(document);
    \\  return out.join('\n');
    \\})()
;

fn randomChangesMatchAResolutionFromScratch() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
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
        \\  :not(.a) > .e { opacity: 0.5; }
        \\  li:nth-child(odd of .f) { color: rgb(9, 0, 0); }
        \\  [data-x="1"] { display: inline; }
        \\  [data-x] + * { border-top-color: rgb(10, 0, 0); }
        \\  #i1 .b { color: rgb(11, 0, 0); }
        \\  #i2 ~ li { background-color: rgb(12, 0, 0); }
        \\  [aria-hidden="true"] { display: none; }
        \\  .g::before { content: attr(data-x); }
        \\  [style*="opacity"] ~ .a { color: rgb(13, 0, 0); }
        \\</style>`;
        \\let html = '';
        \\for (let s = 0; s < 4; s++) {
        \\  html += '<div id="s' + s + '">';
        \\  for (let i = 0; i < 4; i++) html += '<div id="d' + s + i + '"><span id="p' + s + i + '"></span><span id="q' + s + i + '"><i id="r' + s + i + '"></i></span></div>';
        \\  html += '<ul id="u' + s + '">';
        \\  for (let i = 0; i < 6; i++) html += '<li id="l' + s + i + '"></li>';
        \\  html += '</ul></div>';
        \\}
        \\document.body.innerHTML = html + '<div id="host"><span id="slotted" slot="s"></span><span id="light"></span></div>';
        \\const host = document.getElementById('host');
        \\const root = host.attachShadow({ mode: 'open' });
        \\root.innerHTML = `<style>
        \\  :host(.a) .in { color: rgb(20, 0, 0); }
        \\  ::slotted(.b) { color: rgb(21, 0, 0); }
        \\  .in + .in2 { background-color: rgb(22, 0, 0); }
        \\</style><div id="in" class="in"><slot name="s"></slot></div><div id="in2" class="in2"></div><slot></slot>`;
        \\globalThis.targets = Array.from(document.querySelectorAll('body *')).concat(Array.from(root.querySelectorAll('div')));
        \\globalThis.seed = 1;
        \\globalThis.rand = (n) => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n; };
        \\globalThis.mutate = () => {
        \\  const e = targets[rand(targets.length)];
        \\  const k = rand(7);
        \\  const names = ['a', 'b', 'c', 'd', 'e', 'f', 'g'];
        \\  if (k <= 2) e.classList.toggle(names[rand(names.length)]);
        \\  else if (k === 3) { if (rand(2)) e.id = ['i1', 'i2', 'x' + rand(9)][rand(3)]; }
        \\  else if (k === 4) { if (rand(2)) e.setAttribute('data-x', String(rand(3))); else e.removeAttribute('data-x'); }
        \\  else if (k === 5) e.setAttribute('aria-hidden', rand(2) ? 'true' : 'false');
        \\  else e.style.opacity = rand(2) ? '' : '0.25';
        \\};
        \\globalThis.readSome = () => {
        \\  const e = targets[rand(targets.length)];
        \\  if (rand(2)) e.clientHeight; else getComputedStyle(e).color;
        \\};
    );
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    var seed: u32 = 1;
    while (seed <= 6) : (seed += 1) {
        var setup: [64]u8 = undefined;
        try page.run(try std.fmt.bufPrint(&setup, "seed = {d}; targets[0].clientHeight;", .{seed}));
        var step: usize = 0;
        while (step < 40) : (step += 1) {
            try page.run("for (let j = 0; j < 1 + rand(3); j++) mutate(); readSome(); if (rand(2)) targets[rand(targets.length)].clientHeight;");
            const incremental = try page.evaluate(snapshot_script);
            defer std.testing.allocator.free(incremental);
            // Every cached style invalid: the generation each key carries
            // moves, as an environment change moves it.
            engine.environmentChanged();
            const scratch = try page.evaluate(snapshot_script);
            defer std.testing.allocator.free(scratch);
            if (!std.mem.eql(u8, incremental, scratch)) {
                std.debug.print("seed {d} step {d}: a cached style differs from a resolution from scratch\n", .{ seed, step });
                var a = std.mem.splitScalar(u8, incremental, '\n');
                var b = std.mem.splitScalar(u8, scratch, '\n');
                while (a.next()) |line_a| {
                    const line_b = b.next() orelse break;
                    if (!std.mem.eql(u8, line_a, line_b)) std.debug.print("  cached  {s}\n  scratch {s}\n", .{ line_a, line_b });
                }
                return error.StaleStyle;
            }
        }
    }
}

test "seeded class, id, style and attribute changes leave every style equal to one resolved from scratch" {
    try helpers.onFreshThread(randomChangesMatchAResolutionFromScratch);
}
