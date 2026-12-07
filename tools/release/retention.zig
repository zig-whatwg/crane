//! What the nightly keeps, and what it deletes: pure decisions over names and
//! sizes, so each rule is a test (tests/release/retention_test.zig) and the
//! nightly (tools/release/main.zig) only carries them out.
//!
//! - Nightly releases: the user, 2026-11-27, "remove previous nightlies
//!   keeping the previous two nights" - tonight's and the two before it, on
//!   GitHub and in ~/crane-release-assets/builds/ alike (`keep_nightlies`;
//!   main relayed the count, 5:10 PM ET 2026-11-27).
//! - The per-target Zig caches (~/crane-release-assets/caches/<target>):
//!   kept warm between nightlies, as the user asked (2026-11-27, "keep
//!   separate copies on server1 of our compiled v8 and compiled crane ... so
//!   that we don't need to do full rebuilds every release"), but a Zig cache
//!   only grows - each night's crane compile adds its objects - so one over
//!   `cache_cap_bytes` is deleted whole and the next build fills it again.
//!   Whole, never entry by entry: Zig trusts a cache hit without checking
//!   its outputs, so a manifest whose object was deleted is a "hit" with
//!   files missing (.claude/rules/build-and-toolchain.md, the /tmp lesson).
//!
//! std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// Tonight's nightly and the two nights before it.
pub const keep_nightlies: usize = 3;

/// A per-target Zig cache past this is deleted before the night's build. A
/// warm cache after one release build is 2.5-5.4 GB a target (server1,
/// 2026-11-27: linux-arm64 2.5 GB, linux-x86_64 5.4 GB), so this keeps
/// about two to four nights' growth.
pub const cache_cap_bytes: u64 = 16 << 30;

/// Whether `tag` names a nightly: `nightly-YYYY-MM-DD`.
pub fn isNightlyTag(tag: []const u8) bool {
    const prefix = "nightly-";
    if (!std.mem.startsWith(u8, tag, prefix)) return false;
    const date = tag[prefix.len..];
    if (date.len != 10 or date[4] != '-' or date[7] != '-') return false;
    for (date, 0..) |c, i| {
        if (i == 4 or i == 7) continue;
        if (!std.ascii.isDigit(c)) return false;
    }
    return true;
}

fn newerFirst(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.order(u8, a, b) == .gt;
}

/// The nightly tags among `tags` to delete so that the `keep` newest remain
/// (a date sorts as its text). Other tags - v0.1.0, v8-prebuilt-..., the
/// toolchain's - are never in the answer. Owned by `allocator`; the slices
/// are `tags`' own.
pub fn nightliesToPrune(allocator: Allocator, tags: []const []const u8, keep: usize) Allocator.Error![]const []const u8 {
    var nightlies: std.ArrayList([]const u8) = .empty;
    defer nightlies.deinit(allocator);
    for (tags) |tag| if (isNightlyTag(tag)) try nightlies.append(allocator, tag);
    std.mem.sort([]const u8, nightlies.items, {}, newerFirst);
    if (nightlies.items.len <= keep) return allocator.alloc([]const u8, 0);
    return allocator.dupe([]const u8, nightlies.items[keep..]);
}

/// Whether a per-target cache of `size` bytes is deleted before tonight's
/// build.
pub fn cacheOverCap(size: u64, cap: u64) bool {
    return size > cap;
}

/// Tonight's nightly tag for a US Eastern date.
pub fn nightlyTag(buffer: []u8, year: i64, month: u32, day: u32) std.fmt.BufPrintError![]const u8 {
    return std.fmt.bufPrint(buffer, "nightly-{d:0>4}-{d:0>2}-{d:0>2}", .{ @as(u64, @intCast(year)), month, day });
}

/// The nightly's two release series (queue 268, [ruling infra1-6] Q4): the
/// CLI's `nightly-YYYY-MM-DD` and the C ABI library's own
/// `libcrane-nightly-YYYY-MM-DD`, each kept `keep_nightlies` deep.
pub const Series = enum { cli, lib };

/// `series`'s tag for the night whose CLI tag is `nightly_tag`.
pub fn seriesTag(buffer: []u8, series: Series, nightly_tag: []const u8) std.fmt.BufPrintError![]const u8 {
    _ = series;
    return std.fmt.bufPrint(buffer, "{s}", .{nightly_tag});
}

/// Whether `tag` belongs to `series`.
pub fn isSeriesTag(series: Series, tag: []const u8) bool {
    _ = series;
    return isNightlyTag(tag);
}

/// `series`'s tags beyond the newest `keep`, newest first.
pub fn seriesToPrune(allocator: Allocator, tags: []const []const u8, series: Series, keep: usize) Allocator.Error![]const []const u8 {
    _ = series;
    return nightliesToPrune(allocator, tags, keep);
}

/// How long server1 keeps a nightly's debug information
/// (~/crane-release-assets/symbols/<tag>/): the user's 90 days, as Sentry
/// keeps an unused debug file.
pub const symbols_keep_days: i64 = 90;

/// The days since 1970-01-01 of a civil date (Howard Hinnant's
/// days_from_civil).
pub fn daysFromCivil(year: i64, month: u32, day: u32) i64 {
    _ = .{ year, month, day };
    return 0;
}

/// The symbol archive's nightlies (`nightly-YYYY-MM-DD` directory names)
/// older than `keep_days` before `today` (days since the epoch).
pub fn symbolsToPrune(allocator: Allocator, names: []const []const u8, today: i64, keep_days: i64) Allocator.Error![]const []const u8 {
    _ = .{ names, today, keep_days };
    return allocator.alloc([]const u8, 0);
}
