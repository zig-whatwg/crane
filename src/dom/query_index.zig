//! A document's query index (lane qperf1, GitHub #553, [ruling qperf1-4]
//! design B): which of the document's elements have a class, and which have
//! an attribute of a name - and, for a name an exact-value query asks
//! about, which have each value - so querySelector and querySelectorAll
//! test only the elements that can match instead of walking the document.
//!
//! VALID AT ONE TREE VERSION. The index is built in one walk of the
//! document's light tree (no shadow tree, no template contents: what the
//! query's walk visits) at the document's DOM tree version
//! (refcount.treeVersion), which every insertion, removal, move, adoption
//! and attribute change moves. A query asks for it at the version it runs
//! at; a stale one is freed, never read. So no mutation hook keeps it: a
//! page that changes its tree pays nothing for it, and a page that never
//! queries never builds one.
//!
//! BUILT ON THE SECOND QUERY AT A VERSION (`want`): a build is one walk plus
//! an append per class and per attribute, more than one query's walk. A
//! script that changes the tree between every two queries - mutate, query,
//! mutate - would rebuild it for every query and pay more than the walks it
//! replaces; the first query at a version walks as before, and the second
//! builds the index the rest read.
//!
//! WHAT IT DOES NOT COVER YET. A selector whose subject names no class, no
//! attribute name and no exact value (`li:first-child`, `:where(...)`,
//! `article:has(...)`) walks as before: the index has no tag-name postings
//! (GitHub #565). And a script that changes the tree between queries never
//! reads an index, because a mutation drops it instead of updating it
//! (GitHub #566). Design A of the ruling, per-element bloom filters kept by
//! the insertion and attribute-change steps, covered both. But it cost
//! 1.5-8.5% on the DOM mutation rows, four of them over the 3% bar, and it
//! stayed 2.5-13x behind Chrome on the attribute rows this index brings to
//! parity ([ruling qperf1-10]; the three-arm round in
//! wpt-results/lanes/qperf1/evidence/measure/three-arms-noB-B-A.txt).
//!
//! What it holds, all in tree order (an element's index is its position in
//! the walk): `elements`, every element; `classes`, a class token's record
//! id (attribute_values: one record per token, the class matcher's own
//! operand) to the elements whose class list has it; `names`, an attribute
//! name id (attribute_names: one id per name) to the elements that have an
//! attribute of that name; and, made on demand from a name's list, `values`,
//! an attribute value id to the elements of that list whose attribute of
//! that name has it. Ids are compared, never bytes: a record cannot be freed
//! while an attribute names it, and freeing that attribute moves the
//! version.
//!
//! The engines: Blink and Gecko keep no such index - they skip subtrees with
//! a per-element bloom filter of the subtree's class and attribute names
//! (selector_query.cc ExecuteSearchSingleCompound, CouldMatchFilter;
//! dom_apis.rs query_selector_fast, subtree_may_have_hashes), design A of
//! the ruling. WebKit starts an attribute-equals walk at the document's
//! cached first element with that attribute
//! (SelectorQuery.cpp executeSingleAttributeExactSelectorData,
//! Document::cachedFirstElementWithAttribute), a one-entry form of this
//! index. Crane's ids make the index cheap to build and exact to read.
const std = @import("std");
const runtime = @import("runtime");
const NodeBase = @import("node_base.zig").NodeBase;
const element_data = @import("element_data.zig");
const attribute_values = @import("attribute_values.zig");
const attribute_names = @import("attribute_names.zig");

/// Positions in `Index.elements`, ascending: tree order.
pub const Postings = std.ArrayList(u32);

/// A name's values: each value id to its elements, made from the name's
/// postings on the first exact-value query about the name.
const ValueMap = std.AutoHashMapUnmanaged(u32, Postings);

/// What an index holds (tests: tree_ordered_map.queryIndexStats): its
/// candidate lists, the elements they name, and the value entries made for
/// exact-value queries.
pub const Stats = struct {
    lists: usize = 0,
    nodes: usize = 0,
    values: usize = 0,
};

pub const Index = struct {
    allocator: std.mem.Allocator,
    /// The tree version the walk read.
    version: u64,
    elements: std.ArrayList(*NodeBase) = .empty,
    classes: std.AutoHashMapUnmanaged(u32, Postings) = .empty,
    names: std.AutoHashMapUnmanaged(u32, Postings) = .empty,
    // tombstones: lives one tree version (the whole index is freed when the version moves), and loses an entry only when filling it failed for memory
    values: std.AutoHashMapUnmanaged(u32, ValueMap) = .empty,

    pub fn deinit(self: *Index) void {
        const a = self.allocator;
        self.elements.deinit(a);
        freeMap(a, &self.classes);
        freeMap(a, &self.names);
        var it = self.values.valueIterator();
        while (it.next()) |map| freeMap(a, map);
        self.values.deinit(a);
    }

    pub fn stats(self: *const Index) Stats {
        var out: Stats = .{ .lists = self.classes.count() + self.names.count() };
        inline for (.{ &self.classes, &self.names }) |map| {
            var it = map.valueIterator();
            while (it.next()) |list| out.nodes += list.items.len;
        }
        var maps = self.values.valueIterator();
        while (maps.next()) |map| {
            var it = map.valueIterator();
            while (it.next()) |list| out.values += list.items.len;
        }
        return out;
    }

    fn freeMap(a: std.mem.Allocator, map: anytype) void {
        var it = map.valueIterator();
        while (it.next()) |list| list.deinit(a);
        map.deinit(a);
    }

    /// The elements whose class list has the token `token` (a one-token
    /// record id), or none.
    pub fn withClass(self: *const Index, token: attribute_values.ValueId) []const u32 {
        const list = self.classes.getPtr(@backingInt(token)) orelse return &.{};
        return list.items;
    }

    /// The elements with an attribute named `name`, or none.
    pub fn withName(self: *const Index, name: attribute_names.NameId) []const u32 {
        const list = self.names.getPtr(@backingInt(name)) orelse return &.{};
        return list.items;
    }

    /// The elements whose attribute named `name` has the value `value`,
    /// made from `name`'s list on the first ask; null when it cannot be made
    /// (out of memory), and the caller reads `withName`.
    pub fn withValue(self: *Index, name: attribute_names.NameId, value: attribute_values.ValueId, scope: *runtime.BrowserScope) ?[]const u32 {
        const a = self.allocator;
        const gop = self.values.getOrPut(a, @backingInt(name)) catch return null;
        if (!gop.found_existing) {
            gop.value_ptr.* = .empty;
            fillValues(a, gop.value_ptr, self.elements.items, self.withName(name), name, scope) catch {
                freeMap(a, gop.value_ptr);
                self.values.removeByPtr(gop.key_ptr);
                return null;
            };
        }
        const list = gop.value_ptr.getPtr(@backingInt(value)) orelse return &.{};
        return list.items;
    }

    fn fillValues(a: std.mem.Allocator, map: *ValueMap, elements: []const *NodeBase, positions: []const u32, name: attribute_names.NameId, scope: *runtime.BrowserScope) !void {
        for (positions) |position| {
            const element = elements[position].registeredInstance() orelse continue;
            const data = element_data.ofIn(element, scope) orelse continue;
            const index = data.indexOfNameId(name) orelse continue;
            const value = data.valueIdAt(index) orelse continue;
            const gop = try map.getOrPut(a, @backingInt(value));
            if (!gop.found_existing) gop.value_ptr.* = .empty;
            try gop.value_ptr.append(a, position);
        }
    }
};

/// The index's place in a document's query caches (tree_ordered_map
/// QueryCaches): the index while it is current, and the version the last
/// query that could have used one ran at.
pub const Slot = struct {
    index: ?*Index = null,
    /// A query that could use an index ran at this version and walked: the
    /// next one at the same version builds it.
    wanted: ?u64 = null,

    pub fn deinit(self: *Slot) void {
        self.drop();
    }

    fn drop(self: *Slot) void {
        const index = self.index orelse return;
        const allocator = index.allocator;
        index.deinit();
        allocator.destroy(index);
        self.index = null;
    }

    /// The index of `root` - a Document's tree node - at `version`, or null:
    /// none yet at this version (the first query at a version walks, the
    /// second builds), or no memory to build one. A stale index is freed
    /// here, never read.
    pub fn current(self: *Slot, allocator: std.mem.Allocator, root: *NodeBase, scope: *runtime.BrowserScope, version: u64) ?*Index {
        if (self.index) |index| {
            if (index.version == version) return index;
            self.drop();
        }
        if (self.wanted != version) {
            self.wanted = version;
            return null;
        }
        const index = allocator.create(Index) catch return null;
        index.* = .{ .allocator = allocator, .version = version };
        build(index, root, scope) catch {
            index.deinit();
            allocator.destroy(index);
            return null;
        };
        self.index = index;
        return index;
    }
};

/// The one walk: every element of `root`'s light tree in tree order, its
/// attribute names and its class tokens.
fn build(index: *Index, root: *NodeBase, scope: *runtime.BrowserScope) !void {
    const a = index.allocator;
    const values = attribute_values.classTable(scope);
    var node: ?*NodeBase = following(root, root);
    while (node) |current| : (node = following(current, root)) {
        if (current.node_type != NodeBase.ELEMENT_NODE) continue;
        const element = current.registeredInstance() orelse continue;
        const data = element_data.ofIn(element, scope) orelse continue;
        const position: u32 = @intCast(index.elements.items.len);
        try index.elements.append(a, current);
        for (data.entryIds()) |entry| {
            const gop = try index.names.getOrPut(a, @backingInt(entry.name));
            if (!gop.found_existing) gop.value_ptr.* = .empty;
            try gop.value_ptr.append(a, position);
        }
        const class = data.classId();
        if (class == .empty) continue;
        const table = values orelse continue;
        if (class.isOneToken()) {
            try addClass(index, class, position);
        } else {
            const names = try table.classNames(class);
            for (names.tokens()) |token| try addClass(index, token, position);
        }
    }
}

fn addClass(index: *Index, token: attribute_values.ValueId, position: u32) !void {
    const gop = try index.classes.getOrPut(index.allocator, @backingInt(token));
    if (!gop.found_existing) gop.value_ptr.* = .empty;
    // A class list is an ordered SET: a token once per element.
    const list = gop.value_ptr;
    if (list.items.len > 0 and list.items[list.items.len - 1] == position) return;
    try list.append(index.allocator, position);
}

/// The node after `node` in tree order within `root`'s descendants.
fn following(node: *NodeBase, root: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != root) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}
