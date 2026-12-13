//! A Document's custom-property store cache (GH #426): the custom property
//! records one cascade resolved, kept by everything that resolution read -
//! the records the parent hands down (its `custom` and `custom_own`), the
//! document's registrations, and the matched declaration blocks that declare
//! custom properties, in cascade order, each with its cascade Source - so the
//! next element with the same inputs takes the records without collecting,
//! sorting, substituting and comparing its custom properties again. CSS
//! Variables 1 §§2-3 and Values 5 Appendix A run unchanged on a miss: a hit
//! only skips recomputing what an earlier element computed from the same
//! inputs.
//!
//! The design is Ladybird's StoreCache (LadybirdBrowser/ladybird,
//! Libraries/LibWeb/Rust/src/css/style/pipeline/custom_properties.rs at
//! 12e1529c73b2, BSD-2-Clause; read for the design, no code copied): "The
//! stores a style thread resolved, keyed by the stores the parent hands down
//! and holds and the declarations cascaded over them, each with the parent's
//! stores kept alive so no key's address is reused." Crane keys the matched
//! BLOCKS rather than the cascaded winners, so a hit also skips the
//! per-element candidate collection and sort. It is the matched-properties
//! cache's idea (dom/style/matched_properties_cache.zig) narrowed to the
//! inputs of the custom-property sub-cascade: elements whose ordinary
//! declarations differ still share their custom properties. On the saved
//! nytimes.com copy a style walk resolves ~644 elements' custom properties
//! (184 declarations each) under 69 distinct keys (lane cprop1 M2).
//!
//! Who looks up: css.cascade.cascade, when its Context carries
//! `custom_store` - the style engine's matched-properties miss path only -
//! for an element with a parent, not the root, not a highlight
//! pseudo-element, whose custom declarations all come from rules (a style
//! attribute's custom block is the element's own: on nytimes.com 46 of 53
//! such contents were distinct, so they would only fill the cache). What
//! enters: a resolution that read nothing of its element's own (cascade.zig,
//! Builder.custom_shareable).
//!
//! Holds and the steps that end them (lesson architecture-a-browsers-strong-
//! hold-comes-with-the-step-that-ends-it). Each entry holds one reference on
//! the parent's two records and the registrations it was keyed by, so no key
//! address is freed and reused while the entry lives (lesson architecture-a-
//! cache-keyed-by-identity-needs-equal-objects-to-be-one-object), and one on
//! each of its two result records. A rule's declaration block is compared by
//! address only: it lives as long as the generation the caller keys the
//! cache with, which every build of the active sheets moves (a CSSOM write to
//! a rule included), as every registration, environment and page color
//! scheme change does - the matched-properties cache's rule (lesson
//! architecture-a-cache-keyed-by-address-must-exclude-objects-their-owner-
//! rewrites-in-place). Released:
//! 1. every entry when the generation moves (`enter`);
//! 2. the least recently used one when the cache is at `max_entries`, or its
//!    own bytes at `max_bytes`;
//! 3. everything with the matched-properties cache that owns it (`deinit`).
//!
//! One per Document's style engine, used on its Browser's window-agent thread
//! only, as the records it holds are (custom_properties.zig).
const std = @import("std");
const Allocator = std.mem.Allocator;
const cascade_mod = @import("cascade.zig");
const custom_properties = @import("custom_properties.zig");
const registered_properties = @import("registered_properties.zig");
const ComputedStyle = @import("computed_style.zig").ComputedStyle;

const CustomProperties = custom_properties.CustomProperties;
const Snapshot = registered_properties.Snapshot;
const Matched = cascade_mod.Matched;
const Source = cascade_mod.Source;

pub const StoreCache = struct {
    allocator: Allocator,
    generation: u64 = 0,
    /// The entries, made on the first `add` and grown x4 up to
    /// `max_entries`. A slot that holds no entry is on the `free` list.
    slots: []Entry = &.{},
    /// Slots handed out so far (`slots[used..]` were never used).
    used: u16 = 0,
    free: u16 = none,
    live: u16 = 0,
    /// Each key hash's newest slot; an entry's `chain` names the next one
    /// with the same hash. An array map: keys come and go without
    /// tombstones (tools/lint_tombstones.zig).
    index: std.AutoArrayHashMapUnmanaged(u64, u16) = .empty,
    /// Least recently used order.
    newest: u16 = none,
    oldest: u16 = none,
    /// The bytes of the key copies the entries own (the slots and the index
    /// are counted by `ownBytes`).
    block_bytes: usize = 0,
    /// Counters for tests and measurement: lookups made, answered, entries
    /// added and evicted, and the custom properties the misses resolved and
    /// skipped as restating their parent's value (cascade.zig).
    lookups: u32 = 0,
    hits: u32 = 0,
    added: u32 = 0,
    evictions: u32 = 0,
    resolved: u32 = 0,
    restated: u32 = 0,

    pub const none = std.math.maxInt(u16);
    /// GH #426's bound. The saved nytimes.com copy needs 69 keys per walk,
    /// and 4 entries already answer 84% of its lookups (lane cprop1 M2).
    pub const max_entries = 512;
    pub const max_bytes = 64 * 1024;
    const first_slots = 8;

    /// What a cascade is handed: the cache, and the generation its keys are
    /// valid for (the matched-properties cache's).
    pub const Use = struct {
        cache: *StoreCache,
        generation: u64,
    };

    const Entry = struct {
        hash: u64 = 0,
        parent_custom: ?*CustomProperties = null,
        parent_own: ?*CustomProperties = null,
        registered: ?*Snapshot = null,
        custom: ?*CustomProperties = null,
        custom_own: ?*CustomProperties = null,
        /// The matched entries that declare custom properties, in order:
        /// block address and Source (copied).
        blocks: []Matched = &.{},
        older: u16 = none,
        newer: u16 = none,
        /// The next entry with the same hash; on the free list, the next
        /// free slot.
        chain: u16 = none,
        /// The resolution took an `inherits: false` registered property's
        /// value from the parent (`inherit`): a hit records it too.
        parent_non_inherited: bool = false,
        in_use: bool = false,
    };

    /// The records a hit hands out, borrowed: the caller retains what it
    /// keeps.
    pub const Found = struct {
        custom: ?*CustomProperties,
        custom_own: ?*CustomProperties,
        parent_non_inherited: bool,
    };

    pub fn init(allocator: Allocator) StoreCache {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *StoreCache) void {
        self.clear();
        self.allocator.free(self.slots);
        self.index.deinit(self.allocator);
        self.slots = &.{};
        self.index = .empty;
        self.used = 0;
    }

    /// Release every entry (the slots and the index keep their memory).
    pub fn clear(self: *StoreCache) void {
        for (self.slots[0..self.used]) |*e| if (e.in_use) self.releaseEntry(e);
        self.index.clearRetainingCapacity();
        self.used = 0;
        self.free = none;
        self.live = 0;
        self.newest = none;
        self.oldest = none;
    }

    fn enter(self: *StoreCache, generation: u64) void {
        if (generation == self.generation) return;
        self.clear();
        self.generation = generation;
    }

    /// The cache's own bytes: its slots, its index and its key copies (the
    /// records it holds are counted by their other holders).
    pub fn ownBytes(self: *const StoreCache) usize {
        const index_bytes = self.index.capacity() * (@sizeOf(u64) + @sizeOf(u16) + @sizeOf(u32));
        return self.slots.len * @sizeOf(Entry) + index_bytes + self.block_bytes;
    }

    /// The key hash of the custom-declaring blocks of `matched` under
    /// `parent` and `registered` (the matched-properties cache's mix over
    /// the same parts): only where to look; a collision costs a compare.
    pub fn keyHash(parent: *const ComputedStyle, registered: ?*const Snapshot, matched: []const Matched) u64 {
        var h: u64 = 0x4355_5354_4f4d;
        h = mix(h, @intFromPtr(parent.custom));
        h = mix(h, @intFromPtr(parent.custom_own));
        h = mix(h, @intFromPtr(registered));
        for (matched) |*m| {
            if (m.block.custom_count == 0) continue;
            const s = &m.source;
            h = mix(h, @intFromPtr(m.block));
            h = mix(h, (@as(u64, @backingInt(s.origin)) << 56) | (@as(u64, s.layer) << 40) | (@as(u64, s.tree_depth) << 24) |
                (@as(u64, s.scope_proximity) << 3) | (@as(u64, @intFromBool(s.per_element)) << 2) |
                (@as(u64, @intFromBool(s.element_attached)) << 1) | @intFromBool(s.tree_count_allowed));
            h = mix(h, (@as(u64, s.order) << 32) ^ (@as(u64, s.specificity.a) << 20) ^ (@as(u64, s.specificity.b) << 10) ^ s.specificity.c);
            h = mix(h, s.tree_scope.serial);
        }
        return h;
    }

    fn mix(h: u64, x: u64) u64 {
        return std.math.rotl(u64, (h ^ x) *% 0x9E3779B97F4A7C15, 29);
    }

    /// Whether `e` was made for exactly these inputs: the same parent
    /// records and registrations, and the same custom-declaring blocks in
    /// the same order, each with an equal Source (every field: priority()
    /// and the cascade's tie-breaks read them).
    fn matches(e: *const Entry, parent: *const ComputedStyle, registered: ?*const Snapshot, matched: []const Matched) bool {
        if (e.parent_custom != parent.custom or e.parent_own != parent.custom_own or e.registered != registered) return false;
        var i: usize = 0;
        for (matched) |*m| {
            if (m.block.custom_count == 0) continue;
            if (i == e.blocks.len) return false;
            const k = &e.blocks[i];
            if (k.block != m.block or !std.meta.eql(k.source, m.source)) return false;
            i += 1;
        }
        return i == e.blocks.len;
    }

    /// The records a resolution with these inputs made, or null.
    pub fn find(self: *StoreCache, generation: u64, hash: u64, parent: *const ComputedStyle, registered: ?*const Snapshot, matched: []const Matched) ?Found {
        self.enter(generation);
        self.lookups +%= 1;
        var at = self.index.get(hash) orelse return null;
        while (at != none) : (at = self.slots[at].chain) {
            const e = &self.slots[at];
            if (!matches(e, parent, registered, matched)) continue;
            self.touch(at);
            self.hits +%= 1;
            return .{ .custom = e.custom, .custom_own = e.custom_own, .parent_non_inherited = e.parent_non_inherited };
        }
        return null;
    }

    /// Keep what a resolution with these inputs made: `custom` and
    /// `custom_own` (each retained). Never fails: out of memory, nothing is
    /// kept.
    pub fn add(self: *StoreCache, generation: u64, hash: u64, parent: *const ComputedStyle, registered: ?*Snapshot, matched: []const Matched, custom: ?*CustomProperties, custom_own: ?*CustomProperties, parent_non_inherited: bool) void {
        self.enter(generation);
        var count: usize = 0;
        for (matched) |*m| count += @intFromBool(m.block.custom_count != 0);
        const need = count * @sizeOf(Matched);
        while (self.oldest != none and (self.live >= max_entries or self.ownBytes() + need > max_bytes)) self.evict(self.oldest);
        const at = self.takeSlot() orelse return;
        const blocks = self.allocator.alloc(Matched, count) catch {
            self.putSlot(at);
            return;
        };
        var i: usize = 0;
        for (matched) |m| if (m.block.custom_count != 0) {
            blocks[i] = m;
            i += 1;
        };
        const gop = self.index.getOrPut(self.allocator, hash) catch {
            self.allocator.free(blocks);
            self.putSlot(at);
            return;
        };
        const chain = if (gop.found_existing) gop.value_ptr.* else none;
        gop.value_ptr.* = at;
        if (parent.custom) |r| r.retain();
        if (parent.custom_own) |r| r.retain();
        if (registered) |r| r.retain();
        if (custom) |r| r.retain();
        if (custom_own) |r| r.retain();
        self.slots[at] = .{
            .hash = hash,
            .parent_custom = parent.custom,
            .parent_own = parent.custom_own,
            .registered = registered,
            .custom = custom,
            .custom_own = custom_own,
            .blocks = blocks,
            .chain = chain,
            .parent_non_inherited = parent_non_inherited,
            .in_use = true,
        };
        self.block_bytes += need;
        self.live += 1;
        self.linkNewest(at);
        self.added +%= 1;
    }

    /// A free slot (growing the slots x4 up to `max_entries`), or null out
    /// of memory.
    fn takeSlot(self: *StoreCache) ?u16 {
        if (self.free != none) {
            const at = self.free;
            self.free = self.slots[at].chain;
            return at;
        }
        if (self.used == self.slots.len) {
            const grown = if (self.slots.len == 0) first_slots else @min(self.slots.len * 4, max_entries);
            if (grown == self.slots.len) return null;
            self.slots = self.allocator.realloc(self.slots, grown) catch return null;
        }
        const at = self.used;
        self.used += 1;
        self.slots[at] = .{};
        return at;
    }

    fn putSlot(self: *StoreCache, at: u16) void {
        self.slots[at] = .{ .chain = self.free };
        self.free = at;
    }

    fn linkNewest(self: *StoreCache, at: u16) void {
        const e = &self.slots[at];
        e.newer = none;
        e.older = self.newest;
        if (self.newest != none) self.slots[self.newest].newer = at;
        self.newest = at;
        if (self.oldest == none) self.oldest = at;
    }

    fn unlink(self: *StoreCache, at: u16) void {
        const e = &self.slots[at];
        if (e.newer != none) self.slots[e.newer].older = e.older else self.newest = e.older;
        if (e.older != none) self.slots[e.older].newer = e.newer else self.oldest = e.newer;
        e.newer = none;
        e.older = none;
    }

    fn touch(self: *StoreCache, at: u16) void {
        if (self.newest == at) return;
        self.unlink(at);
        self.linkNewest(at);
    }

    fn evict(self: *StoreCache, at: u16) void {
        self.unlink(at);
        const e = &self.slots[at];
        // Out of its hash's chain.
        const head = self.index.getPtr(e.hash).?;
        if (head.* == at) {
            if (e.chain == none) {
                _ = self.index.swapRemove(e.hash);
            } else {
                head.* = e.chain;
            }
        } else {
            var prev = head.*;
            while (self.slots[prev].chain != at) prev = self.slots[prev].chain;
            self.slots[prev].chain = e.chain;
        }
        self.releaseEntry(e);
        self.putSlot(at);
        self.evictions +%= 1;
    }

    /// The references this cache holds on `record` (tests and measurement).
    pub fn holds(self: *const StoreCache, record: *const CustomProperties) u32 {
        var n: u32 = 0;
        for (self.slots[0..self.used]) |*e| if (e.in_use) {
            for ([_]?*CustomProperties{ e.parent_custom, e.parent_own, e.custom, e.custom_own }) |held| {
                if (held == record) n += 1;
            }
        };
        return n;
    }

    /// The bytes of the records nothing but this cache keeps alive - entries
    /// whose parent no element holds any more, waiting for least-recently-
    /// used order to evict them (measurement: GH #426's pinned figure). Each
    /// such record counted once: its header and entries.
    pub fn pinnedBytes(self: *const StoreCache) usize {
        var total: usize = 0;
        for (self.slots[0..self.used], 0..) |*e, at| if (e.in_use) {
            for ([_]?*CustomProperties{ e.parent_custom, e.parent_own, e.custom, e.custom_own }, 0..) |held, which| {
                const record = held orelse continue;
                if (record.refs != self.holds(record)) continue;
                if (self.seenBefore(record, at, which)) continue;
                total += @sizeOf(CustomProperties) + record.entries.len * @sizeOf(CustomProperties.Entry);
            }
        };
        return total;
    }

    /// Whether `record` is held at an earlier place than slot `at`'s
    /// `which`-th record.
    fn seenBefore(self: *const StoreCache, record: *const CustomProperties, at: usize, which: usize) bool {
        for (self.slots[0 .. at + 1], 0..) |*e, i| if (e.in_use) {
            const places = [_]?*CustomProperties{ e.parent_custom, e.parent_own, e.custom, e.custom_own };
            const end = if (i == at) which else places.len;
            for (places[0..end]) |held| if (held == record) return true;
        };
        return false;
    }

    fn releaseEntry(self: *StoreCache, e: *Entry) void {
        if (e.parent_custom) |r| r.release();
        if (e.parent_own) |r| r.release();
        if (e.registered) |r| r.release();
        if (e.custom) |r| r.release();
        if (e.custom_own) |r| r.release();
        self.block_bytes -= e.blocks.len * @sizeOf(Matched);
        self.allocator.free(e.blocks);
        e.* = .{};
        self.live -= 1;
    }
};
