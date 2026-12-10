//! Implementation for HTMLAllCollection interface: `document.all`.
//!
//! Spec: https://html.spec.whatwg.org/multipage/common-dom-interfaces.html#the-htmlallcollection-interface
//!
//! "All HTMLAllCollection objects are rooted at a Document and have a filter
//! that matches all elements, so the elements represented by the collection
//! of an HTMLAllCollection object consist of all the descendant elements of
//! the root Document." Its [[IsHTMLDDA]] slot (typeof "undefined", falsy,
//! loosely equal to null and undefined) and its [[Call]] are the engine
//! adapter's: the generated binding marks the template undetectable and
//! callable, and the call runs `call_item`.
//!
//! Like an HTMLCollection (Blink's HTMLAllCollection is one, of type kDocAll),
//! the collection HOLDS its root (node_holds.MemberHold, the edge in
//! `live_collections.root_slot`), so script that keeps only `document.all`
//! keeps its document; and it reads the root's descendants through a
//! live_collections.IndexCache, so an indexed loop over an unchanged tree is
//! linear (Blink's CollectionIndexCache).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const webidl = @import("webidl");
const engine = @import("engine");
const dom = @import("dom");
const live_collections = dom.live_collections;
const node_holds = dom.node_holds;
const tree_ordered_map = dom.tree_ordered_map;
const HTMLAllCollection = interfaces.HTMLAllCollection;

pub const State = HTMLAllCollection.State;

pub const ImplError = error{ InvalidStateError, IndexSizeError, OutOfMemory };

/// `interfaces.HTMLAllCollection.initWith(.., .{ .all_root = document })`:
/// the Document the collection is rooted at (Document.get_all).
pub const construction_args = .{"all_root"};

pub const InternalState = struct {
    /// The root Document, held for the collection's life.
    root_hold: node_holds.MemberHold = .{},
    /// The root's descendant elements' count and the last element read, valid
    /// while the root's tree version is unmoved.
    cache: live_collections.IndexCache = .{},

    /// runtime.VTable.trace_held_nodes: the root, in the collector's atomic
    /// pause (as HTMLCollection traces its root).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = getInternal(instance) orelse return;
        self.root_hold.trace(tracer);
    }
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = allocator;
    _ = StateType;
    const state = instance.stateAs(State) orelse return error.InvalidStateError;
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = .{};
    state.own._internal = internal;
    if (@hasField(@TypeOf(args), "all_root")) internal.root_hold.take(instance, args.all_root, live_collections.root_slot);
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    internal.root_hold.release(instance, live_collections.root_slot);
    runtime.arenaOf(instance).destroy(InternalState, internal);
}

/// The root Document, while it lives.
fn rootOf(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.root_hold.get();
}

/// The elements the collection represents, in tree order: the root's
/// descendant elements.
const Walk = struct {
    root: *dom.NodeBase,

    pub fn first(self: Walk) ?*runtime.Instance {
        return self.elementFrom(self.root.firstChild());
    }

    pub fn next(self: Walk, after: *runtime.Instance) ?*runtime.Instance {
        const base = dom.instance_bridge.getNodeBase(@ptrCast(after)) orelse return null;
        return self.elementFrom(nextInTreeOrder(base, self.root));
    }

    fn elementFrom(self: Walk, start: ?*dom.NodeBase) ?*runtime.Instance {
        var at = start;
        while (at) |node| : (at = nextInTreeOrder(node, self.root)) {
            if (node.node_type != dom.NodeBase.ELEMENT_NODE) continue;
            if (dom.instance_bridge.getInstance(node)) |element| return @ptrCast(@alignCast(element));
        }
        return null;
    }
};

/// The node after `node` in tree order within `root`'s subtree.
fn nextInTreeOrder(node: *dom.NodeBase, root: *dom.NodeBase) ?*dom.NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != root) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}

/// The collection's walk with its cache brought up to date: kept while the
/// root's tree version has not moved (live_collections.IndexCache.fresh),
/// begun again otherwise. Null once the root is gone.
fn reader(instance: *runtime.Instance) ?struct { internal: *InternalState, walk: Walk } {
    const internal = getInternal(instance) orelse return null;
    const root = internal.root_hold.get() orelse {
        internal.cache = .{};
        return null;
    };
    const root_base = internal.root_hold.liveBase() orelse return null;
    if (!internal.cache.fresh(root_base)) {
        const document = live_collections.nodeDocument(root);
        const version = if (document) |d| live_collections.treeVersion(d) else null;
        _ = internal.cache.begin(live_collections.Link.to(root), document, version);
        internal.cache.keyDocument(root_base);
    }
    return .{ .internal = internal, .walk = .{ .root = root_base } };
}

/// Getter for length: "return the number of nodes represented by the
/// collection."
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const read = reader(instance) orelse return 0;
    return read.internal.cache.count(read.walk);
}

/// "Get the "all"-indexed element": "return the index-th element in
/// collection, or null if there is no such index-th element."
fn indexed(instance: *runtime.Instance, index: u32) ?*runtime.Instance {
    const read = reader(instance) orelse return null;
    return read.internal.cache.item(read.walk, index);
}

/// The indexed property getter: "the result of getting the "all"-indexed
/// element from this given the passed index." The supported property
/// indices are HTMLCollection's - the represented elements' - so an index
/// past them is none (IndexSizeError: no such indexed property).
pub fn call_getter(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    return indexed(instance, index) orelse error.IndexSizeError;
}

/// "Get the "all"-named element(s)" from this collection given `name`.
fn named(instance: *runtime.Instance, name: []const u8) !?typedefs.HTMLCollectionOrElement {
    // 1. "If name is the empty string, return null."
    if (name.len == 0) return null;
    const root = rootOf(instance) orelse return null;
    // 2. "Let subCollection be an HTMLCollection object rooted at the same
    //    Document as collection, whose filter matches only elements that are
    //    either: "all"-named elements with a name attribute equal to name,
    //    or, elements with an ID equal to name."
    // 3-4. One element: that element; none: null. Counted first, so a single
    //    match makes no collection.
    const answer = tree_ordered_map.named(root, .all, name);
    if (answer.count == 0) return null;
    if (answer.count == 1) return .{ .element = answer.first orelse return null };
    // 5. "Otherwise, return subCollection": live, and the same object while
    //    its wrapper lives (Blink's Document::DocumentAllNamedItems, a cached
    //    collection of type kDocumentAllNamedItems).
    return .{ .htmlcollection = try tree_ordered_map.namedCollection(root, .all, name) };
}

/// Operation: namedItem(name): "return the result of getting the
/// "all"-named element(s) from this given name." Also the named property
/// getter.
pub fn call_namedItem(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?typedefs.HTMLCollectionOrElement {
    return named(instance, name.asSlice());
}

/// Operation: item, which is also the legacy caller (`document.all(x)`).
/// Spec: https://html.spec.whatwg.org/multipage/common-dom-interfaces.html#dom-htmlallcollection-item
pub fn call_item(instance: *runtime.Instance, nameOrIndex: webidl.Opt(runtime.DOMString)) anyerror!?typedefs.HTMLCollectionOrElement {
    // 1. If nameOrIndex was not provided, return null.
    if (!nameOrIndex.wasPassed()) return null;
    // 2. Return the result of getting the "all"-indexed or named element(s)
    //    from this, given nameOrIndex:
    const key = nameOrIndex.getValue().asSlice();
    // 2.1. "If nameOrIndex, converted to a JavaScript String value, is an
    //      array index property name, return the result of getting the
    //      "all"-indexed element from collection given the number represented
    //      by nameOrIndex."
    if (arrayIndex(key)) |index| {
        const element = indexed(instance, index) orelse return null;
        return .{ .element = element };
    }
    // 2.2. "Return the result of getting the "all"-named element(s) from
    //      collection given nameOrIndex."
    return named(instance, key);
}

/// ECMAScript's array index: a String that is the canonical numeric string
/// of an integer in [0, 2^32 - 2] - "0", or digits with no leading zero.
fn arrayIndex(key: []const u8) ?u32 {
    if (key.len == 0 or key.len > 10) return null;
    if (key.len > 1 and key[0] == '0') return null;
    var value: u64 = 0;
    for (key) |c| {
        if (c < '0' or c > '9') return null;
        value = value * 10 + (c - '0');
    }
    if (value > std.math.maxInt(u32) - 1) return null;
    return @intCast(value);
}

/// The supported property names: "the non-empty values of all the id
/// attributes of all the elements represented by the collection, and the
/// non-empty values of all the name attributes of all the "all"-named
/// elements represented by the collection, in tree order, ignoring later
/// duplicates, with the id of an element preceding its name if it
/// contributes both, they differ from each other, and neither is the
/// duplicate of an earlier entry."
pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
    const root = rootOf(instance) orelse return &.{};
    return tree_ordered_map.supportedNames(root, .all, allocator);
}

/// Whether `name` is one of the supported property names, for one name.
pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
    const root = rootOf(instance) orelse return false;
    return tree_ordered_map.isNamed(root, .all, name.asSlice());
}
