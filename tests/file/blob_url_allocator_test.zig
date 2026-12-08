//! A blob URL is the caller's: the store makes it with the allocator the
//! caller hands it (lane conc1 B1a, GH #208).
//!
//! URL.createObjectURL's binding frees its result with its realm's allocator,
//! and the store made the string with its own. Both are one Browser's heap
//! today, so the wrong free went unnoticed; once the store is shared by
//! several Browsers (tmp/plans/conc1-design.md, the Profile) its allocator
//! is not the realm's. The caller's allocator here is a leak-checking one of
//! its own, apart from the store's.

const std = @import("std");
const file = @import("file");

test "a blob URL is made with the allocator its caller hands the store, and freed with it" {
    var store = file.BlobURLStore.init(std.testing.allocator);
    defer store.deinit();
    var realm: @import("root").poisoning.DebugAllocator(.{}) = .init;
    const realm_allocator = realm.allocator();
    const blob = try file.BlobData.init(std.testing.allocator, "body", "text/plain");
    defer blob.deinit();
    const origin = "https://example.com";

    const url = try store.createObjectURLIn(realm_allocator, blob, origin, null, null);
    try std.testing.expect(std.mem.startsWith(u8, url, "blob:https://example.com/"));
    // The entry is the store's: it resolves while the caller holds the URL...
    const resolved = store.resolve(url, .{ .environment = origin }) orelse return error.TestExpectedEntry;
    resolved.deinit();
    // ...and after the caller let go of its string.
    const kept = try std.testing.allocator.dupe(u8, url);
    defer std.testing.allocator.free(kept);
    realm_allocator.free(url);
    try std.testing.expectEqual(std.heap.Check.ok, realm.deinit());
    const still = store.resolve(kept, .{ .environment = origin }) orelse return error.TestExpectedEntry;
    still.deinit();
}
