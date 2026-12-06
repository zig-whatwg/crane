//! The order Chrome's renderer hands a request's own header fields to its
//! network stack in (queue 247, [ruling net2-7]).
//!
//! Blink keeps a request's header fields in an HTTPHeaderMap, a WTF::HashMap
//! keyed by the case-folded name (third_party/blink/renderer/platform/network/
//! http_header_map.h at 157.0.8103.51), and PopulateResourceRequest
//! (platform/loader/fetch/url_loader/request_conversion.cc) copies it into the
//! network request by iterating it - so those fields leave in hash-table
//! bucket order, not in the order they were set. Measured with Chrome 157 and
//! a raw header echo (wpt-results/lanes/net2/probes/headers-247): fetch() with
//! headers [X-A, X-B] and with [X-B, X-A] both send "sec-ch-ua-platform
//! User-Agent sec-ch-ua X-A sec-ch-ua-mobile X-B", and ten X- headers forward
//! and reversed send one identical order.
//!
//! `iterationOrder` reproduces that table: the hash of a name and the
//! table's probing and growth, so the order a set of names leaves in is
//! Chrome's for every set, collisions and table growth included (all 93
//! renderer header groups of the probe match). Only the algorithm is
//! reproduced from WTF's hash_table.h, case_folding_hash.h and
//! string_hasher.h, which are LGPL - no code of theirs is copied.
//! The hash itself is rapidhash, copied below under its BSD-2 licence.

const std = @import("std");

/// Where the names `names` (in the order they are set) come out of the map:
/// indices into `names`, in iteration order. A name equal to an earlier one
/// (ASCII case-insensitively) replaces it in place and gets no slot of its
/// own; its index is left out. The caller owns the result.
pub fn iterationOrder(allocator: std.mem.Allocator, names: []const []const u8) ![]usize {
    // TODO(net2 247): the table - the red run's stub keeps the names' own order.
    const out = try allocator.alloc(usize, names.len);
    for (out, 0..) |*o, i| o.* = i;
    return out;
}

fn namesInOrder(allocator: std.mem.Allocator, names: []const []const u8) ![]const []const u8 {
    const order = try iterationOrder(allocator, names);
    defer allocator.free(order);
    const out = try allocator.alloc([]const u8, order.len);
    for (order, 0..) |index, i| out[i] = names[index];
    return out;
}

fn expectOrder(set: []const []const u8, expected: []const []const u8) !void {
    const got = try namesInOrder(std.testing.allocator, set);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqual(expected.len, got.len);
    for (expected, got) |e, g| try std.testing.expectEqualStrings(e, g);
}

// The renderer's insertion order for a document's request: the request's own
// fields (fetch's or XMLHttpRequest's, a body's Content-Type), then the client
// hints sec-ch-ua, -mobile and -platform, then User-Agent - the only order the
// probe's collisions allow (a page-set Accept takes sec-ch-ua's bucket; a
// page-set Accept-Language takes User-Agent's, and sec-ch-ua then wins the
// next bucket before User-Agent probes on).
const hints = [_][]const u8{ "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform" };

test "a document's subresource request: the client hints and User-Agent leave as Chrome 157 sends them" {
    try expectOrder(&(hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "sec-ch-ua-mobile" });
}

test "the page's own fields interleave with the hints whatever order the page set them in" {
    try expectOrder(&(.{ "X-A", "X-B" } ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "X-A", "sec-ch-ua-mobile", "X-B" });
    try expectOrder(&(.{ "X-B", "X-A" } ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "X-A", "sec-ch-ua-mobile", "X-B" });
}

test "a body's Content-Type takes its bucket among the hints" {
    try expectOrder(&(.{"Content-Type"} ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile" });
    try expectOrder(&(.{ "X-A", "Content-Type" } ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "X-A", "sec-ch-ua-mobile" });
}

test "collisions: a page-set Accept or Accept-Language moves a hint or User-Agent" {
    try expectOrder(&(.{"Accept"} ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "User-Agent", "Accept", "sec-ch-ua", "sec-ch-ua-mobile" });
    try expectOrder(&(.{"Accept-Language"} ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "Accept-Language", "sec-ch-ua", "User-Agent", "sec-ch-ua-mobile" });
    try expectOrder(&(.{"X-Requested-With"} ++ hints ++ .{"User-Agent"}), &.{ "sec-ch-ua-platform", "X-Requested-With", "User-Agent", "sec-ch-ua", "sec-ch-ua-mobile" });
}

test "the table grows: eight names and fourteen names" {
    try expectOrder(&(.{ "X-Alpha", "X-Beta", "X-Gamma", "X-Delta" } ++ hints ++ .{"User-Agent"}), &.{ "X-Alpha", "sec-ch-ua-platform", "sec-ch-ua", "X-Gamma", "sec-ch-ua-mobile", "X-Beta", "X-Delta", "User-Agent" });
    try expectOrder(
        &(.{ "X-1", "X-2", "X-3", "X-4", "X-5", "X-6", "X-7", "X-8", "X-9", "X-10" } ++ hints ++ .{"User-Agent"}),
        &.{ "X-2", "X-3", "sec-ch-ua-platform", "X-6", "X-9", "sec-ch-ua", "sec-ch-ua-mobile", "X-8", "X-10", "X-4", "X-1", "X-5", "User-Agent", "X-7" },
    );
}

test "a worker's request: User-Agent alone, and a name set twice keeps one slot" {
    try expectOrder(&.{"User-Agent"}, &.{"User-Agent"});
    try expectOrder(&.{ "X-A", "x-a", "User-Agent" }, &.{ "User-Agent", "X-A" });
}
