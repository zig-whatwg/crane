//! Lane docfree1 (queue 142): a node's document outlives the node - the rule
//! `Node.liveOwnerDocument`'s net stands under ("a node keeps its document").
//! The net's warning, "a node's document was freed while the node named it",
//! came 186 times from 68 files of a full bug-finding sweep (lane isoedge1's
//! A/B, 2026-12-02). A trace of each Document's free and of the read names
//! three owners, one test each:
//!
//! - A tree's last hold ending re-checks its document before it settles the
//!   tree itself (dom.refcount: `adjustForeign` -> `documentLowered` comes
//!   before `lowered(tree_root)`), so the deferred teardown queue held
//!   [document, tree] and freed the document first.
//! - A host torn down with its document lets its shadow root go as a root of
//!   its own (dom.shadow_hosts.hostDestroyed -> refcount.hostGone), queued
//!   behind the document being freed.
//! - A document's own teardown freed its template contents owner document
//!   outright (Document.deinitOwn), before the document's tree - whose
//!   templates' contents name it - and whatever held a node of it (decision
//!   D6: a held detached node keeps its document). The test pins the held
//!   node; the tree's contents are the WPT files' case (one item: no slice
//!   between them to look in).
//!
//! The read that found them is the teardown of an HTMLScriptElement or an
//! HTMLLinkElement (dom.document_rendering.unblock -> Node.ownerDocument).
//!
//! WebKit keeps a Document while any node names it: every node but a
//! document counts in its document's referencing-node count from its
//! construction to its destruction (Source/WebCore/dom/Node.cpp, Node::Node
//! and Node::~Node: "This may destroy the document"), and the Document is
//! deleted only once that count and its reference count are both zero
//! (Document.h, Document::decrementReferencingNodeCount; Document.cpp,
//! Document::removedLastRef). A host drops its shadow root in its destructor
//! (Element.cpp, Element::~Element -> removeShadowRoot), so an unreferenced
//! shadow tree dies with its host. Blink traces each node's tree scope
//! (Node::Trace visits tree_scope_): no document is swept while a node names
//! it.
//!
//! Each test runs on std.testing.allocator in a Debug build, whose Browsers
//! poison a released node's state (runtime.BrowserScope.poisonsReleasedNodes).
const h = @import("refcount_holders_helpers.zig");
const std = h.std;
const testing = h.testing;
const dom = h.dom;
const runtime = h.runtime;
const clock = @import("clock");
const interfaces = @import("interfaces");

const DeferredTeardown = runtime.gc.DeferredTeardown;

fn queueOf(page: h.Page) *DeferredTeardown {
    return &page.browser.agent_host.deferred_teardown;
}

fn instanceOf(node: *dom.NodeBase) !*runtime.Instance {
    return @ptrCast(@alignCast(dom.instance_bridge.getInstance(node) orelse return error.NotANode));
}

/// Turns of the event loop - at least one - until the deferred teardown's
/// queue is empty (its slices run between tasks; how many turns that takes
/// is the host's load, so the wait is on the queue, with a deadline).
fn turnUntilEmpty(page: h.Page) !void {
    const queue = queueOf(page);
    const deadline = clock.monotonicMillis() + 60 * std.time.ms_per_s;
    _ = try page.browser.runEventLoopBlocking(20);
    while (!queue.isEmpty()) {
        if (clock.monotonicMillis() >= deadline) return error.TestConditionNeverCame;
        _ = try page.browser.runEventLoopBlocking(20);
    }
}

/// An instance and the slab generation it had when it was read: alive while
/// its slot still carries it. Reading it holds nothing.
const Seen = struct {
    instance: *runtime.Instance,
    generation: u64,

    fn of(node: *dom.NodeBase) !Seen {
        const instance = try instanceOf(node);
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }

    fn alive(self: Seen) bool {
        return runtime.SlabAllocator.generationOf(self.instance) == self.generation;
    }
};

/// Run the deferred teardown queue one slice at a time until `node` and
/// `document` are both freed. While the node lives, its document must.
fn expectDocumentOutlives(page: h.Page, node: Seen, document: Seen) !void {
    const queue = queueOf(page);
    var slices: usize = 0;
    while (true) {
        const node_alive = node.alive();
        const document_alive = document.alive();
        if (node_alive and !document_alive) {
            std.debug.print("after {d} slice(s) the document was freed while a node that names it lived\n", .{slices});
            return error.DocumentFreedBeforeItsNode;
        }
        if (!node_alive and !document_alive) return;
        // Both are garbage: the queue frees both.
        if (queue.isEmpty()) return error.GarbageNotQueued;
        _ = queue.runSlice(1);
        slices += 1;
        if (slices > 10_000) return error.QueueNeverEmptied;
    }
}

/// A windowless document and a detached script element of it, each kept
/// only by a native hold. The document's hold ends first - its held detached
/// element still keeps it (decision D6) - then the element's: the element's
/// tree and its document are garbage at the same moment.
fn aDocumentOutlivesItsDetachedTree() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run("globalThis.d = document.implementation.createHTMLDocument('docfree1'); globalThis.s = d.createElement('script');");
    const document = try page.node("d");
    const element = try page.node("s");
    dom.refcount.holderRef(document);
    dom.refcount.holderRef(element);
    try page.run("d = null; s = null;");
    try page.collect();
    try turnUntilEmpty(page);
    const document_seen = try Seen.of(document);
    const element_seen = try Seen.of(element);

    dom.refcount.holderDeref(document);
    // D6: the held detached element keeps its document.
    try testing.expect(!document.rc_flags.garbage);
    try testing.expect(document_seen.alive());
    dom.refcount.holderDeref(element);
    try expectDocumentOutlives(page, element_seen, document_seen);
}

test "a garbage document is freed after the detached tree of it that went garbage with it" {
    try h.onFreshThread(aDocumentOutlivesItsDetachedTree);
}

/// A windowless document with a shadow host in its tree, kept only by a
/// native hold; nothing holds the shadow tree. The hold ends: the document's
/// tree - the host's shadow tree with it - is garbage.
fn aShadowTreeGoesWithItsHostBeforeItsDocument() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.d = document.implementation.createHTMLDocument('docfree1');
        \\d.body.appendChild(d.createElement('div')).attachShadow({ mode: 'open' }).innerHTML = '<script></script>';
    );
    const document = try page.node("d");
    const shadow_child = try Seen.of(try page.node("d.body.firstChild.shadowRoot.firstChild"));
    dom.refcount.holderRef(document);
    try page.run("d = null;");
    try page.collect();
    try turnUntilEmpty(page);
    const document_seen = try Seen.of(document);
    try testing.expect(shadow_child.alive());

    dom.refcount.holderDeref(document);
    try expectDocumentOutlives(page, shadow_child, document_seen);
}

test "a host's shadow tree is freed before the document they name" {
    try h.onFreshThread(aShadowTreeGoesWithItsHostBeforeItsDocument);
}

/// A node removed from a template's contents names the template contents
/// owner document (HTML 4.12.3 "appropriate template contents owner
/// document"; the removal leaves it there), whatever becomes of the document
/// whose template it was. Kept by a native hold - a counted holder, which
/// decision D6 says keeps its document - it outlives that document's
/// teardown, and so must its own document. (Script's hold is a wrapper, whose
/// traced edge to its document already keeps that document's wrapper.)
fn aHeldTemplateContentNodeKeepsItsDocument() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.d = document.implementation.createHTMLDocument('docfree1');
        \\d.body.innerHTML = '<template><script></script></template>';
        \\globalThis.kept = d.querySelector('template').content.firstChild;
        \\kept.remove();
    );
    const document = try page.node("d");
    const kept = try page.node("kept");
    dom.refcount.holderRef(document);
    dom.refcount.holderRef(kept);
    try page.run("d = null; kept = null;");
    try page.collect();
    try turnUntilEmpty(page);
    const document_seen = try Seen.of(document);
    const kept_seen = try Seen.of(kept);
    const owner = kept.documentInstance() orelse return error.NoNodeDocument;
    const owner_seen: Seen = .{ .instance = owner, .generation = runtime.SlabAllocator.generationOf(owner) };
    try testing.expect(owner != document_seen.instance);
    try testing.expect(kept.documentIsLive());

    // The template's document goes: nothing holds it or a node of it.
    dom.refcount.holderDeref(document);
    const queue = queueOf(page);
    var slices: usize = 0;
    while (document_seen.alive()) {
        if (queue.isEmpty()) return error.GarbageNotQueued;
        _ = queue.runSlice(1);
        slices += 1;
        if (slices > 10_000) return error.QueueNeverEmptied;
    }
    // The held node lives, and so does its document.
    try testing.expect(kept_seen.alive());
    if (!owner_seen.alive()) {
        std.debug.print("the template contents owner document went with the document that made it, while a held node named it\n", .{});
        return error.DocumentFreedBeforeItsNode;
    }

    dom.refcount.holderDeref(kept);
    try expectDocumentOutlives(page, kept_seen, owner_seen);
}

test "a held node of a template's contents keeps the template contents owner document" {
    try h.onFreshThread(aHeldTemplateContentNodeKeepsItsDocument);
}

/// A document whose own state holds a detached tree of it - its editing undo
/// history keeps what a delete removed (dom.editor_states) - is still freed
/// once its browsing context is gone: the destroyed document lets its own
/// references go (refcount_teardown.documentDereffed -> releaseOwnReferences),
/// the tree is freed, and then the document. A document that waits for its
/// detached trees (`DocumentCounts.foreign_roots`) must be re-checked when
/// the last of them goes, or it would wait for good: the cycle check of the
/// integrator's ruling docfree1-1.
fn aDocumentWhoseUndoHistoryHoldsItsRemovedTreeIsFreed() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.f = document.createElement('iframe');
        \\document.body.append(f);
        \\globalThis.d = f.contentDocument;
        \\d.designMode = 'on';
        \\d.body.innerHTML = 'a<b>removed</b>c';
        \\globalThis.removed = d.body.childNodes[1];
        \\{
        \\  const range = d.createRange();
        \\  range.selectNode(removed);
        \\  d.getSelection().removeAllRanges();
        \\  d.getSelection().addRange(range);
        \\}
        \\if (!d.execCommand('delete')) throw new Error('delete did nothing');
        \\if (removed.parentNode !== null) throw new Error('the element is still in the document: ' + d.body.innerHTML);
    );
    const document = try Seen.of(try page.node("d"));
    const removed_base = try page.node("removed");
    const removed = try Seen.of(removed_base);
    try page.run("removed = null;");
    try page.collect();
    try turnUntilEmpty(page);
    // The undo history holds the removed tree: a held detached tree of the
    // document (a foreign hold, decision D6).
    if (!removed.alive()) {
        std.debug.print("cycle check: RemovedTreeNotKeptByTheUndoHistory\n", .{});
        return error.RemovedTreeNotKeptByTheUndoHistory;
    }
    if (!dom.refcount.isHeld(removed_base)) {
        std.debug.print("cycle check: RemovedTreeNotHeld\n", .{});
        return error.RemovedTreeNotHeld;
    }

    try page.run("f.remove(); f = null; d = null;");
    for (0..3) |_| {
        try page.collect();
        try turnUntilEmpty(page);
    }
    if (removed.alive()) {
        std.debug.print("cycle check: RemovedTreeNeverFreed (its document {s})\n", .{if (document.alive()) "alive" else "freed"});
        return error.RemovedTreeNeverFreed;
    }
    if (document.alive()) {
        std.debug.print("cycle check: DocumentNeverFreed\n", .{});
        return error.DocumentNeverFreed;
    }
}

test "a document whose undo history holds a detached tree of it is still freed" {
    try h.onFreshThread(aDocumentWhoseUndoHistoryHoldsItsRemovedTreeIsFreed);
}

/// The counts of the Document whose NodeBase is `document`.
fn countsOf(document: *dom.NodeBase) !*dom.refcount.DocumentCounts {
    return dom.refcount.documentCounts(try instanceOf(document)) orelse error.NoCounts;
}

fn memoryOf(page: h.Page) *runtime.gc.ExternalMemory {
    return &page.browser.scope.dom_memory;
}

/// A windowless document and a detached script element of it, each held
/// only natively; their holds end in the failing order, so the queue holds
/// [document, tree] (refcount re-checks the document first). Returns both,
/// seen, with exactly those two items queued.
const WaitingPair = struct {
    document: *dom.NodeBase,
    element: *dom.NodeBase,
    document_seen: Seen,
    element_seen: Seen,

    fn make(page: h.Page) !WaitingPair {
        try page.run("globalThis.d = document.implementation.createHTMLDocument('docfree1'); globalThis.s = d.createElement('script');");
        const document = try page.node("d");
        const element = try page.node("s");
        dom.refcount.holderRef(document);
        dom.refcount.holderRef(element);
        try page.run("d = null; s = null;");
        try page.collect();
        try turnUntilEmpty(page);
        const pair: WaitingPair = .{
            .document = document,
            .element = element,
            .document_seen = try Seen.of(document),
            .element_seen = try Seen.of(element),
        };
        dom.refcount.holderDeref(document);
        dom.refcount.holderDeref(element);
        const queue = queueOf(page);
        if (queue.count != 2) {
            std.debug.print("queued {d} items, expected the document and its tree\n", .{queue.count});
            return error.UnexpectedQueue;
        }
        try testing.expect(document.rc_flags.garbage);
        try testing.expect(element.rc_flags.garbage);
        return pair;
    }

    /// The document's slice comes first: it leaves the queue unfreed, still
    /// garbage, marked to be queued again; its tree is still queued.
    fn documentSliceWaits(self: WaitingPair, page: h.Page) !void {
        const queue = queueOf(page);
        _ = queue.runSlice(1);
        try testing.expect(self.document_seen.alive());
        try testing.expect(self.element_seen.alive());
        try testing.expect(self.document.rc_flags.garbage);
        const counts = try countsOf(self.document);
        try testing.expect(counts.awaiting_trees);
        try testing.expectEqual(@as(u32, 1), counts.foreign_roots);
        try testing.expectEqual(@as(usize, 1), queue.count);
    }
};

/// The requeue path: the document's slice waits for its tree, the tree's
/// free queues the document again, and the next slice frees it. Nothing is
/// left dying or predicted in the figure.
fn aWaitingDocumentIsQueuedAgainByItsLastTreesFree() !void {
    const page = try h.Page.open();
    defer page.close();
    const pair = try WaitingPair.make(page);
    try pair.documentSliceWaits(page);

    const queue = queueOf(page);
    // The tree's slice: freed, and the document queued again.
    _ = queue.runSlice(1);
    try testing.expect(!pair.element_seen.alive());
    try testing.expect(pair.document_seen.alive());
    try testing.expect(pair.document.rc_flags.garbage);
    {
        const counts = try countsOf(pair.document);
        try testing.expect(!counts.awaiting_trees);
        try testing.expectEqual(@as(u32, 0), counts.foreign_roots);
    }
    try testing.expectEqual(@as(usize, 1), queue.count);
    // The next slice frees it.
    _ = queue.runSlice(1);
    try testing.expect(!pair.document_seen.alive());
    try testing.expect(queue.isEmpty());
    try testing.expectEqual(@as(usize, 0), memoryOf(page).dying);
    try testing.expectEqual(@as(usize, 0), memoryOf(page).predicted);
}

test "a garbage document waiting for its detached tree is queued again by that tree's free, and freed in the next slice" {
    try h.onFreshThread(aWaitingDocumentIsQueuedAgainByItsLastTreesFree);
}

/// The same wait, ended by adoption: the waiting tree is adopted into
/// another document (DOM "adopt"), so it no longer names the waiting one,
/// which is queued again and freed; the tree, its own garbage item, goes
/// after, naming its new document - which lives.
fn aWaitingDocumentIsQueuedAgainWhenItsTreeIsAdoptedOut() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run("globalThis.other = document.implementation.createHTMLDocument('other');");
    const other = try page.node("other");
    const other_seen = try Seen.of(other);
    dom.refcount.holderRef(other);
    defer dom.refcount.holderDeref(other);
    try page.run("other = null;");
    const pair = try WaitingPair.make(page);
    try pair.documentSliceWaits(page);

    // Adopt the waiting tree's root into the other document.
    const adopted = try interfaces.Document.call_adoptNode(try instanceOf(other), pair.element_seen.instance);
    try testing.expect(adopted == pair.element_seen.instance);
    try testing.expect(pair.element.documentBase() == other);
    {
        const counts = try countsOf(pair.document);
        try testing.expect(!counts.awaiting_trees);
        try testing.expectEqual(@as(u32, 0), counts.foreign_roots);
    }
    try testing.expect(pair.document.rc_flags.garbage);

    // Every queued item runs: the document is freed; the adopted tree too,
    // garbage still (nothing holds it), after or before - it names the
    // other document now.
    const queue = queueOf(page);
    var slices: usize = 0;
    while (!queue.isEmpty()) {
        _ = queue.runSlice(1);
        slices += 1;
        if (slices > 100) return error.QueueNeverEmptied;
    }
    try testing.expect(!pair.document_seen.alive());
    try testing.expect(!pair.element_seen.alive());
    try testing.expect(other_seen.alive());
    try testing.expectEqual(@as(usize, 0), memoryOf(page).dying);
    try testing.expectEqual(@as(usize, 0), memoryOf(page).predicted);
}

test "a garbage document waiting for its detached tree is queued again when that tree is adopted into another document" {
    try h.onFreshThread(aWaitingDocumentIsQueuedAgainWhenItsTreeIsAdoptedOut);
}
