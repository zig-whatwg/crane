//! CSS image and font selection at the rendering opportunity
//! (dom.style.resource_loading.renderingSteps): the CSS images of every
//! element whose flat-tree lineage has no display:none (the Q5 browser
//! majority), and the fonts rendered text uses (CSS Fonts 4 §5.2).
//!
//! GitHub #119 (lane pages2): after any DOM change, the next frame read the
//! styles of every element's and every text node's flat-tree ancestors again
//! - O(N x depth) a frame, 45-74% of the Browser thread on news pages. One
//! step now reads each style a bounded number of times; Blink and WebKit
//! select a style's images when that element's style is resolved (Blink
//! ElementStyleResources::LoadPendingResources, WebKit
//! Style::loadPendingResources), each element once.
//!
//! The second test is the exactness proof the shared answers need: seeded
//! trees of shadow roots (open and closed), slots with and without assigned
//! nodes, display none and contents, content-visibility hidden, textareas,
//! inputs and generated content, where every eligibility answer one step
//! gives must equal the answer of a fresh walk.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");
const resource_loading = dom.style.engine.resource_loading;

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

/// A CSS image and a font every element's selection considers.
const sheet =
    \\document.head.innerHTML = '<style>' +
    \\  '@font-face { font-family: F; src: url(data:font/woff2;base64,AAAA) }' +
    \\  'body { font-family: F, sans-serif }' +
    \\  '.bg { background-image: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==) }' +
    \\  '.gen::before { content: "g" } .gen::after { content: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==) }' +
    \\  '.none { display: none } .contents { display: contents } .skip { content-visibility: hidden }' +
    \\  '</style>';
;

fn oneChangeReadsEachStyleABoundedNumberOfTimes() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(sheet);
    // 3,000 elements in chains 20 deep, each with a text.
    try page.run(
        \\let parent = document.body;
        \\for (let i = 0; i < 3000; i++) {
        \\  const d = document.createElement('div');
        \\  if (i % 10 === 0) d.className = 'bg';
        \\  d.append('t' + i);
        \\  if (i % 20 === 0) parent = document.body;
        \\  parent.appendChild(d);
        \\  parent = d;
        \\}
    );
    try page.settle();
    // One element more: the next rendering step selects again.
    try page.run("document.body.appendChild(document.createElement('span')).textContent = 'x';");
    try page.settle();
    const reads = resource_loading.lastSelectionReadsForTest(documentOf(page)) orelse return error.NoSelection;
    // About 6,000 nodes: each element's style, its ::before and ::after, and
    // each text's parent - a few reads each, not one per ancestor.
    const nodes = 6_000;
    if (reads > 6 * nodes) std.debug.print("one step's selection read {d} styles for about {d} nodes\n", .{ reads, nodes });
    try testing.expect(reads <= 6 * nodes);
}

test "one rendering step's resource selection reads each style a bounded number of times, not once per descendant" {
    try helpers.onFreshThread(oneChangeReadsEachStyleABoundedNumberOfTimes);
}

fn seededTreesAgree() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(sheet);
    // A seeded tree: classes from the sheet, shadow roots (open and closed)
    // with slots, light children assigned or not, textareas, inputs, text.
    try page.run(
        \\globalThis.build = (seed) => {
        \\  let state = seed >>> 0;
        \\  const rand = (n) => { state = (Math.imul(state, 1664525) + 1013904223) >>> 0; return state % n; };
        \\  const classes = ['', '', '', 'bg', 'gen', 'none', 'contents', 'skip', 'bg gen', 'contents bg'];
        \\  const root = document.createElement('section');
        \\  document.body.replaceChildren(root);
        \\  const grow = (parent, depth) => {
        \\    const count = depth > 5 ? 0 : 1 + rand(4);
        \\    for (let i = 0; i < count; i++) {
        \\      const kind = rand(12);
        \\      if (kind === 0) { parent.append('text ' + depth); continue; }
        \\      if (kind === 1) { const t = document.createElement('textarea'); t.append('area'); parent.append(t); continue; }
        \\      if (kind === 2) { const input = document.createElement('input'); input.className = classes[rand(classes.length)]; parent.append(input); continue; }
        \\      const e = document.createElement(rand(3) === 0 ? 'span' : 'div');
        \\      e.className = classes[rand(classes.length)];
        \\      if (rand(5) === 0) e.slot = 's' + rand(2);
        \\      e.append('in ' + depth);
        \\      parent.append(e);
        \\      if (kind === 3 && !(parent instanceof ShadowRoot) && !e.shadowRoot) {
        \\        const shadow = e.attachShadow({ mode: rand(2) ? 'open' : 'closed' });
        \\        const slot = document.createElement('slot');
        \\        if (rand(2)) slot.name = 's' + rand(2);
        \\        slot.className = classes[rand(classes.length)];
        \\        slot.append('fallback');
        \\        shadow.append(slot);
        \\        grow(shadow, depth + 1);
        \\        grow(slot, depth + 1);
        \\      }
        \\      grow(e, depth + 1);
        \\    }
        \\  };
        \\  grow(root, 0);
        \\};
    );
    var seed: u32 = 1;
    while (seed <= 24) : (seed += 1) {
        var buffer: [32]u8 = undefined;
        try page.run(try std.fmt.bufPrint(&buffer, "build({d});", .{seed}));
        try page.settle();
        const checked = dom.style.engine.resourceEligibilityAgreesForTest(documentOf(page)) catch |err| {
            std.debug.print("seed {d}: the selection's eligibility differs from a fresh walk's\n", .{seed});
            return err;
        };
        try testing.expect(checked > 0);
    }
}

test "every eligibility answer of one selection equals a fresh walk's, over seeded shadow, slot and display trees" {
    try helpers.onFreshThread(seededTreesAgree);
}
