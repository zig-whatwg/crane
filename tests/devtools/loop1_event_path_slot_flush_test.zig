//! cdpd1 D4, the event-path half (lane loop1): building an event's path
//! through a child of a shadow host flushes that shadow tree's pending
//! `DOM.distributedNodesUpdated`, as Chrome does. Blink's
//! EventPath::CalculatePath asks `current->AssignedSlot()` of every child of
//! a shadow host on the path (third_party/blink/renderer/core/dom/events/
//! event_path.cc:113-118), and Node::AssignedSlot recalculates a dirty slot
//! assignment (flat_tree_traversal.cc:132, SlotAssignment::RecalcAssignment),
//! whose probe::DidPerformSlotDistribution sends the event (InspectorDOMAgent;
//! Chromium 461c62b66d7c). The slot reads' half is
//! tests/devtools/cdpd1_slot_read_flush_test.zig.

const std = @import("std");
const testing = std.testing;
const harness = @import("cdpd1_harness.zig");
const Harness = harness.Harness;
const page = harness.page;
const setUp = harness.setUp;
const expectEvents = harness.expectEvents;

test "an event dispatched at a shadow host's child flushes the host's pending distributedNodesUpdated before its listeners run" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, page, null);
    try h.run("document.getElementById('a').attachShadow({ mode: 'open' }).innerHTML = '<slot></slot>';");
    try h.settle();
    // #document 1, HTML 2, HEAD 3, BODY 4, DIV#a 5, SPAN 6, "x" 7, P#b 8,
    // ShadowRoot 9 -> requestChildNodes binds SLOT 10.
    _ = try h.call("DOM.requestChildNodes", "{\"nodeId\":9}");

    const from = h.seen.items.len;
    try h.run(
        \\const host = document.getElementById('a');
        \\const el = document.createElement('i');
        \\host.appendChild(el);
        \\el.addEventListener('ping', () => el.setAttribute('data-heard', '1'));
        \\el.dispatchEvent(new Event('ping'));
    );
    // The path is built before any listener runs: the slot's change arrives
    // first, then the listener's attribute change; the next rendering update
    // sends nothing again.
    try expectEvents(&h, from,
        \\childNodeInserted 5 6 I#11/0
        \\distributedNodesUpdated 10 [SPAN,I]
        \\attributeModified 11 data-heard=1
        \\
    );
    const after = h.seen.items.len;
    try h.settle();
    try expectEvents(&h, after, "");
}

test "a closed shadow root's pending distributedNodesUpdated is flushed by an event path too" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try setUp(&h, page, null);
    // A closed root: script cannot read it, the path still passes its slot
    // (Blink's AssignedSlot, unlike AssignedSlotForBinding, asks any root).
    try h.run("globalThis.root = document.getElementById('a').attachShadow({ mode: 'closed' }); root.innerHTML = '<slot></slot>';");
    try h.settle();
    _ = try h.call("DOM.requestChildNodes", "{\"nodeId\":9}");

    const from = h.seen.items.len;
    try h.run(
        \\const host = document.getElementById('a');
        \\const el = document.createElement('i');
        \\host.appendChild(el);
        \\el.addEventListener('ping', () => el.setAttribute('data-heard', '1'));
        \\el.dispatchEvent(new Event('ping'));
    );
    try expectEvents(&h, from,
        \\childNodeInserted 5 6 I#11/0
        \\distributedNodesUpdated 10 [SPAN,I]
        \\attributeModified 11 data-heard=1
        \\
    );
}
