//! A Browser's cached copies of its Profile's shared localStorage areas
//! (GH #413, lane conc1 #413-5 and #413-5b, [rulings conc1-66, conc1-68,
//! conc1-69, conc1-70, conc1-72]).
//!
//! Every browser serves a page's localStorage reads from its own process's
//! copy of the area: Chrome's renderer CachedStorageArea reads map_ once
//! EnsureLoaded's synchronous GetAll filled it, writes map_ and then Puts
//! to the browser process's StorageAreaImpl, whose KeyChanged reaches every
//! other renderer's copy (third_party/blink/renderer/modules/storage/
//! cached_storage_area.cc; components/services/storage/dom_storage/
//! storage_area_impl.cc); WebKit's StorageAreaMap and Firefox's LSSnapshot
//! keep per-process copies too. A Browser of a Profile keeps one cached area
//! per storage key its pages use, in its own memory, so a read takes no lock
//! and copies nothing (webidl Storage: the map is the Browser's own).
//!
//! - LOADED on first use, the shared area's entries copied under its lock
//!   (`acquire`: Chrome's EnsureLoaded).
//! - WRITTEN to the copy, so the writing Browser's documents read a write at
//!   once, and to the area's RECORD of this Browser's writes since its last
//!   checkpoint (`set`, `remove`, `clear`) - Firefox's LSSnapshot, whose
//!   SetItem records the write and whose Checkpoint sends the task's writes
//!   to the parent's datastore once the task ends (dom/localstorage/
//!   LSSnapshot.cpp; design only, MPL). While no other Browser hears the
//!   area the record is COALESCED - per key the last write, read from the
//!   copy at the checkpoint, a clear first if one came - as Firefox's
//!   LSWriteOptimizer when no other process observes it; once one does, it
//!   is ORDERED: every op, told to the others in order (LSWriteAndNotifyInfo).
//!   A record that began coalescing is checkpointed first when a Browser
//!   starts hearing mid-task (`modeFor`, one atomic load an op).
//! - CHECKPOINTED (`checkpoint`): the record applied to the shared area under
//!   its lock, each change told to the other Browsers while the lock is
//!   still held, so every Browser's FIFO sink has them in the shared area's
//!   apply order, each with the shared area's own old value then (as
//!   Chrome's StorageAreaImpl::Put computes it). At the end of every task
//!   (dom.storage_checkpoint, the window event loop after the task's
//!   microtask checkpoint: Firefox's CycleCollectedJSContext::
//!   AfterProcessTask runs the stable-state queue, LSSnapshot::Run, there),
//!   where script stops mid-task (a synchronous XMLHttpRequest, a simple
//!   dialog), at a document's unload, at the Browser's end, and before an
//!   area is dropped or hears another Browser's change.
//! - QUOTA by reservation (`reserve`): a write past this Browser's
//!   reservation reserves the rest in the shared bottle, under its lock,
//!   refused when the stored bytes, every Browser's reservations and its own
//!   pass the quota - web_storage's check, at the same byte, for a single
//!   writer (Firefox: LSSnapshot::UpdateUsage asks the parent for more peak
//!   usage). At the checkpoint a growing write over the quota is dropped
//!   (Chrome's StorageAreaImpl::Put; only a copy that has not yet heard
//!   another Browser's removal gets one through) and the copy reloads
//!   (WebKit's StorageAreaMap::didSetItem resyncs its map the same way;
//!   Chrome's renderer rolls the one key back, CachedStorageArea::
//!   KeyChangeFailed).
//! - KEPT COHERENT by `refresh`: another Browser's change reaches this
//!   Browser's window thread by the notice its storage event travels by
//!   (dom.storage_events, FIFO: in the shared area's order), and the key's
//!   CURRENT shared value is read again under the lock (all entries for a
//!   clear, or a reload notice). Chrome applies the value the notice carries
//!   and keeps pending local writes aside (CachedStorageArea::KeyChanged);
//!   one process's lock lets Crane read the source instead, after applying
//!   its own pending record, which converges on the shared area's state.
//! - BOUNDED as Blink bounds its cache: on a miss, once the cached areas hold
//!   `total_limit_bytes` or more, every area no Storage object references is
//!   dropped first (StorageNamespace::GetCachedArea calls
//!   StorageController::ClearAreasIfNeeded, which past
//!   kStorageControllerTotalCacheLimitInBytes runs CleanUpUnusedAreas: the
//!   areas whose only reference is the namespace's - storage_controller.cc,
//!   storage_namespace.cc, read 12-12). On critical memory pressure the
//!   unreferenced areas go too (`evictUnused`, browser.platform_events): Blink
//!   has no such step there - this one stands on the integrator's [ruling
//!   conc1-68]. A dropped area loads again on its next use; a pending record
//!   is applied before its area goes.
//!
//! One Browser's, on its window thread only (localStorage is a Window's):
//! no lock of its own. LOCK ORDER of what it takes: the shared storage's
//! maps `mutex`, then `hearers_mutex` (a checkpoint's tell) - never the
//! other way (storage.UserAgentStorage).

const std = @import("std");
const Allocator = std.mem.Allocator;
const testing = std.testing;
const invariant = @import("invariant");
const standard = @import("standard.zig");
const UserAgentStorage = standard.UserAgentStorage;
const StorageKey = standard.StorageKey;
const StorageProxyMap = standard.StorageProxyMap;
const StorageBottle = standard.StorageBottle;

/// Blink's total cache limit on a device that is not low-end
/// (kStorageControllerTotalCacheLimitInBytes, 5 * 1024 * 1024; 1 MiB on a
/// low-end one, a distinction Crane does not make). Blink sums each area's
/// quota_used(), UTF-16 bytes; Crane sums the UTF-8 bytes of the keys and
/// values.
pub const total_limit_bytes: usize = 5 * 1024 * 1024;

/// How a record keeps a Browser's writes until its checkpoint.
pub const Mode = enum {
    /// Per key the last write, read from the copy at the checkpoint (a clear
    /// first, if one came): no other Browser hears the area, so nothing is
    /// told (Firefox's LSWriteOptimizer, no other process observing).
    coalesced,
    /// Every op with its key, value and document URL: told to the other
    /// Browsers, in order, as the checkpoint applies it (Firefox's
    /// LSWriteAndNotifyInfo, another process observing).
    ordered,
};

/// The most a coalesced record reserves beyond the write that asked: later
/// writes within it take no lock. Taken from free space alone, so a single
/// writer is refused at the byte it would be without it; an ordered record
/// takes none, so no writer is refused for another's slack.
pub const slack_bytes: u64 = 64 * 1024;

/// The bytes one key and its value count toward the quota (web_storage's
/// checkQuota: the UTF-8 lengths).
fn itemBytes(key: []const u8, value: []const u8) u64 {
    return key.len + value.len;
}

/// An ordered record's op.
const Op = struct {
    kind: enum { set, remove, clear },
    /// OWNED: a set's and a remove's key, a set's value, and the URL of the
    /// document whose Storage object wrote (the storage event's url).
    key: []u8 = &.{},
    value: []u8 = &.{},
    url: []u8 = &.{},

    fn deinit(self: Op, memory: Allocator) void {
        memory.free(self.key);
        memory.free(self.value);
        memory.free(self.url);
    }
};

/// A Browser's writes to one area since its last checkpoint.
const Record = struct {
    /// Null: nothing recorded since the last checkpoint.
    mode: ?Mode = null,
    /// Coalesced: a clear comes first.
    cleared: bool = false,
    /// Coalesced: the keys written (each OWNED); their values are the copy's.
    // tombstones: cleared at every checkpoint (the end of each task, clearRetainingCapacity frees every slot); a key is removed only to undo the insert of a write that failed
    dirty: std.StringHashMapUnmanaged(void) = .empty,
    /// Ordered: every op, in order.
    ops: std.ArrayListUnmanaged(Op) = .empty,
    /// The quota the writes were checked against, which the checkpoint
    /// checks them against again.
    quota: u64 = std.math.maxInt(u64),

    fn len(self: *const Record) usize {
        const mode = self.mode orelse return 0;
        return switch (mode) {
            .coalesced => self.dirty.count(),
            .ordered => self.ops.items.len,
        };
    }

    fn dropDirty(self: *Record, memory: Allocator) void {
        var it = self.dirty.keyIterator();
        while (it.next()) |key| memory.free(key.*);
        self.dirty.clearRetainingCapacity();
    }

    fn reset(self: *Record, memory: Allocator) void {
        self.dropDirty(memory);
        for (self.ops.items) |op| op.deinit(memory);
        self.ops.clearRetainingCapacity();
        self.cleared = false;
        self.mode = null;
        self.quota = std.math.maxInt(u64);
    }

    fn deinit(self: *Record, memory: Allocator) void {
        self.reset(memory);
        self.dirty.deinit(memory);
        self.ops.deinit(memory);
    }
};

/// One storage key's cached area: a copy of the shared area's map in the
/// Browser's memory, how many Storage objects use it, and the Browser's
/// writes to it not yet in the shared area.
pub const CachedArea = struct {
    key: StorageKey,
    map: std.StringHashMap([]u8),
    refs: u32 = 0,
    record: Record = .{},
    /// The bytes the record's writes add to the area (negative: free), by
    /// the copy's old values.
    growth: i64 = 0,
    /// The bytes reserved for them in the shared bottle
    /// (StorageBottle.reserved).
    reserved: u64 = 0,

    /// The proxy a Storage object reads the copy through: the Browser's own
    /// map, `memory` its allocator - no shared area, no lock.
    pub fn proxy(self: *CachedArea, memory: Allocator) StorageProxyMap {
        return .{ .backing_map = &self.map, .allocator = memory };
    }

    /// Whether a checkpoint has something to apply or give back.
    pub fn pending(self: *const CachedArea) bool {
        return self.record.mode != null or self.reserved != 0;
    }

    /// How many entries the record holds: keys when coalesced, ops when
    /// ordered.
    pub fn recordLen(self: *const CachedArea) usize {
        return self.record.len();
    }

    fn bytes(self: *const CachedArea) usize {
        var total: usize = 0;
        var it = self.map.iterator();
        while (it.next()) |entry| total += entry.key_ptr.len + entry.value_ptr.len;
        return total;
    }

    fn clearEntries(self: *CachedArea, memory: Allocator) void {
        var it = self.map.iterator();
        while (it.next()) |entry| {
            memory.free(entry.key_ptr.*);
            memory.free(entry.value_ptr.*);
        }
        self.map.clearRetainingCapacity();
    }

    fn destroy(self: *CachedArea, memory: Allocator) void {
        self.record.deinit(memory);
        self.clearEntries(memory);
        self.map.deinit();
        self.key.deinit();
        memory.destroy(self);
    }
};

/// A Browser's cached areas (a supplement of its scope, the Browser's own).
pub const CachedAreas = struct {
    allocator: Allocator,
    areas: std.ArrayListUnmanaged(*CachedArea) = .empty,
    /// When a miss drops the unreferenced areas (`total_limit_bytes`).
    limit: usize = total_limit_bytes,
    /// What a checkpoint applies with (`bind`): the Profile's shared
    /// storage, the memory the Browser's thread writes it with (its cache of
    /// the Profile's heap, by value), and the Browser's own hearer (its
    /// Relay's), never told of its own writes. BORROWED: each outlives the
    /// areas (the Profile; the Browser's scope).
    shared: ?*UserAgentStorage = null,
    memory: ?Allocator = null,
    own: ?*const UserAgentStorage.Hearer = null,
    /// Whether an area may have something pending: the end of a task's
    /// checkpoint (`checkpointAll`) returns at once when none may.
    dirty: bool = false,

    pub const WriteError = error{ QuotaExceededError, OutOfMemory };

    pub fn init(allocator: Allocator) CachedAreas {
        return .{ .allocator = allocator };
    }

    /// The Browser's first localStorage use (dom.browser_state.cachedAreasOf).
    pub fn bind(self: *CachedAreas, shared: *UserAgentStorage, memory: ?Allocator, own: ?*const UserAgentStorage.Hearer) void {
        self.shared = shared;
        self.memory = memory;
        self.own = own;
    }

    /// With the Browser's scope: its Storage objects ended before it. What
    /// is still pending is applied first - the Browser's end already
    /// checkpointed (dom.storage_checkpoint.finish), so normally nothing is.
    pub fn deinit(self: *CachedAreas) void {
        self.checkpointAll();
        for (self.areas.items) |area| area.destroy(self.allocator);
        self.areas.deinit(self.allocator);
    }

    pub fn count(self: *const CachedAreas) usize {
        return self.areas.items.len;
    }

    fn find(self: *const CachedAreas, key: StorageKey) ?*CachedArea {
        for (self.areas.items) |area| if (area.key.equals(key)) return area;
        return null;
    }

    /// `key`'s cached area, with a reference for the caller (`release`):
    /// the one the Browser holds, else a copy of `shared`'s area made now.
    /// Null when "obtain a storage key" fails for `key`.
    pub fn acquire(self: *CachedAreas, shared: *UserAgentStorage, key: StorageKey) !?*CachedArea {
        if (self.find(key)) |area| {
            area.refs += 1;
            return area;
        }
        // Blink's StorageNamespace::GetCachedArea on a miss:
        // StorageController::ClearAreasIfNeeded before the new area.
        if (self.totalBytes() >= self.limit) _ = self.evictUnused();
        const area = try self.allocator.create(CachedArea);
        errdefer self.allocator.destroy(area);
        area.* = .{ .key = try key.clone(self.allocator), .map = std.StringHashMap([]u8).init(self.allocator) };
        errdefer {
            area.clearEntries(self.allocator);
            area.map.deinit();
            area.key.deinit();
        }
        if (!try standard.copyLocalArea(shared, key, &area.map, self.allocator)) {
            area.map.deinit();
            area.key.deinit();
            self.allocator.destroy(area);
            return null;
        }
        try self.areas.append(self.allocator, area);
        area.refs = 1;
        return area;
    }

    /// A Storage object no longer uses `area`.
    pub fn release(self: *CachedAreas, area: *CachedArea) void {
        _ = self;
        invariant.assert(area.refs > 0, @src());
        area.refs -= 1;
    }

    /// Drop every area no Storage object uses, each applying its pending
    /// record first; how many went.
    pub fn evictUnused(self: *CachedAreas) usize {
        var dropped: usize = 0;
        var i: usize = 0;
        while (i < self.areas.items.len) {
            const area = self.areas.items[i];
            if (area.refs != 0) {
                i += 1;
                continue;
            }
            self.checkpoint(area);
            _ = self.areas.swapRemove(i);
            area.destroy(self.allocator);
            dropped += 1;
        }
        return dropped;
    }

    /// The bytes of every cached key and value.
    pub fn totalBytes(self: *const CachedAreas) usize {
        var total: usize = 0;
        for (self.areas.items) |area| total += area.bytes();
        return total;
    }

    /// Another Browser changed `key`'s shared area: `changed`'s current
    /// shared value read again into this Browser's copy (or the key
    /// removed), every entry for a clear or a reload notice (`changed`
    /// null). The area's own pending record is applied first, so the read
    /// never undoes a write this Browser has not checkpointed. Nothing when
    /// the Browser holds no copy of the area.
    pub fn refresh(self: *CachedAreas, shared: *UserAgentStorage, key: StorageKey, changed: ?[]const u8) !void {
        const area = self.find(key) orelse return;
        self.checkpoint(area);
        if (changed) |name| return standard.copyLocalKey(shared, key, name, &area.map, self.allocator);
        area.clearEntries(self.allocator);
        _ = try standard.copyLocalArea(shared, key, &area.map, self.allocator);
    }

    // ------------------------------------------------------------------
    // The record (#413-5b)
    // ------------------------------------------------------------------

    /// Whether a Browser other than this one hears the shared storage: one
    /// atomic load.
    fn othersHear(self: *const CachedAreas) bool {
        const shared = self.shared orelse return false;
        return shared.hearersCount() > @intFromBool(self.own != null);
    }

    /// Before a write to `area`: the record's mode for it - ordered when
    /// another Browser hears the shared storage, coalesced otherwise. A
    /// record that began coalescing and now meets another hearer - a Browser
    /// that started mid-task - is checkpointed first, then ordered ([ruling
    /// conc1-70]; Firefox fixes the mode for a snapshot's life).
    pub fn modeFor(self: *CachedAreas, area: *CachedArea) Mode {
        const others = self.othersHear();
        if (area.record.mode) |mode| {
            if (mode == .ordered or !others) return mode;
            self.checkpoint(area);
        }
        return if (others) .ordered else .coalesced;
    }

    /// `mode` (`modeFor`'s, just asked) is the record's from the op that
    /// begins it.
    fn begin(area: *CachedArea, mode: Mode) void {
        if (area.record.mode) |current| invariant.assert(current == mode, @src());
        area.record.mode = mode;
    }

    /// HTML setItem steps 4-5 on `area` for this Browser - the caller ran
    /// 1-3 on the copy, so `key` changes: the quota (`reserve`), the copy,
    /// the record. Refused or out of memory, neither the copy nor the record
    /// changes. `mode` is `modeFor`'s, just asked; `url` (BORROWED) the
    /// writing document's, which an ordered record keeps.
    pub fn set(self: *CachedAreas, area: *CachedArea, mode: Mode, key: []const u8, value: []const u8, quota: u64, url: []const u8) WriteError!void {
        if (area.record.mode) |current| invariant.assert(current == mode, @src());
        const old_bytes: u64 = if (area.map.get(key)) |old| itemBytes(key, old) else 0;
        const delta: i64 = @as(i64, @intCast(itemBytes(key, value))) - @as(i64, @intCast(old_bytes));
        try self.reserve(area, area.growth + delta, quota, mode);
        switch (mode) {
            .coalesced => {
                const added = try self.markDirty(area, key);
                errdefer if (added) self.unmarkDirty(area, key);
                try area.proxy(self.allocator).set(key, value);
            },
            .ordered => {
                try area.record.ops.ensureUnusedCapacity(self.allocator, 1);
                const op = try self.ownedOp(.set, key, value, url);
                errdefer op.deinit(self.allocator);
                try area.proxy(self.allocator).set(key, value);
                area.record.ops.appendAssumeCapacity(op);
            },
        }
        begin(area, mode);
        area.record.quota = quota;
        area.growth += delta;
        self.dirty = true;
    }

    /// HTML removeItem steps 2-3 on `area` (the caller found `key` in the
    /// copy). Out of memory, nothing changes.
    pub fn remove(self: *CachedAreas, area: *CachedArea, mode: Mode, key: []const u8, url: []const u8) Allocator.Error!void {
        if (area.record.mode) |current| invariant.assert(current == mode, @src());
        const old = area.map.get(key) orelse return;
        const delta: i64 = -@as(i64, @intCast(itemBytes(key, old)));
        switch (mode) {
            .coalesced => _ = try self.markDirty(area, key),
            .ordered => {
                try area.record.ops.ensureUnusedCapacity(self.allocator, 1);
                area.record.ops.appendAssumeCapacity(try self.ownedOp(.remove, key, "", url));
            },
        }
        _ = area.proxy(self.allocator).delete(key);
        begin(area, mode);
        area.growth += delta;
        self.dirty = true;
    }

    /// HTML clear step 1 on `area` (the caller found it not empty). Out of
    /// memory, nothing changes.
    pub fn clear(self: *CachedAreas, area: *CachedArea, mode: Mode, url: []const u8) Allocator.Error!void {
        if (area.record.mode) |current| invariant.assert(current == mode, @src());
        const freed: i64 = @intCast(area.bytes());
        switch (mode) {
            // What was written before the clear is gone with it.
            .coalesced => {
                area.record.dropDirty(self.allocator);
                area.record.cleared = true;
            },
            .ordered => {
                try area.record.ops.ensureUnusedCapacity(self.allocator, 1);
                area.record.ops.appendAssumeCapacity(try self.ownedOp(.clear, "", "", url));
            },
        }
        area.clearEntries(self.allocator);
        begin(area, mode);
        area.growth -= freed;
        self.dirty = true;
    }

    fn markDirty(self: *CachedAreas, area: *CachedArea, key: []const u8) Allocator.Error!bool {
        const entry = try area.record.dirty.getOrPut(self.allocator, key);
        if (entry.found_existing) return false;
        entry.key_ptr.* = self.allocator.dupe(u8, key) catch |err| {
            area.record.dirty.removeByPtr(entry.key_ptr);
            return err;
        };
        return true;
    }

    fn unmarkDirty(self: *CachedAreas, area: *CachedArea, key: []const u8) void {
        const removed = area.record.dirty.fetchRemove(key) orelse return;
        self.allocator.free(removed.key);
    }

    fn ownedOp(self: *CachedAreas, kind: @FieldType(Op, "kind"), key: []const u8, value: []const u8, url: []const u8) Allocator.Error!Op {
        var op: Op = .{ .kind = kind };
        errdefer op.deinit(self.allocator);
        op.key = try self.allocator.dupe(u8, key);
        op.value = try self.allocator.dupe(u8, value);
        op.url = try self.allocator.dupe(u8, url);
        return op;
    }

    /// The quota for a write that brings `area`'s pending growth to
    /// `growth`. Within the area's reservation: nothing to do, no lock. Past
    /// it: the shortfall reserved in the shared bottle under its lock -
    /// refused when the stored bytes, every Browser's reservations and the
    /// shortfall pass `quota`, which for a single writer, whose reservation
    /// is its own, is web_storage's check (new usage > quota) at the same
    /// byte. A coalesced record also takes slack, from free space alone
    /// (`slack_bytes`); an ordered one - other Browsers may write - only the
    /// shortfall. Firefox: LSSnapshot::UpdateUsage asks the parent for more
    /// peak usage, its minimum the shortfall (SendIncreasePeakUsage).
    fn reserve(self: *CachedAreas, area: *CachedArea, growth: i64, quota: u64, mode: Mode) WriteError!void {
        if (growth <= @as(i64, @intCast(area.reserved))) return;
        const shared = self.shared orelse return error.QuotaExceededError;
        const shortfall: u64 = @intCast(growth - @as(i64, @intCast(area.reserved)));
        shared.lockFor(self.memory);
        defer shared.unlock();
        // A shelf its profile directory could not give (a read that
        // failed) holds no room for the write.
        const found = shared.localBottleLocked(area.key) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else error.QuotaExceededError;
        const bottle = found orelse return error.QuotaExceededError;
        const committed = bottle.estimateUsage() + bottle.reserved;
        if (committed + shortfall > quota) return error.QuotaExceededError;
        const slack: u64 = switch (mode) {
            .coalesced => @min(slack_bytes, quota - committed - shortfall),
            .ordered => 0,
        };
        bottle.reserved += shortfall + slack;
        area.reserved += shortfall + slack;
        self.dirty = true;
    }

    /// Every area's `checkpoint`: the end of a task (dom.storage_checkpoint)
    /// - nothing to do, one load - and the other flush points.
    pub fn checkpointAll(self: *CachedAreas) void {
        if (!self.dirty) return;
        self.dirty = false;
        for (self.areas.items) |area| self.checkpoint(area);
    }

    /// Apply `area`'s record to the shared area under its lock, telling the
    /// other Browsers what changed while the lock is still held - so every
    /// Browser's FIFO sink has the changes in the shared area's apply order
    /// (LOCK ORDER: the maps' `mutex`, then `hearers_mutex`, which `tell`
    /// takes) - and give the reservation back. Firefox: LSSnapshot::
    /// Checkpoint. An op the shared area refuses (`applyOrdered`) is
    /// dropped, and the copy reloads after the lock is let go.
    pub fn checkpoint(self: *CachedAreas, area: *CachedArea) void {
        if (!area.pending()) return;
        var reload = false;
        if (self.shared) |shared| {
            {
                shared.lockFor(self.memory);
                defer shared.unlock();
                if (shared.localBottleLocked(area.key) catch null) |bottle| {
                    reload = !self.apply(shared, bottle, area);
                    // Saturating: a bottle made again since (its shelf
                    // removed) holds none of this area's reservation.
                    bottle.reserved -|= area.reserved;
                } else reload = area.record.len() != 0;
            }
            if (reload) {
                area.clearEntries(self.allocator);
                _ = standard.copyLocalArea(shared, area.key, &area.map, self.allocator) catch {};
            }
        }
        area.reserved = 0;
        area.growth = 0;
        area.record.reset(self.allocator);
    }

    /// The record applied to `bottle`, the lock held; false when an op was
    /// dropped (over the quota, or out of memory).
    fn apply(self: *CachedAreas, shared: *UserAgentStorage, bottle: *StorageBottle, area: *CachedArea) bool {
        const mode = area.record.mode orelse return true;
        const map = bottle.sharedProxy(shared);
        var usage = bottle.estimateUsage();
        return switch (mode) {
            .coalesced => self.applyCoalesced(shared, map, area, &usage),
            .ordered => self.applyOrdered(shared, map, area, &usage),
        };
    }

    /// A coalesced record: the clear, then each written key's value in the
    /// copy (absent: removed) - removals and shrinking writes before growing
    /// ones, so the bytes only fall and then rise to the copy's total, which
    /// passed the quota: a single writer never has one dropped. A Browser
    /// that began hearing after these writes - none heard when they were
    /// made - may hold a copy loaded before them: it reloads, with no event
    /// ([ruling conc1-72]).
    fn applyCoalesced(self: *CachedAreas, shared: *UserAgentStorage, map: StorageProxyMap, area: *CachedArea, usage: *u64) bool {
        var changed = false;
        var applied = true;
        if (area.record.cleared and map.count() != 0) {
            map.clear();
            usage.* = 0;
            changed = true;
        }
        for ([_]bool{ false, true }) |growing| {
            var it = area.record.dirty.keyIterator();
            while (it.next()) |key_ptr| {
                const key = key_ptr.*;
                const old = map.get(key);
                const old_bytes: u64 = if (old) |v| itemBytes(key, v) else 0;
                const value = area.map.get(key) orelse {
                    if (growing or old == null) continue;
                    _ = map.delete(key);
                    usage.* -= old_bytes;
                    changed = true;
                    continue;
                };
                const new_bytes = itemBytes(key, value);
                if ((new_bytes > old_bytes) != growing) continue;
                if (old) |v| if (std.mem.eql(u8, v, value)) continue;
                if (growing and usage.* + new_bytes - old_bytes > area.record.quota) {
                    applied = false;
                    continue;
                }
                map.set(key, value) catch {
                    applied = false;
                    continue;
                };
                usage.* = usage.* + new_bytes - old_bytes;
                changed = true;
            }
        }
        if (changed) {
            const reload: UserAgentStorage.Change = .{ .key = null, .old_value = null, .new_value = null, .url = "", .storage_key = area.key, .reload = true };
            shared.tellOthers(self.own, &reload);
        }
        return applied;
    }

    /// An ordered record: each op in turn, its old value the shared area's
    /// now, told to the other Browsers as it is applied; an op that changes
    /// nothing there is not told. A growing write over the quota is dropped
    /// (Chrome's StorageAreaImpl::Put checks only an item that grows).
    fn applyOrdered(self: *CachedAreas, shared: *UserAgentStorage, map: StorageProxyMap, area: *CachedArea, usage: *u64) bool {
        var applied = true;
        for (area.record.ops.items) |op| switch (op.kind) {
            .set => {
                const old = map.get(op.key);
                if (old) |v| if (std.mem.eql(u8, v, op.value)) continue;
                const old_bytes: u64 = if (old) |v| itemBytes(op.key, v) else 0;
                const new_bytes = itemBytes(op.key, op.value);
                if (new_bytes > old_bytes and usage.* + new_bytes - old_bytes > area.record.quota) {
                    applied = false;
                    continue;
                }
                // The old value outlives the write that frees it: the
                // others' notices carry it.
                const old_copy: ?[]u8 = if (old) |v| self.allocator.dupe(u8, v) catch {
                    applied = false;
                    continue;
                } else null;
                defer if (old_copy) |v| self.allocator.free(v);
                map.set(op.key, op.value) catch {
                    applied = false;
                    continue;
                };
                usage.* = usage.* + new_bytes - old_bytes;
                const change: UserAgentStorage.Change = .{ .key = op.key, .old_value = old_copy, .new_value = op.value, .url = op.url, .storage_key = area.key };
                shared.tellOthers(self.own, &change);
            },
            .remove => {
                const old = map.get(op.key) orelse continue;
                // Told before the removal frees the old value; the lock
                // keeps the order invisible.
                const change: UserAgentStorage.Change = .{ .key = op.key, .old_value = old, .new_value = null, .url = op.url, .storage_key = area.key };
                shared.tellOthers(self.own, &change);
                usage.* -= itemBytes(op.key, old);
                _ = map.delete(op.key);
            },
            .clear => {
                if (map.count() == 0) continue;
                map.clear();
                usage.* = 0;
                const change: UserAgentStorage.Change = .{ .key = null, .old_value = null, .new_value = null, .url = op.url, .storage_key = area.key };
                shared.tellOthers(self.own, &change);
            },
        };
        return applied;
    }
};

const key_a = StorageKey.initBorrowed("https://a.test", "https://a.test", false);
const key_b = StorageKey.initBorrowed("https://b.test", "https://b.test", false);

/// The shared area of `key` in `shared`, written as another Browser writes
/// it: under its lock.
fn setShared(shared: *UserAgentStorage, key: StorageKey, name: []const u8, value: []const u8) !void {
    const map = (try standard.obtainLocalStorageBottleMap(shared, key, .localStorage)).?;
    shared.lock();
    defer shared.unlock();
    try map.set(name, value);
}

fn sharedStorage() UserAgentStorage {
    var shared = UserAgentStorage.init(testing.allocator);
    shared.shared = true;
    return shared;
}

test "CachedAreas: a cached area holds the shared area's entries from its first use, in the Browser's memory" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "k", "v");
    var areas = CachedAreas.init(testing.allocator);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);
    try testing.expectEqualStrings("v", area.map.get("k").?);
    try testing.expectEqual(@as(usize, 1), area.map.count());
    // One area per storage key: a second Storage object of the Browser for
    // the key shares it.
    const again = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(again);
    try testing.expectEqual(area, again);
}

test "CachedAreas: an unreferenced area is dropped on memory pressure and reloads with the shared area's current entries" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "k", "1");
    var areas = CachedAreas.init(testing.allocator);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    try testing.expectEqualStrings("1", area.map.get("k").?);
    areas.release(area);
    try testing.expectEqual(@as(usize, 1), areas.evictUnused());
    try testing.expectEqual(@as(usize, 0), areas.count());
    // Changed meanwhile by another Browser: the reload reads it.
    try setShared(&shared, key_a, "k", "2");
    try setShared(&shared, key_a, "n", "new");
    const reloaded = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(reloaded);
    try testing.expectEqualStrings("2", reloaded.map.get("k").?);
    try testing.expectEqualStrings("new", reloaded.map.get("n").?);
}

test "CachedAreas: an area a Storage object still uses is never dropped" {
    var shared = sharedStorage();
    defer shared.deinit();
    var areas = CachedAreas.init(testing.allocator);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);
    try testing.expectEqual(@as(usize, 0), areas.evictUnused());
    try testing.expectEqual(@as(usize, 1), areas.count());
}

test "CachedAreas: a miss past the total limit drops the unreferenced areas before it loads" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "k", "0123456789abcdef");
    var areas = CachedAreas.init(testing.allocator);
    defer areas.deinit();
    areas.limit = 8;
    const first = (try areas.acquire(&shared, key_a)).?;
    areas.release(first);
    try testing.expect(areas.totalBytes() >= areas.limit);
    const second = (try areas.acquire(&shared, key_b)).?;
    defer areas.release(second);
    try testing.expectEqual(@as(usize, 1), areas.count());
}

test "CachedAreas: refresh re-reads a key's current shared value, removes a key the area lost, and reloads on a clear" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "k", "1");
    try setShared(&shared, key_a, "gone", "x");
    var areas = CachedAreas.init(testing.allocator);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);
    try setShared(&shared, key_a, "k", "2");
    try areas.refresh(&shared, key_a, "k");
    try testing.expectEqualStrings("2", area.map.get("k").?);
    {
        const map = (try standard.obtainLocalStorageBottleMap(&shared, key_a, .localStorage)).?;
        shared.lock();
        defer shared.unlock();
        _ = map.delete("gone");
    }
    try areas.refresh(&shared, key_a, "gone");
    try testing.expect(area.map.get("gone") == null);
    {
        const map = (try standard.obtainLocalStorageBottleMap(&shared, key_a, .localStorage)).?;
        shared.lock();
        defer shared.unlock();
        map.clear();
        try map.set("after", "clear");
    }
    try areas.refresh(&shared, key_a, null);
    try testing.expectEqual(@as(usize, 1), area.map.count());
    try testing.expectEqualStrings("clear", area.map.get("after").?);
    // A key no area of the Browser holds: nothing to do.
    try areas.refresh(&shared, key_b, "k");
}

// ============================================================================
// #413-5b: the write record and its checkpoint ([rulings conc1-69, -70, -72])
// ============================================================================

/// A hearer that keeps what it is told, as text: "key:old>new;" per change
/// ("*" a clear's key, "-" no value), "reload;" for a reload notice.
const Heard = struct {
    hearer: UserAgentStorage.Hearer = .{ .context = undefined, .changed = &changed },
    log: std.ArrayList(u8) = .empty,

    fn listen(self: *Heard, shared: *UserAgentStorage) void {
        self.hearer.context = self;
        shared.hear(&self.hearer);
    }

    fn end(self: *Heard, shared: *UserAgentStorage) void {
        shared.stopHearing(&self.hearer);
        self.log.deinit(testing.allocator);
    }

    fn changed(context: *anyopaque, change: *const UserAgentStorage.Change) void {
        const self: *Heard = @ptrCast(@alignCast(context));
        if (change.reload) {
            self.log.appendSlice(testing.allocator, "reload;") catch {};
            return;
        }
        self.log.print(testing.allocator, "{s}:{s}>{s};", .{ change.key orelse "*", change.old_value orelse "-", change.new_value orelse "-" }) catch {};
    }
};

/// `name`'s value in `key`'s shared area now, read under its lock, against
/// `expected` (null: absent).
fn expectShared(shared: *UserAgentStorage, key: StorageKey, name: []const u8, expected: ?[]const u8) !void {
    var map = std.StringHashMap([]u8).init(testing.allocator);
    defer {
        var it = map.iterator();
        while (it.next()) |entry| {
            testing.allocator.free(entry.key_ptr.*);
            testing.allocator.free(entry.value_ptr.*);
        }
        map.deinit();
    }
    _ = try standard.copyLocalArea(shared, key, &map, testing.allocator);
    const value = map.get(name);
    if (expected) |want| {
        try testing.expect(value != null);
        try testing.expectEqualStrings(want, value.?);
    } else try testing.expect(value == null);
}

/// `n` bytes of `byte`, a constant (the quota tests' values).
fn filled(comptime byte: u8, comptime n: usize) []const u8 {
    return &struct {
        const bytes: [n]u8 = @splat(byte);
    }.bytes;
}

/// The quota the record tests write against: small, so a byte is seen.
const test_quota: u64 = 100;

/// A Browser's cached areas as a Browser of `shared`'s Profile binds them:
/// `own` its hearer, hearing from now.
fn boundAreas(shared: *UserAgentStorage, own: *Heard) CachedAreas {
    own.listen(shared);
    var areas = CachedAreas.init(testing.allocator);
    areas.bind(shared, null, &own.hearer);
    return areas;
}

test "CachedAreas: one task's writes coalesce while no other Browser hears - none in the shared area until the checkpoint, then one write per key" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "gone", "x");
    var own: Heard = .{};
    var areas = boundAreas(&shared, &own);
    defer own.end(&shared);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);

    try testing.expectEqual(Mode.coalesced, areas.modeFor(area));
    try areas.set(area, .coalesced, "k", "1", test_quota, "u");
    try areas.set(area, .coalesced, "k", "2", test_quota, "u");
    try areas.set(area, .coalesced, "j", "x", test_quota, "u");
    try areas.remove(area, .coalesced, "gone", "u");
    // The writing Browser reads its writes at once.
    try testing.expectEqualStrings("2", area.map.get("k").?);
    try testing.expect(area.map.get("gone") == null);
    // The shared area has none of them yet.
    try expectShared(&shared, key_a, "k", null);
    try expectShared(&shared, key_a, "gone", "x");
    // One entry per key written: k, j and gone.
    try testing.expectEqual(@as(usize, 3), area.recordLen());
    try testing.expect(area.pending());

    areas.checkpoint(area);
    try testing.expect(!area.pending());
    try expectShared(&shared, key_a, "k", "2");
    try expectShared(&shared, key_a, "j", "x");
    try expectShared(&shared, key_a, "gone", null);
    // The writer's own Browser is never told.
    try testing.expectEqualStrings("", own.log.items);
}

test "CachedAreas: a Browser that starts hearing mid-task - the coalesced part is flushed first, with a reload notice, then every later op is kept and told in order with the shared area's old value" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "k", "0");
    var own: Heard = .{};
    var areas = boundAreas(&shared, &own);
    defer own.end(&shared);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);

    try areas.set(area, areas.modeFor(area), "k", "1", test_quota, "u1");
    // A second Browser of the Profile starts: it hears from now.
    var other: Heard = .{};
    other.listen(&shared);
    defer other.end(&shared);
    // The next op sees it: the coalesced part goes to the shared area first,
    // and the newcomer, whose copy may predate it, reloads - no event for
    // writes made before it heard.
    const mode = areas.modeFor(area);
    try testing.expectEqual(Mode.ordered, mode);
    try expectShared(&shared, key_a, "k", "1");
    try testing.expectEqualStrings("reload;", other.log.items);
    try areas.set(area, mode, "k", "2", test_quota, "u2");
    try areas.set(area, areas.modeFor(area), "n", "x", test_quota, "u2");
    try areas.remove(area, areas.modeFor(area), "n", "u2");
    try areas.clear(area, areas.modeFor(area), "u2");
    // Ordered ops wait for the checkpoint too.
    try expectShared(&shared, key_a, "k", "1");
    try testing.expectEqual(@as(usize, 4), area.recordLen());

    areas.checkpoint(area);
    try testing.expectEqualStrings("reload;k:1>2;n:->x;n:x>-;*:->-;", other.log.items);
    try testing.expectEqualStrings("", own.log.items);
    try expectShared(&shared, key_a, "k", null);
    try testing.expectEqual(@as(usize, 0), area.map.count());
}

test "CachedAreas: a single writer is refused at the byte today's check refuses - within a task and across a checkpoint - and a refused write changes nothing" {
    var shared = sharedStorage();
    defer shared.deinit();
    var own: Heard = .{};
    var areas = boundAreas(&shared, &own);
    defer own.end(&shared);
    defer areas.deinit();
    const area = (try areas.acquire(&shared, key_a)).?;
    defer areas.release(area);

    const x49 = filled('x', 49);
    // 50 bytes, then 100: exactly the quota (web_storage checkQuota refuses
    // new usage > quota).
    try areas.set(area, areas.modeFor(area), "a", x49, test_quota, "u");
    try areas.set(area, areas.modeFor(area), "b", x49, test_quota, "u");
    // 101: refused, and neither the copy nor the record changes.
    try testing.expectError(error.QuotaExceededError, areas.set(area, areas.modeFor(area), "c", "", test_quota, "u"));
    try testing.expect(area.map.get("c") == null);
    try testing.expectEqual(@as(usize, 2), area.recordLen());
    areas.checkpoint(area);
    try expectShared(&shared, key_a, "b", x49);
    // Across the checkpoint, the same byte.
    try testing.expectError(error.QuotaExceededError, areas.set(area, areas.modeFor(area), "c", "", test_quota, "u"));
    // A removal frees what it held, within the task.
    try areas.remove(area, areas.modeFor(area), "b", "u");
    try areas.set(area, areas.modeFor(area), "c", filled('z', 48), test_quota, "u");
    try areas.set(area, areas.modeFor(area), "d", "", test_quota, "u");
    try testing.expectError(error.QuotaExceededError, areas.set(area, areas.modeFor(area), "e", "", test_quota, "u"));
    areas.checkpoint(area);
    try expectShared(&shared, key_a, "b", null);
    try expectShared(&shared, key_a, "d", "");
}

test "CachedAreas: two writers - each is refused over the quota counting the other's unflushed growth, never more" {
    var shared = sharedStorage();
    defer shared.deinit();
    var own_a: Heard = .{};
    var areas_a = boundAreas(&shared, &own_a);
    defer own_a.end(&shared);
    defer areas_a.deinit();
    var own_b: Heard = .{};
    var areas_b = boundAreas(&shared, &own_b);
    defer own_b.end(&shared);
    defer areas_b.deinit();
    const a = (try areas_a.acquire(&shared, key_a)).?;
    defer areas_a.release(a);
    const b = (try areas_b.acquire(&shared, key_a)).?;
    defer areas_b.release(b);

    // Each hears the other: ordered, and a reservation holds the growth
    // alone - no slack another writer would be refused for.
    try testing.expectEqual(Mode.ordered, areas_a.modeFor(a));
    try areas_a.set(a, .ordered, "a", filled('x', 59), test_quota, "ua");
    try testing.expectError(error.QuotaExceededError, areas_b.set(b, areas_b.modeFor(b), "b", filled('y', 40), test_quota, "ub"));
    try areas_b.set(b, areas_b.modeFor(b), "b", filled('y', 39), test_quota, "ub");
    areas_a.checkpoint(a);
    // A's 60 bytes are stored now, B's 40 still reserved.
    try testing.expectError(error.QuotaExceededError, areas_a.set(a, areas_a.modeFor(a), "c", "", test_quota, "ua"));
    areas_b.checkpoint(b);
    try expectShared(&shared, key_a, "a", filled('x', 59));
    try expectShared(&shared, key_a, "b", filled('y', 39));
    try testing.expectEqualStrings(comptime "b:->" ++ filled('y', 39) ++ ";", own_a.log.items);
    try testing.expectEqualStrings(comptime "a:->" ++ filled('x', 59) ++ ";", own_b.log.items);
}

test "CachedAreas: an op over the quota at apply - a copy that had not heard another writer's removal - is dropped, told to nobody, and the writer's copy reloads" {
    var shared = sharedStorage();
    defer shared.deinit();
    try setShared(&shared, key_a, "K", filled('k', 49));
    var own_a: Heard = .{};
    var areas_a = boundAreas(&shared, &own_a);
    defer own_a.end(&shared);
    defer areas_a.deinit();
    var own_b: Heard = .{};
    var areas_b = boundAreas(&shared, &own_b);
    defer own_b.end(&shared);
    defer areas_b.deinit();
    const a = (try areas_a.acquire(&shared, key_a)).?;
    defer areas_a.release(a);
    const b = (try areas_b.acquire(&shared, key_a)).?;
    defer areas_b.release(b);

    // B removes K and fills 70 bytes: stored at its checkpoint.
    try areas_b.remove(b, areas_b.modeFor(b), "K", "ub");
    try areas_b.set(b, areas_b.modeFor(b), "F", filled('f', 69), test_quota, "ub");
    areas_b.checkpoint(b);
    // A has not heard it (its notice would refresh the copy): by its copy,
    // replacing K grows the area by 5 bytes; by the shared area, by 55.
    try areas_a.set(a, areas_a.modeFor(a), "K", filled('k', 54), test_quota, "ua");
    own_b.log.clearRetainingCapacity();
    areas_a.checkpoint(a);
    // Chrome's StorageAreaImpl::Put refuses a growing write over the quota;
    // the writer's copy reloads from the shared area.
    try expectShared(&shared, key_a, "K", null);
    try testing.expectEqualStrings("", own_b.log.items);
    try testing.expect(a.map.get("K") == null);
    try testing.expectEqualStrings(filled('f', 69), a.map.get("F").?);
    try testing.expectEqual(@as(usize, 1), a.map.count());
}

test "CachedAreas: an unreferenced area whose record is pending is flushed before it is dropped - on memory pressure and on a miss past the limit" {
    var shared = sharedStorage();
    defer shared.deinit();
    var own: Heard = .{};
    var areas = boundAreas(&shared, &own);
    defer own.end(&shared);
    defer areas.deinit();

    const area = (try areas.acquire(&shared, key_a)).?;
    try areas.set(area, areas.modeFor(area), "k", "pressure", test_quota, "u");
    areas.release(area);
    try testing.expectEqual(@as(usize, 1), areas.evictUnused());
    try expectShared(&shared, key_a, "k", "pressure");

    areas.limit = 1;
    const again = (try areas.acquire(&shared, key_a)).?;
    try areas.set(again, areas.modeFor(again), "k", "limit", test_quota, "u");
    areas.release(again);
    const other = (try areas.acquire(&shared, key_b)).?;
    defer areas.release(other);
    try testing.expectEqual(@as(usize, 1), areas.count());
    try expectShared(&shared, key_a, "k", "limit");
}

test "CachedAreas: a Browser's areas apply what is still pending when they end (Browser teardown)" {
    var shared = sharedStorage();
    defer shared.deinit();
    var own: Heard = .{};
    var areas = boundAreas(&shared, &own);
    defer own.end(&shared);
    {
        defer areas.deinit();
        const area = (try areas.acquire(&shared, key_a)).?;
        defer areas.release(area);
        try areas.set(area, areas.modeFor(area), "k", "last", test_quota, "u");
    }
    try expectShared(&shared, key_a, "k", "last");
}
