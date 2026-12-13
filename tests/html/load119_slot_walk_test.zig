//! GitHub #119 ([rulings load119-24, load119-26], plan 1): a slot assignment
//! change resolved the whole document again. Every "assign slottables" that
//! changed a slot's assigned nodes moved the style engine's slot version,
//! which every cached style's key carries, and a slot inserted into or
//! removed from a shadow tree left the change to the whole document
//! (invalidation.DocumentWide.slot). On nytimes.com, web components cloning
//! templates with slots into their shadow roots made 18 slot-version moves
//! and 2-3 whole-document walks per load (wpt-results/lanes/load119/
//! gentrace-f09d7eea2).
//!
//! Blink marks only the nodes whose flat-tree parent changed: SlotAssignment::
//! RecalcAssignment finds each slottable whose assigned slot changed, and
//! Node::FlatTreeParentChanged sets its style recalc (core/dom/
//! slot_assignment.cc, core/dom/node.cc; read for the design). These tests
//! count the styles one assignment change and a geometry read resolve (the
//! realm's style serial counter), and check the values the new slots give.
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

fn expectFew(page: helpers.Page, what: []const u8, source: []const u8) !void {
    const count = try resolutionsDuring(page, source);
    if (count > 30) std.debug.print("{s} resolved {d} styles\n", .{ what, count });
    // The nodes whose slot changed, their slots and what they hold - not
    // the document's 1,400 elements.
    try std.testing.expect(count <= 30);
}

/// 200 cards of 7 elements, and #host: a shadow root with slots `a` and `b`
/// in a wrapper, each slot giving its assigned nodes a color, and a light
/// child #s1 in slot `a`. Read once.
fn openHost() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  body { color: rgb(1, 2, 3); }
        \\  .card { margin: 4px; transition: opacity 0.2s; }
        \\  .card .title { font-weight: bold; }
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '<div id="host"><span slot="a" id="s1">one</span></div>';
        \\for (let i = 0; i < 200; i++) {
        \\  html += '<div class="card" id="card' + i + '"><h3 class="title">Headline ' + i + '</h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p><div class="slot"></div></div>';
        \\}
        \\document.body.innerHTML = html;
        \\globalThis.shadow = $('host').attachShadow({ mode: 'open' });
        \\shadow.innerHTML = '<style>slot[name=a] { color: rgb(200, 0, 0) } slot[name=b] { color: rgb(0, 0, 200) } slot[name=c] { color: rgb(0, 150, 0) } ::slotted(.x) { font-style: italic }</style>' +
        \\  '<div class="wrap" id="wrap"><slot name="a"></slot><slot name="b"></slot></div>';
        \\globalThis.colorOf = (e) => getComputedStyle(e).color;
        \\if (colorOf($('s1')) !== 'rgb(200, 0, 0)') throw new Error('s1 in slot a: ' + colorOf($('s1')));
        \\$('card0').clientHeight;
    );
    return page;
}

fn assignmentChanges() !void {
    const page = try openHost();
    defer page.close();
    // A new light child for slot a.
    try expectFew(page, "a child appended to a host", "globalThis.s2 = document.createElement('span'); s2.slot = 'a'; s2.className = 'x'; s2.id = 's2'; $('host').append(s2); $('card9').clientHeight;");
    try page.run(
        \\if (colorOf(s2) !== 'rgb(200, 0, 0)') throw new Error('s2 in slot a: ' + colorOf(s2));
        \\if (getComputedStyle(s2).fontStyle !== 'italic') throw new Error('s2 ::slotted(.x): ' + getComputedStyle(s2).fontStyle);
    );
    // Moved to slot b by its slot attribute.
    try expectFew(page, "a child moved to another slot", "s2.slot = 'b'; $('card9').clientHeight;");
    try page.run("if (colorOf(s2) !== 'rgb(0, 0, 200)') throw new Error('s2 in slot b: ' + colorOf(s2));");
    // Out of every slot, and back.
    try expectFew(page, "a child's slot named nowhere", "s2.slot = 'none'; $('card9').clientHeight;");
    try expectFew(page, "a child's slot named again", "s2.slot = 'a'; $('card9').clientHeight;");
    try page.run("if (colorOf(s2) !== 'rgb(200, 0, 0)') throw new Error('s2 back in slot a: ' + colorOf(s2));");
    // Removed from the host.
    try expectFew(page, "a slotted child removed", "s2.remove(); $('card9').clientHeight;");
    try page.run("if (colorOf($('s1')) !== 'rgb(200, 0, 0)') throw new Error('s1 after the removal: ' + colorOf($('s1')));");
}

test "a slot assignment change resolves the nodes whose slot changed, not the document" {
    try helpers.onFreshThread(assignmentChanges);
}

fn slotInsertedAndRemoved() !void {
    const page = try openHost();
    defer page.close();
    // A light child for slot c, which does not exist yet: in no slot.
    try page.run("globalThis.s3 = document.createElement('span'); s3.slot = 'c'; s3.id = 's3'; $('host').append(s3); $('card9').clientHeight;");
    // A wrapper holding slot c put into the shadow tree, as a component
    // cloning its template does.
    try expectFew(page, "a slot inserted into a shadow tree", "globalThis.box = document.createElement('div'); box.innerHTML = '<slot name=\"c\"></slot>'; shadow.getElementById('wrap').append(box); $('card9').clientHeight;");
    try page.run("if (colorOf(s3) !== 'rgb(0, 150, 0)') throw new Error('s3 in the new slot c: ' + colorOf(s3));");
    // The slot taken out again: s3 is in no slot.
    try expectFew(page, "a slot removed from a shadow tree", "box.remove(); $('card9').clientHeight;");
    // Slot a replaced by a new slot a earlier in tree order: s1 follows the
    // first one.
    try expectFew(page, "a slot of the same name put first", "globalThis.first = document.createElement('slot'); first.name = 'a'; first.style.color = 'rgb(9, 9, 9)'; shadow.getElementById('wrap').prepend(first); $('card9').clientHeight;");
    try page.run("if (colorOf($('s1')) !== 'rgb(9, 9, 9)') throw new Error('s1 in the first slot a: ' + colorOf($('s1')));");
}

test "a slot inserted into or removed from a shadow tree resolves the nodes whose slot changed, not the document" {
    try helpers.onFreshThread(slotInsertedAndRemoved);
}

fn inheritanceAndNestedSlots() !void {
    const page = try openHost();
    defer page.close();
    // A slotted element with a child: the child inherits through it from
    // the slot, and follows it to another slot.
    try page.run("globalThis.p = document.createElement('p'); p.slot = 'a'; p.innerHTML = '<b id=\\'inner\\'>x</b>'; $('host').append(p); $('card9').clientHeight;");
    try page.run("if (colorOf($('inner')) !== 'rgb(200, 0, 0)') throw new Error('inner under slot a: ' + colorOf($('inner')));");
    try expectFew(page, "a slotted element with a child moved to another slot", "p.slot = 'b'; $('card9').clientHeight;");
    try page.run("if (colorOf($('inner')) !== 'rgb(0, 0, 200)') throw new Error('inner under slot b: ' + colorOf($('inner')));");
    // A host inside the shadow tree whose own slot is assigned to slot b of
    // the outer tree: an element slotted into the inner host's slot reads the
    // outer slot through it.
    try page.run(
        \\globalThis.innerHost = document.createElement('div');
        \\innerHost.slot = 'b';
        \\$('host').append(innerHost);
        \\globalThis.innerShadow = innerHost.attachShadow({ mode: 'open' });
        \\innerShadow.innerHTML = '<slot></slot>';
        \\globalThis.leaf = document.createElement('i');
        \\innerHost.append(leaf);
        \\$('card9').clientHeight;
        \\if (colorOf(leaf) !== 'rgb(0, 0, 200)') throw new Error('leaf through slot b: ' + colorOf(leaf));
    );
    try expectFew(page, "a host moved to another slot", "innerHost.slot = 'a'; $('card9').clientHeight;");
    try page.run("if (colorOf(leaf) !== 'rgb(200, 0, 0)') throw new Error('leaf through slot a: ' + colorOf(leaf));");
}

test "a slotted element's descendants and a nested host's slotted nodes follow it to another slot" {
    try helpers.onFreshThread(inheritanceAndNestedSlots);
}

fn textUnderSlottedElements() !void {
    const page = try openHost();
    defer page.close();
    // A text change under a slotted element that no dir=auto slot reads:
    // what reads the text, not the document.
    try expectFew(page, "a text change under a slotted element", "$('s1').firstChild.data = 'changed'; $('card9').clientHeight;");
    try expectFew(page, "an element put under a slotted element", "$('s1').append(document.createElement('em')); $('card9').clientHeight;");
    // A dir=auto slot reads the text of what is assigned to it: its
    // direction, and its assigned nodes', follow the text.
    try page.run(
        \\globalThis.autoSlot = document.createElement('slot');
        \\autoSlot.name = 'r';
        \\autoSlot.dir = 'auto';
        \\shadow.getElementById('wrap').append(autoSlot);
        \\globalThis.rtl = document.createElement('span');
        \\rtl.slot = 'r';
        \\rtl.textContent = 'abc';
        \\$('host').append(rtl);
        \\$('card9').clientHeight;
        \\if (getComputedStyle(rtl).direction !== 'ltr') throw new Error('rtl with Latin text: ' + getComputedStyle(rtl).direction);
        \\rtl.firstChild.data = '\u05d0\u05d1\u05d2';
        \\$('card9').clientHeight;
        \\if (getComputedStyle(rtl).direction !== 'rtl') throw new Error('rtl with Hebrew text: ' + getComputedStyle(rtl).direction);
    );
}

test "a text change under a slotted element resolves what reads the text; a dir=auto slot's assigned nodes follow its direction" {
    try helpers.onFreshThread(textUnderSlottedElements);
}
