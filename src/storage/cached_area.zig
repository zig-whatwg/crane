//! A Browser's cached copies of its Profile's shared localStorage areas
//! (GH #413, lane conc1 #413-5, [rulings conc1-66, conc1-68]).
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
//! - WRITTEN by the Storage implementation after the shared area, under its
//!   lock, accepted the write - quota, old value and order are the shared
//!   area's - so the writing Browser reads its write at once.
//! - KEPT COHERENT by `refresh`: another Browser's change reaches this
//!   Browser's window thread by the notice its storage event travels by
//!   (dom.storage_events, FIFO: in the shared area's order), and the key's
//!   CURRENT shared value is read again under the lock (all entries for a
//!   clear). Chrome applies the value the notice carries and keeps pending
//!   local writes aside (CachedStorageArea::KeyChanged); one process's lock
//!   lets Crane read the source instead, which converges on the shared
//!   area's state whatever this Browser wrote since.
//! - BOUNDED as Blink bounds its cache: on a miss, once the cached areas hold
//!   `total_limit_bytes` or more, every area no Storage object references is
//!   dropped first (StorageNamespace::GetCachedArea calls
//!   StorageController::ClearAreasIfNeeded, which past
//!   kStorageControllerTotalCacheLimitInBytes runs CleanUpUnusedAreas: the
//!   areas whose only reference is the namespace's - storage_controller.cc,
//!   storage_namespace.cc, read 12-12). On critical memory pressure the
//!   unreferenced areas go too (`evictUnused`, browser.platform_events): Blink
//!   has no such step there - this one stands on the integrator's [ruling
//!   conc1-68]. A dropped area loads again on its next use.
//!
//! One Browser's, on its window thread only (localStorage is a Window's):
//! no lock of its own.

const std = @import("std");
const Allocator = std.mem.Allocator;
const testing = std.testing;
const invariant = @import("invariant");
const standard = @import("standard.zig");
const UserAgentStorage = standard.UserAgentStorage;
const StorageKey = standard.StorageKey;
const StorageProxyMap = standard.StorageProxyMap;

/// Blink's total cache limit on a device that is not low-end
/// (kStorageControllerTotalCacheLimitInBytes, 5 * 1024 * 1024; 1 MiB on a
/// low-end one, a distinction Crane does not make). Blink sums each area's
/// quota_used(), UTF-16 bytes; Crane sums the UTF-8 bytes of the keys and
/// values.
pub const total_limit_bytes: usize = 5 * 1024 * 1024;

/// One storage key's cached area: a copy of the shared area's map in the
/// Browser's memory, and how many Storage objects use it.
pub const CachedArea = struct {
    key: StorageKey,
    map: std.StringHashMap([]u8),
    refs: u32 = 0,

    /// The proxy a Storage object reads and writes the copy through: the
    /// Browser's own map, `memory` its allocator - no shared area, no lock.
    pub fn proxy(self: *CachedArea, memory: Allocator) StorageProxyMap {
        return .{ .backing_map = &self.map, .allocator = memory };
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

    pub fn init(allocator: Allocator) CachedAreas {
        return .{ .allocator = allocator };
    }

    /// With the Browser's scope: its Storage objects ended before it.
    pub fn deinit(self: *CachedAreas) void {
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

    /// Drop every area no Storage object uses; how many went.
    pub fn evictUnused(self: *CachedAreas) usize {
        var dropped: usize = 0;
        var i: usize = 0;
        while (i < self.areas.items.len) {
            const area = self.areas.items[i];
            if (area.refs != 0) {
                i += 1;
                continue;
            }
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
    /// removed), every entry for a clear (`changed` null). Nothing when the
    /// Browser holds no copy of the area.
    pub fn refresh(self: *CachedAreas, shared: *UserAgentStorage, key: StorageKey, changed: ?[]const u8) !void {
        const area = self.find(key) orelse return;
        if (changed) |name| return standard.copyLocalKey(shared, key, name, &area.map, self.allocator);
        area.clearEntries(self.allocator);
        _ = try standard.copyLocalArea(shared, key, &area.map, self.allocator);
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
