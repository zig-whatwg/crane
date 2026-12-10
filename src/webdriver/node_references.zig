//! A WebDriver session's node references (W3C WebDriver 12, "Elements"):
//! the "browsing context group node map" - a weak map from nodes to their
//! WebDriver node ids - and the "navigable seen nodes map", the ids each
//! navigable has handed out.
//!
//! WEAK, as the spec's map is: an entry names its node by address and slab
//! generation (html.user_input.Weak), never holding it, so a reference keeps
//! nothing alive and a collected node's reference finds no node (stale
//! element reference). No counted reference, no traced edge: this is a
//! name, as CDP's document bindings are (src/devtools/dom_node_map.zig), not
//! a hold (src/AGENTS.md, "DOM lifetime").
//!
//! A node's id is made in the navigable that first serialized it, and only
//! that navigable "has seen" it: a reference is known only in the browsing
//! context whose active document's navigable made it ("a node reference is
//! known"). Ids are globally unique strings: UUIDs from the platform's
//! randomness, as New Session's id is (protocol.generateSessionId).
//!
//! On the Browser's thread only, like every remote end step.

const std = @import("std");
const runtime = @import("runtime");
const platform = @import("platform");
const Weak = @import("html").user_input.Weak;

const Instance = runtime.Instance;

/// A WebDriver node id: a UUID's 36 characters.
pub const Id = [36]u8;

pub const Store = struct {
    allocator: std.mem.Allocator,
    entries: std.ArrayListUnmanaged(Entry) = .empty,

    const Entry = struct {
        id: Id,
        node: Weak,
        /// The navigable whose seen nodes the id was appended to.
        navigable: u64,
    };

    pub fn init(allocator: std.mem.Allocator) Store {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Store) void {
        self.entries.deinit(self.allocator);
    }

    /// "Get or create a node reference" for `node`, seen in the navigable
    /// `navigable` (the current browsing context's active document's node
    /// navigable). An existing id is returned as it is: only a new one is
    /// added to the navigable's seen nodes (step 5).
    pub fn getOrCreate(self: *Store, target: *Instance, navigable: u64) error{OutOfMemory}!Id {
        for (self.entries.items) |entry| {
            if (entry.node.get() == target) return entry.id;
        }
        // Entries whose node was collected name nothing: they go before the
        // list grows.
        self.prune();
        // 5.1 "Let node id be a new globally unique string."
        const id = newId();
        // 5.2-5.6.
        try self.entries.append(self.allocator, .{ .id = id, .node = Weak.of(target), .navigable = navigable });
        return id;
    }

    /// "A node reference is known" in the navigable `navigable`.
    pub fn isKnown(self: *const Store, reference: []const u8, navigable: u64) bool {
        const entry = self.find(reference) orelse return false;
        return entry.navigable == navigable;
    }

    /// "Get a node": the node `reference` names, or null when it names none
    /// (an unknown id, or a node that was collected).
    pub fn node(self: *const Store, reference: []const u8) ?*Instance {
        const entry = self.find(reference) orelse return null;
        return entry.node.get();
    }

    fn find(self: *const Store, reference: []const u8) ?*const Entry {
        if (reference.len != @sizeOf(Id)) return null;
        for (self.entries.items) |*entry| {
            if (std.mem.eql(u8, &entry.id, reference)) return entry;
        }
        return null;
    }

    /// Drop the entries whose node is gone: a weak map's entry goes with its
    /// key. A reference to one then names no node in any navigable, which
    /// "get a known element" answers as it answers an unknown one.
    fn prune(self: *Store) void {
        var i: usize = 0;
        while (i < self.entries.items.len) {
            if (self.entries.items[i].node.get() == null) {
                _ = self.entries.swapRemove(i);
            } else i += 1;
        }
    }
};

/// RFC 4122 4.4: a version 4 UUID from random bits.
fn newId() Id {
    var bytes: [16]u8 = undefined;
    platform.fillRandom(&bytes);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    var out: Id = undefined;
    const hex = "0123456789abcdef";
    var o: usize = 0;
    for (bytes, 0..) |b, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            out[o] = '-';
            o += 1;
        }
        out[o] = hex[b >> 4];
        out[o + 1] = hex[b & 0x0f];
        o += 2;
    }
    return out;
}

test "a node id is a version 4 UUID" {
    const id = newId();
    try std.testing.expectEqual(@as(u8, '-'), id[8]);
    try std.testing.expectEqual(@as(u8, '-'), id[13]);
    try std.testing.expectEqual(@as(u8, '4'), id[14]);
    try std.testing.expectEqual(@as(u8, '-'), id[18]);
    try std.testing.expectEqual(@as(u8, '-'), id[23]);
    try std.testing.expect(!std.mem.eql(u8, &id, &newId()));
}
