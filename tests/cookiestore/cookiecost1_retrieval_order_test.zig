//! The retrieval order (RFC 6265bis 5.8.3 step 2; layered cookies "Retrieve
//! Cookies" step 3) at every list length the jar's sort handles: longer paths
//! first, then earlier creation-times, and a tie in both keeps the jar's
//! order. Lane cookiecost1 (GitHub #301) sorts short lists by insertion and
//! long ones by block sort; this pins that the order is the same either way,
//! on either side of the cutoff, with many ties.
const std = @import("std");
const cookiestore = @import("cookiestore");

const paths = [_][]const u8{ "/", "/a", "/a/", "/a/b", "/a/b/" };

/// One stored cookie as the reference order reads it.
const Entry = struct { index: usize, path_len: usize, creation: i64 };

fn referenceLess(_: void, a: Entry, b: Entry) bool {
    if (a.path_len != b.path_len) return a.path_len > b.path_len;
    if (a.creation != b.creation) return a.creation < b.creation;
    return a.index < b.index;
}

fn expectOrder(count: usize, seed: u64) !void {
    const allocator = std.testing.allocator;
    var jar = cookiestore.CookieJar.init(allocator);
    defer jar.deinit();
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    const options: cookiestore.StoreOptions = .{ .host = "example.com", .is_secure = true, .http_only_allowed = true };

    var name_buf: [64]u8 = undefined;
    for (0..count) |i| {
        const path = paths[random.uintLessThan(usize, paths.len)];
        const input = try std.fmt.bufPrint(&name_buf, "c{d}={d}; Path={s}", .{ i, i, path });
        _ = try cookiestore.parseAndStoreCookie(allocator, &jar, input, "/", options);
    }
    try std.testing.expectEqual(count, jar.cookies.items.len);

    // Creation times from three values: most cookies tie with others on
    // both keys, so only a stable sort gives the reference order.
    const entries = try allocator.alloc(Entry, count);
    defer allocator.free(entries);
    for (jar.cookies.items, entries, 0..) |*cookie, *entry, i| {
        cookie.creation_time = 1 + @as(i64, random.uintLessThan(u8, 3));
        entry.* = .{ .index = i, .path_len = cookie.path.len, .creation = cookie.creation_time };
    }
    // The reference: a total order (the jar's position breaks the last tie),
    // so any sort reaches it.
    std.sort.pdq(Entry, entries, {}, referenceLess);
    var expected: std.ArrayList(u8) = .empty;
    defer expected.deinit(allocator);
    for (entries, 0..) |entry, i| {
        if (i > 0) try expected.appendSlice(allocator, "; ");
        const cookie = jar.cookies.items[entry.index];
        try expected.print(allocator, "{s}={s}", .{ cookie.name, cookie.value });
    }

    const header = try cookiestore.generateCookieHeader(allocator, &jar, .{
        .host = "example.com",
        .path = "/a/b/c",
        .is_http = true,
        .is_secure = true,
    });
    defer allocator.free(header);
    try std.testing.expectEqualStrings(expected.items, header);
}

test "retrieval order is longest path, earliest creation, then jar order, at every length" {
    // Around the insertion cutoff (32) and the block sort's own small cases
    // (below 4 and below 8), up to the per-domain limit (50).
    for ([_]usize{ 0, 1, 2, 3, 4, 7, 8, 9, 16, 31, 32, 33, 34, 48, 50 }) |count| {
        for (0..4) |seed| try expectOrder(count, 0xC00C1E + seed * 7919 + count);
    }
}
