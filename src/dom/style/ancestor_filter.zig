//! An ancestor Bloom filter for the style walk (GitHub #119, [rulings
//! load119-31, load119-34], (iv)): Blink's SelectorFilter
//! (core/css/selector_filter.cc) with RuleData's descendant selector
//! identifier hashes (core/css/rule_set.cc, RuleData::
//! ComputeEntirelyCoveredByBucketing and CollectDescendantSelectorIdentifierHashes),
//! read for the design. A style rule records, when its sheet is compiled,
//! up to four hashes of the ids, classes and type names its ancestor
//! compounds require (`Hashes.ofComplex`); the update walk keeps a counting
//! Bloom filter of the ids, classes and type names of the element's
//! ancestors in its tree (`Walk`); a candidate one of whose hashes the
//! filter has never seen cannot match, and is rejected before the matcher
//! walks the ancestors. On a saved espn.com copy 99.4% of the candidates
//! that reach the combinator walk are rejected so
//! (wpt-results/lanes/load119/walkprof-319b1ac79/filter_probe.mjs).
//!
//! A false negative is a wrong style, so the filter only ever rejects on a
//! hash a matching ancestor would have added:
//! - a hash comes only from a compound the selector reaches through a
//!   descendant or child combinator - an ancestor of the subject, as every
//!   compound before it is the subject, an ancestor of it or a sibling of
//!   one - never from inside :not(), :is(), :where(), :has() or
//!   :nth-child(of S);
//! - names are lowercased on both sides (a quirks-mode document compares
//!   classes and ids case-insensitively), so case only adds false
//!   positives;
//! - a selector with :host, ::slotted(), ::part(), :scope, a relative
//!   selector or an unresolved `&` records no hash: its ancestors are not
//!   the element's tree's alone;
//! - the walk holds ancestors of document-tree elements only; an element
//!   in a shadow tree, and every read outside the walk, uses no filter.
const std = @import("std");
const builtin = @import("builtin");
const selector = @import("selector");
const infra = @import("infra");
const runtime = @import("runtime");
const NodeBase = @import("../node_base.zig").NodeBase;
const element_data = @import("../element_data.zig");

pub const Filter = infra.AncestorBloomFilter;

pub const Kind = enum(u8) { tag = 't', id = 'i', class = 'c' };

/// A name's hash for `kind`, ASCII-lowercased (FNV-1a over the kind's byte
/// and the name). Public for the tests that check what a walk's filter
/// holds (tests/html/load119_ancestor_filter_walk_test.zig).
pub fn hashOf(kind: Kind, name: []const u8) u32 {
    var h: u32 = 2166136261;
    h ^= @backingInt(kind);
    h *%= 16777619;
    for (name) |byte| {
        h ^= std.ascii.toLower(byte);
        h *%= 16777619;
    }
    return h;
}

/// The hashes a style rule's ancestors must all carry.
pub const Hashes = struct {
    items: [capacity]u32 = undefined,
    len: u8 = 0,

    pub const capacity = 4;

    fn add(self: *Hashes, hash: u32) void {
        if (self.len == capacity) return;
        for (self.items[0..self.len]) |known| if (known == hash) return;
        self.items[self.len] = hash;
        self.len += 1;
    }

    /// Up to four hashes of `complex`'s ancestor compounds' ids, classes
    /// and type names, nearest first; empty when it has none, or when its
    /// ancestors are not the element's tree's alone.
    pub fn ofComplex(complex: *const selector.ComplexSelector) Hashes {
        var out: Hashes = .{};
        if (complex.is_relative or !compoundAllowsFilter(&complex.compound)) return .{};
        for (complex.combinators) |*pair| if (!compoundAllowsFilter(&pair.compound)) return .{};
        for (complex.combinators) |*pair| {
            switch (pair.combinator) {
                .Descendant, .Child => {},
                // A sibling of the subject or of one of its ancestors: no
                // ancestor of it necessarily carries its names.
                .NextSibling, .SubsequentSibling => continue,
            }
            for (pair.compound.simple_selectors) |*simple| switch (simple.*) {
                .Id => |id| out.add(hashOf(.id, id.id)),
                .Class => |class| out.add(hashOf(.class, class.class_name)),
                .Type => |t| out.add(hashOf(.tag, t.lower_name)),
                else => {},
            };
            if (out.len == capacity) break;
        }
        return out;
    }

    /// Whether `filter` rules the rule out: one of its hashes is on no
    /// ancestor (Blink's SelectorFilter::FastRejectSelector).
    pub fn rejectedBy(self: *const Hashes, filter: *const Filter) bool {
        for (self.items[0..self.len]) |hash| if (!filter.mightContain(hash)) return true;
        return false;
    }
};

/// Whether a compound leaves the selector's ancestors in the element's own
/// tree.
fn compoundAllowsFilter(compound: *const selector.CompoundSelector) bool {
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .Nesting => return false,
        .PseudoElement => |pseudo| if (pseudo.argument != null or pseudo.part_names.len != 0 or std.mem.eql(u8, pseudo.name, "slotted") or std.mem.eql(u8, pseudo.name, "part")) return false,
        .PseudoClass => |pseudo| switch (pseudo.kind) {
            .Host, .Scope => return false,
            else => {},
        },
        else => {},
    };
    return true;
}

/// An update walk's ancestor filter (engine.updateSubtree): the ids, classes
/// and type names of the document-tree elements above the one being
/// resolved, pushed as the walk goes down in tree order and removed as it
/// leaves them (Blink's SelectorFilter::PushParent and PopParent).
pub const Walk = struct {
    allocator: std.mem.Allocator,
    filter: Filter = .init(),
    /// The elements whose names are in the filter, outermost first.
    stack: std.ArrayList(Entry) = .empty,
    /// Each entry's hashes, as added (so each comes out as it went in).
    hashes: std.ArrayList(u32) = .empty,
    /// An allocation failed while the walk kept its stack: the stack may
    /// miss an ancestor of what follows, and a filter missing one rejects a
    /// rule that matches. Every later element is resolved unfiltered
    /// ([ruling load119-40]).
    off: bool = false,
    /// Debug builds: the elements pushed, which the update adds to its
    /// document's count (engine Rare.ancestor_filter_pushes).
    pushes: if (builtin.mode == .debug) usize else void = if (builtin.mode == .debug) 0 else {},

    const Entry = struct { node: *NodeBase, first_hash: usize };

    pub fn deinit(self: *Walk) void {
        self.stack.deinit(self.allocator);
        self.hashes.deinit(self.allocator);
    }

    /// The filter for resolving `node`, after the walk's elements that are
    /// not its ancestors are removed; null for a node out of the document
    /// tree (a shadow tree's: its ancestors are not the walk's), whose
    /// candidates are matched unfiltered.
    pub fn enter(self: *Walk, node: *NodeBase) ?*const Filter {
        if (self.off or !inDocumentTree(node)) return null;
        while (self.stack.items.len > 0 and self.stack.items[self.stack.items.len - 1].node != node.parent_node) self.pop();
        if (self.stack.items.len == 0 and !parentIsDocument(node)) {
            // The walk starts below the document element: its ancestors.
            self.pushAncestors(node) catch {
                self.off = true;
                return null;
            };
        }
        return &self.filter;
    }

    /// `node`, resolved, joins the ancestors of what follows it in the walk.
    pub fn push(self: *Walk, node: *NodeBase) void {
        if (self.off or !inDocumentTree(node)) return;
        self.pushOne(node) catch {
            self.off = true;
        };
    }

    fn pushAncestors(self: *Walk, node: *NodeBase) std.mem.Allocator.Error!void {
        var chain: std.ArrayList(*NodeBase) = .empty;
        defer chain.deinit(self.allocator);
        var at = node.parent_node;
        while (at) |n| : (at = n.parent_node) {
            if (n.node_type != NodeBase.ELEMENT_NODE) break;
            try chain.append(self.allocator, n);
        }
        var i = chain.items.len;
        while (i > 0) {
            i -= 1;
            try self.pushOne(chain.items[i]);
        }
    }

    /// All or nothing: on an allocation failure the hashes list is as it
    /// was and the filter unchanged, so the stack and the filter stay in
    /// step (the caller turns the walk's filter off).
    fn pushOne(self: *Walk, node: *NodeBase) std.mem.Allocator.Error!void {
        try self.stack.ensureUnusedCapacity(self.allocator, 1);
        const first = self.hashes.items.len;
        errdefer self.hashes.shrinkRetainingCapacity(first);
        if (node.registeredInstance()) |element| if (element_data.of(element)) |data| {
            try self.hashes.append(self.allocator, hashOf(.tag, data.localName()));
            const id = data.idValue();
            if (id.len != 0) try self.hashes.append(self.allocator, hashOf(.id, id));
            var classes = std.mem.tokenizeAny(u8, data.classValue(), " \t\n\x0c\r");
            while (classes.next()) |class| try self.hashes.append(self.allocator, hashOf(.class, class));
        };
        for (self.hashes.items[first..]) |hash| self.filter.add(hash);
        self.stack.appendAssumeCapacity(.{ .node = node, .first_hash = first });
        if (builtin.mode == .debug) self.pushes += 1;
    }

    fn pop(self: *Walk) void {
        const entry = self.stack.pop().?;
        for (self.hashes.items[entry.first_hash..]) |hash| self.filter.remove(hash);
        self.hashes.shrinkRetainingCapacity(entry.first_hash);
    }
};

fn inDocumentTree(node: *NodeBase) bool {
    var root = node;
    while (root.parent_node) |parent| root = parent;
    return root.node_type == NodeBase.DOCUMENT_NODE;
}

fn parentIsDocument(node: *NodeBase) bool {
    const parent = node.parent_node orelse return true;
    return parent.node_type == NodeBase.DOCUMENT_NODE;
}
