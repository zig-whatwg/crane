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

test "the library's own series: libcrane-nightly-YYYY-MM-DD, kept three deep apart from the CLI's (queue 268)" {
    var buffer: [64]u8 = undefined;
    try testing.expectEqualStrings("libcrane-nightly-2026-12-08", try retention.seriesTag(&buffer, .lib, "nightly-2026-12-08"));
    try testing.expectEqualStrings("nightly-2026-12-08", try retention.seriesTag(&buffer, .cli, "nightly-2026-12-08"));
    try testing.expect(retention.isSeriesTag(.lib, "libcrane-nightly-2026-12-08"));
    try testing.expect(!retention.isSeriesTag(.lib, "nightly-2026-12-08"));
    try testing.expect(!retention.isSeriesTag(.cli, "libcrane-nightly-2026-12-08"));
    const tags = [_][]const u8{
        "nightly-2026-12-08",          "libcrane-nightly-2026-12-08", "nightly-2026-12-07", "libcrane-nightly-2026-12-07",
        "nightly-2026-12-06",          "libcrane-nightly-2026-12-06", "nightly-2026-12-05", "libcrane-nightly-2026-12-05",
        "libcrane-nightly-2026-12-04",
    };
    const cli = try retention.seriesToPrune(testing.allocator, &tags, .cli, 3);
    defer testing.allocator.free(cli);
    try testing.expectEqual(@as(usize, 1), cli.len);
    try testing.expectEqualStrings("nightly-2026-12-05", cli[0]);
    const lib = try retention.seriesToPrune(testing.allocator, &tags, .lib, 3);
    defer testing.allocator.free(lib);
    try testing.expectEqual(@as(usize, 2), lib.len);
    try testing.expectEqualStrings("libcrane-nightly-2026-12-05", lib[0]);
    try testing.expectEqualStrings("libcrane-nightly-2026-12-04", lib[1]);
}

test "the symbol archive keeps 90 days of nightlies (queue 268a)" {
    try testing.expectEqual(@as(i64, 90), retention.symbols_keep_days);
    try testing.expectEqual(@as(i64, 0), retention.daysFromCivil(1970, 1, 1));
    try testing.expectEqual(@as(i64, 20_795), retention.daysFromCivil(2026, 12, 8));
    try testing.expectEqual(@as(i64, 11_016), retention.daysFromCivil(2000, 2, 29));
    const today = retention.daysFromCivil(2026, 12, 8);
    const names = [_][]const u8{ "nightly-2026-12-08", "nightly-2026-09-09", "nightly-2026-09-08", "nightly-2026-06-01", "not-a-nightly", "nightly-2026-9-1" };
    const old = try retention.symbolsToPrune(testing.allocator, &names, today, retention.symbols_keep_days);
    defer testing.allocator.free(old);
    try testing.expectEqual(@as(usize, 2), old.len);
    try testing.expectEqualStrings("nightly-2026-09-08", old[0]);
    try testing.expectEqualStrings("nightly-2026-06-01", old[1]);
}
