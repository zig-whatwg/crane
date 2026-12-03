//! Lane docnet1 (queue 147): the own holds of a windowless Document - one
//! made without a browsing context (createHTMLDocument, DOMParser, new
//! Document(), createDocument, the template contents owner document).
//!
//! A Document's own state takes counted holds on nodes of its own tree, or
//! of subtrees removed from it: its editing undo history
//! (dom.editor_states), its top layer (popovers, modal dialogs, fullscreen
//! elements, the open dialogs list, the pending fullscreen events) and its
//! autofocus candidates. Those holds keep the document's tree, and through
//! it the document, alive - a cycle that only "destroy a document" breaks
//! (refcount_teardown.documentDereffed -> releaseOwnReferences, refcount
//! step 7b). A windowless document is never destroyed, so if it could take
//! one of those holds it would live until its agent's end.
//!
//! The measurement: each kind of windowless document runs every maker of
//! those holds that script has - the editing commands and undo, showModal,
//! show, an open attribute set before and after insertion, requestClose,
//! showPopover (auto and hint), the command invokers, requestFullscreen, an
//! autofocus control and focus() - and then:
//! - its own state holds no node (no undo step, no top-layer entry, no open
//!   dialog, no pending fullscreen event, no pointer target, no autofocus
//!   candidate), and its page's top document took no autofocus candidate;
//! - once script drops it, the counts free it (a hold of its own would keep
//!   it), and the Browser's end finds no node alive (refcount_teardown.
//!   agentEnded: an ERROR in a unit test).
//!
//! The template contents owner document is kept by the page document that
//! made it (refcount step 5i), so only its own state is read.
//!
//! WebKit's equal: Document::removedLastRef (Source/WebCore/dom/Document.cpp)
//! asserts the top layer empty once a document with no references left has
//! removed its children, and its autofocus candidates are weak and kept only
//! by a top document with a page (Document::appendAutofocusCandidate); the
//! editing undo stack is the page's (EditorClient), and a document's
//! UndoManager is emptied when it leaves its frame
//! (Document::willBeRemovedFromFrame).
//!
//! The measurement that led here (lane docnet1, chat2, 2026-12-03): every
//! maker refused - each needs a fully active document or a selection, which
//! only a document with a browsing context has - and the only trace any kind
//! kept was an EMPTY top-layer state (html.popover's show makes it before
//! its validity check), which holds nothing and goes with the document.
const h = @import("refcount_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");
const std = h.std;
const testing = h.testing;
const dom = h.dom;
const runtime = h.runtime;
const clock = @import("clock");

const DeferredTeardown = runtime.gc.DeferredTeardown;

fn queueOf(page: h.Page) *DeferredTeardown {
    return &page.browser.agent_host.deferred_teardown;
}

fn instanceOf(node: *dom.NodeBase) !*runtime.Instance {
    return @ptrCast(@alignCast(dom.instance_bridge.getInstance(node) orelse return error.NotANode));
}

/// Turns of the event loop - at least one - until the deferred teardown's
/// queue is empty (its slices run between tasks), with a deadline.
fn turnUntilEmpty(page: h.Page) !void {
    const queue = queueOf(page);
    const deadline = clock.monotonicMillis() + 60 * std.time.ms_per_s;
    _ = try page.browser.runEventLoopBlocking(20);
    while (!queue.isEmpty()) {
        if (clock.monotonicMillis() >= deadline) return error.TestConditionNeverCame;
        _ = try page.browser.runEventLoopBlocking(20);
    }
}

/// Every maker of a document's own holds that script has, run on the
/// windowless document `d`: what each answered, as JSON.
const makers_script =
    \\globalThis.tryEveryOwnHold = (d) => {
    \\  const out = {};
    \\  const el = (name) => d.createElementNS('http://www.w3.org/1999/xhtml', name);
    \\  const attempt = (name, f) => { try { out[name] = f(); } catch (e) { out[name] = e.name; } };
    \\  if (!d.documentElement) d.appendChild(el('html'));
    \\  let body = d.body;
    \\  if (!body) { body = el('body'); d.documentElement.appendChild(body); }
    \\  // Editing: a selection in an editing host, the commands, undo.
    \\  attempt('designMode', () => { d.designMode = 'on'; return d.designMode; });
    \\  body.setAttribute('contenteditable', 'true');
    \\  const p = el('p'); p.textContent = 'abc'; body.appendChild(p);
    \\  attempt('selection', () => { const s = d.getSelection(); if (s) s.collapse(p.firstChild, 1); return s === null ? 'null' : s.rangeCount; });
    \\  for (const [c, v] of [['insertText', 'x'], ['delete', ''], ['forwardDelete', ''], ['insertParagraph', ''], ['bold', ''], ['insertHTML', '<b>y</b>'], ['selectAll', '']]) attempt(c, () => d.execCommand(c, false, v));
    \\  attempt('undoEnabled', () => d.queryCommandEnabled('undo'));
    \\  attempt('undo', () => d.execCommand('undo'));
    \\  attempt('redo', () => d.execCommand('redo'));
    \\  // The top layer: modal and non-modal dialogs, the open attribute,
    \\  // popovers, the command invokers, fullscreen.
    \\  const modal = el('dialog'); modal.id = 'modal'; body.appendChild(modal);
    \\  attempt('showModal', () => { modal.showModal(); return 'no exception'; });
    \\  attempt('modalMatches', () => modal.matches(':modal'));
    \\  const shown = el('dialog'); shown.id = 'shown'; body.appendChild(shown);
    \\  attempt('show', () => { shown.show(); return shown.open; });
    \\  attempt('requestClose', () => { shown.requestClose('r'); return shown.open; });
    \\  const parsedOpen = el('dialog'); parsedOpen.setAttribute('open', ''); body.appendChild(parsedOpen);
    \\  const setOpen = el('dialog'); body.appendChild(setOpen); setOpen.setAttribute('open', '');
    \\  const auto = el('div'); auto.id = 'auto'; auto.setAttribute('popover', 'auto'); body.appendChild(auto);
    \\  attempt('showPopoverAuto', () => { auto.showPopover(); return 'no exception'; });
    \\  attempt('autoMatches', () => auto.matches(':popover-open'));
    \\  const hint = el('div'); hint.setAttribute('popover', 'hint'); body.appendChild(hint);
    \\  attempt('showPopoverHint', () => { hint.showPopover({ source: auto }); return 'no exception'; });
    \\  attempt('togglePopover', () => auto.togglePopover());
    \\  for (const [target, command] of [['modal', 'show-modal'], ['auto', 'show-popover'], ['shown', 'request-close']]) {
    \\    const button = el('button'); button.setAttribute('commandfor', target); button.setAttribute('command', command); body.appendChild(button);
    \\    attempt('command ' + command, () => { button.click(); return 'clicked'; });
    \\  }
    \\  const popoverButton = el('button'); popoverButton.setAttribute('popovertarget', 'auto'); body.appendChild(popoverButton);
    \\  attempt('popovertarget', () => { popoverButton.click(); return auto.matches(':popover-open'); });
    \\  const full = el('div'); body.appendChild(full);
    \\  attempt('requestFullscreen', () => { const pr = full.requestFullscreen(); pr.then(() => { out.fullscreenSettled = 'fulfilled'; }, (e) => { out.fullscreenSettled = e.name; }); return typeof pr; });
    \\  attempt('fullscreenElement', () => String(d.fullscreenElement));
    \\  // Autofocus and focus.
    \\  const control = el('input'); control.setAttribute('autofocus', ''); body.appendChild(control);
    \\  attempt('focus', () => { control.focus(); return d.activeElement === control; });
    \\  const area = el('textarea'); body.appendChild(area);
    \\  attempt('focusTextarea', () => { area.focus(); return d.activeElement === area; });
    \\  attempt('insertTextInControl', () => d.execCommand('insertText', false, 'z'));
    \\  // A removed subtree: what a hold of the document's own state on it
    \\  // would keep is a detached tree of the document (a foreign hold).
    \\  const removed = el('section'); removed.append(el('dialog'), el('input')); body.appendChild(removed); removed.remove();
    \\  return out;
    \\};
    \\globalThis.facts = (r) => JSON.stringify(r);
;

/// What a document's own state holds now - each is a counted hold on a node
/// of its tree or of a subtree removed from it.
const OwnHolds = struct {
    editor_state: bool = false,
    undo_holds_nodes: bool = false,
    top_layer_state: bool = false,
    top_layer_entries: usize = 0,
    open_dialogs: usize = 0,
    fullscreen_events: usize = 0,
    pointer_targets: usize = 0,
    autofocus_state: bool = false,
    autofocus_candidates: bool = false,

    fn of(document: *runtime.Instance) !OwnHolds {
        const internal = dom.document_internals.getInternal(document) orelse return error.NotADocument;
        var holds: OwnHolds = .{};
        if (internal.editor_state) |state| {
            holds.editor_state = true;
            holds.undo_holds_nodes = dom.editor_states.holdsNodes(state);
        }
        const shared = internal.interaction_state orelse return holds;
        if (shared.top_layer) |layer| {
            holds.top_layer_state = true;
            holds.top_layer_entries = layer.entries.items.len;
            holds.open_dialogs = layer.open_dialogs.items.len;
            holds.fullscreen_events = layer.fullscreen_events.items.len;
            for ([_]*const dom.node_holds.MemberHold{ &layer.pointerdown_target, &layer.hint_parent, &layer.dialog_pointerdown_target }) |hold| {
                if (hold.get() != null) holds.pointer_targets += 1;
            }
        }
        if (shared.autofocus) |state| {
            holds.autofocus_state = true;
            holds.autofocus_candidates = state.first != null;
        }
        return holds;
    }

    /// Whether any of them holds a node.
    fn holdsANode(self: OwnHolds) bool {
        return self.undo_holds_nodes or self.top_layer_entries != 0 or self.open_dialogs != 0 or
            self.fullscreen_events != 0 or self.pointer_targets != 0 or self.autofocus_candidates;
    }
};

const Kind = struct {
    name: []const u8,
    /// Script that makes the document.
    make: []const u8,
    /// Whether nothing but script keeps it (the template contents owner
    /// document is its page document's).
    script_only: bool = true,
};

const kinds = [_]Kind{
    .{ .name = "createHTMLDocument", .make = "document.implementation.createHTMLDocument('docnet1')" },
    .{ .name = "DOMParser text/html", .make = "new DOMParser().parseFromString('<!doctype html><title>docnet1</title><body></body>', 'text/html')" },
    .{ .name = "new Document()", .make = "new Document()" },
    .{ .name = "createDocument XHTML", .make = "document.implementation.createDocument('http://www.w3.org/1999/xhtml', 'html', null)" },
    .{ .name = "DOMParser XHTML", .make = "new DOMParser().parseFromString('<html xmlns=\"http://www.w3.org/1999/xhtml\"><body></body></html>', 'application/xhtml+xml')" },
    .{ .name = "template contents owner", .make = "document.createElement('template').content.ownerDocument", .script_only = false },
};

/// What a failure prints: what each maker answered, the document's own
/// state and its counts.
fn printFacts(kind: Kind, answers: []const u8, holds: OwnHolds, document: *dom.NodeBase) void {
    const internal = dom.document_internals.getInternal(instanceOf(document) catch return);
    std.debug.print("docnet1 [{s}] script: {s}\n", .{ kind.name, answers });
    std.debug.print("docnet1 [{s}] own state: {any}\n", .{ kind.name, holds });
    if (internal) |i| std.debug.print("docnet1 [{s}] counts: document {d}, subtree holds {d}, foreign holds {d}, foreign roots {d}, referencing nodes {d}\n", .{
        kind.name,
        dom.refcount.count(document),
        document.subtree_holds,
        i.refcounts.foreign_holds,
        i.refcounts.foreign_roots,
        i.refcounts.referencing_nodes,
    });
}

fn windowlessDocumentTakesNoOwnHold(kind: Kind) !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(makers_script);
    const make = try std.fmt.allocPrint(testing.allocator, "globalThis.d = {s}; globalThis.r = tryEveryOwnHold(d);", .{kind.make});
    defer testing.allocator.free(make);
    try page.run(make);
    // Pending work the makers queued (a toggle task, a promise reaction)
    // runs or is dropped.
    try loop_settle.settle(page.browser);
    const context = page.browser.current_context orelse return error.NoPage;
    const answers = try context.evaluateScriptToString("facts(r)", testing.allocator);
    defer testing.allocator.free(answers);
    const document = try page.node("d");
    const document_instance = try instanceOf(document);
    const holds = try OwnHolds.of(document_instance);
    // The page's own document is the top document autofocus candidates go to.
    const top = try OwnHolds.of(try instanceOf(try page.node("document")));

    if (holds.holdsANode() or top.autofocus_candidates) {
        printFacts(kind, answers, holds, document);
        std.debug.print("docnet1 [{s}]: a windowless document's own state holds a node (page document autofocus candidates: {})\n", .{ kind.name, top.autofocus_candidates });
        return error.WindowlessDocumentHoldsItsOwnNodes;
    }
    if (!kind.script_only) return;

    // Dropped by script, it is garbage: the counts free it.
    const generation = runtime.SlabAllocator.generationOf(document_instance);
    try page.run("d = null; r = null;");
    try page.collect();
    try turnUntilEmpty(page);
    try page.collect();
    try turnUntilEmpty(page);
    if (runtime.SlabAllocator.generationOf(document_instance) == generation) {
        printFacts(kind, answers, holds, document);
        std.debug.print("docnet1 [{s}]: the dropped windowless document is still alive (count {d}, subtree holds {d})\n", .{ kind.name, dom.refcount.count(document), document.subtree_holds });
        return error.WindowlessDocumentNotFreed;
    }
}

fn eachKind(comptime index: usize) fn () anyerror!void {
    return struct {
        fn run() anyerror!void {
            return windowlessDocumentTakesNoOwnHold(kinds[index]);
        }
    }.run;
}

test "a createHTMLDocument document takes no hold of its own on its nodes, and is freed once dropped" {
    try h.onFreshThread(eachKind(0));
}

test "a DOMParser text/html document takes no hold of its own on its nodes, and is freed once dropped" {
    try h.onFreshThread(eachKind(1));
}

test "a new Document() takes no hold of its own on its nodes, and is freed once dropped" {
    try h.onFreshThread(eachKind(2));
}

test "a createDocument XHTML document takes no hold of its own on its nodes, and is freed once dropped" {
    try h.onFreshThread(eachKind(3));
}

test "a DOMParser XHTML document takes no hold of its own on its nodes, and is freed once dropped" {
    try h.onFreshThread(eachKind(4));
}

test "the template contents owner document takes no hold of its own on its nodes" {
    try h.onFreshThread(eachKind(5));
}
