//! tools/release/retention.zig: which nightlies the nightly deletes, and
//! when a per-target Zig cache is deleted whole.

const std = @import("std");
const testing = std.testing;
const retention = @import("release_retention");

test "the nightly keeps tonight's and the previous two nights', the user's count" {
    try testing.expectEqual(@as(usize, 3), retention.keep_nightlies);
    const tags = [_][]const u8{
        "nightly-2026-11-27",
        "v8-prebuilt-15.7.112.43",
        "nightly-2026-11-30",
        "nightly-2026-11-28",
        "toolchain-zig-0.17.1-dev.77c319a0f0",
        "nightly-2026-11-29",
        "v0.1.0-rc1",
    };
    const pruned = try retention.nightliesToPrune(testing.allocator, &tags, retention.keep_nightlies);
    defer testing.allocator.free(pruned);
    try testing.expectEqual(@as(usize, 1), pruned.len);
    try testing.expectEqualStrings("nightly-2026-11-27", pruned[0]);
}

test "with three nightlies or fewer nothing is deleted, and no other tag ever is" {
    const tags = [_][]const u8{ "nightly-2026-11-28", "v0.1.0", "nightly-2026-11-27", "v8-prebuilt-15.7.112.43" };
    const pruned = try retention.nightliesToPrune(testing.allocator, &tags, 3);
    defer testing.allocator.free(pruned);
    try testing.expectEqual(@as(usize, 0), pruned.len);

    const many = [_][]const u8{ "nightly-2026-12-01", "nightly-2026-11-25", "nightly-2026-11-30", "nightly-2026-11-26", "nightly-2026-11-29" };
    const old = try retention.nightliesToPrune(testing.allocator, &many, 3);
    defer testing.allocator.free(old);
    try testing.expectEqual(@as(usize, 2), old.len);
    try testing.expectEqualStrings("nightly-2026-11-26", old[0]);
    try testing.expectEqualStrings("nightly-2026-11-25", old[1]);
}

test "only nightly-YYYY-MM-DD is a nightly" {
    try testing.expect(retention.isNightlyTag("nightly-2026-11-27"));
    for ([_][]const u8{ "nightly-2026-11-27-rc", "nightly-20261127", "nightly-2026-1a-27", "nightly-", "Nightly-2026-11-27", "v0.1.0" }) |tag| {
        try testing.expect(!retention.isNightlyTag(tag));
    }
}

test "a per-target cache is deleted whole only past the cap" {
    try testing.expect(!retention.cacheOverCap(5_400_000_000, retention.cache_cap_bytes));
    try testing.expect(retention.cacheOverCap(retention.cache_cap_bytes + 1, retention.cache_cap_bytes));
    try testing.expect(!retention.cacheOverCap(retention.cache_cap_bytes, retention.cache_cap_bytes));
}

test "tonight's tag is the Eastern date, zero-padded" {
    var buffer: [32]u8 = undefined;
    try testing.expectEqualStrings("nightly-2026-11-28", try retention.nightlyTag(&buffer, 2026, 11, 28));
    try testing.expectEqualStrings("nightly-2027-01-05", try retention.nightlyTag(&buffer, 2027, 1, 5));
}
