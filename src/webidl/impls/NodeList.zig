//! Implementation for NodeList interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-nodelist
//! WHATWG DOM Standard §4.2.6
//!
//! A NodeList object is a collection of nodes, usually returned by
//! properties such as Node.childNodes and methods such as
//! document.querySelectorAll().
//!
//! ## Live vs Static Collections
//!
//! Per spec (https://dom.spec.whatwg.org/#concept-collection):
//! - A collection can be either **live** or **static**
//! - If a collection is live, the attributes and methods operate on the
//!   **actual underlying data**, not a snapshot
//! - Node.childNodes returns a **live** NodeList
//! - document.querySelectorAll() returns a **static** NodeList
//!
//! ## [SameObject] Semantics
//!
//! The `childNodes` attribute has [SameObject] extended attribute, meaning
//! the same NodeList object must be returned on every access. This is
//! achieved by caching the NodeList in Node's internal state.
//!
//! ## Implementation
//!
//! Live NodeLists query their root on demand. Tree-only filters
//! may reuse an indexed cursor when the node document and its mutation version
//! still match. Association-dependent lists are recomputed on every read.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const infra = @import("infra");
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;
const engine = @import("engine");
const NodeList = interfaces.NodeList;
const dom = @import("dom");
const node_holds = dom.node_holds;
const live_collections = dom.live_collections;

pub const State = NodeList.State;

pub const ImplError = error{
    NotImplemented,
    InvalidState,
    OutOfMemory,
};

/// Type of live collection filter
pub const LiveCollectionType = enum {
    labels,
    named_controls,
    named_form_images,
    elements_by_name,
    /// Match all direct children (for Node.childNodes)
    children,
    /// Match elements by tag name (for getElementsByTagName)
    elements_by_tag,
    /// Match elements by class name (for getElementsByClassName)
    elements_by_class,
    /// Match elements by namespace and local name
    elements_by_ns,
};

/// Internal state for NodeList implementation
/// NodeList can be either live (reflecting DOM changes) or static (snapshot)
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// A static list's nodes, which it HOLDS for as long as it lives,
    /// whatever happens to the trees they came from: Blink's StaticNodeList
    /// holds HeapVector<Member<Node>> (core/dom/static_node_list.h), WebKit's
    /// Vector<Ref<Node>>. Counted holds, no wrapper per node, traced while
    /// the list's wrapper is kept (`traceHeldNodes`; the wrapper redesign's
    /// P6, src/dom/node_holds.zig). Held as bare pointers, a node whose
    /// detached tree was collected was freed under the list
    /// (crane/ed-static-nodelist-gc.html). Live lists query on demand and
    /// hold nothing here.
    held: node_holds.Holder,

    /// Whether this is a live NodeList (reflects DOM changes) or static
    is_live: bool = false,

    /// For live NodeLists, the root node to query from
    root: ?*runtime.Instance = null,
    root_generation: u64 = 0,
    /// A live list HOLDS its root (refcount design 5h; WebKit's
    /// LiveNodeList keeps `Ref<ContainerNode> m_ownerNode`, its
    /// ChildNodeList `Ref<ContainerNode> m_parent`): one counted reference
    /// for its life, and its wrapper keeps the root's opaque root
    /// (`live_collections.root_slot`). A RadioNodeList's root is a
    /// collection, kept but not counted.
    root_hold: node_holds.MemberHold = .{},
    cache: live_collections.IndexCache = .{},
    /// A named list's name (getElementsByName, a form's named controls and
    /// images) and, for getElementsByName, the items its count walked
    /// (live_collections.ItemList; GitHub #552), valid with `cache`. Out of
    /// line: a list with no name - every childNodes list - pays one pointer,
    /// 8 bytes fewer than the name's slice it replaced.
    named: ?*Named = null,

    /// Type of live collection (determines what nodes match)
    live_type: LiveCollectionType = .children,

    /// Filter parameters for live collections
    /// For elements_by_tag: the tag name to match
    /// For elements_by_class: the class name to match
    filter_name: ?[]const u8 = null,

    /// Namespace URI for elements_by_ns filter
    filter_namespace: ?[]const u8 = null,

    pub fn init(allocator: std.mem.Allocator) InternalState {
        return .{
            .allocator = allocator,
            .held = node_holds.Holder.init(allocator),
        };
    }

    /// runtime.VTable.trace_held_nodes (the wrapper redesign's P6, design
    /// 4.4 "Holders"): a static list's nodes (Blink's StaticNodeTypeList::
    /// Trace visits nodes_, core/dom/static_node_list.h, Chromium
    /// 131.0.6778.0) and a live list's root (LiveNodeListBase traces its
    /// owner node), in the collector's atomic pause. Makes no wrapper.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = Accessor.get(instance) orelse return;
        self.held.trace(tracer);
        self.root_hold.trace(tracer);
    }

    pub fn deinit(self: *InternalState, list: *runtime.Instance) void {
        self.held.release();
        self.root_hold.release(list, live_collections.root_slot);
        if (self.named) |named| {
            named.items.deinit(self.allocator);
            self.allocator.free(named.name);
            self.allocator.destroy(named);
        }
        // Note: filter_name and filter_namespace are slices into
        // other owned memory, don't free them here
    }
};

/// A named list's out-of-line state (`InternalState.named`).
const Named = struct {
    name: []const u8,
    items: live_collections.ItemList = .{},

    fn make(allocator: std.mem.Allocator, name: []const u8) !*Named {
        const named = try allocator.create(Named);
        errdefer allocator.destroy(named);
        named.* = .{ .name = try allocator.dupe(u8, name) };
        return named;
    }
};

/// Get internal state from instance using shared accessor
const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // Other impls fill a static list they created (an element's labels).
    @import("dom").node_lists.install(.{ .set_static = &setStaticNodes, .set_static_bases = &setStaticBases, .labels = &makeLabels, .named_controls = &makeNamedControls, .named_form_images = &makeNamedFormImages, .elements_by_name = &makeElementsByName, .child_nodes = &makeChildNodes });
}

fn makeElementsByName(list: *runtime.Instance, document: *runtime.Instance, name: []const u8) !void {
    const internal = getInternal(list) orelse return error.InvalidState;
    internal.named = try Named.make(internal.allocator, name);
    internal.is_live = true;
    internal.root = document;
    internal.root_generation = runtime.SlabAllocator.generationOf(document);
    internal.root_hold.take(list, document, live_collections.root_slot);
    internal.live_type = .elements_by_name;
}

fn makeNamedControls(list: *runtime.Instance, collection: *runtime.Instance, name: []const u8) !void {
    const internal = getInternal(list) orelse return error.InvalidState;
    internal.named = try Named.make(internal.allocator, name);
    // The same retained root mechanism serves a collection as a labels target.
    try makeLabels(list, collection);
    internal.live_type = .named_controls;
}

fn namedControlAt(internal: *InternalState, wanted: ?u32, count: *u32) ?*runtime.Instance {
    const collection = internal.root orelse return null;
    if (runtime.SlabAllocator.generationOf(collection) != internal.root_generation or runtime.instance_lifecycle.isCleanedUp(collection)) return null;
    const name = (internal.named orelse return null).name;
    const length = interfaces.HTMLCollection.get_length(collection) catch return null;
    var index: u32 = 0;
    while (index < length) : (index += 1) {
        const element = (interfaces.HTMLCollection.call_item(collection, index) catch null) orelse continue;
        if (!@import("html").form_associated.hasControlName(element, name)) continue;
        if (wanted) |target| if (count.* == target) return element;
        count.* += 1;
    }
    return null;
}

fn makeNamedFormImages(list: *runtime.Instance, form: *runtime.Instance, name: []const u8) !void {
    const internal = getInternal(list) orelse return error.InvalidState;
    internal.named = try Named.make(internal.allocator, name);
    // Hold the form directly: a temporary backing HTMLCollection would have
    // no native owner (MemberHold only counts nodes), codex-lpo Q6.
    try makeLabels(list, form);
    internal.live_type = .named_form_images;
}

fn namedFormImageAt(internal: *InternalState, wanted: ?u32, count: *u32) ?*runtime.Instance {
    const form = internal.root orelse return null;
    if (runtime.SlabAllocator.generationOf(form) != internal.root_generation or runtime.instance_lifecycle.isCleanedUp(form)) return null;
    const name = (internal.named orelse return null).name;
    const forms = @import("html").form_associated;
    const root = forms.rootOf(form);
    var node: ?*runtime.Instance = root;
    // HTML form named getter step 2: image candidates in tree order. Query
    // association on every read, as names and owners can change independently.
    while (node) |element| : (node = forms.nextInTree(element, root, false)) {
        if (element.stateAs(interfaces.HTMLImageElement.State) == null) continue;
        if (forms.formOwner(element) != form or !forms.hasControlName(element, name)) continue;
        if (wanted) |target| if (count.* == target) return element;
        count.* += 1;
    }
    return null;
}

fn makeLabels(list: *runtime.Instance, element: *runtime.Instance) !void {
    const internal = getInternal(list) orelse return error.InvalidState;
    internal.is_live = true;
    internal.live_type = .labels;
    internal.root = element;
    internal.root_generation = runtime.SlabAllocator.generationOf(element);
    internal.root_hold.take(list, element, live_collections.root_slot);
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);

    // Initialize internal state
    const state = instance.getState(State);
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = InternalState.init(allocator);
    state.own._internal = internal;

    // Initialize length to 0
    state.own.length = 0;

    return instance;
}

/// dom.node_lists: make an empty list the static list of `nodes`, held.
/// `within`: a node they all descend from (no longer needed: the list's
/// trace finds their trees in the collector's pause).
fn setStaticNodes(list: *runtime.Instance, nodes: []const *runtime.Instance, within: ?*runtime.Instance) anyerror!void {
    _ = within;
    clear(list);
    const internal = getInternal(list) orelse return error.InvalidState;
    try internal.held.hold(*runtime.Instance, nodes);
    list.getState(State).own.length = @intCast(internal.held.holds.len);
}

/// dom.node_lists: `setStaticNodes`, given the tree nodes, all descendants
/// of `within`.
fn setStaticBases(list: *runtime.Instance, nodes: []const *@import("dom").NodeBase, within: *@import("dom").NodeBase) anyerror!void {
    _ = within;
    clear(list);
    const internal = getInternal(list) orelse return error.InvalidState;
    try internal.held.hold(*@import("dom").NodeBase, nodes);
    list.getState(State).own.length = @intCast(internal.held.holds.len);
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        // A childNodes list's owner caches it raw: it lets go of it now.
        if (internal.is_live and internal.live_type == .children) {
            if (internal.root_hold.get()) |owner| @import("dom").refcount.childNodesFreed(owner, instance);
        }
        internal.deinit(instance);

        // Return the block itself, not just what it points to.
        // `internal.deinit()` releases the strings and lists the state
        // OWNS; without this the state struct stays allocated for the
        // life of the process - measured at 208 bytes per discarded
        // element across the impls still doing it this way.
        runtime.arenaOf(instance).destroy(InternalState, internal);
        state.own._internal = null;
    }
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// Getter for length
/// Spec: https://dom.spec.whatwg.org/#dom-nodelist-length
/// Returns the number of nodes in the collection.
/// For live collections, queries the root node on-demand.
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const internal = getInternal(instance) orelse return 0;

    // For live collections, query on-demand
    if (internal.is_live) {
        return getLiveLength(internal);
    }

    // For static collections, the held nodes
    return @intCast(internal.held.holds.len);
}

/// Operation: item(index)
/// Spec: https://dom.spec.whatwg.org/#dom-nodelist-item
/// Returns the node at the given index, or null if out of bounds.
/// For live collections, queries the root node on-demand.
pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;

    // For live collections, query on-demand
    if (internal.is_live) {
        return getLiveItem(internal, index);
    }

    // For static collections, the held node; null out of bounds, per spec.
    return internal.held.get(index);
}

// ============================================================================
// Internal helper functions (for DOM implementation)
// ============================================================================

/// Clear all nodes from the list, letting go of its holds.
pub fn clear(instance: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    internal.held.release();

    // Update length in state
    const state = instance.getState(State);
    state.own.length = 0;
}

// ============================================================================
// Live Collection Support
// ============================================================================

/// `dom.node_lists.childNodes`: make `instance` - just created, empty - the
/// live NodeList of `root`'s children that Node.childNodes returns.
/// This is a live collection that reflects changes to the DOM tree
/// Spec: https://dom.spec.whatwg.org/#concept-collection-live
fn makeChildNodes(instance: *runtime.Instance, root: *runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidState;

    // Configure as a live collection
    internal.is_live = true;
    internal.root = root;
    internal.root_generation = runtime.SlabAllocator.generationOf(root);
    internal.root_hold.take(instance, root, live_collections.root_slot);
    internal.live_type = .children;
}

/// Get the length of a live collection by querying the root node
/// For .children type, counts direct children of root
fn getLiveLength(internal: *InternalState) u32 {
    const root = internal.root orelse return 0;

    switch (internal.live_type) {
        .elements_by_name => {
            if (!prepareCache(internal)) return 0;
            const named = internal.named orelse return 0;
            var walk = NameWalk.init(root, named.name);
            return named.items.count(&internal.cache, internal.allocator, &walk);
        },
        .named_controls => {
            // Form-owner association needs invalidation beyond tree versions.
            var count: u32 = 0;
            _ = namedControlAt(internal, null, &count);
            return count;
        },
        .named_form_images => {
            var count: u32 = 0;
            _ = namedFormImageAt(internal, null, &count);
            return count;
        },
        .labels => {
            // Label association needs invalidation beyond tree versions.
            if (runtime.SlabAllocator.generationOf(root) != internal.root_generation or runtime.instance_lifecycle.isCleanedUp(root)) return 0;
            const labels = @import("html").form_associated.labelsOf(internal.allocator, root) catch return 0;
            defer internal.allocator.free(labels);
            return @intCast(labels.len);
        },
        .children => {
            if (!prepareCache(internal)) return 0;
            if (internal.cache.version != null) {
                var walk = ChildrenWalk{ .root = root };
                return internal.cache.count(&walk);
            }
            // Keep the existing null-version traversal until the counter is wired:
            // count the root's direct children along the tree's links.
            return childCount(root);
        },
        // Other live collection types can be added here
        else => return 0,
    }
}

/// The number of `root`'s children, along its NodeBase's sibling links: the
/// count Node's own helper made. A safety limit stops a corrupted tree's cycle
/// from hanging the count.
fn childCount(root: *runtime.Instance) u32 {
    const base = @import("dom").instance_bridge.getNodeBase(@ptrCast(root)) orelse return 0;
    const max_iterations: u32 = 1_000_000;
    var count: u32 = 0;
    var child = base.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        count += 1;
        if (count >= max_iterations) return count;
    }
    return count;
}

/// Get the nth item from a live collection by querying the root node
/// For .children type, returns the nth direct child
fn getLiveItem(internal: *InternalState, index: u32) ?*runtime.Instance {
    const root = internal.root orelse return null;

    switch (internal.live_type) {
        .elements_by_name => {
            if (!prepareCache(internal)) return null;
            const named = internal.named orelse return null;
            var walk = NameWalk.init(root, named.name);
            return named.items.item(&internal.cache, &walk, index);
        },
        .named_controls => {
            // Form-owner association needs invalidation beyond tree versions.
            var count: u32 = 0;
            return namedControlAt(internal, index, &count);
        },
        .named_form_images => {
            var count: u32 = 0;
            return namedFormImageAt(internal, index, &count);
        },
        .labels => {
            // Label association needs invalidation beyond tree versions.
            if (runtime.SlabAllocator.generationOf(root) != internal.root_generation or runtime.instance_lifecycle.isCleanedUp(root)) return null;
            const labels = @import("html").form_associated.labelsOf(internal.allocator, root) catch return null;
            defer internal.allocator.free(labels);
            return if (index < labels.len) labels[index] else null;
        },
        .children => {
            if (!prepareCache(internal)) return null;
            if (internal.cache.version != null) {
                var walk = ChildrenWalk{ .root = root };
                return internal.cache.item(&walk, index);
            }
            // Keep the existing null-version traversal until the counter is wired.
            // Walk children to find the nth one
            var child = interfaces.Node.get_firstChild(root) catch null;
            var current_index: u32 = 0;

            while (child) |c| {
                if (current_index == index) {
                    return c;
                }
                current_index += 1;
                child = interfaces.Node.get_nextSibling(c) catch null;
            }
            return null;
        },
        // Other live collection types can be added here
        else => return null,
    }
}

fn prepareCache(internal: *InternalState) bool {
    const root = internal.root orelse return false;
    // Nothing changed since the last full check: one registry read.
    const root_base = internal.root_hold.liveBase();
    if (root_base) |base| if (internal.cache.fresh(base)) return true;
    const link = live_collections.Link{ .instance = root, .generation = internal.root_generation };
    if (link.get() == null) {
        internal.cache = .{};
        dropItems(internal);
        return false;
    }
    const document = live_collections.nodeDocument(root);
    const version = if (document) |doc| live_collections.treeVersion(doc) else null;
    // A cache that begins again (a moved version, an adopted root) drops the
    // items counted under it.
    if (!internal.cache.begin(link, document, version)) dropItems(internal);
    if (root_base) |base| internal.cache.keyDocument(base);
    return true;
}

fn dropItems(internal: *InternalState) void {
    if (internal.named) |named| named.items.drop();
}

const ChildrenWalk = struct {
    root: *runtime.Instance,

    pub fn first(self: *@This()) ?*runtime.Instance {
        return interfaces.Node.get_firstChild(self.root) catch null;
    }
    pub fn next(_: *@This(), node: *runtime.Instance) ?*runtime.Instance {
        return interfaces.Node.get_nextSibling(node) catch null;
    }
};

/// HTML 3.1.3 getElementsByName: "all the HTML elements in that document
/// that have a name attribute whose value is identical to the elementName
/// argument, in tree order" - a present name="" matches "", a missing name
/// never does (Blink NameNodeList::ElementMatches, name_node_list.cc; WebKit
/// NameNodeList::elementMatches; Gecko Document::MatchNameAttribute).
///
/// The walk follows the document's own tree links (NodeBase: light tree
/// only, so no shadow tree and no template contents) and reads each
/// element's namespace and name attribute in place (dom.element_data), in
/// its Browser's tables found once: no allocation, no generated-layer call
/// per node. It read each node through get_firstChild, get_nextSibling,
/// get_namespaceURI and call_getAttributeNS, two DOMStrings allocated per
/// element - 44% of getElementsByName's reads in getAttributeNS alone
/// (GitHub #552's profile).
const NameWalk = struct {
    root_instance: *runtime.Instance,
    name: []const u8,
    /// The root's tree node and its Browser's tables, filled on the walk's
    /// first step (`prepare`): a list whose kept items answer the read never
    /// walks, and pays for neither (lane gebn1, GitHub #595: two NodeBase
    /// lookups and a scope read on every `.length` and `[i]` of a counted
    /// list). The per-node loop reads them from here, as it did when they
    /// were filled up front.
    root: *dom.NodeBase = undefined,
    scope: *runtime.BrowserScope = undefined,
    prepared: bool = false,

    fn init(root: *runtime.Instance, name: []const u8) NameWalk {
        return .{ .root_instance = root, .name = name };
    }

    fn prepare(self: *@This()) bool {
        if (self.prepared) return true;
        self.root = dom.instance_bridge.getNodeBase(@ptrCast(self.root_instance)) orelse return false;
        self.scope = runtime.BrowserScope.ofInstance(self.root_instance);
        self.prepared = true;
        return true;
    }

    pub fn first(self: *@This()) ?*runtime.Instance {
        if (!self.prepare()) return null;
        return self.seek(self.root.firstChild());
    }
    pub fn next(self: *@This(), node: *runtime.Instance) ?*runtime.Instance {
        if (!self.prepare()) return null;
        const base = dom.instance_bridge.getNodeBase(@ptrCast(node)) orelse return null;
        return self.seek(self.following(base));
    }
    fn seek(self: *@This(), start: ?*dom.NodeBase) ?*runtime.Instance {
        var current = start;
        while (current) |node| : (current = self.following(node)) {
            if (self.matches(node)) |element| return element;
        }
        return null;
    }
    /// The node after `node` in tree order among the root's descendants.
    fn following(self: *@This(), node: *dom.NodeBase) ?*dom.NodeBase {
        if (node.firstChild()) |child| return child;
        var current = node;
        while (current != self.root) {
            if (current.next_sibling) |sibling| return sibling;
            current = current.parent_node orelse return null;
        }
        return null;
    }
    fn matches(self: *@This(), node: *dom.NodeBase) ?*runtime.Instance {
        if (node.node_type != dom.NodeBase.ELEMENT_NODE) return null;
        const element = node.registeredInstance() orelse return null;
        const data = dom.element_data.ofIn(element, self.scope) orelse return null;
        if (!data.name.isHtml()) return null;
        const value = data.findValue(null, "name") orelse return null;
        return if (std.mem.eql(u8, value, self.name)) element else null;
    }
};
