//! GitHub #119 ([rulings load119-6, -8]): window.length and window[i] read
//! a Window's document-tree child navigables (HTML 7.3.3), and Crane found
//! them by walking the whole document for navigable containers on every
//! call (dom.navigables.collectContainers), then putting them in the order
//! the navigable's children were inserted. Ad code reads window.length and
//! frames[i] often - on theguardian.com, 2.7% of the window agent's thread
//! between 2 and 16 s went to that walk (wpt-results/lanes/load119/
//! profile-eb082bcb9). The list is the navigable's children, in insertion
//! order, whose containers are in the document tree: Blink's
//! DOMWindow::length() reads FrameTree::ScopedChildCount(), its scoped
//! children counted, never a DOM walk.
//!
//! These tests pin the list and its order in the cases where a container
//! leaves the document tree or comes back - a move within the document,
//! into a shadow root, a removal, a container in a disconnected subtree -
//! with the answers Crane gave by the walk (run first at main 719015d99's
//! successor eb082bcb9, before the change).
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

fn listMatchesTheChildren() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\const check = (what, frames) => {
        \\  if (window.length !== frames.length) throw new Error(what + ': length ' + window.length + ', expected ' + frames.length);
        \\  for (let i = 0; i < frames.length; i++) {
        \\    if (window[i] !== frames[i].contentWindow) throw new Error(what + ': window[' + i + '] is not ' + (frames[i].id || 'the frame'));
        \\  }
        \\  if (window[frames.length] !== undefined) throw new Error(what + ': window[' + frames.length + '] is defined');
        \\};
        \\const mk = (id) => { const f = document.createElement('iframe'); f.id = id; return f; };
        \\const a = mk('a'), b = mk('b'), c = mk('c');
        \\const wrap = document.createElement('div'); document.body.appendChild(wrap);
        \\wrap.appendChild(a); document.body.appendChild(b); document.body.insertBefore(c, wrap);
        \\// In insertion order, not tree order: c is first in the tree, inserted last.
        \\check('three inserted', [a, b, c]);
        \\// A move removes and inserts again: a new navigable, now the last child.
        \\document.body.appendChild(a);
        \\check('a moved to the end', [b, c, a]);
        \\// Into a shadow root: connected, but not in the document tree.
        \\const host = document.createElement('div'); document.body.appendChild(host);
        \\host.attachShadow({ mode: 'open' }).appendChild(b);
        \\if (!b.isConnected || !b.contentWindow) throw new Error('b in the shadow root has no navigable');
        \\check('b moved into a shadow root', [c, a]);
        \\// Removed: its navigable is gone.
        \\c.remove();
        \\check('c removed', [a]);
        \\// A container in a subtree never connected has no navigable.
        \\const loose = document.createElement('div'); loose.appendChild(mk('d'));
        \\check('a frame in a disconnected subtree', [a]);
        \\// Back out of the shadow root into the document: a new child again.
        \\document.body.appendChild(b);
        \\check('b back in the document', [a, b]);
        \\// A nested document's frames are its own Window's, not this one's.
        \\a.contentDocument.body.appendChild(a.contentDocument.createElement('iframe'));
        \\check('a frame inside a', [a, b]);
        \\if (a.contentWindow.length !== 1) throw new Error("a's own length: " + a.contentWindow.length);
    );
}

test "window.length and window[i] list the document-tree child navigables in insertion order through moves, shadow roots and removals" {
    try helpers.onFreshThread(listMatchesTheChildren);
}
