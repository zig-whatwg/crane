//! The DevTools DOM agents' probes: where the DOM tells the Chrome DevTools
//! Protocol remote end (src/devtools) that a tree changed, so a client's DOM
//! domain stays live (roadmap cdp-live-dom; lane cdpd1, design
//! tmp/plans/cdpd1-design.md section 1).
//!
//! Blink's probe layer, reproduced: every probe is an inline check of ONE
//! process-wide atomic - CoreProbeSink::s_existingAgents, read by
//! HasAgentsGlobal in each generated probe (Chromium 157.0.8103.78,
//! third_party/blink/renderer/build/scripts/templates/
//! instrumenting_probes_inl.h.tmpl, probe_sink.h.tmpl) - and only behind it
//! the sink of the node's Browser (Blink: the local root frame's
//! CoreProbeSink, its InspectorDOMAgents). With no DOM agent enabled
//! anywhere, a probe costs one acquire load and a branch not taken, and its
//! arguments are not computed: each call site reads
//!
//!     if (inspector_probes.active()) inspector_probes.didInsertDOMNode(node);
//!
//! The sink is a side table of the Browser's scope (`.inspector_probes`),
//! which src/devtools fills when it adopts the Browser and clears when it
//! lets the Browser go (devtools.BrowserSide): no hook slot, since the agents
//! belong to a Browser, not to the process. Without src/devtools (-Dcdp=false)
//! nothing ever opens the gate.
//!
//! The probes sit where Blink's do, not at the MutationObserver record
//! points: insertion after the link and the slot steps, before the insertion
//! steps (ContainerNode::InsertNodeVector); removal before the unlink
//! (ContainerNode::WillRemoveChild); an attribute after its change steps
//! (Element::DidAddAttribute, DidModifyAttribute, DidRemoveAttribute); data
//! after its children changed steps (CharacterData::DidModifyData); a shadow
//! root once attached (Element::AttachShadowRootInternal); the top layer
//! when its members change (Document::AddToTopLayer, RemoveFromTopLayer);
//! a document's title when its title element or that element's text changes
//! (HTMLTitleElement / SVGTitleElement ChildrenChanged, InsertedInto,
//! RemovedFrom), behind a gate of its own: the Browsers adopted, since a
//! target's title needs no DOM agent.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const NodeBase = @import("node_base.zig").NodeBase;

// Blink's CoreProbeSink::s_existingAgents: how many CDP DOM agents are
// enabled in this process, in any Browser. A fast-return gate and nothing
// else: every probe reads it first and reads nothing through it. Each
// Browser's thread changes it only with atomic read-modify-writes (an
// agent's enable, and its disable or its session's end), probes read it with
// an acquire load, and a probe that finds it open in a Browser whose own sink
// has no agent (another Browser's agent opened it) finds none there and
// returns.
// process-wide: a gate counting the DOM agents enabled in any Browser (Blink's s_existingAgents); atomic increments and decrements from each Browser's thread, acquire reads, never a pointer: a stale open read only costs a sink lookup that finds no agent
var enabled_agents: std.atomic.Value(u32) = .init(0);

/// Whether any DOM agent is enabled in the process: the one check at every
/// probe site (Blink's HasAgentsGlobal(kInspectorDOMAgent)).
pub inline fn active() bool {
    return enabled_agents.load(.acquire) != 0;
}

/// A DOM agent was enabled (Blink: InspectorDOMAgent::EnableAndReset ->
/// InstrumentingAgents::AddInspectorDOMAgent).
pub fn agentEnabled() void {
    _ = enabled_agents.fetchAdd(1, .acq_rel);
}

/// A DOM agent was disabled or its session ended (RemoveInspectorDOMAgent).
pub fn agentDisabled() void {
    const before = enabled_agents.fetchSub(1, .acq_rel);
    invariant.assert(before != 0, @src());
}

/// How many DOM agents are enabled in the process (tests).
pub fn enabledAgentCount() u32 {
    return enabled_agents.load(.acquire);
}

// The title probe's gate: how many Browsers src/devtools has adopted. A
// target's info carries its page's title whether or not a DOM agent is
// enabled (Blink reports every title the page sets to its WebContents,
// probe or none), so this probe opens with the Browser's adoption, not with
// DOM.enable.
// process-wide: a gate counting the Browsers the CDP remote end has adopted in any thread (BrowserSide install / uninstall); atomic increments and decrements, acquire reads, never a pointer: a stale open read only costs a sink lookup that finds no sink
var adopted_browsers: std.atomic.Value(u32) = .init(0);

/// Whether any Browser is adopted by the CDP remote end: the one check at
/// the title probe's sites.
pub inline fn titlesObserved() bool {
    return adopted_browsers.load(.acquire) != 0;
}

/// A Browser was adopted (BrowserSide.install).
pub fn browserAdopted() void {
    _ = adopted_browsers.fetchAdd(1, .acq_rel);
}

/// A Browser was let go (BrowserSide.uninstall).
pub fn browserReleased() void {
    const before = adopted_browsers.fetchSub(1, .acq_rel);
    invariant.assert(before != 0, @src());
}

/// An attribute's qualified name, as a probe reports it: Blink's
/// QualifiedName::ToString is "prefix:localName", or the local name.
pub const AttributeName = struct {
    prefix: ?[]const u8,
    local_name: []const u8,
};

/// What a Browser's agents do with each probe (src/devtools). Every
/// function runs on the Browser's window agent thread, inside the DOM
/// algorithm that called the probe: it reads the tree, and never runs script
/// or mutates the tree.
pub const VTable = struct {
    did_insert_dom_node: *const fn (context: *anyopaque, node: *runtime.Instance) void,
    will_remove_dom_node: *const fn (context: *anyopaque, node: *runtime.Instance) void,
    /// `value` null: the attribute was removed.
    did_modify_dom_attr: *const fn (context: *anyopaque, element: *runtime.Instance, name: AttributeName, value: ?[]const u8) void,
    character_data_modified: *const fn (context: *anyopaque, node: *runtime.Instance) void,
    did_invalidate_style_attr: *const fn (context: *anyopaque, element: *runtime.Instance) void,
    did_push_shadow_root: *const fn (context: *anyopaque, host: *runtime.Instance, root: *runtime.Instance) void,
    top_layer_elements_changed: *const fn (context: *anyopaque, document: *runtime.Instance) void,
    /// A node was made (its registration); the agents that capture node
    /// stack traces take the running script's stack.
    node_created: *const fn (context: *anyopaque, node: *runtime.Instance) void,
    /// A slot's assigned nodes changed (DOM "assign slottables").
    slot_assignment_changed: *const fn (context: *anyopaque, slot: *runtime.Instance) void,
    /// Script read a slot's distribution (`HTMLSlotElement.assignedNodes()`,
    /// `assignedElements()`, or `Slottable.assignedSlot`): flush any pending
    /// `DOM.distributedNodesUpdated` notifications for `node`'s shadow tree
    /// (Blink `SlotAssignment::RecalcAssignment` ->
    /// `probe::DidPerformSlotDistribution`; lane cdpd1 D4). `node` is either an
    /// `HTMLSlotElement` or an open `ShadowRoot`.
    flush_slot_distribution: *const fn (context: *anyopaque, node: *runtime.Instance, flatten: bool) void,
    /// A document's rendering update reached its style step.
    rendering_updated: *const fn (context: *anyopaque, document: *runtime.Instance) void,
    /// A Document's or ShadowRoot's adoptedStyleSheets changed.
    did_modify_adopted_style_sheets: *const fn (context: *anyopaque, owner: *runtime.Instance) void,
    /// `document`'s title may have changed (behind `titlesObserved`, not
    /// `active`): its title element, or that element's text, changed.
    title_may_have_changed: *const fn (context: *anyopaque, document: *runtime.Instance) void,
    /// `document`'s focused area changed (the Accessibility agents' only).
    focused_area_changed: *const fn (context: *anyopaque, document: *runtime.Instance) void,
    /// A text control's value changed (the Accessibility agents' only).
    control_value_changed: *const fn (context: *anyopaque, element: *runtime.Instance) void,
    /// A parser-created `<style>` element's 0-based start line and column in
    /// the HTML source (behind `titlesObserved`, for CDP `CSS.styleSheetAdded`).
    style_element_created: *const fn (context: *anyopaque, element: *runtime.Instance, start_line: u32, start_col: u32) void,
    /// Whether a CSS agent forces pseudo-class `which` on `element`
    /// (CSS.forcePseudoState; lane cdp2a).
    force_pseudo_state: *const fn (context: *anyopaque, element: *runtime.Instance, which: ForcedPseudo) bool,
};

/// The pseudo-classes CSS.forcePseudoState can force (Blink's
/// InspectorCSSAgent::ForcePseudoState switch).
pub const ForcedPseudo = enum {
    active,
    focus,
    focus_within,
    focus_visible,
    hover,
    target,
    target_current,
    enabled,
    disabled,
    valid,
    invalid,
    user_valid,
    user_invalid,
    required,
    optional,
    read_only,
    read_write,
    in_range,
    out_of_range,
    visited,
    link,
    checked,
    indeterminate,
    placeholder_shown,
    autofill,
    open,
};

/// A Browser's probe sink: its scope's `.inspector_probes` table.
pub const Sink = struct {
    /// The Browser's agents, set while src/devtools has adopted it.
    context: ?*anyopaque = null,
    vtable: ?*const VTable = null,

    pub fn init(allocator: std.mem.Allocator) Sink {
        _ = allocator;
        return .{};
    }

    pub fn deinit(self: *Sink) void {
        self.* = .{};
    }

    /// Install `vtable`'s handlers for the Browser (null: remove them).
    pub fn set(self: *Sink, context: ?*anyopaque, vtable: ?*const VTable) void {
        self.context = context;
        self.vtable = vtable;
    }
};

/// The sink of the Browser that made `instance`, while it has agents.
fn sinkOf(instance: *const runtime.Instance) ?struct { context: *anyopaque, vtable: *const VTable } {
    const scope = runtime.BrowserScope.ofInstance(instance);
    const sink = scope.existingTable(.inspector_probes, Sink) orelse return null;
    const vtable = sink.vtable orelse return null;
    const context = sink.context orelse return null;
    return .{ .context = context, .vtable = vtable };
}

// ============================================================================
// The probes (behind `active()`)
// ============================================================================

/// DOM "insert", step 7: `node` was just linked into its parent (Blink
/// probe::DidInsertDOMNode).
pub noinline fn didInsertDOMNode(node: *NodeBase) void {
    const instance = node.registeredInstance() orelse return;
    const sink = sinkOf(instance) orelse return;
    sink.vtable.did_insert_dom_node(sink.context, instance);
}

/// DOM "remove": `node` is about to leave its parent, which it still has
/// (Blink probe::WillRemoveDOMNode).
pub noinline fn willRemoveDOMNode(node: *NodeBase) void {
    const instance = node.registeredInstance() orelse return;
    const sink = sinkOf(instance) orelse return;
    sink.vtable.will_remove_dom_node(sink.context, instance);
}

/// DOM "handle attribute changes", after its steps: Blink's
/// probe::DidModifyDOMAttr for an added or changed attribute - nothing when
/// the value did not change (InspectorDOMAgent::WillModifyDOMAttr sets
/// suppress_attribute_modified_event_ for old == new) - and
/// probe::DidRemoveDOMAttr for a removed one. A styled element's style
/// attribute also invalidates its inline style (Element::StyleAttributeChanged
/// -> probe::DidInvalidateStyleAttr, for every set and removal, the same
/// value too); set by its own declaration block's update (CSSOM "update
/// style attribute", `cssom_update`) it ONLY invalidates, as Blink's CSSOM
/// path never changes the attribute but by a lazy synchronization that runs
/// no probe (AttributeModificationReason::kBySynchronizationOfLazyAttribute).
pub noinline fn attributeChanged(
    element: *runtime.Instance,
    namespace: ?[]const u8,
    prefix: ?[]const u8,
    local_name: []const u8,
    old_value: ?[]const u8,
    new_value: ?[]const u8,
    styled: bool,
    cssom_update: bool,
) void {
    const sink = sinkOf(element) orelse return;
    const is_style = styled and namespace == null and std.mem.eql(u8, local_name, "style");
    if (is_style) sink.vtable.did_invalidate_style_attr(sink.context, element);
    if (is_style and cssom_update) return;
    if (new_value) |value| {
        if (old_value) |old| if (std.mem.eql(u8, old, value)) return;
    }
    sink.vtable.did_modify_dom_attr(sink.context, element, .{ .prefix = prefix, .local_name = local_name }, new_value);
}

/// CSSOM changed an element's inline style without its attribute (Blink
/// Element::InlineStyleChanged -> probe::DidInvalidateStyleAttr).
pub noinline fn didInvalidateStyleAttr(element: *runtime.Instance) void {
    const sink = sinkOf(element) orelse return;
    sink.vtable.did_invalidate_style_attr(sink.context, element);
}

/// DOM "replace data", after its steps (Blink CharacterData::DidModifyData ->
/// probe::CharacterDataModified).
pub noinline fn characterDataModified(node: *runtime.Instance) void {
    const sink = sinkOf(node) orelse return;
    sink.vtable.character_data_modified(sink.context, node);
}

/// DOM "attach a shadow root": `root` is `host`'s now (Blink
/// probe::DidPushShadowRoot).
pub noinline fn didPushShadowRoot(host: *runtime.Instance, root: *runtime.Instance) void {
    const sink = sinkOf(host) orelse return;
    sink.vtable.did_push_shadow_root(sink.context, host, root);
}

/// `document`'s top layer gained or lost a member (Blink
/// probe::TopLayerElementsChanged).
pub noinline fn topLayerElementsChanged(document: *runtime.Instance) void {
    const sink = sinkOf(document) orelse return;
    sink.vtable.top_layer_elements_changed(sink.context, document);
}

/// A node was made: its registration (dom.instance_bridge.register, Blink's
/// Node constructor -> probe::NodeCreated).
pub noinline fn nodeCreated(node: *runtime.Instance) void {
    const sink = sinkOf(node) orelse return;
    sink.vtable.node_created(sink.context, node);
}

/// DOM "assign slottables" changed `slot`'s assigned nodes. Blink assigns
/// lazily and reports the change when it recalculates the assignment
/// (HTMLSlotElement::NotifySlottedNodesOfFlatTreeChange ->
/// probe::DidPerformSlotDistribution, from the next style recalc or slot
/// read); Crane assigns as the DOM standard says, at once, so the agents
/// keep it until the document's next rendering update (`renderingUpdated`) or
/// a script slot read (`flushSlotDistribution`).
pub noinline fn slotAssignmentChanged(slot: *NodeBase) void {
    const instance = slot.registeredInstance() orelse return;
    const sink = sinkOf(instance) orelse return;
    sink.vtable.slot_assignment_changed(sink.context, instance);
}

/// Script read `HTMLSlotElement.assignedNodes()`, `assignedElements()`, or
/// `Slottable.assignedSlot` (lane cdpd1 D4): flush any pending
/// `DOM.distributedNodesUpdated` notifications for `node`'s shadow tree
/// synchronously (matching Blink's lazy `SlotAssignment::RecalcAssignment` ->
/// `probe::DidPerformSlotDistribution`). `node` is an `HTMLSlotElement` or an
/// open `ShadowRoot`.
pub noinline fn flushSlotDistribution(node: *runtime.Instance, flatten: bool) void {
    const sink = sinkOf(node) orelse return;
    sink.vtable.flush_slot_distribution(sink.context, node, flatten);
}

/// HTML "update the rendering" step 16 for `document`: where Blink's
/// lifecycle update recalculates style - and with it slot assignment and
/// pseudo-elements.
pub noinline fn renderingUpdated(document: *runtime.Instance) void {
    const sink = sinkOf(document) orelse return;
    sink.vtable.rendering_updated(sink.context, document);
}

/// `owner`'s (a Document's or a ShadowRoot's) adoptedStyleSheets changed
/// (Blink's TreeScope::StyleSheetWasAdded / Removed ->
/// probe::DidModifyAdoptedStyleSheets).
pub noinline fn didModifyAdoptedStyleSheets(owner: *runtime.Instance) void {
    const sink = sinkOf(owner) orelse return;
    sink.vtable.did_modify_adopted_style_sheets(sink.context, owner);
}

/// The title element of `node`'s document - an HTML title element, or the
/// SVG title child of an SVG document element - was inserted, removed, or
/// had its children changed (HTML "the title element"; Blink's
/// HTMLTitleElement and SVGTitleElement ChildrenChanged / InsertedInto /
/// RemovedFrom -> Document::SetTitleElement / UpdateTitle -> the frame's
/// DidReceiveTitle): the document's title may differ now. `document` is the
/// node's document while it is still in it.
pub noinline fn titleMayHaveChanged(document: *runtime.Instance) void {
    const sink = sinkOf(document) orelse return;
    sink.vtable.title_may_have_changed(sink.context, document);
}

/// `document`'s focused area was designated anew (dom.focused_area.set: the
/// focusing, unfocusing and focus fixup steps). Blink:
/// Document::SetFocusedElement -> AXObjectCacheImpl::
/// HandleFocusedUIElementChanged, whose focus events reach the
/// Accessibility agents (lane a11y1).
pub noinline fn focusedAreaChanged(document: *runtime.Instance) void {
    const sink = sinkOf(document) orelse return;
    sink.vtable.focused_area_changed(sink.context, document);
}

/// `element`'s (an input's or a textarea's) value changed, by script or by
/// an edit. Blink: AXObjectCacheImpl::HandleValueChanged /
/// HandleEditableTextContentChanged, reaching the Accessibility agents
/// (lane a11y1).
pub noinline fn controlValueChanged(element: *runtime.Instance) void {
    const sink = sinkOf(element) orelse return;
    sink.vtable.control_value_changed(sink.context, element);
}

/// Selector matching asks whether DevTools forces pseudo-class `which` on
/// `element` (Blink's probe::ForcePseudoState in SelectorChecker::
/// CheckPseudoClass): a forced pseudo-class matches; one not forced is
/// decided as usual. Behind `active()`: a CSS agent needs a DOM agent.
pub noinline fn forcePseudoState(element: *runtime.Instance, which: ForcedPseudo) bool {
    const sink = sinkOf(element) orelse return false;
    return sink.vtable.force_pseudo_state(sink.context, element, which);
}

/// A parser-created `<style>` element's 0-based start line and column in the
/// HTML source (behind `titlesObserved`). Used by the CDP CSS domain to
/// report accurate `CSSStyleSheetHeader.{startLine,startColumn}` for inline
/// stylesheets without enlarging DOM element structs.
pub noinline fn styleElementCreated(element: *runtime.Instance, start_line: u32, start_col: u32) void {
    const sink = sinkOf(element) orelse return;
    sink.vtable.style_element_created(sink.context, element, start_line, start_col);
}

test "the gate is closed while no agent is enabled, and counts agents" {
    const before = enabledAgentCount();
    agentEnabled();
    try std.testing.expect(active());
    try std.testing.expectEqual(before + 1, enabledAgentCount());
    agentDisabled();
    try std.testing.expectEqual(before, enabledAgentCount());
    try std.testing.expectEqual(before != 0, active());
}

test "the title probe's gate opens with an adopted Browser, apart from the DOM agents' gate" {
    const agents = enabledAgentCount();
    const before = adopted_browsers.load(.acquire);
    browserAdopted();
    try std.testing.expect(titlesObserved());
    try std.testing.expectEqual(agents, enabledAgentCount());
    browserReleased();
    try std.testing.expectEqual(before, adopted_browsers.load(.acquire));
    try std.testing.expectEqual(before != 0, titlesObserved());
}
