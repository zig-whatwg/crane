//! A Browser's cached copies of its Profile's shared localStorage areas
//! (GH #413, lane conc1 #413-5, [rulings conc1-66, conc1-68]).
//!
//! RED (#413-5): the tests below name the module's API before it exists.

const std = @import("std");
const testing = std.testing;
const standard = @import("standard.zig");
const UserAgentStorage = standard.UserAgentStorage;
const StorageKey = standard.StorageKey;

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
