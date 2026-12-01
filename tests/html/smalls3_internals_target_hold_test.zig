//! A CustomStateSet and an ElementInternals name their element through a
//! counted hold (dom.node_holds.RefHold), never a bare pointer (src/AGENTS.md
//! "DOM lifetime"; lane smalls3 item 1, ruling smalls3-1).
//!
//! Script keeps the element through the traced edge each draws from its
//! wrapper (engine.traceChildChecked "targetElement"), as Blink's
//! CustomStateSet and ElementInternals trace their `Member<Element>`
//! (Chromium core/html/custom/custom_state_set.h `element_`,
//! element_internals.h `target_`). The native link they read for
//! invalidation and for the internals' steps is the hold: a counted
//! reference while it holds, and a node freed under it - the Browser's final
//! sweep releases an orphan's NodeBase with its slab generation still live -
//! reads as gone (`Hold.get`: the generation AND the teardown-begun flag).
//! The generation check alone, which both used, passed such a node.
//!
//! Run under std.testing.allocator.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");
const onFreshThread = helpers.onFreshThread;

/// The final sweep's probe: a sweep the test adds after the Document's
/// (`teardown_sweeps.withSweepForTest`), which runs once the `.nodes` sweep
/// released every orphan's NodeBase and before the Browser's slab goes - the
/// one window in which a node is freed while its generation still reads
/// live. The internals and its states live in an engine-free context of the
/// test's own, so no realm's end takes them first; they are let go here,
/// inside the Browser whose slab their holds read.
const SweptProbe = struct {
    var internals: ?*runtime.Instance = null;
    var ran: bool = false;
    var shadow_read: ?anyerror!?*runtime.Instance = null;

    fn sweep(_: *runtime.BrowserScope) void {
        ran = true;
        const owner = internals orelse return;
        // An internals step that reads its target: the target is gone.
        shadow_read = interfaces.ElementInternals.get_shadowRoot(owner);
        // A states change asks for the target's style invalidation
        // (CustomStateSet.statesChanged): the target is gone, so nothing of
        // it is read.
        if (interfaces.ElementInternals.get_states(owner)) |states| {
            if (interfaces.CustomStateSet.setlikeEntries(states)) |entries| entries.append("after-the-sweep") catch {};
        } else |_| {}
        // The internals owns its states here (no engine: no edge); both let
        // go of their holds, which forget a node freed under them.
        runtime.Instance.deinit(owner);
        internals = null;
    }
};

fn targetReleasedByTheFinalSweep() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    // The holds keep their node past every realm's end on purpose: the final
    // sweep is what this tests.
    dom.refcount_teardown.allowLiveNodesAtAgentEnd(&browser.agent_host.deferred_teardown, "an engine-free internals holds an orphan past the realms' end, which is what this tests");
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    const document = page.document_instance orelse return error.NoDocument;

    // The standalone runtime for the engine-free context (its scope is the
    // test's, not the Browser's).
    runtime.initializeRuntime(testing.allocator);
    defer runtime.deinitializeRuntime();
    var context = try runtime.ContextData.init(testing.allocator, .{});
    defer context.deinit();

    // An element made natively and never inserted or wrapped: an orphan only
    // the final registry sweep frees.
    const orphan = try interfaces.Document.call_createElement(document, runtime.DOMString.initInterned("section"), .{ .was_passed = false, .value = undefined });
    const internals = try interfaces.ElementInternals.init(testing.allocator, &context);
    var internals_owned = true;
    defer if (internals_owned) runtime.Instance.deinit(internals);
    try dom.custom_elements.setInternalsTarget(internals, orphan);
    const states = try interfaces.ElementInternals.get_states(internals);
    const entries = interfaces.CustomStateSet.setlikeEntries(states) orelse return error.NoEntries;
    try entries.append("before-the-sweep");
    try testing.expectEqual(@as(?*runtime.Instance, null), try interfaces.ElementInternals.get_shadowRoot(internals));

    SweptProbe.internals = internals;
    internals_owned = false;
    const probe = dom.teardown_sweeps.withSweepForTest(.documents, &SweptProbe.sweep);
    defer probe.restore();
    browser_alive = false;
    browser.deinit();

    try testing.expect(SweptProbe.ran);
    try testing.expect(SweptProbe.internals == null);
    const read = SweptProbe.shadow_read orelse return error.NotRead;
    // Gone: never a read of the released element.
    try testing.expectError(error.InvalidStateError, read);
}

test "an ElementInternals and its CustomStateSet read an element the final sweep released as gone" {
    try onFreshThread(targetReleasedByTheFinalSweep);
}

fn setsAndInternalsKeepTheirElementForScript() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\class Face extends HTMLElement {
        \\  static formAssociated = true;
        \\  constructor() { super(); this.internals = this.attachInternals(); this.internals.states.add('on'); }
        \\}
        \\customElements.define('smalls3-face', Face);
        \\// Script keeps only the states set and the internals of an element
        \\// it lets go of, in a detached tree and in a removed frame.
        \\globalThis.kept = (() => {
        \\  const root = document.createElement('div');
        \\  const face = root.appendChild(new Face());
        \\  return { states: face.internals.states, internals: face.internals };
        \\})();
        \\const frame = document.body.appendChild(document.createElement('iframe'));
        \\frame.contentWindow.eval(`
        \\  class Face extends HTMLElement {
        \\    static formAssociated = true;
        \\    constructor() { super(); this.internals = this.attachInternals(); this.internals.states.add('framed'); }
        \\  }
        \\  customElements.define('smalls3-frame-face', Face);
        \\  window.face = document.body.appendChild(new Face());
        \\`);
        \\globalThis.framed = { states: frame.contentWindow.face.internals.states, internals: frame.contentWindow.face.internals };
        \\frame.remove();
    );
    try page.turn();
    try page.run(
        \\collectNow();
        \\for (const held of [kept, framed]) {
        \\  held.states.add('later');
        \\  if (!held.states.has('later')) throw new Error('a states set lost an add');
        \\  held.states.delete('later');
        \\  held.states.clear();
        \\  if (held.internals.states !== held.states) throw new Error('internals.states is not the same object');
        \\  if (held.internals.shadowRoot !== null) throw new Error('shadowRoot');
        \\  if (held.internals.form !== null) throw new Error('form');
        \\}
    );
}

test "script holding a states set or an internals keeps its element, in a detached tree and out of a removed frame" {
    try onFreshThread(setsAndInternalsKeepTheirElementForScript);
}

fn droppedElementsFreeWithTheirSetsAndInternals() !void {
    // The element keeps its internals and states by edges, and they keep it
    // by counted holds and edges: script letting go of all of them must free
    // every one - std.testing.allocator and the agent's end
    // (refcount_teardown.agentEnded: no node alive) say whether it does.
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\class Face extends HTMLElement {
        \\  static formAssociated = true;
        \\  constructor() { super(); const internals = this.attachInternals(); internals.states.add('on'); internals.setFormValue('v'); }
        \\}
        \\customElements.define('smalls3-dropped-face', Face);
        \\(() => {
        \\  const root = document.createElement('div');
        \\  for (let i = 0; i < 200; i++) root.appendChild(new Face());
        \\  for (let i = 0; i < 200; i++) document.body.appendChild(new Face()).remove();
        \\})();
    );
    try page.turn();
    try page.run("collectNow(); collectNow();");
    try page.settle();
}

test "elements dropped with their states sets and internals are freed with them" {
    try onFreshThread(droppedElementsFreeWithTheirSetsAndInternals);
}
