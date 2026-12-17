//! A document's query index (lane qperf1, GitHub #553, [rulings qperf1-4,
//! qperf1-10, qperf1-13] design B): for a class token or an attribute name a
//! query has asked about, the document's elements that have it - and, for a
//! name an exact-value query asks about, those elements by value - so
//! querySelector and querySelectorAll test only the elements that can match
//! instead of walking the document.
//!
//! VALID AT ONE TREE VERSION. Each list is made by a walk of the document's
//! light tree (no shadow tree, no template contents: what the query's walk
//! visits) at the document's DOM tree version (refcount.treeVersion), which
//! every insertion, removal, move, adoption and attribute change moves. A
//! query asks for the index at the version it runs at; a stale one is freed,
//! never read. So no mutation hook keeps it: a page that changes its tree
//! pays nothing for it, and a page that never queries makes no list.
//!
//! ONLY WHAT QUERIES ASK FOR, ON THE SECOND ASK ([ruling qperf1-13]). A
//! requirement - a class token, an attribute name - gets its list the second
//! time a query asks for it at one version: the first query walks as before
//! and marks it wanted, so a script that changes the tree between every two
//! queries never pays for a list it will not read. A compound's wanted
//! requirements are made together, in one walk. Each list is exact-size, in
//! tree order, of the elements themselves (no array of every element), and a
//! name's values are one array of (value, position) pairs sorted by value,
//! made on the first exact-value query of that name - no list per value.
//! The whole-document index this replaced (an entry per class token and per
//! attribute of every element, a 16-slot list per distinct value) held about
//! 39 bytes per element on a 53,000-element page and 8.6 MB more on the
//! agent queries' page (the Mac memory pass of a195d76f7); this one holds 8
//! bytes per element a queried requirement names, and 8 more per element of
//! a name an exact value asks about.
//!
//! WHAT IT DOES NOT COVER YET. A selector whose subject names no class, no
//! attribute name and no exact value (`li:first-child`, `:where(...)`,
//! `article:has(...)`) walks as before: the index has no tag-name lists
//! (GitHub #565). And a script that changes the tree between queries never
//! reads an index, because a mutation drops it instead of updating it
//! (GitHub #566). Design A of the ruling, per-element bloom filters kept by
//! the insertion and attribute-change steps, covered both. But it cost
//! 1.5-8.5% on the DOM mutation rows, four of them over the 3% bar, and it
//! stayed 2.5-13x behind Chrome on the attribute rows this index brings to
//! parity ([ruling qperf1-10]; the three-arm round in
//! wpt-results/lanes/qperf1/evidence/measure/three-arms-noB-B-A.txt).
//!
//! Keys are ids, never bytes: a class token's record id (attribute_values:
//! one record per token, the class matcher's own operand), an attribute
//! name's id (attribute_names: one per name) and a value's id. A record an
//! attribute names cannot be freed, and freeing that attribute moves the
//! version. A class operand a query made for a token no element has yet is
//! a parked record that can be freed while the tree stands still, and its
//! slot reused for another token: the index is dropped whenever the class
//! table's `operand_frees` moves, as the matcher's cached operands are.
//!
//! The engines: Blink and Gecko keep no such index - they skip subtrees with
//! a per-element bloom filter of the subtree's class and attribute names
//! (selector_query.cc ExecuteSearchSingleCompound, CouldMatchFilter;
//! dom_apis.rs query_selector_fast, subtree_may_have_hashes), design A of
//! the ruling. WebKit starts an attribute-equals walk at the document's
//! cached first element with that attribute
//! (SelectorQuery.cpp executeSingleAttributeExactSelectorData,
//! Document::cachedFirstElementWithAttribute), a one-entry form of these
//! lists. Crane's ids make a list cheap to make and exact to read.
const std = @import("std");
const runtime = @import("runtime");
const NodeBase = @import("node_base.zig").NodeBase;
const element_data = @import("element_data.zig");
const attribute_values = @import("attribute_values.zig");
const attribute_names = @import("attribute_names.zig");

/// What an index holds (tests: tree_ordered_map.queryIndexStats): its
/// made lists, the elements they name, and the value entries made for
/// exact-value queries.
pub const Stats = struct {
    lists: usize = 0,
    nodes: usize = 0,
    values: usize = 0,
};

/// A requirement a list answers: a class token (its record id), or an
/// attribute name in no namespace - one name id, or two whose union is the
/// candidates (an attribute selector's name with upper case in an HTML
/// document: an HTML element compares the lowercase name, any other the
/// name as written).
pub const Key = struct {
    kind: Kind,
    first: u32,
    second: u32,

    pub const Kind = enum(u8) { class, name };

    pub fn class(token: attribute_values.ValueId) Key {
        return .{ .kind = .class, .first = @backingInt(token), .second = @backingInt(token) };
    }

    pub fn name(first: attribute_names.NameId, second: attribute_names.NameId) Key {
        return .{ .kind = .name, .first = @backingInt(first), .second = @backingInt(second) };
    }
};

/// A name's value entry: an element's value id and its position in the
/// name's list.
pub const ValueRef = struct {
    value: u32,
    position: u32,

    fn lessThan(_: void, a: ValueRef, b: ValueRef) bool {
        return a.value < b.value or (a.value == b.value and a.position < b.position);
    }
};

const Entry = struct {
    /// False while the requirement is only wanted: asked once at this
    /// version, with no list yet.
    made: bool = false,
    /// The elements with it, in tree order; exact-size.
    nodes: []const *NodeBase = &.{},
    /// Every element of `nodes` by its value of the name, sorted by value
    /// then position: made on the first exact-value query of a one-name
    /// list.
    values: ?[]const ValueRef = null,

    fn deinit(self: *Entry, allocator: std.mem.Allocator) void {
        allocator.free(self.nodes);
        if (self.values) |values| allocator.free(values);
    }
};

/// The elements a query tests: a list, or the run of a name's value entries
/// with one value (each names a position in the list).
pub const Candidates = struct {
    nodes: []const *NodeBase = &.{},
    refs: ?[]const ValueRef = null,

    pub fn count(self: Candidates) usize {
        return if (self.refs) |refs| refs.len else self.nodes.len;
    }

    pub fn iterator(self: Candidates) Iterator {
        return .{ .candidates = self };
    }

    pub const Iterator = struct {
        candidates: Candidates,
        at: usize = 0,

        pub fn next(self: *Iterator) ?*NodeBase {
            const c = self.candidates;
            if (self.at >= c.count()) return null;
            defer self.at += 1;
            return if (c.refs) |refs| c.nodes[refs[self.at].position] else c.nodes[self.at];
        }
    };
};

/// The most requirements one walk makes (one compound's).
pub const max_keys = 8;

pub const Index = struct {
    allocator: std.mem.Allocator,
    /// The tree version every list was made at.
    version: u64,
    /// The class table's `operand_frees` when the index was made.
    operand_frees: u64,
    // tombstones: lives one tree version (emptied when the version moves), and no entry is removed within a version
    entries: std.AutoHashMapUnmanaged(Key, Entry) = .empty,

    pub fn deinit(self: *Index) void {
        self.freeLists();
        self.entries.deinit(self.allocator);
    }

    fn freeLists(self: *Index) void {
        var it = self.entries.valueIterator();
        while (it.next()) |entry| entry.deinit(self.allocator);
    }

    /// Empties the index for `version`: every list freed, the table's room
    /// kept (a script that changes the tree between queries makes no
    /// allocation here per query).
    fn reset(self: *Index, version: u64, operand_frees: u64) void {
        self.freeLists();
        self.entries.clearRetainingCapacity();
        self.version = version;
        self.operand_frees = operand_frees;
    }

    pub fn stats(self: *const Index) Stats {
        var out: Stats = .{};
        var it = self.entries.valueIterator();
        while (it.next()) |entry| {
            if (!entry.made) continue;
            out.lists += 1;
            out.nodes += entry.nodes.len;
            if (entry.values) |values| out.values += values.len;
        }
        return out;
    }

    /// `key`'s list, if made at this version.
    pub fn list(self: *const Index, key: Key) ?[]const *NodeBase {
        const entry = self.entries.getPtr(key) orelse return null;
        return if (entry.made) entry.nodes else null;
    }

    /// Notes a query's ask for `key`, which has no list: true at its second
    /// ask at this version (make it now), false at its first (now wanted)
    /// or with no memory to note it.
    pub fn want(self: *Index, key: Key) bool {
        const gop = self.entries.getOrPut(self.allocator, key) catch return false;
        if (gop.found_existing) return !gop.value_ptr.made;
        gop.value_ptr.* = .{};
        return false;
    }

    /// Makes the lists of `keys` (each wanted, none made) in one walk of
    /// `root`'s light tree. On an error none is made and each stays wanted.
    /// At most `max_keys` keys (one compound's).
    pub fn make(self: *Index, keys: []const Key, root: *NodeBase, scope: *runtime.BrowserScope) error{OutOfMemory}!void {
        const a = self.allocator;
        var lists: [max_keys]std.ArrayList(*NodeBase) = @splat(.empty);
        defer for (lists[0..keys.len]) |*l| l.deinit(a);
        const table = attribute_values.classTable(scope);
        var node: ?*NodeBase = following(root, root);
        while (node) |current| : (node = following(current, root)) {
            if (current.node_type != NodeBase.ELEMENT_NODE) continue;
            const element = current.registeredInstance() orelse continue;
            const data = element_data.ofIn(element, scope) orelse continue;
            for (keys, 0..) |key, i| {
                if (try has(key, data, table)) try lists[i].append(a, current);
            }
        }
        // Exact-size copies: what the index keeps (a list's growth room,
        // which a shrink in place would keep allocated, is freed).
        var made: [max_keys][]*NodeBase = undefined;
        var count: usize = 0;
        errdefer for (made[0..count]) |slice| a.free(slice);
        for (lists[0..keys.len]) |*l| {
            made[count] = try a.dupe(*NodeBase, l.items);
            count += 1;
        }
        for (keys, made[0..keys.len]) |key, slice| {
            const entry = self.entries.getPtr(key).?;
            entry.* = .{ .made = true, .nodes = slice };
        }
    }

    /// The elements of `key`'s made one-name list whose attribute `name` has
    /// value `value`: the run of the list's value entries, made on the first
    /// exact-value ask. Null with no memory to make them (the caller reads
    /// the name's list).
    pub fn withValue(self: *Index, key: Key, name: attribute_names.NameId, value: attribute_values.ValueId, scope: *runtime.BrowserScope) ?Candidates {
        const entry = self.entries.getPtr(key) orelse return null;
        if (!entry.made) return null;
        const values = entry.values orelse made: {
            const refs = valuesOf(self.allocator, entry.nodes, name, scope) catch return null;
            entry.values = refs;
            break :made refs;
        };
        const wanted = @backingInt(value);
        const start = std.sort.lowerBound(ValueRef, values, wanted, struct {
            fn order(v: u32, ref: ValueRef) std.math.Order {
                return std.math.order(v, ref.value);
            }
        }.order);
        var end = start;
        while (end < values.len and values[end].value == wanted) end += 1;
        return .{ .nodes = entry.nodes, .refs = values[start..end] };
    }
};

/// Whether `data`'s element has `key`'s requirement.
fn has(key: Key, data: element_data.View, table: ?*attribute_values.Table) error{OutOfMemory}!bool {
    switch (key.kind) {
        .class => {
            const id = data.classId();
            if (id == .empty) return false;
            // A class value means its Browser made the table.
            return table.?.hasToken(id, @fromBackingInt(key.first));
        },
        .name => {
            if (data.indexOfNameId(@fromBackingInt(key.first)) != null) return true;
            return key.second != key.first and data.indexOfNameId(@fromBackingInt(key.second)) != null;
        },
    }
}

/// `nodes`' value entries for `name`, sorted by value then position; exact
/// size.
fn valuesOf(allocator: std.mem.Allocator, nodes: []const *NodeBase, name: attribute_names.NameId, scope: *runtime.BrowserScope) error{OutOfMemory}![]ValueRef {
    var refs: std.ArrayList(ValueRef) = try .initCapacity(allocator, nodes.len);
    errdefer refs.deinit(allocator);
    for (nodes, 0..) |node, position| {
        const element = node.registeredInstance() orelse continue;
        const data = element_data.ofIn(element, scope) orelse continue;
        const index = data.indexOfNameId(name) orelse continue;
        const value = data.valueIdAt(index) orelse continue;
        refs.appendAssumeCapacity(.{ .value = @backingInt(value), .position = @intCast(position) });
    }
    std.sort.pdq(ValueRef, refs.items, {}, ValueRef.lessThan);
    return refs.toOwnedSlice(allocator);
}

/// The index's place in a document's query caches (tree_ordered_map
/// QueryCaches): the index of the current tree version.
pub const Slot = struct {
    index: ?*Index = null,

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

    /// The index at `version` - emptied on the first ask at a version - or
    /// null with no memory. A stale index's lists (another version, or a
    /// class operand freed since they were made) are freed here, never read.
    pub fn current(self: *Slot, allocator: std.mem.Allocator, scope: *runtime.BrowserScope, version: u64) ?*Index {
        const frees = operandFrees(scope);
        if (self.index) |index| {
            if (index.version != version or index.operand_frees != frees) index.reset(version, frees);
            return index;
        }
        const index = allocator.create(Index) catch return null;
        index.* = .{ .allocator = allocator, .version = version, .operand_frees = frees };
        self.index = index;
        return index;
    }
};

fn operandFrees(scope: *runtime.BrowserScope) u64 {
    const table = attribute_values.tableOf(scope) orelse return 0;
    return table.operand_frees;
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
