//! GitHub #119 ([ruling load119-12]): each rebuild of a document's active
//! style sheets sorted EVERY sheet owner into tree order (dom.style.engine
//! buildActive, sortTreeOrder), with a comparator that walks the sibling
//! list between two owners. With hundreds of <style> elements side by side in
//! <head> - an ad-heavy page's - one rebuild is O(n log n) comparisons of
//! O(n) steps each, and every sheet a script inserts brings another rebuild.
//! On techcrunch.com the sort was 10-12% of the window agent's thread in the
//! seconds before load (stop-sampled, wpt-results/lanes/load119/
//! tc-window-d55bb5dd9).
//!
//! Blink keeps its style sheet candidates in tree order as they are inserted
//! (StyleEngine's TreeOrderedList, core/dom/tree_ordered_list.cc: Add finds
//! the place of the new node; nothing is sorted when the active sheets are
//! collected). These tests count the steps of that bookkeeping (the style
//! engine's Rare `tree_order_steps`, debug builds: each comparison and each
//! sibling link walked) for a sheet inserted at each end of 300 siblings,
//! and pin the cascade and styleSheets order through insertions, moves,
//! removals, depth and shadow trees.
const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn orderSteps(page: helpers.Page) !usize {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return rare.tree_order_steps;
}

fn manySiblingSheets() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // 300 sheets side by side in <head>; a MediaQueryList gives the engine
    // its Rare state, where the steps are counted.
    try page.run(
        \\{
        \\  window.mql = matchMedia('all');
        \\  let html = '';
        \\  for (let i = 0; i < 300; i++) html += '<style>.s' + i + ' { margin-left: ' + (i % 7) + 'px; }</style>';
        \\  document.head.innerHTML = html;
        \\  document.body.innerHTML = '<div id="probe" class="p">x</div>';
        \\  getComputedStyle(document.getElementById('probe')).color;
        \\}
    );
    const before = try orderSteps(page);
    // One sheet at the front, one at the end, each followed by a style read
    // (a rebuild of the active sheets); the later sheet wins.
    try page.run(
        \\{
        \\  const probe = document.getElementById('probe');
        \\  const first = document.createElement('style');
        \\  first.textContent = '.p { color: rgb(1, 2, 3); }';
        \\  document.head.insertBefore(first, document.head.firstChild);
        \\  if (getComputedStyle(probe).color !== 'rgb(1, 2, 3)') throw new Error('front sheet: ' + getComputedStyle(probe).color);
        \\  const last = document.createElement('style');
        \\  last.textContent = '.p { color: rgb(4, 5, 6); }';
        \\  document.head.appendChild(last);
        \\  if (getComputedStyle(probe).color !== 'rgb(4, 5, 6)') throw new Error('end sheet: ' + getComputedStyle(probe).color);
        \\}
    );
    const steps = (try orderSteps(page)) - before;
    if (steps > 2400) std.debug.print("two sheets inserted among 300 siblings: {d} tree-order steps\n", .{steps});
    // Linear in the siblings for the front insertion, constant for the end
    // one - not a sort of every owner at each rebuild.
    try std.testing.expect(steps <= 2400);
}

test "a sheet inserted among 300 sibling sheets costs the tree-order bookkeeping linear work, not a sort of every owner at each rebuild" {
    try helpers.onFreshThread(manySiblingSheets);
}

fn cascadeFollowsTreeOrder() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\{
        \\  const color = (el) => getComputedStyle(el).color;
        \\  const expect = (what, got, want) => { if (got !== want) throw new Error(what + ': ' + got + ', expected ' + want); };
        \\  const sheet = (id, css) => { const s = document.createElement('style'); s.id = id; s.textContent = css; return s; };
        \\  document.head.innerHTML = '';
        \\  document.body.innerHTML = '<div id="t" class="p">t</div>';
        \\  const t = document.getElementById('t');
        \\  const a = sheet('a', '.p { color: rgb(1, 0, 0); }');
        \\  const b = sheet('b', '.p { color: rgb(2, 0, 0); }');
        \\  document.head.append(a, b);
        \\  expect('b after a', color(t), 'rgb(2, 0, 0)');
        \\  // A move: a after b.
        \\  document.head.appendChild(a);
        \\  expect('a moved after b', color(t), 'rgb(1, 0, 0)');
        \\  // An insertion at the front changes nothing.
        \\  const c = sheet('c', '.p { color: rgb(3, 0, 0); }');
        \\  document.head.insertBefore(c, document.head.firstChild);
        \\  expect('c at the front', color(t), 'rgb(1, 0, 0)');
        \\  // A sheet in <body>, after every <head> sheet, wins; removed, a wins again.
        \\  const d = sheet('d', '.p { color: rgb(4, 0, 0); }');
        \\  document.body.appendChild(d);
        \\  expect('d in body', color(t), 'rgb(4, 0, 0)');
        \\  d.remove();
        \\  expect('d removed', color(t), 'rgb(1, 0, 0)');
        \\  // document.styleSheets is in tree order.
        \\  expect('styleSheets', Array.from(document.styleSheets, (s) => s.ownerNode.id).join(','), 'c,b,a');
        \\  // Depth: a sheet two levels down, before a sibling sheet of its
        \\  // ancestor, comes first; its subtree moved to the end, it wins.
        \\  const deep = document.createElement('div');
        \\  deep.innerHTML = '<div><style id="e">.r { color: rgb(8, 0, 0); }</style></div>';
        \\  const r = document.createElement('span'); r.className = 'r';
        \\  document.body.append(deep, sheet('f', '.r { color: rgb(9, 0, 0); }'), r);
        \\  expect('f after the deep e', color(r), 'rgb(9, 0, 0)');
        \\  document.body.appendChild(deep);
        \\  expect('the deep e moved last', color(r), 'rgb(8, 0, 0)');
        \\  expect('styleSheets after the move', Array.from(document.styleSheets, (s) => s.ownerNode.id).join(','), 'c,b,a,f,e');
        \\  // A shadow tree's sheets are in its own tree order.
        \\  const host = document.createElement('div');
        \\  document.body.appendChild(host);
        \\  const root = host.attachShadow({ mode: 'open' });
        \\  root.innerHTML = '<style id="g">.q { color: rgb(5, 0, 0); }</style><span class="q">q</span>';
        \\  const q = root.querySelector('.q');
        \\  expect('shadow g', color(q), 'rgb(5, 0, 0)');
        \\  root.insertBefore(sheet('h', '.q { color: rgb(6, 0, 0); }'), root.firstChild);
        \\  expect('shadow h at the front', color(q), 'rgb(5, 0, 0)');
        \\  root.appendChild(sheet('i', '.q { color: rgb(7, 0, 0); }'));
        \\  expect('shadow i at the end', color(q), 'rgb(7, 0, 0)');
        \\  expect('shadow styleSheets', Array.from(root.styleSheets, (s) => s.ownerNode.id).join(','), 'h,g,i');
        \\  // The document's own order is untouched by the shadow tree's sheets.
        \\  expect('document styleSheets', Array.from(document.styleSheets, (s) => s.ownerNode.id).join(','), 'c,b,a,f,e');
        \\}
    );
}

test "the cascade and styleSheets follow tree order through insertions at each end, moves, removals, depth and shadow trees" {
    try helpers.onFreshThread(cascadeFollowsTreeOrder);
}
