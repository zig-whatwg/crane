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
//! 2. an entry whose key parent record no element holds any more - only
//!    caches (CustomProperties.cache_holds: this store's entries and the
//!    matched-properties cache's kept styles) and the entry's own result's
//!    parent link: no element can present that record as a parent again, so
//!    the entry can serve nothing, and an unchanged entry's result is that
//!    very record. Each `add` first evicts such entries from the old end
//!    (`sweep`). A root custom property changed by script makes a new root
//!    record every style update; kept until least-recently-used order reached
//!    them, the dead entries held one root record each (style.custom-shared-
//!    3000: ~1 MB);
//! 3. the least recently used one when the cache is at `max_entries`, or at
//!    `max_bytes` counting its own bytes and the records it PINS - those no
//!    element and no other cache holds, chains and owned values included
//!    (`recount`, exact and O(entries), run once per `recountEvery(live)`
//!    adds and misses - O(1) an operation): what the store alone keeps alive
//!    is held to the cap whatever pattern the sweep misses;
//! 4. everything with the matched-properties cache that owns it (`deinit`).
//!
//! Admission (lesson architecture-a-caches-admission-rule-follows-what-its-
//! entries-did-not-how-many-there-are). Every resolution is kept as it comes
//! until evicted entries show that keys do not repeat: of the last
//! `evidence` entries evicted, fewer than one in `served_share` answered a
//! lookup (each child under a parent whose custom property is its own, new
//! every update: style.custom-unique-3000 added and evicted 1,500 entries an
//! update and served none). From then a key gets an entry on its second
//! sighting (`admits`: a tag table, the matched-properties cache's
//! doorkeeper); and as soon as lookups hit again - one in `hit_share` of the
//! last `lookup_window` - every resolution is kept as it comes again. A new
//! generation starts over.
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
    /// The bytes of the records only this store keeps alive, at the last
    /// `recount`; adds and misses since then.
    pinned_bytes: usize = 0,
    ops_since_count: u32 = 0,
    /// The admission rule (file comment): on, a key is kept from its second
    /// sighting; `seen` holds one tag per slot while it is on.
    second_sighting: bool = false,
    seen: ?*[seen_slots]u32 = null,
    /// Its evidence: entries evicted since the last weighing and how many of
    /// them served; lookups and hits since the last window.
    window_evicted: u32 = 0,
    window_served: u32 = 0,
    window_lookups: u32 = 0,
    window_hits: u32 = 0,
    /// `recount`'s scratch, kept between counts (no allocation once grown):
    /// the records the entries reach, each one's index, and what each takes
    /// from the store and from pinned children.
    count_records: std.ArrayList(*CustomProperties) = .empty,
    count_index: std.AutoArrayHashMapUnmanaged(*CustomProperties, u32) = .empty,
    count_inside: std.ArrayList(u32) = .empty,
    /// Counters for tests and measurement: lookups made, answered, entries
    /// added and evicted, and the custom properties the misses resolved and
    /// skipped as restating their parent's value (cascade.zig).
    lookups: u32 = 0,
    hits: u32 = 0,
    added: u32 = 0,
    evictions: u32 = 0,
    /// Entries evicted because their key parent was dead (`sweep`).
    dead_evictions: u32 = 0,
    /// Misses given no entry: first sightings under the admission rule.
    skipped: u32 = 0,
    resolved: u32 = 0,
    restated: u32 = 0,

    pub const none = std.math.maxInt(u16);
    /// GH #426's bound. The saved nytimes.com copy needs 69 keys per walk,
    /// and 4 entries already answer 84% of its lookups (lane cprop1 M2).
    pub const max_entries = 512;
    pub const max_bytes = 64 * 1024;
    const first_slots = 8;
    /// Dead entries one `add` evicts at most from the old end.
    const sweep_limit = 16;
    /// The admission rule's tuning (file comment): tags kept, evicted entries
    /// weighed at once and the share of them that must have served, lookups
    /// per window and the share of them that hit to turn it off.
    pub const seen_slots = 256;
    pub const evidence = 64;
    pub const served_share = 8;
    pub const lookup_window = 256;
    pub const hit_share = 4;

    /// Adds and misses between two exact counts of the pinned bytes: as many
    /// as there are live entries, at least 32 - the count is O(entries), so
    /// O(1) an operation.
    fn recountEvery(live: u16) u32 {
        return @max(32, @as(u32, live));
    }

    /// One add or miss: the pinned bytes counted again when they are due.
    fn noteOperation(self: *StoreCache) void {
        self.ops_since_count += 1;
        if (self.ops_since_count >= recountEvery(self.live)) self.enforce();
    }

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
        /// The entry answered a lookup (what the admission rule weighs).
        served: bool = false,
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
        self.count_records.deinit(self.allocator);
        self.count_index.deinit(self.allocator);
        self.count_inside.deinit(self.allocator);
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
        self.pinned_bytes = 0;
        self.ops_since_count = 0;
        self.keepFirstSightings();
    }

    /// Every resolution kept as it comes (how the cache starts), the
    /// evidence started over.
    fn keepFirstSightings(self: *StoreCache) void {
        self.second_sighting = false;
        if (self.seen) |seen| self.allocator.destroy(seen);
        self.seen = null;
        self.window_evicted = 0;
        self.window_served = 0;
        self.window_lookups = 0;
        self.window_hits = 0;
    }

    /// Whether a miss's key gets an entry: always, unless the rule is on;
    /// then at its second sighting - the first leaves the key's tag in its
    /// slot (direct-mapped by the hash's low bits; the tag its high 32 bits,
    /// never 0). A tag another key overwrote, or one that collides, delays
    /// or admits an entry and nothing else. Out of memory for the table: no
    /// entry.
    fn admits(self: *StoreCache, hash: u64) bool {
        if (!self.second_sighting) return true;
        const seen = self.seen orelse made: {
            const table = self.allocator.create([seen_slots]u32) catch return false;
            table.* = @splat(0);
            self.seen = table;
            break :made table;
        };
        const slot = &seen[@as(usize, @truncate(hash % seen_slots))];
        const tag = @as(u32, @truncate(hash >> 32)) | 1;
        if (slot.* == tag) return true;
        slot.* = tag;
        return false;
    }

    /// A lookup's outcome, for the rule: while it is on, a window in which
    /// one lookup in `hit_share` hits turns it off.
    fn noteLookup(self: *StoreCache, hit: bool) void {
        if (!self.second_sighting) return;
        self.window_lookups += 1;
        self.window_hits += @intFromBool(hit);
        if (self.window_lookups < lookup_window) return;
        if (self.window_hits * hit_share >= self.window_lookups) {
            self.keepFirstSightings();
        } else {
            self.window_lookups = 0;
            self.window_hits = 0;
        }
    }

    /// An evicted entry, for the rule: while it is off, `evidence` evicted
    /// entries of which fewer than one in `served_share` served turn it on.
    fn noteEvicted(self: *StoreCache, served: bool) void {
        if (self.second_sighting) return;
        self.window_evicted += 1;
        self.window_served += @intFromBool(served);
        if (self.window_evicted < evidence) return;
        if (self.window_served * served_share < self.window_evicted) self.second_sighting = true;
        self.window_evicted = 0;
        self.window_served = 0;
    }

    /// A cascade handed this cache under `generation`: a moved generation
    /// releases every entry now, not at the next lookup (a sheet removed
    /// leaves no custom declaration to look up).
    pub fn noteGeneration(self: *StoreCache, generation: u64) void {
        self.enter(generation);
    }

    fn enter(self: *StoreCache, generation: u64) void {
        if (generation == self.generation) return;
        self.clear();
        self.generation = generation;
    }

    /// The cache's own bytes: its slots, its index and its key copies.
    pub fn ownBytes(self: *const StoreCache) usize {
        const index_bytes = self.index.capacity() * (@sizeOf(u64) + @sizeOf(u16) + @sizeOf(u32));
        const seen_bytes: usize = if (self.seen != null) @sizeOf([seen_slots]u32) else 0;
        return self.slots.len * @sizeOf(Entry) + index_bytes + self.block_bytes + seen_bytes;
    }

    /// What the cap holds to: its own bytes and the records it pins.
    pub fn bytes(self: *const StoreCache) usize {
        return self.ownBytes() + self.pinned_bytes;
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
        var at = self.index.get(hash) orelse {
            self.noteMiss();
            return null;
        };
        while (at != none) : (at = self.slots[at].chain) {
            const e = &self.slots[at];
            if (!matches(e, parent, registered, matched)) continue;
            self.touch(at);
            self.hits +%= 1;
            e.served = true;
            self.noteLookup(true);
            return .{ .custom = e.custom, .custom_own = e.custom_own, .parent_non_inherited = e.parent_non_inherited };
        }
        self.noteMiss();
        return null;
    }

    /// A miss: the rule's evidence, and dead entries swept at the old end -
    /// a miss under the rule may add nothing, and dead entries must not wait
    /// for the next add.
    fn noteMiss(self: *StoreCache) void {
        self.noteLookup(false);
        self.sweep();
        self.noteOperation();
    }

    /// Keep what a resolution with these inputs made: `custom` and
    /// `custom_own` (each retained). Never fails: out of memory, nothing is
    /// kept.
    pub fn add(self: *StoreCache, generation: u64, hash: u64, parent: *const ComputedStyle, registered: ?*Snapshot, matched: []const Matched, custom: ?*CustomProperties, custom_own: ?*CustomProperties, parent_non_inherited: bool) void {
        self.enter(generation);
        self.sweep();
        if (!self.admits(hash)) {
            self.skipped +%= 1;
            return;
        }
        var count: usize = 0;
        for (matched) |*m| count += @intFromBool(m.block.custom_count != 0);
        const need = count * @sizeOf(Matched);
        while (self.oldest != none and (self.live >= max_entries or self.bytes() + need > max_bytes)) self.evict(self.oldest);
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
        hold(parent.custom);
        hold(parent.custom_own);
        if (registered) |r| r.retain();
        hold(custom);
        hold(custom_own);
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
        self.noteOperation();
    }

    /// Recount what the store pins and evict the least recently used entries
    /// while its bytes are past the cap: a quarter of the live entries at a
    /// time, then count again (the evicted entries' records may be pinned by
    /// the ones left).
    fn enforce(self: *StoreCache) void {
        self.recount() catch {
            // No room to count: keep nothing that might pin.
            self.clear();
            return;
        };
        while (self.bytes() > max_bytes and self.oldest != none) {
            var batch = @max(1, self.live / 4);
            while (batch > 0 and self.oldest != none) : (batch -= 1) self.evict(self.oldest);
            self.recount() catch {
                self.clear();
                return;
            };
        }
    }

    /// The bytes of the records only this store keeps alive: a record is
    /// pinned when every reference on it is an entry's or a pinned child
    /// record's parent link - counted from the deepest records up (a child
    /// is always deeper than its parent: CustomProperties.ancestors), each
    /// record once, with the values only it holds (byteSize).
    fn recount(self: *StoreCache) Allocator.Error!void {
        self.ops_since_count = 0;
        self.count_records.clearRetainingCapacity();
        self.count_index.clearRetainingCapacity();
        self.count_inside.clearRetainingCapacity();
        for (self.slots[0..self.used]) |*e| if (e.in_use) {
            for ([_]?*CustomProperties{ e.parent_custom, e.parent_own, e.custom, e.custom_own }) |held| {
                const first = held orelse continue;
                var it: ?*CustomProperties = first;
                var direct = true;
                while (it) |r| : (it = r.parent) {
                    const gop = try self.count_index.getOrPut(self.allocator, r);
                    if (!gop.found_existing) {
                        gop.value_ptr.* = @intCast(self.count_records.items.len);
                        try self.count_records.append(self.allocator, r);
                        try self.count_inside.append(self.allocator, 0);
                    } else if (!direct) break;
                    if (direct) self.count_inside.items[gop.value_ptr.*] += 1;
                    direct = false;
                }
            }
        };
        std.mem.sortUnstable(*CustomProperties, self.count_records.items, {}, struct {
            fn deeper(_: void, a: *CustomProperties, b: *CustomProperties) bool {
                return a.ancestors > b.ancestors;
            }
        }.deeper);
        var total: usize = 0;
        for (self.count_records.items) |r| {
            const inside = self.count_inside.items[self.count_index.get(r).?];
            if (r.refs != inside) continue;
            total += r.byteSize();
            if (r.parent) |p| if (self.count_index.get(p)) |at| {
                self.count_inside.items[at] += 1;
            };
        }
        self.pinned_bytes = total;
    }

    /// Hold `record` for an entry: one reference, noted as a cache's.
    fn hold(record: ?*CustomProperties) void {
        const r = record orelse return;
        r.retain();
        CustomProperties.noteCacheHold(r);
    }

    /// `hold` undone.
    fn unhold(record: ?*CustomProperties) void {
        const r = record orelse return;
        CustomProperties.noteCacheRelease(r);
        r.release();
    }

    /// Whether no element holds `parent` any more: every reference on it is
    /// a cache's or a parent link from one of `results` that no element holds
    /// either (an entry's changed result chains to its key parent).
    fn deadParent(parent: ?*const CustomProperties, results: [2]?*const CustomProperties) bool {
        const p = parent orelse return false;
        if (!p.cacheHoldsExact()) return false;
        var inside: u32 = p.cache_holds;
        for (results) |result| {
            const r = result orelse continue;
            if (r == p or r.parent != p) continue;
            if (r.cacheHoldsExact() and r.refs == r.cache_holds) inside += 1;
        }
        return p.refs == inside;
    }

    /// Whether `e` can serve no lookup again: its key's parent record (or
    /// own record) is held by no element, so no element is a parent with it,
    /// and none can become one.
    fn dead(e: *const Entry) bool {
        const results: [2]?*const CustomProperties = .{ e.custom, e.custom_own };
        return deadParent(e.parent_custom, results) or deadParent(e.parent_own, results);
    }

    /// Evict dead entries from the old end - where entries no lookup touches
    /// drift - at most `sweep_limit` of them.
    fn sweep(self: *StoreCache) void {
        var n: usize = 0;
        while (n < sweep_limit and self.oldest != none and dead(&self.slots[self.oldest])) : (n += 1) {
            self.evict(self.oldest);
            self.dead_evictions +%= 1;
        }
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
        const served = e.served;
        self.releaseEntry(e);
        self.putSlot(at);
        self.evictions +%= 1;
        self.noteEvicted(served);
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

    fn releaseEntry(self: *StoreCache, e: *Entry) void {
        unhold(e.parent_custom);
        unhold(e.parent_own);
        if (e.registered) |r| r.release();
        unhold(e.custom);
        unhold(e.custom_own);
        self.block_bytes -= e.blocks.len * @sizeOf(Matched);
        self.allocator.free(e.blocks);
        e.* = .{};
        self.live -= 1;
    }
};
