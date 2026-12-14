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
const interfaces = @import("interfaces");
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

// [ruling load119-40]: two false negatives. (1) The filter's 8-bit counters
// saturated at 255 on add and were decremented on remove, so a slot that
// had seen more than 255 adds went back to 0 while a matching ancestor was
// still on the stack. Stylo keeps a saturated counter at its maximum until
// the filter is cleared (servo/components/selectors/bloom.rs,
// BloomStorageU8::adjust_slot; read for the design, MPL 2.0, no code
// taken). (2) An allocation failure while the walk built its stack left a
// stack that looked complete and was not.

const Filter = dom.style.ancestor_filter.Filter;
const Walk = dom.style.ancestor_filter.Walk;
const hashOf = dom.style.ancestor_filter.hashOf;

test "a counter that saw more than 255 adds stays set while its first hash is still on the stack" {
    var filter = Filter.init();
    const x: u32 = 0x00a5c3d7;
    filter.add(x);
    for (0..300) |_| filter.add(x);
    for (0..300) |_| filter.remove(x);
    try testing.expect(filter.mightContain(x));
    // Forced collisions: x and 255 other hashes in both of x's slots (they
    // differ in the top byte, which no slot reads) - 256 adds to each.
    var collided = Filter.init();
    collided.add(x);
    const slot1 = x & 0xfff;
    const slot2 = (x >> 12) & 0xfff;
    for (1..256) |top| collided.add(slot1 | (slot2 << 12) | (@as(u32, @intCast(top)) << 24));
    for (1..256) |top| collided.remove(slot1 | (slot2 << 12) | (@as(u32, @intCast(top)) << 24));
    try testing.expect(collided.mightContain(x));
}

/// A page whose `.target` sits under one `.x` after `inner`, a subtree that
/// pushed and popped more than 255 `x` hashes, and a transition (so a
/// geometry read runs the update walk).
fn targetAfter(inner: []const u8) !void {
    const page = try helpers.Page.open();
    defer page.close();
    var buffer: [256]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer, "globalThis.inner = {s};", .{inner}));
    try page.run(
        \\document.head.innerHTML = '<style>.target { color: rgb(1, 2, 3); transition: opacity 0.2s } .x .target { color: rgb(9, 9, 9) }</style>';
        \\document.body.innerHTML = '<div class="x" id="outer">' + globalThis.inner + '<span class="target" id="t">t</span></div>';
        \\document.body.clientHeight;
        \\document.documentElement.style.setProperty('--walk', '1');
        \\document.body.clientHeight;
        \\const color = getComputedStyle(document.getElementById('t')).color;
        \\if (color !== 'rgb(9, 9, 9)') throw new Error('.x .target after the subtree: ' + color);
    );
}

fn afterDeepNesting() !void {
    // 300 nested `div.x` before the target: more than 255 adds of x's hash
    // (and of div's) on the stack at once, then 300 removes.
    try targetAfter("'<div class=\"x\">'.repeat(300) + '</div>'.repeat(300)");
}

test "a .x .target rule still matches a target under the outer .x after more than 255 nested .x" {
    try helpers.onFreshThread(afterDeepNesting);
}

fn afterDuplicateTokens() !void {
    // One element whose class names x 300 times.
    try targetAfter("'<div class=\"' + 'x '.repeat(300) + '\"></div>'");
}

test "a .x .target rule still matches after an element whose class repeats x more than 255 times" {
    try helpers.onFreshThread(afterDuplicateTokens);
}

/// The elements of `root`'s subtree in tree order.
fn elementsInOrder(root: *dom.NodeBase, out: *std.ArrayList(*dom.NodeBase)) !void {
    if (root.node_type == dom.NodeBase.ELEMENT_NODE) try out.append(testing.allocator, root);
    var child = root.firstChild();
    while (child) |c| : (child = c.next_sibling) try elementsInOrder(c, out);
}

/// Whether `filter` holds every hash of every element above `node`.
fn holdsAncestors(filter: *const Filter, node: *dom.NodeBase) bool {
    var at = node.parent_node;
    while (at) |a| : (at = a.parent_node) {
        if (a.node_type != dom.NodeBase.ELEMENT_NODE) break;
        const instance = a.registeredInstance() orelse continue;
        const data = dom.element_data.of(instance) orelse continue;
        if (!filter.mightContain(hashOf(.tag, data.localName()))) return false;
        if (data.idValue().len != 0 and !filter.mightContain(hashOf(.id, data.idValue()))) return false;
        var classes = std.mem.tokenizeAny(u8, data.classValue(), " \t\n\x0c\r");
        while (classes.next()) |class| if (!filter.mightContain(hashOf(.class, class))) return false;
    }
    return true;
}

/// An allocator whose allocation number `fail_at` fails, and only that one:
/// std.testing.FailingAllocator fails every allocation from its index on,
/// so the walk never sees an allocation succeed after one failed - the
/// state in which it pushed onto a stack that missed ancestors.
const FailOnce = struct {
    child: std.mem.Allocator,
    fail_at: usize,
    index: usize = 0,
    failed: bool = false,

    fn allocator(self: *FailOnce) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        defer self.index += 1;
        if (self.index == self.fail_at) {
            self.failed = true;
            return null;
        }
        return self.child.rawAlloc(len, alignment, ret_addr);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.child.rawResize(memory, alignment, new_len, ret_addr);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.child.rawRemap(memory, alignment, new_len, ret_addr);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        self.child.rawFree(memory, alignment, ret_addr);
    }
};

/// Asks `walk` for the filter of every `stride`th node of `nodes`, in tree
/// order, as the update walk does for the elements it matches candidates
/// with ancestor hashes for: every filter it hands out holds every ancestor
/// of its element.
fn walkChecked(walk: *Walk, nodes: []const *dom.NodeBase, fail_index: usize, stride: usize) !void {
    for (nodes, 0..) |node, i| {
        if (i % stride != 0) continue;
        if (walk.filterFor(node)) |filter| {
            if (!holdsAncestors(filter, node)) {
                std.debug.print("allocation {d} failing (every {d}th): a filter misses an ancestor of a <{s}>\n", .{ fail_index, stride, dom.element_data.of(node.registeredInstance().?).?.localName() });
                return error.FalseNegative;
            }
        }
    }
}

/// Walks `root`'s subtree as the update walk does, its allocations failing
/// at each index in turn - from that index on (FailingAllocator), and at
/// that index alone (FailOnce).
fn sweepFailures(root: *dom.NodeBase) !void {
    var nodes: std.ArrayList(*dom.NodeBase) = .empty;
    defer nodes.deinit(testing.allocator);
    try elementsInOrder(root, &nodes);
    for ([_]usize{ 1, 2, 3 }) |stride| {
        var fail_index: usize = 0;
        while (true) : (fail_index += 1) {
            var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = fail_index });
            var walk: Walk = .{ .allocator = failing.allocator() };
            defer walk.deinit();
            try walkChecked(&walk, nodes.items, fail_index, stride);
            if (!failing.has_induced_failure) break;
        }
        fail_index = 0;
        while (true) : (fail_index += 1) {
            var once: FailOnce = .{ .child = testing.allocator, .fail_at = fail_index };
            var walk: Walk = .{ .allocator = once.allocator() };
            defer walk.deinit();
            try walkChecked(&walk, nodes.items, fail_index, stride);
            if (!once.failed) break;
        }
    }
}

fn allocationFailures() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.body.innerHTML = '<div id="a" class="p k"><div class="q"><span id="s" class="r">x</span><b class="t">y</b></div><i class="u">z</i></div><p class="w"><em>e</em></p>';
    );
    const document = page.browser.current_context.?.document_instance.?;
    const document_node = dom.instance_bridge.getNodeBase(document).?;
    // From the document element down.
    try sweepFailures(document_node.firstChild().?);
    // From below it: the walk first pushes the start's ancestors.
    const q = (try interfaces.Document.call_querySelector(document, runtime.DOMString.initInterned(".q"))).?;
    try sweepFailures(dom.instance_bridge.getNodeBase(q).?);
}

test "an allocation failure at any point of the walk never hands out a filter that misses an ancestor, from the root or from below it" {
    try helpers.onFreshThread(allocationFailures);
}

// [ruling load119-42]: one update's marked subtrees share one ancestor
// filter (Blink keeps one SelectorFilter across a recalc; ideas only), so a
// marked root next to the last one pushes only the ancestors they do not
// share - not its whole chain, nor a fresh 4 KB filter.

fn filterPushes(page: helpers.Page) !usize {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return rare.ancestor_filter_pushes;
}

fn markedSubtreesShareTheFilter() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try helpers.Page.open();
    defer page.close();
    // 20 cards in one section (perf_bench's ancestorToggle shape): the
    // toggle marks the 20 titles, each a marked root with 40 links inside -
    // a subtree large enough for the filter (engine filtered_subtree_nodes).
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.card { transition: opacity 0.2s } .section.zone .title { color: rgb(0, 120, 0) } .card a { margin-left: 1px }</style>';
        \\let links = '';
        \\for (let j = 0; j < 40; j++) links += '<a href="#a' + j + '">t' + j + '</a>';
        \\let html = '<div id="host"><div class="section">';
        \\for (let i = 0; i < 20; i++) html += '<div class="card"><h3 class="title">' + links + '</h3><p class="meta">m</p></div>';
        \\document.body.innerHTML = html + '</div></div>';
        \\document.body.clientHeight;
    );
    const before = try filterPushes(page);
    try page.run(
        \\document.querySelector('.section').classList.add('zone');
        \\document.body.clientHeight;
        \\if (getComputedStyle(document.querySelectorAll('.title')[17]).color !== 'rgb(0, 120, 0)') throw new Error('title 17');
        \\const link = document.querySelectorAll('.title a')[17 * 40 + 9];
        \\if (getComputedStyle(link).marginLeft !== '1px') throw new Error('title 17 link 9: ' + getComputedStyle(link).marginLeft);
    );
    const pushes = (try filterPushes(page)) - before;
    // Shared, and asked for each link `.card a` is a candidate for: the
    // first title's 6 ancestors, then per title its card and the title -
    // about 46. One filter per title pushed each title's whole chain and
    // every link: 46 a title, 920.
    if (pushes > 100) std.debug.print("20 marked titles of 40 links: the ancestor filters pushed {d} elements\n", .{pushes});
    try testing.expect(pushes > 0);
    try testing.expect(pushes <= 100);
}

test "an update's marked subtrees share one ancestor filter, pushing only the ancestors the last one did not share" {
    try helpers.onFreshThread(markedSubtreesShareTheFilter);
}

/// Marked roots in one update, in tree order: deep under `.a`, shallow
/// under `.b`, deep under `.c`, inside a shadow tree (whose elements get no
/// filter), and a shadow host's light child. Each root's colour change
/// re-resolves its leaf, whose margin comes from an ancestor above the root:
/// the shared filter must hold that ancestor after re-syncing.
fn sharedFilterAcrossSubtrees() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>.w { transition: opacity 0.2s } .k { color: rgb(1, 1, 1) } .a .leaf { margin-left: 1px } .b .leaf { margin-left: 2px } .c .leaf { margin-left: 3px }</style>';
        \\// 40 fillers in each root: a subtree large enough for the filter.
        \\const fill = '<i>f</i>'.repeat(40);
        \\document.body.innerHTML =
        \\  '<div class="a"><div><div><div class="w" id="w1"><b class="leaf" id="l1">1</b>' + fill + '</div></div></div></div>' +
        \\  '<div class="b"><div class="w" id="w2"><b class="leaf" id="l2">2</b>' + fill + '</div></div>' +
        \\  '<div class="c"><section><div><div><div class="w" id="w3"><b class="leaf" id="l3">3</b>' + fill + '</div></div></div></section></div>' +
        \\  '<div class="a" id="host"><div class="w" id="w5"><b class="leaf" id="l5">5</b>' + fill + '</div></div>';
        \\const root = document.getElementById('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = '<style>.leaf { margin-left: 4px } .k { color: rgb(4, 4, 4) }</style><div class="w" id="w4"><b class="leaf" id="l4">4</b>' + fill + '</div><slot></slot>';
        \\globalThis.shadowLeaf = root.getElementById('l4');
        \\globalThis.shadowWrap = root.getElementById('w4');
        \\document.body.clientHeight;
        \\const $ = (id) => document.getElementById(id);
        \\globalThis.check = (what, element, color, margin) => {
        \\  const s = getComputedStyle(element);
        \\  if (s.color !== color || s.marginLeft !== margin) throw new Error(what + ': ' + s.color + ' ' + s.marginLeft + ', expected ' + color + ' ' + margin);
        \\};
        \\for (const w of [$('w1'), $('w2'), $('w3'), globalThis.shadowWrap, $('w5')]) w.classList.add('k');
        \\document.body.clientHeight;
        \\check('deep under .a', $('l1'), 'rgb(1, 1, 1)', '1px');
        \\check('shallow under .b', $('l2'), 'rgb(1, 1, 1)', '2px');
        \\check('deep under .c', $('l3'), 'rgb(1, 1, 1)', '3px');
        \\check('in the shadow tree', globalThis.shadowLeaf, 'rgb(4, 4, 4)', '4px');
        \\check("the host's light child", $('l5'), 'rgb(1, 1, 1)', '1px');
        \\// Between two marks the root's ancestor chain changes: w2 moves
        \\// from under .b to deep under .c.
        \\document.querySelector('.c section div div').append($('w2'));
        \\for (const w of [$('w1'), $('w2'), $('w3')]) w.classList.remove('k');
        \\document.body.clientHeight;
        \\check('moved under .c', $('l2'), 'rgb(0, 0, 0)', '3px');
        \\check('deep under .a, again', $('l1'), 'rgb(0, 0, 0)', '1px');
    );
}

test "one update's shared ancestor filter holds each marked root's ancestors - deeper, shallower, across a shadow boundary, after a move" {
    try helpers.onFreshThread(sharedFilterAcrossSubtrees);
}

/// Two marked roots in one update, one just under the filter's threshold
/// (engine filtered_subtree_nodes: 64 nodes) and one just over: 31 and 32
/// children of an element and a text node each, with the root, 63 and 65
/// nodes. The one under is matched unfiltered, the one over through the
/// filter; their elements' styles are the same (Debug builds match every
/// rejected candidate too).
fn thresholdSidesAgree() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\window.mql = matchMedia('all');
        \\document.head.innerHTML = '<style>.w { transition: opacity 0.2s } .k { color: rgb(1, 1, 1) } .a i { margin-left: 1px } .zz i { margin-left: 9px } .a .w > i:nth-child(2n) { margin-right: 2px }</style>';
        \\document.body.innerHTML = '<div class="a"><div class="w" id="under">' + '<i>x</i>'.repeat(31) + '</div><div class="w" id="over">' + '<i>x</i>'.repeat(32) + '</div></div>';
        \\document.body.clientHeight;
    );
    const before = if (builtin.mode == .debug) try rejections(page) else 0;
    try page.run(
        \\document.getElementById('under').classList.add('k');
        \\document.getElementById('over').classList.add('k');
        \\document.body.clientHeight;
        \\const read = (id) => Array.from(document.getElementById(id).children).map((e) => { const s = getComputedStyle(e); return s.color + ' ' + s.marginLeft + ' ' + s.marginRight; });
        \\const under = read('under');
        \\const over = read('over');
        \\for (let i = 0; i < under.length; i++) if (under[i] !== over[i]) throw new Error('child ' + i + ': under ' + under[i] + ', over ' + over[i]);
        \\if (under[1] !== 'rgb(1, 1, 1) 1px 2px') throw new Error('child 1: ' + under[1]);
        \\if (over[31] !== 'rgb(1, 1, 1) 1px 2px') throw new Error('over child 31: ' + over[31]);
    );
    // The subtree over the threshold went through the filter: `.zz i` was
    // rejected for its 32 children.
    if (builtin.mode == .debug) try testing.expect((try rejections(page)) - before >= 32);
}

test "a marked subtree just under the filter's threshold and one just over it give their elements the same styles" {
    try helpers.onFreshThread(thresholdSidesAgree);
}
