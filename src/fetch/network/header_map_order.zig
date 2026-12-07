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
    var table: Table = .{ .allocator = allocator };
    defer table.deinit();
    for (names, 0..) |name, i| try table.set(names, name, i);
    const out = try allocator.alloc(usize, table.keys);
    var n: usize = 0;
    for (table.buckets) |bucket| if (bucket) |index| {
        out[n] = index;
        n += 1;
    };
    return out;
}

/// An open-addressing table of indices into the caller's names, growing as
/// WTF's HashTable grows (the algorithm reproduced from its description, not
/// its LGPL code): the first insertion makes 8 buckets; a name goes to bucket
/// `hash & mask`, else to the next free one along the triangular probe
/// i, i+1, i+3, i+6, ...; after an insertion that leaves half the buckets or
/// more used, the table doubles and its names go in again in bucket order.
/// Nothing is ever removed from a request's map here, so there are no
/// deleted buckets to count.
const Table = struct {
    allocator: std.mem.Allocator,
    buckets: []?usize = &.{},
    keys: usize = 0,

    fn deinit(self: *Table) void {
        if (self.buckets.len > 0) self.allocator.free(self.buckets);
    }

    fn set(self: *Table, names: []const []const u8, name: []const u8, index: usize) !void {
        if (self.buckets.len == 0) try self.rehash(names, 8);
        const mask = self.buckets.len - 1;
        var i: usize = hash24(name) & mask;
        var probe: usize = 0;
        while (self.buckets[i]) |held| {
            // A name set again replaces the value in its own bucket.
            if (std.ascii.eqlIgnoreCase(names[held], name)) return;
            probe += 1;
            i = (i + probe) & mask;
        }
        self.buckets[i] = index;
        self.keys += 1;
        if (self.keys * 2 >= self.buckets.len) try self.rehash(names, self.buckets.len * 2);
    }

    fn rehash(self: *Table, names: []const []const u8, size: usize) !void {
        const old = self.buckets;
        self.buckets = try self.allocator.alloc(?usize, size);
        @memset(self.buckets, null);
        const mask = size - 1;
        for (old) |bucket| if (bucket) |index| {
            var i: usize = hash24(names[index]) & mask;
            var probe: usize = 0;
            while (self.buckets[i] != null) {
                probe += 1;
                i = (i + probe) & mask;
            }
            self.buckets[i] = index;
        };
        if (old.len > 0) self.allocator.free(old);
    }
};

/// The name's hash as the map keys it: rapidhash over the name case-folded to
/// UTF-16 code units, kept to its low 24 bits and never 0 (WTF's
/// DeprecatedCaseFoldingHash over HashString24, whose top 8 bits StringImpl
/// keeps for flags).
fn hash24(name: []const u8) u32 {
    const h: u32 = @truncate(rapidhashFolded(name) & 0xff_ffff);
    return if (h == 0) 0x80_0000 else h;
}

// rapidhash - Very fast, high quality, platform-independent hashing algorithm.
// Copyright (C) 2024 Nicolas De Carli
// Based on 'wyhash', by Wang Yi <godspeed_china@yeah.net>
// BSD 2-Clause License (https://www.opensource.org/licenses/bsd-license.php)
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//    * Redistributions of source code must retain the above copyright
//      notice, this list of conditions and the following disclaimer.
//    * Redistributions in binary form must reproduce the above
//      copyright notice, this list of conditions and the following disclaimer
//      in the documentation and/or other materials provided with the
//      distribution.
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// Translated from Chromium's copy, third_party/rapidhash/rapidhash.h at
// 157.0.8103.51 (rapidhash_internal with the default seed and secrets), read
// through Blink's CaseFoldingHashReader<LChar>: every input byte is one
// case-folded UTF-16 code unit, so the hashed length is twice the name's and
// each 32-bit read is two characters, each 64-bit read four. Also in
// THIRD_PARTY_NOTICES.md.
const rapid_seed: u64 = 0xbdd89aa982704029;
const rapid_secret = [3]u64{ 0x2d358dccaa6c78a5, 0x8bb84b93962eacc9, 0x4b33a62ed433d4a3 };

fn rapidMul128(a: u64, b: u64) [2]u64 {
    const r = @as(u128, a) * @as(u128, b);
    return .{ @truncate(r), @truncate(r >> 64) };
}

fn rapidMix(a: u64, b: u64) u64 {
    const r = rapidMul128(a, b);
    return r[0] ^ r[1];
}

/// A header name is a token: ASCII only, folded to lowercase.
fn folded(name: []const u8, char: usize) u64 {
    return std.ascii.toLower(name[char]);
}

fn read32(name: []const u8, char: usize) u64 {
    return folded(name, char) | folded(name, char + 1) << 16;
}

fn read64(name: []const u8, char: usize) u64 {
    return folded(name, char) | folded(name, char + 1) << 16 | folded(name, char + 2) << 32 | folded(name, char + 3) << 48;
}

fn rapidhashFolded(name: []const u8) u64 {
    const len: u64 = name.len * 2; // bytes the reader yields
    var seed = rapid_seed ^ rapidMix(rapid_seed ^ rapid_secret[0], rapid_secret[1]) ^ len;
    var a: u64 = 0;
    var b: u64 = 0;
    if (len <= 16) {
        if (len >= 4) {
            const plast: usize = @intCast((len - 4) / 2);
            a = (read32(name, 0) << 32) | read32(name, plast);
            const delta: usize = @intCast(((len & 24) >> @intCast(len >> 3)) / 2);
            b = (read32(name, delta) << 32) | read32(name, plast - delta);
        } else if (len > 0) {
            a = folded(name, 0);
            b = 0;
        }
    } else {
        var i: u64 = len;
        var p: usize = 0;
        if (i > 48) {
            var see1 = seed;
            var see2 = seed;
            while (true) {
                seed = rapidMix(read64(name, p) ^ rapid_secret[0], read64(name, p + 4) ^ seed);
                see1 = rapidMix(read64(name, p + 8) ^ rapid_secret[1], read64(name, p + 12) ^ see1);
                see2 = rapidMix(read64(name, p + 16) ^ rapid_secret[2], read64(name, p + 20) ^ see2);
                p += 24;
                i -= 48;
                if (i < 48) break;
            }
            seed ^= see1 ^ see2;
        }
        if (i > 16) {
            seed = rapidMix(read64(name, p) ^ rapid_secret[2], read64(name, p + 4) ^ seed ^ rapid_secret[1]);
            if (i > 32) seed = rapidMix(read64(name, p + 8) ^ rapid_secret[2], read64(name, p + 12) ^ seed);
        }
        // The last 16 bytes: after the 48-byte rounds `i` may be under 16,
        // and rapidhash then reads back into bytes it already took (a signed
        // offset in the original).
        const base: isize = @intCast(p);
        const rest: isize = @intCast(i);
        a = read64(name, @intCast(base + @divTrunc(rest - 16, 2)));
        b = read64(name, @intCast(base + @divTrunc(rest - 8, 2)));
    }
    a ^= rapid_secret[1];
    b ^= seed;
    const ab = rapidMul128(a, b);
    return rapidMix(ab[0] ^ rapid_secret[0] ^ len, ab[1] ^ rapid_secret[1]);
}

test "hash24 matches the model the probe was checked with" {
    // Values from tmp/net2/hdr/wtfmodel.py (wpt-results/lanes/net2/probes/headers-247/wtfmodel.py),
    // whose orders match all 93 of Chrome 157's measured renderer groups.
    try std.testing.expectEqual(@as(u32, 0xc21178), hash24("User-Agent"));
    try std.testing.expectEqual(@as(u32, 0x33f009), hash24("sec-ch-ua"));
    try std.testing.expectEqual(@as(u32, 0x9b488d), hash24("sec-ch-ua-mobile"));
    try std.testing.expectEqual(@as(u32, 0xffbec3), hash24("sec-ch-ua-platform"));
    try std.testing.expectEqual(@as(u32, 0x7cd99b), hash24("Content-Type"));
    try std.testing.expectEqual(@as(u32, 0x3c604d), hash24("X-A"));
    try std.testing.expectEqual(@as(u32, 0x592219), hash24("accept"));
    try std.testing.expectEqual(@as(u32, 0x0f8c57), hash24("X-Requested-With"));
    // Each of rapidhash's length paths: 1 character, 5, 30 (over 48 bytes), 44.
    try std.testing.expectEqual(@as(u32, 0x64635e), hash24("A"));
    try std.testing.expectEqual(@as(u32, 0x34a43a), hash24("Range"));
    try std.testing.expectEqual(@as(u32, 0xcde9ea), hash24("Access-Control-Request-Headers"));
    try std.testing.expectEqual(@as(u32, 0x6e68a6), hash24("Sec-Fetch-Storage-Access-Extra-Long-Name-123"));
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
