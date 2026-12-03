//! The generated [SameObject] caches' edges (binding3 item 9h).
//!
//! A generated [SameObject] getter caches the child its impl made in the
//! owner's generated state (`cached_<name>`), as a bare pointer. Whoever
//! wraps the child owns it: the wrapper cache frees it once its wrapper is
//! collected. A script read wraps it, and the binding ties its wrapper to the
//! owner's (interface.zig `recordSameObjectEdge`). A native read -
//! `interfaces.SVGAElement.get_href` from an extract-an-origin step - made a
//! child that nothing wrapped and nothing freed: an SVGAnimatedString, its
//! attribute name and its namespace per element (Codex row 45 Q14).
//!
//! So the getter traces the child it caches from its owner, whoever reads it
//! first (`made`): engine.traceChildChecked makes the child's wrapper in its
//! relevant realm, which then owns the child, and keeps it for exactly as
//! long as the owner's wrapper lives - or holds it until the owner gets one.
//! That is what a script read leaves, so a native read and a script read
//! leave one state. Blink keeps the same object the same way: the owner's
//! `Trace` visits the child's `Member<>` (Element::Trace visits its
//! ElementRareData, whose class_list_, dataset_ and attribute_map_ are
//! traced members).
//!
//! The edge is drawn FIRST and the cache names the child only once it is
//! drawn (lane keptchild1, queue 116 / GitHub #77): the child's wrap can run
//! out of memory, and a child cached with no edge was kept by no wrapper and
//! freed by nothing. On failure it goes back by what codegen declares it to
//! be (`Made`: made per miss, or the impl's). A live collection - it holds
//! its owner - is kept as WebKit keeps one (`keepCollection`, GitHub #83).
//!
//! The owner's destruction chain ends an edge still waiting for the owner's
//! wrapper (`end`): engine.forgetTracedChild, which an owner that can be
//! freed unwrapped calls from its teardown. The edge of an owner that has a
//! wrapper dies with the wrapper.
//!
//! The slot is the attribute's, in a namespace of its own ("SameObject:"),
//! apart from the slots impls trace their own children in.
//!
//! An ELEMENT's family-wide caches (classList, part, children, dataset,
//! attributeStyleMap, SVG's and MathML's style, SVG's className) are not in
//! its generated State but in its sparse rare block (lane cg1, N1;
//! dom.node_rare_data, lane rare1): `elementGet` / `elementReserve` /
//! `elementMade`, and `endElement` in the destruction chain. A div paid 56
//! bytes for 7 pointers that are null on nearly every element; the block
//! costs nothing until one is read, and 16 bytes for the first. classList is
//! bit 0, read with no popcount. Blink keeps the same objects in its
//! ElementRareDataVector (Element::classList() -> EnsureElementRareData()
//! .GetClassList / SetClassList; kDataset, kPart, kCssomMapWrapper) and the
//! children collection in NodeListsNodeData. The codegen decides which
//! caches go where (writer.zig `sameObjectPlace`). Identity is unchanged: a
//! field, once set, is never cleared while its element lives.
//!
//! A NODE's childNodes list is in the same block, for any node (lane nm2:
//! the block's word is the node's NodeBase's, and Node's State carried 8
//! bytes for the list on every node): `nodeGet` / `nodeReserve` /
//! `nodeMade` / `endNode`, which find the holder from the node's NodeBase,
//! not through Element's hook. Its slot IS cleared when the list is freed
//! before its node (the list holds the node, never the reverse:
//! dom.refcount's childNodesFreed): the next read makes a new list, as
//! Blink's and WebKit's NodeListsNodeData drop a collected child node list.
const std = @import("std");
const engine = @import("engine");
const runtime = @import("runtime");
const node_rare_data = @import("node_rare_data.zig");
const instance_bridge = @import("instance_bridge.zig");

/// The traced slot of the [SameObject] attribute whose cache is
/// `cached_<attribute>`.
fn slotOf(comptime attribute: []const u8) engine.TracedSlot {
    return .{ .name = "SameObject:" ++ attribute };
}

/// What a [SameObject] getter's child is to its owner when the edge that
/// keeps it cannot be drawn (lane keptchild1, queue 116 / GitHub #77;
/// [ruling keptchild1-1]). DECLARED by codegen (src/webidl/codegen/
/// same_object_children.zig), never inferred from the wrap state: a child
/// an impl keeps is as unwrapped on its first read as one it made for it.
pub const Made = enum {
    /// The impl made it for this cache miss and keeps nothing: the generated
    /// cache was to be its one owner. A failed keep frees it whole
    /// (runtime.gc.releaseFreshResult) - nothing else ever would.
    per_miss,
    /// The impl keeps it itself (DOMQuad's points, Element's NamedNodeMap):
    /// a failed keep leaves it to the impl, uncached, and the next read draws
    /// the edge again. The safe default: freeing it would free it under the
    /// impl - so an impl that keeps a copy must free it itself: its owner's
    /// teardown frees an unwrapped one (gc.releaseOwned,
    /// KeptChild.releaseOwned), or it draws its own edge before naming it.
    /// A copy only its getter reads is a second cache: drop it and declare
    /// the child made per miss (codegen same_object_children.zig).
    impl_keeps,
};

/// `child` was just made for `owner`'s [SameObject] `attribute`: `owner`
/// keeps it, as a script read would have it kept - THE EDGE FIRST, and the
/// caller names the child in its cache only once this returns (the lesson
/// architecture-draw-the-edge-before-the-owner-names-the-child.md, which the
/// generated caches were the last site of). The edge wraps the child in its
/// relevant realm (engine.traceChildChecked) - or holds it until an
/// unwrapped owner gets a wrapper - and that wrap can run out of memory
/// (ruling traceerr1-4). Then nothing changed: the child is unwrapped and
/// unmarked, no edge is drawn, and it goes back by `how` while the getter
/// fails. Before this the failure was dropped: the owner kept a child no
/// wrapper reached, which only a wrapper's end frees in Crane - it outlived
/// its owner, or, a live collection holding its owner, kept the whole tree
/// (tests/v8/leak2_fresh_result_wrap_failure_test.zig's kept children).
///
/// Blink cannot reach this state: DOMDataStore::SetWrapper has no
/// out-of-memory path (platform/bindings/dom_data_store.h), and the owner
/// keeps its child as a traced Member whether or not it is wrapped
/// (Element::classList -> NodeRareData::EnsureClassList,
/// core/dom/node_rare_data.h, chromium 0c007debb761). WebKit's binding
/// receives a `Ref<T>` from the getter; a child its wrapper never took dies
/// when that Ref drops (ChildNodeList.cpp). A failed keep here is that drop.
pub fn made(owner: *runtime.Instance, child: *runtime.Instance, comptime attribute: []const u8, comptime how: Made) engine.Error!void {
    engine.traceChildChecked(owner, child, slotOf(attribute)) catch |err| return giveBack(child, how, err);
}

/// `made` for a LIVE COLLECTION of `owner` - one that holds `owner` by its
/// root hold - kept as WebKit keeps one (`keepCollection`).
pub fn madeCollection(owner: *runtime.Instance, collection: *runtime.Instance, comptime attribute: []const u8, comptime how: Made) engine.Error!void {
    _ = keepCollection(owner, collection, slotOf(attribute)) catch |err| return giveBack(collection, how, err);
}

/// A failed keep's child goes back by `how`; the getter fails with `err`.
fn giveBack(child: *runtime.Instance, comptime how: Made, err: engine.Error) engine.Error {
    if (how == .per_miss) runtime.gc.releaseFreshResult(child);
    return err;
}

/// Whether a generated cache's `child` - its slab generation `generation`
/// when it was cached - is still that child: its slot not freed or reissued,
/// its teardown not begun. A generated cache of a live collection reads
/// through it (codegen's `cached_<name>_generation`): the cache is WEAK, as
/// WebKit's are, so a collection freed before its owner - one no script saw,
/// whose own weak wrapper owned it (`keepCollection`) - is made again, never
/// read freed. Two loads. Blink's owner caches are traced Members (Oilpan
/// frees owner and collection as one); its weak part is the Document's
/// LiveNodeListRegistry, which "weakly holds (node list, invalidation type)
/// pairs" and drops a dead list in ProcessCustomWeakness
/// (core/dom/live_node_list_registry.h, chromium 0c007debb761, BSD) - a
/// freed list is never read there either.
pub inline fn liveChild(child: *runtime.Instance, generation: u64) bool {
    return runtime.SlabAllocator.generationOf(child) == generation and !runtime.instance_lifecycle.isCleanedUp(child);
}

/// The rare-data fields whose child is a LIVE COLLECTION of its owner: a
/// node's childNodes NodeList and an element's children HTMLCollection. A
/// live collection holds its root - the owner - by a counted reference
/// (dom.node_holds.MemberHold, the collection's `root_hold`), released only
/// by the collection's own destructor.
fn holdsItsOwner(comptime field: node_rare_data.Field) bool {
    return field == .child_nodes or field == .children;
}

/// Keep live collection `collection` of `owner` in `slot`, as WebKit keeps
/// one (lane keptchild1, GitHub #83; rulings keptchild1-2, -5): true when
/// `owner`'s wrapper in its relevant realm keeps it by an edge, false when
/// only isolated worlds' wrappers do or its own wrapper owns it. For the generated caches (`madeCollection`) and every impl that
/// keeps a collection of its own (a select's options, a form's elements,
/// tables.Collection, LabelsCache, ElementInternals' labels).
///
/// - `owner` has a wrapper in any world (every script read: the binding's
///   `this`): an edge from each wrapper it has
///   (engine.traceChildFromWrappers) - its relevant realm's, and each
///   isolated world's (lane isoedge1, queue 124, GitHub #91; rulings
///   isoedge1-1, -2). An owner only a world wrapped (a DevTools or MCP
///   script's) once waited for its relevant realm's wrapper, holding the
///   collection strongly - the cycle below, through a world (keptchild1's
///   KNOWN GAP). Blink keeps an object from any world's wrapper
///   (DOMDataStore) and its collections from the object
///   (NodeListsNodeData's Members), so nothing waits there either.
/// - `owner` has none - a NATIVE read of a node no script wrapped
///   (dom/accessibility.zig naming a control): no edge. An edge from an
///   unwrapped owner waits in its realm's wrapper cache holding the child's
///   wrapper STRONGLY until the owner is wrapped or its teardown ends it -
///   and the collection holds the owner, so that teardown never comes: the
///   owner, its node document and that document's tree stayed until the
///   realm ended, with no failure needed
///   (tests/v8/keptchild1_native_collection_read_test.zig). The collection
///   gets its own wrapper instead, which owns it and is weak: the next full
///   collection frees it, and the owner's cache lets it go - the
///   destructor's clear (`collectionFreed`; dom.refcount's childNodesFreed)
///   or the cache's generation (`liveChild`) - and the next read makes
///   another. Script never saw it, so no identity is lost; a script read
///   wraps the owner first and keeps its list by an edge.
///
/// That is WebKit's model: the owner's cache of a collection is WEAK
/// (NodeListsNodeData's `SingleThreadWeakPtr<ChildNodeList>
/// m_childNodeList`, the m_atomNameCaches entries removed by ~LiveNodeList
/// and ~HTMLCollection; Source/WebCore/dom/NodeRareData.h,
/// ChildNodeList.cpp, WebKit 16e22b7ec4f0), the collection holds its owner
/// (`const Ref<ContainerNode> m_ownerNode`), and a collection's wrapper is
/// kept by its owner's opaque root only once script has given it
/// properties of its own (JSNodeListOwner::isReachableFromOpaqueRoots,
/// bindings/js/JSNodeListCustom.cpp) - a list no script saw lives only
/// while its reader's Ref does. Blink keeps owner and collection as traced
/// Members of each other (NodeListsNodeData's `Member<LiveNodeListBase>`
/// atomic_name_caches_, LiveNodeListBase's `Member<ContainerNode>
/// owner_node_`; core/dom/node_lists_node_data.h, live_node_list_base.h)
/// and Oilpan frees the pair as one - a cycle Crane's counts cannot see,
/// so Crane takes WebKit's shape. A collection's frees wait for the
/// agent's next safe point (runtime.gc.DeferredTeardown: nothing is freed
/// while a DOM algorithm is on the stack), so a native reader's use of it
/// is safe.
///
/// Fallible: the edge's wrap or the collection's own wrap can run out of
/// memory (ruling traceerr1-4). Then nothing changed - the collection is
/// unwrapped and unmarked, no edge is drawn - and the caller frees the
/// collection it made and fails its step; left, it would hold the owner and
/// its tree for good (queue 116). A wrap refused for any other reason (a
/// realm being torn down wraps nothing more) is no failure, as before.
pub fn keepCollection(owner: *runtime.Instance, collection: *runtime.Instance, slot: engine.TracedSlot) engine.Error!bool {
    switch (try engine.traceChildFromWrappers(owner, collection, slot)) {
        .relevant_realm => return true,
        // Only isolated worlds' wrappers keep it: false, so an impl's next
        // read keeps it again - on the relevant realm's wrapper once script
        // there has the owner. A world's wrapper can die while that one
        // lives, and an impl's cache has no binding edge of its own
        // ([ruling isoedge1-2]).
        .other_worlds => return false,
        .none => {},
    }
    // A realm with no engine wraps nothing and collects nothing.
    if (!collection.ctx.hasEngine()) return false;
    // A hit on a collection an earlier native read wrapped.
    if (engine.hasWrapper(collection)) return false;
    const wrapper = engine.retainValue(collection.ctx, .{ .instance = collection }) catch |err| {
        if (err == error.OutOfMemory) return err;
        return false;
    };
    wrapper.release();
    return false;
}

/// `collection` - a live collection rooted at `owner`, which it held - is
/// being freed: `owner`'s rare-data caches of it let it go, so the next read
/// makes another and none names a freed object. Called from the
/// collection's destructor while it still holds `owner` (WebKit's
/// ~ChildNodeList -> NodeListsNodeData::removeChildNodeList). Never makes a
/// wrapper; makes no engine call.
pub fn collectionFreed(owner: *runtime.Instance, collection: *runtime.Instance) void {
    // Through the accessors the getters use: a node's own holder for
    // childNodes, the element's for children (none for a non-element).
    if (instance_bridge.getNodeBase(owner)) |node| {
        if (node_rare_data.get(node.rare, .child_nodes) == collection) node_rare_data.clear(&node.rare, .child_nodes);
    }
    if (node_rare_data.access(owner)) |element| {
        if (node_rare_data.get(element.holder.*, .children) == collection) node_rare_data.clear(element.holder, .children);
    }
}

/// `owner` no longer keeps the child of its [SameObject] `attribute` that
/// `made` traced: end the edge, or the one waiting for `owner`'s wrapper -
/// for an impl that keeps the object itself (Element's NamedNodeMap) and
/// ends it in its teardown, as `end` does for a State's caches. Never makes
/// a wrapper.
pub fn forget(owner: *runtime.Instance, comptime attribute: []const u8) void {
    engine.forgetTracedChild(owner, slotOf(attribute));
}

/// `owner`'s destruction chain is at `State`'s level: end the edge each of
/// that level's cached children may still wait on (an owner freed before it
/// was ever wrapped). Never makes a wrapper; safe in any teardown, the
/// collector's included (engine.forgetTracedChild).
pub fn end(comptime State: type, owner: *runtime.Instance) void {
    const own = &owner.getState(State).own;
    inline for (comptime std.meta.fieldNames(@TypeOf(own.*)), comptime std.meta.fieldTypes(@TypeOf(own.*))) |field_name, field_type| {
        if (comptime std.mem.startsWith(u8, field_name, "cached_") and field_type == ?*runtime.Instance) {
            if (@field(own, field_name) != null) engine.forgetTracedChild(owner, slotOf(field_name["cached_".len..]));
        }
    }
}

// ============================================================================
// An element's caches: in its rare data
// ============================================================================

/// The child `owner`, an element, keeps in its rare data's `field`, or null
/// before it made one. The generated getter's hit: the element's holder,
/// then the field's slot (bit 0 needs no popcount). Never allocates.
pub inline fn elementGet(owner: *runtime.Instance, comptime field: node_rare_data.Field) ?*runtime.Instance {
    comptime std.debug.assert(node_rare_data.Value(field) == *runtime.Instance);
    return node_rare_data.get(node_rare_data.of(owner), field);
}

/// Give `field` its bit in `owner`'s rare data before the child is made, so
/// that keeping it after (`elementMade`) cannot fail: a child must not exist
/// unless it can be kept. InvalidStateError for an instance that is no
/// element.
pub fn elementReserve(owner: *runtime.Instance, comptime field: node_rare_data.Field) error{ OutOfMemory, InvalidStateError }!void {
    const access = node_rare_data.access(owner) orelse return error.InvalidStateError;
    try node_rare_data.reserve(node_rare_data.contextOf(owner), access.holder, field);
}

/// `child` was just made for `owner`'s [SameObject] `attribute`, whose
/// `field` `elementReserve` gave its bit: the element keeps it as `made`
/// (or, a live collection, `madeCollection`) does - the edge first - and
/// only then names it there, in place (the holder is read now - making the
/// child may have moved the block). On a failed keep nothing is named and
/// the child goes back by `how`. The store never allocates.
pub fn elementMade(owner: *runtime.Instance, comptime field: node_rare_data.Field, child: *runtime.Instance, comptime attribute: []const u8, comptime how: Made) engine.Error!void {
    // Kept first - a live collection as WebKit keeps one - and named only
    // once kept (`made`).
    if (comptime holdsItsOwner(field)) try madeCollection(owner, child, attribute, how) else try made(owner, child, attribute, how);
    const access = node_rare_data.access(owner).?;
    node_rare_data.putReserved(access.holder, field, child);
}

/// One rare-data cache of a level: its field and its attribute (the slot of
/// its edge).
pub const ElementCache = struct {
    field: node_rare_data.Field,
    attribute: []const u8,
};

/// `owner`'s destruction chain is at a level whose caches are `caches`, in
/// its rare data: end the edge each cached child may still wait on, as `end`
/// does for a State's. Runs before Element's teardown frees the block (the
/// chain runs a level before its parent's). The slots are left: the block
/// goes with the element. Never makes a wrapper.
pub fn endElement(owner: *runtime.Instance, comptime caches: []const ElementCache) void {
    const holder = node_rare_data.of(owner);
    if (holder.block == null) return;
    inline for (caches) |cache| {
        if (node_rare_data.get(holder, cache.field) != null) engine.forgetTracedChild(owner, slotOf(cache.attribute));
    }
}

// ============================================================================
// A node's caches: in its rare data, whatever kind of node it is
// ============================================================================

/// The child `owner`, a node, keeps in its rare data's `field`, or null
/// before it made one - and for an instance that is no live node. The
/// generated getter's hit. Never allocates.
pub inline fn nodeGet(owner: *runtime.Instance, comptime field: node_rare_data.Field) ?*runtime.Instance {
    comptime std.debug.assert(node_rare_data.Value(field) == *runtime.Instance);
    const node = instance_bridge.getNodeBase(owner) orelse return null;
    return node_rare_data.get(node.rare, field);
}

/// Give `field` its bit in `owner`'s rare data before the child is made, so
/// that keeping it after (`nodeMade`) cannot fail. InvalidStateError for an
/// instance that is no live node.
pub fn nodeReserve(owner: *runtime.Instance, comptime field: node_rare_data.Field) error{ OutOfMemory, InvalidStateError }!void {
    const node = instance_bridge.getNodeBase(owner) orelse return error.InvalidStateError;
    try node_rare_data.reserve(node.rareContext(), &node.rare, field);
}

/// `child` was just made for `owner`'s [SameObject] `attribute`, whose
/// `field` `nodeReserve` gave its bit: the node keeps it as `elementMade`
/// does - the edge first, then the name in place (the holder is read now -
/// making the child may have moved the block). The store never allocates.
pub fn nodeMade(owner: *runtime.Instance, comptime field: node_rare_data.Field, child: *runtime.Instance, comptime attribute: []const u8, comptime how: Made) engine.Error!void {
    // Kept first, named only once kept (`made`, `madeCollection`).
    if (comptime holdsItsOwner(field)) try madeCollection(owner, child, attribute, how) else try made(owner, child, attribute, how);
    const node = instance_bridge.getNodeBase(owner).?;
    node_rare_data.putReserved(&node.rare, field, child);
}

/// `owner`'s destruction chain is at Node's level, whose caches `caches` are
/// in its rare data: end the edge each cached child may still wait on, as
/// `end` does for a State's. Runs before Node's teardown frees the block.
/// Never makes a wrapper.
pub fn endNode(owner: *runtime.Instance, comptime caches: []const ElementCache) void {
    const node = instance_bridge.getNodeBase(owner) orelse return;
    if (node.rare.block == null) return;
    inline for (caches) |cache| {
        if (node_rare_data.get(node.rare, cache.field) != null) engine.forgetTracedChild(owner, slotOf(cache.attribute));
    }
}
