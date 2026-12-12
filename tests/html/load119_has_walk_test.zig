//! GitHub #119 ([rulings nyt1-1, load119-15], F1a): a child-list change
//! under an element whose style was never resolved left the whole document
//! to the next update. Its :has() walk (dom.style.invalidation
//! walkHasAnchors) looks for anchors up the ancestor chain, and gave up -
//! the change "unhandled", the tree version moved - at the first ancestor
//! with no style state: a container a script just made and filled before
//! any style read. On espn.com six such full walks a run, 0.8-1.5 s, came
//! from list items put into new lists (nyt1's trace: "unhandled child+
//! li/ul", wpt-results/lanes/load119/espn-e0f84d2db).
//!
//! An element never styled was never matched: no :has() of its own or of a
//! sibling's was evaluated on it, so it records no anchor and there is
//! nothing on it to invalidate - the anchors above it are what count. Blink
//! keeps its :has() flags on the elements a match visited and walks up
//! through them (StyleEngine::InvalidateAncestorsOrSiblingsAffectedByHas,
//! core/css/style_engine.cc, read for the design); an element no match
//! visited carries none. These tests count the styles one such insertion and
//! a geometry read resolve (the realm's style serial counter), and check
//! that the anchor above the new container still changes.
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

/// 200 cards of 7 elements under rules with a subject :has() and a
/// transition (a document that declares one updates its style on a
/// geometry read).
fn openCards() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  .card { margin: 4px; transition: opacity 0.2s; color: rgb(10, 20, 30); }
        \\  .card:has(.hot) { color: rgb(200, 0, 0); }
        \\  .card .title { font-weight: bold; }
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '';
        \\for (let i = 0; i < 200; i++) {
        \\  html += '<div class="card" id="card' + i + '"><h3 class="title">Headline ' + i + '</h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p><div class="slot" id="slot' + i + '"></div></div>';
        \\}
        \\document.body.innerHTML = html;
        \\$('card0').clientHeight;
    );
    return page;
}

fn newContainerInsertion() !void {
    const page = try openCards();
    defer page.close();
    // A new list, filled before any read: the items' parent has no style yet.
    const resolved = try resolutionsDuring(page,
        \\{
        \\  const list = document.createElement('ul');
        \\  $('slot5').appendChild(list);
        \\  for (let i = 0; i < 3; i++) { const li = document.createElement('li'); li.textContent = 'item ' + i; list.appendChild(li); }
        \\  const hot = document.createElement('li'); hot.className = 'hot'; list.appendChild(hot);
        \\  $('card9').clientHeight;
        \\}
    );
    if (resolved > 60) std.debug.print("a list filled under a new container resolved {d} styles\n", .{resolved});
    // The new list and its items, the card above (an anchor whose :has()
    // now matches) and what it reaches - not the document's 1,400 elements.
    try std.testing.expect(resolved <= 60);
    try page.run(
        \\if (getComputedStyle($('card5')).color !== 'rgb(200, 0, 0)') throw new Error('card5 (its :has(.hot) now matches): ' + getComputedStyle($('card5')).color);
        \\if (getComputedStyle($('card6')).color !== 'rgb(10, 20, 30)') throw new Error('card6: ' + getComputedStyle($('card6')).color);
    );
}

test "a child-list change under an element never styled updates the :has() anchors above it, not the whole document" {
    try helpers.onFreshThread(newContainerInsertion);
}

fn removalUnderNewContainer() !void {
    const page = try openCards();
    defer page.close();
    // A hot item in a new container, read; then taken out of a second new
    // container's sibling list before any read.
    try page.run(
        \\{
        \\  const box = document.createElement('div');
        \\  const inner = document.createElement('div');
        \\  box.appendChild(inner);
        \\  $('slot7').appendChild(box);
        \\  const hot = document.createElement('span'); hot.className = 'hot'; hot.id = 'hot7';
        \\  inner.appendChild(hot);
        \\  if (getComputedStyle($('card7')).color !== 'rgb(200, 0, 0)') throw new Error('card7 with .hot: ' + getComputedStyle($('card7')).color);
        \\}
    );
    try page.run(
        \\{
        \\  const fresh = document.createElement('div');
        \\  $('slot7').appendChild(fresh);
        \\  fresh.appendChild($('hot7'));
        \\  fresh.removeChild($('hot7'));
        \\  if (getComputedStyle($('card7')).color !== 'rgb(10, 20, 30)') throw new Error('card7 without .hot: ' + getComputedStyle($('card7')).color);
        \\}
    );
}

test "an anchor above an element never styled stops matching when the argument's element leaves it" {
    try helpers.onFreshThread(removalUnderNewContainer);
}
