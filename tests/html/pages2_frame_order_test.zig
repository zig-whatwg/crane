//! HTML 8.1.7.3 "update the rendering" step 2: the documents of one update
//! are sorted so that a document comes after its container document, and two
//! documents with the same container document come in the shadow-including
//! tree order of their navigable containers. Step 14 runs each document's
//! animation frame callbacks in that order, so the order the callbacks run
//! in shows it - frames in an open and in a closed shadow tree included: a
//! host's shadow tree comes before its light children (DOM "shadow-including
//! tree order", the shadow-including preorder, depth-first traversal).
//!
//! GitHub #119 (lane pages2): the comparison of two sibling frames walked the
//! whole container document from its root; it now compares their containers'
//! shadow-including ancestor chains (Blink's Node::compareDocumentPosition).
//! These pins hold the order across that change.
const std = @import("std");
const testing = std.testing;
const helpers = @import("edges_node_holders_helpers.zig");

fn shadowIncludingOrder() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.order = [];
        \\const frame = (name) => { const f = document.createElement('iframe'); f.name = name; return f; };
        \\globalThis.frames_ = [];
        \\const add = (parent, ...nodes) => { for (const n of nodes) { parent.append(n); if (n.localName === 'iframe') frames_.push(n); } };
        \\add(document.body, frame('a'));
        \\// An open shadow tree with a slot: its frames, then the host's
        \\// light child (assigned to the slot).
        \\const openHost = document.createElement('div');
        \\document.body.append(openHost);
        \\const openRoot = openHost.attachShadow({ mode: 'open' });
        \\add(openRoot, frame('open-1'), document.createElement('slot'), frame('open-2'));
        \\add(openHost, frame('light-of-open-host'));
        \\add(document.body, frame('b'));
        \\// A closed shadow tree, its frame deep in it.
        \\const closedHost = document.createElement('div');
        \\document.body.append(closedHost);
        \\const closedRoot = closedHost.attachShadow({ mode: 'closed' });
        \\const deep = document.createElement('section');
        \\closedRoot.append(document.createElement('p'), deep);
        \\add(deep.appendChild(document.createElement('div')), frame('closed-deep'));
        \\add(closedRoot, frame('closed-after'));
        \\// Inserted before frames already there: tree order, not insertion order.
        \\document.body.insertBefore(frame('first'), document.body.firstChild);
        \\frames_.unshift(document.body.firstChild);
        \\add(document.body, frame('last'));
    );
    try page.settle();
    try page.run(
        \\requestAnimationFrame(() => order.push('top'));
        \\for (const f of frames_) f.contentWindow.requestAnimationFrame(() => order.push(f.name));
    );
    try page.settle();
    const got = try page.evaluate("order.join(',')");
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("top,first,a,open-1,open-2,light-of-open-host,b,closed-deep,closed-after,last", got);
}

test "one update runs its documents' animation frame callbacks in their containers' shadow-including tree order" {
    try helpers.onFreshThread(shadowIncludingOrder);
}

fn nestedFrames() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // A frame's frames come after it and before its next sibling's: each
    // document after its container document, siblings in tree order.
    try page.run(
        \\globalThis.order = [];
        \\const outer = document.body.appendChild(document.createElement('iframe'));
        \\outer.name = 'outer';
        \\const inner2 = outer.contentDocument.body.appendChild(outer.contentDocument.createElement('iframe'));
        \\inner2.name = 'inner-2';
        \\const inner1 = outer.contentDocument.createElement('iframe');
        \\inner1.name = 'inner-1';
        \\outer.contentDocument.body.insertBefore(inner1, inner2);
        \\const next = document.body.appendChild(document.createElement('iframe'));
        \\next.name = 'next';
        \\globalThis.frames_ = [next, inner2, outer, inner1];
    );
    try page.settle();
    try page.run(
        \\for (const f of frames_) f.contentWindow.requestAnimationFrame(() => order.push(f.name));
        \\requestAnimationFrame(() => order.push('top'));
    );
    try page.settle();
    const got = try page.evaluate("order.join(',')");
    defer testing.allocator.free(got);
    // The rules: outer and next after top, inner-1 and inner-2 after outer,
    // and each pair of siblings in tree order. HTML leaves next's place
    // relative to outer's frames open ("sorted arbitrarily except"); Crane
    // compares where their ancestors part, so a frame's documents come
    // before its next sibling's.
    try testing.expectEqualStrings("top,outer,inner-1,inner-2,next", got);
}

test "a frame's documents come after it, in their containers' tree order" {
    try helpers.onFreshThread(nestedFrames);
}
