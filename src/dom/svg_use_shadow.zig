//! SVG 2 5.5.1: the use-element shadow tree.
//!
//! Spec: https://svgwg.org/svg2-draft/struct.html#UseShadowTree
//!
//! "When the user agent successfully resolves a use element to identify a
//! referenced element, the user agent must create a use-element shadow tree
//! whose host is the use element itself": each node of the referenced
//! subtree cloned (an element instance), the instance root a child of the
//! shadow root; "all mutations to the referenced document subtree are
//! reflected in the shadow tree"; an unresolved or invalid reference
//! discards the tree; "a set of references that directly or indirectly
//! reference a element to create a circular dependency is an invalid
//! circular reference"; "within a use-element shadow tree, script elements
//! are inert".
//!
//! As the browsers build it (Blink core/svg/svg_use_element.cc at chromium
//! ff9fc9b21d25; WebKit Source/WebCore/svg/SVGUseElement.cpp; reproduced,
//! not copied):
//!   - the shadow root is a closed user-agent shadow root
//!     (Element::CreateUserAgentShadowRoot / ensureUserAgentShadowRoot):
//!     script never reaches it through `shadowRoot`, events from the
//!     instances are retargeted to the use element;
//!   - a rebuild is scheduled, never run inside the mutation that asked for
//!     it (Blink InvalidateShadowTree -> ScheduleShadowTreeRecreation, run at
//!     the next style update; WebKit invalidateShadowTree likewise). Crane
//!     queues one element task per use element (coalesced while pending);
//!   - a rebuild clears the shadow root and clones the referenced element
//!     anew (Blink BuildPendingResource -> DetachShadowTree +
//!     AttachShadowTree), skipping it when an ancestor use is about to
//!     replace this one;
//!   - every SVG element of the referenced subtree is instanced but
//!     foreignObject, and no element outside SVG is (`isLeftOut`, which
//!     cites the browsers: SVG 2's "any valid SVG document subtree" as
//!     Firefox ships it, less what all three leave out). Crane clones node by
//!     node and leaves those subtrees out, where Blink and Gecko deep-clone
//!     and remove them (PostProcessInstanceTree, RemoveForbiddenNodes):
//!     nothing left out is ever created. What an instance must not do is the
//!     algorithms' own: "script elements are inert" (prepare the script
//!     element returns for one, html/script_execution.zig) and a style
//!     element makes no sheet (html/style_block.zig), both through
//!     `isInUseTree`;
//!   - a reference is circular when the referenced element is the use
//!     element or a shadow-including ancestor of it, or when an ancestor
//!     (through shadow hosts) carries the referenced element's id in the
//!     same document (HasCycleUseReferencing): nested uses stop there;
//!   - a mutation of the referenced subtree (children, character data,
//!     attributes) invalidates the use elements built from it
//!     (SVGElement::InvalidateInstances); a mutation of the instances does
//!     not; an element gaining or losing the referenced id re-resolves the
//!     reference (the id observer, ObserveTarget);
//!   - a reference into another document clones from that document once its
//!     download completes (ResourceNotifyFinished; style/svg_resources.zig).
//!
//! SVG 2 5.5.3's style scoping: `ruleSourceOf` names the sheets that match a
//! use-element shadow tree's instances - a tree of the use element's
//! document, or the other document the tree was cloned from (the style
//! engine, style/engine.zig collectMatched, matches them).
//!
//! Not done here (queued, integrator 2026-11-28 7:12 AM ET): the width/height
//! transfer to an svg or symbol instance root (5.5.2, layout), and Blink's
//! copying of non-markup event listeners to instances (Blink only).
//!
//! The document keeps, per use element with a tree, weak links
//! (same_object.Link) to the use and the element it was cloned from: what a
//! mutation is checked against. It holds nothing alive. The use element
//! holds its shadow root (Element's shadow root slot, a traced edge); a
//! queued rebuild holds the use element (node_holds.ElementTask).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const typedefs = @import("typedefs");
const NodeBase = @import("node_base.zig").NodeBase;
const instance_bridge = @import("instance_bridge.zig");
const document_internals = @import("document_internals.zig");
const same_object = @import("same_object.zig");
const node_holds = @import("node_holds.zig");
const element_data = @import("element_data.zig");
const custom_elements = @import("custom_elements.zig");
const encoding_parse = @import("encoding_parse.zig");
const mutation = @import("mutation.zig");
const svg_resources = @import("style/svg_resources.zig");

const Instance = runtime.Instance;
const Allocator = std.mem.Allocator;
const log = std.log.scoped(.svg_use_shadow);

const svg_namespace = "http://www.w3.org/2000/svg";

/// A document's use elements with a tree (built, or resolved to nothing in
/// the same document - an element that later takes the id builds one).
pub const DocumentState = struct {
    entries: std.ArrayListUnmanaged(Entry) = .empty,
    /// The use elements whose tree was cloned from another document, with
    /// that document, whose sheets match the instances (SVG 2 5.5.3,
    /// `ruleSourceOf`): weak links, keyed by the use element for the style
    /// engine's lookup.
    external: std.AutoArrayHashMapUnmanaged(*Instance, External) = .empty,

    pub fn deinit(self: *DocumentState, allocator: Allocator) void {
        for (self.entries.items) |entry| allocator.free(entry.target_id);
        self.entries.deinit(allocator);
        self.external.deinit(allocator);
    }
};

const External = struct {
    use: same_object.Link,
    /// The document the use element's tree was cloned from.
    document: same_object.Link,
};

const Entry = struct {
    use: same_object.Link,
    /// The same-document element the tree was cloned from; null for none or
    /// for another document's (which no mutation of this one reaches).
    target: ?same_object.Link,
    /// The id the same-document reference names (owned), "" for none.
    target_id: []u8,
};

/// Why a rebuild was asked for.
pub const Reason = enum {
    /// The reference or the referenced subtree changed: build again.
    full,
    /// An id may have moved: build again only if the reference now resolves
    /// to another element.
    check,
};

// ============================================================================
// Scheduling
// ============================================================================

/// SVG 2 5.5.1 for `use`: its shadow tree is (re)built in a task, unless a
/// rebuild is already queued (a full one wins over a check).
pub fn invalidate(use: *Instance, reason: Reason) void {
    const node = instance_bridge.getNodeBase(use) orelse return;
    if (!node.is_connected) return;
    if (RebuildTask.pending(use)) |task| {
        if (reason == .full) task.payload.reason = .full;
        return;
    }
    if (!RebuildTask.queue(.{use}, .{ .reason = reason })) log.debug("a use shadow tree rebuild was not queued", .{});
}

/// `use` left `document` (removed from it, or adopted into another): no
/// rebuild runs for it there, and no mutation of `document` reaches it
/// (Blink SVGUseElement::RemovedFrom: ClearResourceReference +
/// CancelShadowTreeRecreation).
pub fn forget(use: *Instance, document: *Instance) void {
    if (RebuildTask.pending(use)) |task| task.cancel();
    const state = stateOf(document, false) orelse return;
    removeEntry(state, document.ctx.allocator, use);
    _ = state.external.swapRemove(use);
}

const RebuildPayload = struct {
    pub const held_count = 1;
    /// Queued given the element's relevant global, as before lane
    /// queuetask1's batch 2: the use element's shadow tree rebuild is no
    /// HTML element task, and nothing observable separates the two readings.
    pub const queued_given_relevant_global = true;
    /// No spec step queues it (Blink and WebKit rebuild at their next style
    /// update); a DOM change asked for it, so the DOM manipulation task
    /// source.
    pub const task_source: runtime.EventLoopTask.Source = .dom_manipulation;

    reason: Reason,

    pub fn steps(self: *RebuildPayload, held: []const node_holds.TaskHold) void {
        const use = held[0].get() orelse return;
        rebuild(use, self.reason) catch |err| log.debug("use shadow tree not built: {}", .{err});
    }
};
const RebuildTask = node_holds.ElementTask(RebuildPayload);

// ============================================================================
// Mutations
// ============================================================================

/// DOM "children changed steps" (installed by SVGUseElement): `parent`'s
/// children or a child's data changed.
pub fn childrenChanged(parent: *NodeBase, change: mutation.ChildrenChange) void {
    if (!parent.is_connected) return;
    if (!seen(parent)) return;
    const state = stateFor(parent) orelse return;
    // A text change moves no id; an insertion or removal may.
    mutated(state, parent, change != .replaced_data);
}

/// An attribute of `element` changed (Element's "handle attribute changes").
/// The no-op path is one walk to the node document's rare data, which is
/// never made here.
pub fn attributeChanged(element: *Instance, local_name: []const u8, namespace: ?[]const u8) void {
    const node = instance_bridge.getNodeBaseUnaudited(element) orelse return;
    if (!node.is_connected) return;
    if (!seen(node)) return;
    const state = stateFor(node) orelse return;
    mutated(state, node, namespace == null and std.mem.eql(u8, local_name, "id"));
}

/// Whether `node`'s document ever recorded a use tree (its sticky
/// DocumentBits bit): the whole cost of an attribute or child change in a
/// document that never had one - the node's document link and one bit, as
/// dom.heading_offsets gates its walk.
inline fn seen(node: *NodeBase) bool {
    const document = node.getNodeDocument() orelse return false;
    if (document.node_type != NodeBase.DOCUMENT_NODE) return false;
    return document.documentBits().use_trees_seen;
}

/// DOM "adopt" step 3 (dom.mutation): nodes moved from `old` to `new` may
/// be <use> elements or referenced subtrees; `new` has seen use trees if
/// `old` had.
pub fn adopted(old: *NodeBase, new: *NodeBase) void {
    if (old == new or old.node_type != NodeBase.DOCUMENT_NODE or new.node_type != NodeBase.DOCUMENT_NODE) return;
    if (old.documentBits().use_trees_seen) new.documentBits().use_trees_seen = true;
}

/// The use-shadow state of `node`'s document, when it has a use element with
/// a tree; null - at once, allocating nothing - otherwise.
fn stateFor(node: *NodeBase) ?*DocumentState {
    const document_node = node.getNodeDocument() orelse return null;
    const document = instance_bridge.getInstanceTyped(Instance, document_node) orelse return null;
    const state = stateOf(document, false) orelse return null;
    if (state.entries.items.len == 0) return null;
    return state;
}

/// A mutation of a node that is not connected reaches neither: a referenced
/// element is connected (its tree scope's getElementById found it), and only
/// a connected element is in its tree's id map - Blink's Element::UpdateId
/// returns for an element in no tree scope (!IsInTreeScope()), so no id
/// observer (TreeScope::AddElementById / RemoveElementById ->
/// IdTargetObserverRegistry::NotifyObservers) runs for it (chromium
/// cdc82caac4d, core/dom/element.cc, core/dom/tree_scope.cc). The clones a
/// rebuild assembles before it attaches them are such nodes: treated as
/// moving ids, they queued a check of every use element, and an external
/// one's check rebuilt it and so cloned again, without end (lane svguse1,
/// GitHub #86). The callers return for them before this.
fn mutated(state: *DocumentState, node: *NodeBase, ids_may_move: bool) void {
    // An instance's own change reaches no reference: a use-element shadow
    // tree's ids are not its document's, and its nodes are no referenced
    // subtree's.
    const in_use_tree = useHostOfRoot(node.getRoot()) != null;
    if (in_use_tree and !ids_may_move) return;
    for (state.entries.items) |entry| {
        if (!entry.use.isLive()) continue;
        if (entry.target) |target| {
            if (target.isLive() and isInclusiveAncestor(target.instance, node)) {
                invalidate(entry.use.instance, .full);
                continue;
            }
        }
        if (ids_may_move and !in_use_tree and entry.target_id.len != 0) invalidate(entry.use.instance, .check);
    }
}

fn isInclusiveAncestor(ancestor: *Instance, node: *NodeBase) bool {
    const target = instance_bridge.getNodeBase(ancestor) orelse return false;
    var current: ?*NodeBase = node;
    while (current) |c| : (current = c.parent_node) {
        if (c == target) return true;
    }
    return false;
}

// ============================================================================
// Building
// ============================================================================

fn rebuild(use: *Instance, reason: Reason) !void {
    const node = instance_bridge.getNodeBase(use) orelse return;
    if (!node.is_connected) return;
    const document = (try interfaces.Node.get_ownerDocument(use)) orelse return;
    if ((try interfaces.Document.get_defaultView(document)) == null) return;
    const allocator = document.ctx.allocator;

    // "Check if this element is scheduled (by an ancestor) to be replaced."
    var host = useHostOfRoot(node.getRoot());
    while (host) |ancestor| {
        if (RebuildTask.pending(ancestor) != null) return;
        const ancestor_node = instance_bridge.getNodeBase(ancestor) orelse break;
        host = useHostOfRoot(ancestor_node.getRoot());
    }

    const resolved = try resolveTarget(allocator, use, document);
    defer allocator.free(resolved.id);
    const state = stateOf(document, true) orelse return error.OutOfMemory;

    if (reason == .check) {
        // Only a reference that now names another element rebuilds.
        if (entryFor(state, use)) |entry| {
            const before: ?*Instance = if (entry.target) |t| (if (t.isLive()) t.instance else null) else null;
            if (before == resolved.target) return;
        }
    }

    const shadow = try custom_elements.attachUserAgentShadow(use);
    // Blink DetachShadowTree: "shadow_root.RemoveChildren()".
    while (try interfaces.Node.get_lastChild(shadow)) |child| _ = try interfaces.Node.call_removeChild(shadow, child);

    // The entry is what later mutations are checked against: recorded
    // whether or not a tree comes of it, so an element that takes the id
    // builds one.
    // An id that moves in this document never changes another document's
    // element, so an external reference records no id to re-resolve on:
    // Blink resolves a same-document target through an id observer on its
    // tree scope and an external one through its resource document alone
    // (SVGUseElement::ResolveTargetElement: ObserveTarget(target_id_observer_,
    // OriginatingTreeScope(), ...) for !IsStructurallyExternal(), else
    // document_content_->GetResourceTarget(); chromium cdc82caac4d,
    // core/svg/svg_use_element.cc). Its tree is rebuilt when that document
    // arrives (svg_resources UseLoad's delivery) or the href changes.
    try recordEntry(state, allocator, use, if (resolved.same_document) resolved.target else null, if (resolved.same_document) resolved.id else "");
    // SVG 2 5.5.3: the sheets the instances match are the other document's
    // when the referenced element is there (`ruleSourceOf`).
    try recordSource(state, allocator, use, if (resolved.same_document) null else resolved.target);

    const target = resolved.target orelse return;
    // "If the referenced element that results from resolving the URL is not
    // an SVG element, then the reference is invalid"; nor is a foreignObject,
    // which no instance tree holds (`isLeftOut`). Golden rule 2 (ruling
    // useclone1-3): any other SVG element may be referenced, as the spec
    // says. The browsers refuse more, each its own set, and none states
    // intent: Gecko only an SVGGraphicsElement (SVGUseElement::
    // UpdateShadowTree, SVGGraphicsElement::FromNodeOrNull; firefox
    // 8f4b9076fe39 - probed in Firefox 161: defs, symbol, a, switch, g, text
    // build, title, desc, metadata and linearGradient do not), Blink and
    // WebKit their SVG 1.1 lists (IsDisallowedElement, isDisallowedElement:
    // title, desc, metadata build, defs does not; Blink's lag on cloning
    // whole subtrees is crbug 386610909, open).
    if (isLeftOut(target)) return;
    // "If the referenced element is a (shadow-including) ancestor of the use
    // element, then this is an invalid circular reference."
    if (try hasCycle(use, target)) return;

    const instance_root = try cloneInstanceTree(allocator, document, target);
    _ = try interfaces.Node.call_appendChild(shadow, instance_root);
}

const Resolved = struct {
    target: ?*Instance,
    /// The fragment, decoded (owned); "" for none.
    id: []u8,
    same_document: bool,
};

/// SVG 2 5.5: "the target element that results from URL processing is the
/// referenced element of the use": the href (or xlink:href) parsed against
/// the document; a same-document fragment is looked up by id in the use
/// element's tree scope (an instance's in its originating scope, Blink's
/// OriginatingTreeScope), another document's through its completed download.
fn resolveTarget(allocator: Allocator, use: *Instance, document: *Instance) !Resolved {
    const none: Resolved = .{ .target = null, .id = &.{}, .same_document = true };
    const href = svg_resources.href(use) orelse return none;
    const url = (try encoding_parse.encodingParseAndSerialize(use, href)) orelse return none;
    defer use.ctx.allocator.free(url);
    const mark = std.mem.indexOfScalar(u8, url, '#');
    // The fragment, percent-decoded (Blink DecodeUrlEscapeSequences).
    const scratch = try allocator.dupe(u8, if (mark) |m| url[m + 1 ..] else "");
    defer allocator.free(scratch);
    const id = try allocator.dupe(u8, std.Uri.percentDecodeInPlace(scratch));
    errdefer allocator.free(id);
    // Blink: element_url_is_local_ = href.starts_with('#'); else the URL
    // without its fragment compared with the document's.
    const document_url = try interfaces.Document.get_URL(document);
    defer document.ctx.allocator.free(document_url);
    const local = std.mem.startsWith(u8, std.mem.trim(u8, href, " \t\n\r\x0C"), "#") or
        std.mem.eql(u8, url[0 .. mark orelse url.len], urlWithoutFragment(document_url));
    if (!local) return .{ .target = svg_resources.externalUseTarget(document, url), .id = id, .same_document = false };
    // No fragment: nothing in the same document (Blink ResolveTargetElement).
    if (id.len == 0) return .{ .target = null, .id = id, .same_document = true };
    const found = try interfaces.NonElementParentNode.call_getElementById(originatingScope(use), runtime.DOMString.initInterned(id));
    return .{ .target = found, .id = id, .same_document = true };
}

fn urlWithoutFragment(url: []const u8) []const u8 {
    return url[0 .. std.mem.indexOfScalar(u8, url, '#') orelse url.len];
}

/// The tree scope `use`'s ids resolve in: its root, or for an instance in a
/// use-element shadow tree, its generating use element's (recursively).
fn originatingScope(use: *Instance) *Instance {
    var element = use;
    while (true) {
        const node = instance_bridge.getNodeBase(element) orelse return element;
        const root = node.getRoot();
        const host = useHostOfRoot(root) orelse return instance_bridge.getInstanceTyped(Instance, root) orelse element;
        element = host;
    }
}

// ============================================================================
// Style scoping
// ============================================================================

/// Whose style sheets match the element instances of a use-element shadow
/// tree (SVG 2 5.5.3).
pub const RuleSource = union(enum) {
    /// The sheets of a tree of the use element's own document: its root (the
    /// document, or a shadow root).
    tree: *NodeBase,
    /// The sheets of the other document the instances were cloned from.
    document: *Instance,
    /// No sheets: the document the instances were cloned from is gone.
    none,
};

/// SVG 2 5.5.3: when `root` is the root of a use-element shadow tree, whose
/// style sheets match its element instances; null for any other root.
///
/// "The shadow tree maintains its own list of stylesheets, whose CSS rules
/// are matched against elements in the shadow tree".
///   - "When the referenced element is from the same document as the use
///     element, the same document stylesheets will apply in both the
///     original document and the shadow tree document fragment". The
///     referenced element is in the tree the use element's reference
///     resolved in (`originatingScope`): the use element's own tree, or -
///     for an instance of a use element, in a nested use tree - the tree of
///     the use element that generated it, recursively.
///   - "When the referenced element is from an external document, the
///     stylesheet objects generated when processing that document apply to
///     the shadow tree": that document's (recorded when the tree was built).
///
/// Golden rule 2 (ruling svguse1-1): the browsers split, and the majorities
/// are the spec's.
///   - Blink (chromium cdc82caac4d, core/css/resolver/style_resolver.cc
///     ScopedResolverFor and MatchElementScopeRules) takes the rules of the
///     tree scope of an instance's CorrespondingElement() - the referencing
///     document's tree for a same-document reference, the other document for
///     an external one - and collects them with the instance's own tree root
///     as the scope, so selectors are matched in the shadow tree
///     (core/css/selector_checker.cc ParentElement and IsAtShadowHost: the
///     use element is the featureless host);
///   - Gecko (firefox 24ee853c9fe, servo/components/style/rule_collector.rs
///     containing_shadow_ignoring_svg_use) matches an instance with the rules
///     of the tree enclosing its use element, skipping use-element shadow
///     trees - for an external reference too, which its comment calls Gecko's
///     alone ("Gecko is the only engine supporting that"; w3c/svgwg#504) -
///     in the shadow tree likewise;
///   - WebKit (86e6d18dcd5, Source/WebCore/svg/SVGElement.cpp
///     SVGElement::resolveCustomStyle) resolves an instance's style as the
///     original element's, in the original's own document and tree: wpt.fyi
///     (2358bd4835) shows Safari alone failing svg/struct/reftests/
///     use-inheritance-001.svg and its :nth-child(of) variants.
/// Whose sheets: the referenced element's document (Blink, WebKit). Matched
/// how: on the instance, in its shadow tree (Blink, Gecko). Together, Blink's
/// behaviour, which is the spec's. Not done: Blink alone also matches
/// :target on an external use element's referenced element (selector_
/// checker.cc MatchesExternalSVGUseTarget, which wpt.fyi's
/// use-external-resource-target-pseudo-002.html shows only Chrome passing);
/// no spec text says it.
pub fn ruleSourceOf(root: *NodeBase) ?RuleSource {
    var host = useHostOfRoot(root) orelse return null;
    if (externalSource(host)) |document| return if (document.isLive()) .{ .document = document.instance } else .none;
    while (true) {
        const host_root = (instance_bridge.getNodeBase(host) orelse return .none).getRoot();
        host = useHostOfRoot(host_root) orelse return .{ .tree = host_root };
    }
}

/// The document `use`'s tree was cloned from, when it is another one.
fn externalSource(use: *Instance) ?same_object.Link {
    const node = instance_bridge.getNodeBase(use) orelse return null;
    const document_node = node.getNodeDocument() orelse return null;
    const document = instance_bridge.getInstanceTyped(Instance, document_node) orelse return null;
    const state = stateOf(document, false) orelse return null;
    const external = state.external.get(use) orelse return null;
    if (!external.use.isLive()) return null;
    return external.document;
}

/// The use element whose user-agent shadow root `root` is, if it is one.
fn useHostOfRoot(root: *NodeBase) ?*Instance {
    if (root.node_type != NodeBase.DOCUMENT_FRAGMENT_NODE) return null;
    const instance = instance_bridge.getInstanceTyped(Instance, root) orelse return null;
    if (instance.vtable != &interfaces.ShadowRoot.vtable) return null;
    const host = interfaces.ShadowRoot.get_host(instance) catch return null;
    return if (isSvgNamed(host, "use")) host else null;
}

fn isSvgNamed(element: *Instance, name: []const u8) bool {
    const data = element_data.of(element) orelse return false;
    return std.mem.eql(u8, data.namespaceSlice() orelse "", svg_namespace) and std.mem.eql(u8, data.localName(), name);
}

/// Whether a use-element shadow tree leaves `element` and its subtree out:
/// it is not an SVG element, or it is a foreignObject.
///
/// SVG 2 5.5.1: "Previous versions of SVG restricted the contents of the
/// shadow tree to SVG graphics elements. This specification allows any valid
/// SVG document subtree to be cloned."
///   - Every other SVG element is instanced (golden rule 2, the spec updated
///     and one browser shipping it; rulings svguse1-3, useclone1-2): Gecko
///     instances every SVG element but foreignObject from the same document
///     (SVGUseElement.cpp RemoveForbiddenNodes, pref
///     svg.use-element.graphics-element-restrictions = 1; firefox
///     8f4b9076fe39; probed in Firefox 161: defs, gradients, pattern, mask,
///     clipPath, marker, filter, style, script, view, animate, set and an
///     unknown SVG element are instanced). Blink lags - it instances SVG
///     1.1's list (IsDisallowedElement, chromium cafa3cc4d43), and its own
///     WPT commit 1682bdf5b4 (svg/styling/use-element-non-rendered-has-
///     selector.html, -sibling-selector.html) says so: "we do not clone all
///     elements into the <use> tree, contrary to what the SVG2 spec says"
///     (crbug 386610909, open); WebKit keeps the same list
///     (isDisallowedElement, WebKit 8f0490eaf51). Another document's subtree
///     follows the same rule: Gecko keeps only graphics elements there, by a
///     pref ("a compromise", its comment), while Blink lags - one declining
///     is no alignment.
///   - foreignObject and every element outside SVG are left out (golden rule
///     2, the spec updated and all three intentionally not following it;
///     ruling useclone1-1): Gecko bug 2080652 (34184ccdb968, 2026-10-21,
///     WPT export 73a91427c4: "Forbid foreignObject in <svg:use>. Even
///     same-origin. This introduces a lot of security edge cases like
///     clonable shadow DOM etc. Matches other engines."); Blink's
///     PostProcessInstanceTree names "<foreignObject>" as the element its
///     list removes; WebKit's list has none of them; svgwg#876 (open): the
///     WG's 2025-11-20 minutes say the spec text should follow the
///     implementations, and none draws a foreignObject or loads a frame in a
///     use tree. svg/struct/reftests/use-foreignObject.html fails in all three
///     (wpt.fyi 8becd6459e, 2026-12-02). So no HTML element - no frame,
///     media element, form control, script or custom element - is ever
///     instanced.
fn isLeftOut(element: *Instance) bool {
    const data = element_data.of(element) orelse return true;
    if (!std.mem.eql(u8, data.namespaceSlice() orelse "", svg_namespace)) return true;
    return std.mem.eql(u8, data.localName(), "foreignObject");
}

/// Whether `element` is in a use-element shadow tree: an element instance,
/// or a node script put there. The algorithms that make an instance inert
/// ask it ("script elements are inert"; a style element makes no sheet). A
/// document that never recorded a use tree answers with one bit (`seen`):
/// its trees are recorded before they are cloned (`rebuild`).
pub fn isInUseTree(element: *Instance) bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (!seen(node)) return false;
    return useHostOfRoot(node.getRoot()) != null;
}

/// SVG 2 5.5's invalid circular reference, as Blink's HasCycleUseReferencing
/// and the spec's ancestor rule find it.
fn hasCycle(use: *Instance, target: *Instance) !bool {
    if (target == use) return true;
    const target_node = instance_bridge.getNodeBase(target) orelse return true;
    const target_document = target_node.getNodeDocument();
    const target_id = idOf(target);
    var current = parentOrHost(use);
    while (current) |element| : (current = parentOrHost(element)) {
        if (element == target) return true;
        if (target_id.len != 0 and std.mem.eql(u8, idOf(element), target_id)) {
            const node = instance_bridge.getNodeBase(element) orelse continue;
            if (node.getNodeDocument() == target_document) return true;
        }
    }
    return false;
}

fn idOf(element: *Instance) []const u8 {
    const data = element_data.of(element) orelse return "";
    const attribute = data.findAttribute(null, "id") orelse return "";
    return attribute.value;
}

/// The parent element, or the host of a shadow root (Blink's
/// ParentOrShadowHostElement).
fn parentOrHost(element: *Instance) ?*Instance {
    const node = instance_bridge.getNodeBase(element) orelse return null;
    const parent = node.parent_node orelse return null;
    if (parent.node_type == NodeBase.ELEMENT_NODE) return instance_bridge.getInstanceTyped(Instance, parent);
    if (parent.node_type != NodeBase.DOCUMENT_FRAGMENT_NODE) return null;
    const instance = instance_bridge.getInstanceTyped(Instance, parent) orelse return null;
    if (instance.vtable != &interfaces.ShadowRoot.vtable) return null;
    return interfaces.ShadowRoot.get_host(instance) catch null;
}

/// The element instances: `target` and its subtree cloned node by node into
/// `document` (importNode, shallow, for each), the elements `isLeftOut`
/// names and what they hold left out.
fn cloneInstanceTree(allocator: Allocator, document: *Instance, target: *Instance) !*Instance {
    const root = try shallowClone(document, target);
    const Frame = struct { source: ?*Instance, clone: *Instance };
    var stack: std.ArrayListUnmanaged(Frame) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, .{ .source = try interfaces.Node.get_firstChild(target), .clone = root });
    while (stack.items.len != 0) {
        const frame = &stack.items[stack.items.len - 1];
        const source = frame.source orelse {
            _ = stack.pop();
            continue;
        };
        frame.source = try interfaces.Node.get_nextSibling(source);
        const parent_clone = frame.clone;
        const node_type = try interfaces.Node.get_nodeType(source);
        if (node_type == interfaces.Node.get_ELEMENT_NODE() and isLeftOut(source)) continue;
        const copy = try shallowClone(document, source);
        _ = try interfaces.Node.call_appendChild(parent_clone, copy);
        if (node_type == interfaces.Node.get_ELEMENT_NODE()) {
            if (try interfaces.Node.get_firstChild(source)) |first| try stack.append(allocator, .{ .source = first, .clone = copy });
        }
    }
    return root;
}

fn shallowClone(document: *Instance, node: *Instance) !*Instance {
    return interfaces.Document.call_importNode(document, node, webidl.Opt(typedefs.BooleanOrImportNodeOptions).passed(.{ .boolean = false }));
}

// ============================================================================
// The document's entries
// ============================================================================

fn stateOf(document: *Instance, create: bool) ?*DocumentState {
    const internal = document_internals.getInternal(document) orelse return null;
    if (!create) {
        const rare = internal.rareData() orelse return null;
        return &rare.use_shadow;
    }
    const rare = internal.ensureRareData(document) catch return null;
    return &rare.use_shadow;
}

fn entryFor(state: *DocumentState, use: *Instance) ?*Entry {
    for (state.entries.items) |*entry| {
        if (entry.use.isLive() and entry.use.instance == use) return entry;
    }
    return null;
}

fn recordEntry(state: *DocumentState, allocator: Allocator, use: *Instance, target: ?*Instance, id: []const u8) !void {
    // From now on the document's mutations are checked (`seen`).
    if (instance_bridge.getNodeBase(use)) |node| {
        if (node.getNodeDocument()) |document| {
            if (document.node_type == NodeBase.DOCUMENT_NODE) document.documentBits().use_trees_seen = true;
        }
    }
    const owned = try allocator.dupe(u8, id);
    errdefer allocator.free(owned);
    // Collected use elements go first.
    var index: usize = 0;
    while (index < state.entries.items.len) {
        if (!state.entries.items[index].use.isLive()) {
            allocator.free(state.entries.items[index].target_id);
            _ = state.entries.swapRemove(index);
            continue;
        }
        index += 1;
    }
    const link: ?same_object.Link = if (target) |t| same_object.Link.to(t) else null;
    if (entryFor(state, use)) |entry| {
        allocator.free(entry.target_id);
        entry.* = .{ .use = entry.use, .target = link, .target_id = owned };
        return;
    }
    try state.entries.append(allocator, .{ .use = same_object.Link.to(use), .target = link, .target_id = owned });
}

/// `use`'s tree comes from `external_target`'s document, or - null - from
/// its own.
fn recordSource(state: *DocumentState, allocator: Allocator, use: *Instance, external_target: ?*Instance) !void {
    // Collected use elements go first.
    var index = state.external.count();
    while (index > 0) {
        index -= 1;
        if (!state.external.values()[index].use.isLive()) state.external.swapRemoveAt(index);
    }
    const target = external_target orelse {
        _ = state.external.swapRemove(use);
        return;
    };
    const source = (try interfaces.Node.get_ownerDocument(target)) orelse {
        _ = state.external.swapRemove(use);
        return;
    };
    try state.external.put(allocator, use, .{ .use = same_object.Link.to(use), .document = same_object.Link.to(source) });
}

fn removeEntry(state: *DocumentState, allocator: Allocator, use: *Instance) void {
    var index: usize = 0;
    while (index < state.entries.items.len) {
        const entry = state.entries.items[index];
        if (!entry.use.isLive() or entry.use.instance == use) {
            allocator.free(entry.target_id);
            _ = state.entries.swapRemove(index);
            continue;
        }
        index += 1;
    }
}
