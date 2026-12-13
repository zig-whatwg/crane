//! GitHub #119 ([rulings load119-24, load119-26], plan 2): a change of the
//! active sheets moved the style engine's generation, so every cached style
//! of the document was resolved again: on nytimes.com 38-45 `<link>` sheets
//! joining the shadow roots of the video player's components, a constructed
//! sheet and an inline `<style>` made 2-5 whole-document walks per load
//! (wpt-results/lanes/load119/gentrace-f09d7eea2).
//!
//! Blink invalidates a shadow tree's sheet change in that tree scope only
//! (StyleEngine::UpdateActiveStyleSheetsInShadow -> ApplyRuleSetChanges for
//! the scope), and a document sheet's added or removed rules by their
//! features (StyleEngine::InvalidateForRuleSetChanges); a whole-document
//! recalc only for rules that reach everything (core/css/style_engine.cc;
//! read for the design). These tests count the styles a sheet change and a
//! geometry read resolve (the realm's style serial counter), check the
//! values the new rules give, and - the matched-properties cache comparing
//! rule blocks by address - that a block freed with its sheet is never
//! matched again by an element whose new rule's block took its address.
const std = @import("std");
const runtime = @import("runtime");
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

fn expectAtMost(page: helpers.Page, what: []const u8, source: []const u8, most: u64) !void {
    const count = try resolutionsDuring(page, source);
    if (count > most) std.debug.print("{s} resolved {d} styles (at most {d} expected)\n", .{ what, count, most });
    try std.testing.expect(count <= most);
}

/// 200 cards of 7 elements, and #host: a shadow root of 40 spans of class
/// `a` and one #inner, and a light child #light in its slot. Read once.
fn openPage() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  body { color: rgb(1, 2, 3); }
        \\  .card { margin: 4px; transition: opacity 0.2s; }
        \\  .card .title { font-weight: bold; }
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '<div id="host"><b id="light">light</b></div>';
        \\for (let i = 0; i < 200; i++) {
        \\  html += '<div class="card" id="card' + i + '"><h3 class="title">Headline ' + i + '</h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p><div class="box"></div></div>';
        \\}
        \\document.body.innerHTML = html;
        \\globalThis.shadow = $('host').attachShadow({ mode: 'open' });
        \\let inner = '<style>.a { margin-left: 1px }</style><div id="wrap"><slot></slot>';
        \\for (let i = 0; i < 40; i++) inner += '<span class="a">s' + i + '</span>';
        \\shadow.innerHTML = inner + '<i id="inner">i</i></div>';
        \\globalThis.colorOf = (e) => getComputedStyle(e).color;
        \\$('card0').clientHeight;
    );
    return page;
}

fn shadowSheetChanges() !void {
    const page = try openPage();
    defer page.close();
    // A sheet joins the shadow tree: its 43 elements, the host and its
    // light child - not the document's 1,400.
    try expectAtMost(page, "a sheet added to a shadow tree", "globalThis.extra = document.createElement('style'); extra.textContent = '.a { color: rgb(0, 128, 0) } :host { outline-color: rgb(4, 5, 6) } ::slotted(b) { color: rgb(7, 8, 9) }'; shadow.append(extra); $('card9').clientHeight;", 80);
    try page.run(
        \\if (colorOf(shadow.querySelector('.a')) !== 'rgb(0, 128, 0)') throw new Error('.a: ' + colorOf(shadow.querySelector('.a')));
        \\if (getComputedStyle($('host')).outlineColor !== 'rgb(4, 5, 6)') throw new Error(':host: ' + getComputedStyle($('host')).outlineColor);
        \\if (colorOf($('light')) !== 'rgb(7, 8, 9)') throw new Error('::slotted(b): ' + colorOf($('light')));
        \\if (colorOf($('card3')) !== 'rgb(1, 2, 3)') throw new Error('card3: ' + colorOf($('card3')));
    );
    // Its rules changed in place.
    try expectAtMost(page, "a shadow tree's sheet edited", "extra.textContent = '.a { color: rgb(0, 0, 128) }'; $('card9').clientHeight;", 80);
    try page.run(
        \\if (colorOf(shadow.querySelector('.a')) !== 'rgb(0, 0, 128)') throw new Error('.a after the edit: ' + colorOf(shadow.querySelector('.a')));
        \\if (getComputedStyle($('host')).outlineColor === 'rgb(4, 5, 6)') throw new Error(':host after the edit still reads its old rule');
        \\if (colorOf($('light')) !== 'rgb(1, 2, 3)') throw new Error('::slotted(b) after the edit: ' + colorOf($('light')));
    );
    // And removed.
    try expectAtMost(page, "a shadow tree's sheet removed", "extra.remove(); $('card9').clientHeight;", 80);
    try page.run("if (colorOf(shadow.querySelector('.a')) !== 'rgb(1, 2, 3)') throw new Error('.a after the removal: ' + colorOf(shadow.querySelector('.a')));");
}

test "a sheet added to, edited in or removed from a shadow tree resolves that tree, its host and its host's children, not the document" {
    try helpers.onFreshThread(shadowSheetChanges);
}

fn documentSheetChanges() !void {
    const page = try openPage();
    defer page.close();
    // A sheet whose rules' subjects no element carries.
    try expectAtMost(page, "a document sheet no element matches", "globalThis.none = document.createElement('style'); none.textContent = '.nothing-here { color: red } #absent span.zzz { color: red }'; document.head.append(none); $('card9').clientHeight;", 10);
    // One whose subject one card carries: that card, and what inherits
    // from it.
    try expectAtMost(page, "a document sheet one card matches", "globalThis.one = document.createElement('style'); one.textContent = '#card7 { color: rgb(9, 0, 0) }'; document.head.append(one); $('card9').clientHeight;", 20);
    try page.run(
        \\if (colorOf($('card7')) !== 'rgb(9, 0, 0)') throw new Error('card7: ' + colorOf($('card7')));
        \\if (colorOf($('card7').querySelector('.title')) !== 'rgb(9, 0, 0)') throw new Error('card7 title: ' + colorOf($('card7').querySelector('.title')));
        \\if (colorOf($('card8')) !== 'rgb(1, 2, 3)') throw new Error('card8: ' + colorOf($('card8')));
    );
    // Removed: what its rules matched.
    try expectAtMost(page, "a document sheet removed", "one.remove(); $('card9').clientHeight;", 20);
    try page.run("if (colorOf($('card7')) !== 'rgb(1, 2, 3)') throw new Error('card7 after the removal: ' + colorOf($('card7')));");
}

test "a document sheet added or removed resolves the elements its rules' subjects name, not the document" {
    try helpers.onFreshThread(documentSheetChanges);
}

fn globalRulesStillReachEverything() !void {
    const page = try openPage();
    defer page.close();
    // A universal rule, and a layer order change, in document sheets:
    // every style.
    try page.run(
        \\globalThis.all = document.createElement('style');
        \\all.textContent = '* { letter-spacing: 1px }';
        \\document.head.append(all);
        \\$('card9').clientHeight;
        \\if (getComputedStyle($('card3').querySelector('time')).letterSpacing !== '1px') throw new Error('universal: ' + getComputedStyle($('card3').querySelector('time')).letterSpacing);
        \\all.remove();
        \\globalThis.layers = document.createElement('style');
        \\layers.textContent = '@layer b, a; @layer a { .title { color: rgb(0, 0, 1) } } @layer b { .title { color: rgb(0, 0, 2) } }';
        \\document.head.append(layers);
        \\$('card9').clientHeight;
        \\if (colorOf($('card3').querySelector('.title')) !== 'rgb(0, 0, 1)') throw new Error('layer a: ' + colorOf($('card3').querySelector('.title')));
        \\layers.textContent = '@layer a, b; @layer a { .title { color: rgb(0, 0, 1) } } @layer b { .title { color: rgb(0, 0, 2) } }';
        \\$('card9').clientHeight;
        \\if (colorOf($('card3').querySelector('.title')) !== 'rgb(0, 0, 2)') throw new Error('layer b: ' + colorOf($('card3').querySelector('.title')));
    );
    // @keyframes in a shadow tree: its animation runs.
    try page.run(
        \\globalThis.frames = document.createElement('style');
        \\frames.textContent = '@keyframes spin { from { opacity: 0.25 } to { opacity: 0.25 } } #inner { animation: spin 10s linear }';
        \\shadow.append(frames);
        \\$('card9').clientHeight;
        \\if (shadow.getElementById('inner').getAnimations().length !== 1) throw new Error('#inner animations: ' + shadow.getElementById('inner').getAnimations().length);
    );
}

test "universal rules, a layer order change and @keyframes still reach every style they can" {
    try helpers.onFreshThread(globalRulesStillReachEverything);
}

fn freedBlocksNeverMatchAgain() !void {
    const page = try openPage();
    defer page.close();
    // A shadow sheet replaced again and again: each new sheet's block may
    // take the address its predecessor's had (std.testing.allocator poisons
    // and reuses freed buckets). The matched-properties cache compares rule
    // blocks by address; an entry made for a freed block must never answer
    // for the block that took its place.
    try page.run(
        \\for (let i = 1; i <= 40; i++) {
        \\  const old = shadow.querySelector('style.swap');
        \\  if (old) old.remove();
        \\  const s = document.createElement('style');
        \\  s.className = 'swap';
        \\  s.textContent = '.a { color: rgb(' + i + ', 0, 0) }';
        \\  shadow.append(s);
        \\  $('card9').clientHeight;
        \\  for (const a of shadow.querySelectorAll('.a')) {
        \\    if (colorOf(a) !== 'rgb(' + i + ', 0, 0)') throw new Error('round ' + i + ': .a reads ' + colorOf(a));
        \\  }
        \\}
    );
}

test "a rule block freed with its sheet never answers a matched-properties lookup for the block that took its address" {
    try helpers.onFreshThread(freedBlocksNeverMatchAgain);
}

fn fontFaceSheetsInShadowTrees() !void {
    const page = try openPage();
    defer page.close();
    try page.run(
        \\globalThis.makeHost = (id) => {
        \\  const h = document.createElement('div'); h.id = id; document.body.append(h);
        \\  const r = h.attachShadow({ mode: 'open' }); r.innerHTML = '<span class="a">x</span><span class="a">y</span>';
        \\  return r;
        \\};
        \\globalThis.r1 = makeHost('h1'); globalThis.r2 = makeHost('h2'); globalThis.r3 = makeHost('h3');
        \\globalThis.fontSheet = (family) => { const s = document.createElement('style'); s.textContent = '@font-face { font-family: ' + family + '; src: url(fonts/' + family + '.woff2) }'; return s; };
        \\$('card0').clientHeight;
    );
    // A face the document has no copy of: the face set changes, and every
    // style is resolved again (Blink's StyleEngine::FontsNeedUpdate).
    const first = try resolutionsDuring(page, "r1.append(fontSheet('Brand')); $('card9').clientHeight;");
    if (first < 1000) std.debug.print("a new face resolved {d} styles (a full walk expected)\n", .{first});
    try std.testing.expect(first >= 1000);
    // The same face in a second shadow tree: the face set stays, and only
    // that tree is resolved again.
    try expectAtMost(page, "a second copy of the same face", "r2.append(fontSheet('Brand')); $('card9').clientHeight;", 20);
    // A copy removed while another stays: the same.
    try expectAtMost(page, "one of two copies of a face removed", "r2.querySelector('style').remove(); $('card9').clientHeight;", 20);
    // A new family: a full walk again.
    const other = try resolutionsDuring(page, "r3.append(fontSheet('Other')); $('card9').clientHeight;");
    if (other < 1000) std.debug.print("a new family resolved {d} styles (a full walk expected)\n", .{other});
    try std.testing.expect(other >= 1000);
}

test "a shadow tree's @font-face sheet that adds no face to the document's face set resolves that tree; a new face resolves every style" {
    try helpers.onFreshThread(fontFaceSheetsInShadowTrees);
}

fn documentSheetOrderChanges() !void {
    const page = try openPage();
    defer page.close();
    // Two sheets whose rules conflict: their order decides, and a reorder,
    // or a sheet adopted twice, reaches every style it can.
    try page.run(
        \\globalThis.s1 = document.createElement('style'); s1.textContent = '.title { color: rgb(1, 1, 1) }';
        \\globalThis.s2 = document.createElement('style'); s2.textContent = '.title { color: rgb(2, 2, 2) }';
        \\document.head.append(s1, s2);
        \\$('card9').clientHeight;
        \\const t = $('card3').querySelector('.title');
        \\if (colorOf(t) !== 'rgb(2, 2, 2)') throw new Error('s2 last: ' + colorOf(t));
        \\document.head.insertBefore(s2, s1);
        \\$('card9').clientHeight;
        \\if (colorOf(t) !== 'rgb(1, 1, 1)') throw new Error('s1 last after the reorder: ' + colorOf(t));
        \\const a = new CSSStyleSheet(); a.replaceSync('.title { color: rgb(3, 3, 3) }');
        \\const b = new CSSStyleSheet(); b.replaceSync('.title { color: rgb(4, 4, 4) }');
        \\document.adoptedStyleSheets = [a, b];
        \\$('card9').clientHeight;
        \\if (colorOf(t) !== 'rgb(4, 4, 4)') throw new Error('b last: ' + colorOf(t));
        \\document.adoptedStyleSheets = [a, b, a];
        \\$('card9').clientHeight;
        \\if (colorOf(t) !== 'rgb(3, 3, 3)') throw new Error('a adopted again last: ' + colorOf(t));
        \\document.adoptedStyleSheets = [b, a];
        \\$('card9').clientHeight;
        \\if (colorOf(t) !== 'rgb(3, 3, 3)') throw new Error('a last after the reorder: ' + colorOf(t));
        \\document.adoptedStyleSheets = [a, b];
        \\$('card9').clientHeight;
        \\if (colorOf(t) !== 'rgb(4, 4, 4)') throw new Error('b last again: ' + colorOf(t));
    );
}

test "a reorder of document sheets, and a sheet adopted twice, change the cascade of every style they reach" {
    try helpers.onFreshThread(documentSheetOrderChanges);
}
