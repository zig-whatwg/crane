//! Lane crt1 batch B (GH #61): Selection.modify keeps each inline formatting
//! context it lays out (src/html/execcommand/visible_position.zig Cache, owned
//! by the document's Selection) while nothing it read has changed, as Blink
//! keeps a block's InlineNodeData until the block needs its inlines collected
//! again. A character move on a 1,000-Text paragraph then costs what it costs
//! on a 10-Text one, and every change it read - a Text's data, a class, a
//! dynamic state, a style sheet, a node moved - gives the new answer.
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");
const harness = @import("editing4_harness.zig");

const caret_script =
    \\globalThis.where = (n, o) => (n.nodeType === 3 ? JSON.stringify(n.data) : n.localName + (n.id ? '#' + n.id : '')) + '@' + o;
    \\globalThis.caret = () => {
    \\  const s = getSelection();
    \\  if (!s.rangeCount) return 'none';
    \\  return where(s.focusNode, s.focusOffset);
    \\};
    \\globalThis.forwardFrom = (node, offset) => {
    \\  getSelection().collapse(node, offset);
    \\  getSelection().modify('move', 'forward', 'character');
    \\  return caret();
    \\};
;

// The per-call time of collapse + a character move at a Text boundary, on a
// paragraph of `n` Text nodes: the best of three runs of `calls` calls, after
// a warm-up (docs/lessons/debugging-a-cost-test-that-times-out-every-run-is-
// a-scaling-bug-measure-it-at-three-sizes.md).
const per_call_script =
    \\globalThis.perCall = (n, calls) => {
    \\  const p = document.createElement('p');
    \\  const nodes = [];
    \\  for (let i = 0; i < n; i++) { const t = document.createTextNode('selection text'); nodes.push(t); p.append(t); }
    \\  document.body.append(p);
    \\  const s = getSelection();
    \\  const step = i => { const k = i % (n - 1); s.collapse(nodes[k], nodes[k].length); s.modify('move', 'forward', 'character'); };
    \\  for (let i = 0; i < 5; i++) step(i);
    \\  let best = Infinity;
    \\  for (let trial = 0; trial < 3; trial++) {
    \\    const t0 = performance.now();
    \\    for (let i = 0; i < calls; i++) step(i);
    \\    best = Math.min(best, (performance.now() - t0) / calls);
    \\  }
    \\  s.removeAllRanges();
    \\  p.remove();
    \\  return best;
    \\};
;

fn characterMoveCostIsConstant() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(per_call_script);
    const small_text = try harness.evaluate(page, "String(perCall(10, 40))");
    defer std.testing.allocator.free(small_text);
    const large_text = try harness.evaluate(page, "String(perCall(1000, 40))");
    defer std.testing.allocator.free(large_text);
    const small = try std.fmt.parseFloat(f64, small_text);
    const large = try std.fmt.parseFloat(f64, large_text);
    // Linear in the paragraph (the whole context laid out again on every
    // call) is about 100 times the 10-Text cost here; constant is about 1.
    if (!(large < 5 * @max(small, 0.001))) {
        std.debug.print("per call: {d:.4} ms at 10 Text nodes, {d:.4} ms at 1,000\n", .{ small, large });
        return error.TestUnexpectedResult;
    }
}

test "a character move on a 1,000-Text paragraph costs what it costs on a 10-Text one" {
    try helpers.onFreshThread(characterMoveCostIsConstant);
}

fn textDataChangeIsSeen() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(caret_script);
    // "abc   def": the two spaces after the first collapse, so forward from
    // after the shown space lands before "d".
    try page.run("document.body.innerHTML = '<div contenteditable id=host>abc   def</div>'; host.focus();");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 4)", "\"abc   def\"@7");
    // The same Text with one space each side: nothing collapses.
    try page.run("host.firstChild.data = 'abc d ef';");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 4)", "\"abc d ef\"@5");
}

test "Selection.modify sees a Text's new data after an earlier move laid it out" {
    try helpers.onFreshThread(textDataChangeIsSeen);
}

fn classChangeIsSeen() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(caret_script);
    try page.run(
        \\document.head.innerHTML = '<style>.gone { display: none }</style>';
        \\document.body.innerHTML = '<div contenteditable id=host>ab<span id=s>cd</span>ef</div>'; host.focus();
    );
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"cd\"@1");
    // A class that takes the span's box away: its text holds no position.
    try page.run("s.className = 'gone';");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"ef\"@1");
}

test "Selection.modify sees a class change that takes a box away" {
    try helpers.onFreshThread(classChangeIsSeen);
}

fn dynamicStateChangeIsSeen() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(caret_script);
    // :defined is a dynamic state: defining the element moves no DOM tree
    // version, only the style its state reads.
    try page.run(
        \\document.head.innerHTML = '<style>x-crt1:not(:defined) { display: none }</style>';
        \\document.body.innerHTML = '<div contenteditable id=host>ab<x-crt1>cd</x-crt1>ef</div>'; host.focus();
    );
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"ef\"@1");
    try page.run("customElements.define('x-crt1', class extends HTMLElement {});");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"cd\"@1");
}

test "Selection.modify sees a dynamic state change that gives an element its box" {
    try helpers.onFreshThread(dynamicStateChangeIsSeen);
}

fn sheetChangeIsSeen() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(caret_script);
    try page.run(
        \\document.head.innerHTML = '<style></style>';
        \\document.body.innerHTML = '<div contenteditable id=host>abc   def</div>'; host.focus();
    );
    try harness.expectEval(page, "forwardFrom(host.firstChild, 4)", "\"abc   def\"@7");
    // A rule inserted through the CSSOM: no DOM mutation, a new sheet
    // generation. white-space: pre keeps every space.
    try page.run("document.styleSheets[0].insertRule('#host { white-space: pre }');");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 4)", "\"abc   def\"@5");
}

test "Selection.modify sees a style sheet change to white-space" {
    try helpers.onFreshThread(sheetChangeIsSeen);
}

fn removedAndReinsertedNodesAreSeen() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(caret_script);
    try page.run("document.body.innerHTML = '<div contenteditable id=host>ab<span id=s>cd</span>ef</div>'; host.focus();");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"cd\"@1");
    // The span removed and inserted again at the end.
    // (Held in a global: once removed, the span is no longer window.s.)
    try page.run("globalThis.span = s; span.remove(); host.append(span);");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"ef\"@1");
    // A Text removed, and a new one with other data inserted where it was.
    try page.run("const ef = host.childNodes[1]; host.insertBefore(document.createTextNode('gh'), ef); ef.remove();");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"gh\"@1");
    // And the span put back where it began.
    try page.run("host.insertBefore(span, host.childNodes[1]);");
    try harness.expectEval(page, "forwardFrom(host.firstChild, 2)", "\"cd\"@1");
}

test "Selection.modify sees nodes removed and inserted again" {
    try helpers.onFreshThread(removedAndReinsertedNodesAreSeen);
}
