//! CBOR (RFC 8949) as WebAuthn uses it: the attestation object, the
//! credential public key (a COSE_Key) and the authenticator extension
//! outputs are CBOR "encoded in the CTAP2 canonical CBOR encoding form"
//! (WebAuthn 3, "CBOR"; FIDO CTAP 2.1 8, "Message Encoding").
//!
//! The encoder writes definite lengths and the shortest head (RFC 8949
//! 4.2.1 "preferred serialization"); a map's keys are written in CTAP2's
//! canonical order - by major type, then by encoded length, then bytewise
//! (CTAP 2.1 8 "Ctap2 canonical CBOR encoding form") - by `MapBuilder`,
//! or in that order by the caller when its keys are fixed.
//!
//! The decoder reads what a client must read back: an attestation object's
//! `authData` (AuthenticatorAttestationResponse.getAuthenticatorData) and a
//! credential public key (getPublicKey). It accepts well-formed CBOR of
//! definite length only, as CTAP2 sends nothing else, and bounds nesting.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const MajorType = enum(u3) {
    unsigned = 0,
    negative = 1,
    bytes = 2,
    text = 3,
    array = 4,
    map = 5,
    tag = 6,
    simple = 7,
};

// ============================================================================
// Encoding
// ============================================================================

/// Appends CBOR items to `out`.
pub const Writer = struct {
    allocator: Allocator,
    out: *std.ArrayListUnmanaged(u8),

    /// RFC 8949 3.1: the head - the major type and the argument, in the
    /// shortest form that holds it (4.2.1).
    pub fn head(self: Writer, major: MajorType, argument: u64) Allocator.Error!void {
        const m: u8 = @as(u8, @backingInt(major)) << 5;
        if (argument < 24) {
            try self.out.append(self.allocator, m | @as(u8, @intCast(argument)));
        } else if (argument <= 0xff) {
            try self.out.appendSlice(self.allocator, &.{ m | 24, @intCast(argument) });
        } else if (argument <= 0xffff) {
            var b: [3]u8 = undefined;
            b[0] = m | 25;
            std.mem.writeInt(u16, b[1..3], @intCast(argument), .big);
            try self.out.appendSlice(self.allocator, &b);
        } else if (argument <= 0xffff_ffff) {
            var b: [5]u8 = undefined;
            b[0] = m | 26;
            std.mem.writeInt(u32, b[1..5], @intCast(argument), .big);
            try self.out.appendSlice(self.allocator, &b);
        } else {
            var b: [9]u8 = undefined;
            b[0] = m | 27;
            std.mem.writeInt(u64, b[1..9], argument, .big);
            try self.out.appendSlice(self.allocator, &b);
        }
    }

    pub fn uint(self: Writer, value: u64) Allocator.Error!void {
        try self.head(.unsigned, value);
    }

    /// RFC 8949 3.1, major type 1: a negative integer -1-n is written as n.
    pub fn int(self: Writer, value: i64) Allocator.Error!void {
        if (value >= 0) return self.head(.unsigned, @intCast(value));
        try self.head(.negative, @intCast(-(value + 1)));
    }

    pub fn bytes(self: Writer, value: []const u8) Allocator.Error!void {
        try self.head(.bytes, value.len);
        try self.out.appendSlice(self.allocator, value);
    }

    pub fn text(self: Writer, value: []const u8) Allocator.Error!void {
        try self.head(.text, value.len);
        try self.out.appendSlice(self.allocator, value);
    }

    pub fn arrayHeader(self: Writer, count: usize) Allocator.Error!void {
        try self.head(.array, count);
    }

    /// The caller writes `count` key/value pairs after it, keys in
    /// canonical order (`compareKeys`).
    pub fn mapHeader(self: Writer, count: usize) Allocator.Error!void {
        try self.head(.map, count);
    }

    /// RFC 8949 3.3: simple values 20 (false) and 21 (true).
    pub fn boolean(self: Writer, value: bool) Allocator.Error!void {
        try self.out.append(self.allocator, if (value) 0xf5 else 0xf4);
    }

    /// Already-encoded CBOR, appended as is.
    pub fn raw(self: Writer, encoded: []const u8) Allocator.Error!void {
        try self.out.appendSlice(self.allocator, encoded);
    }
};

/// CTAP 2.1 8, "Ctap2 canonical CBOR encoding form": map keys sort by major
/// type, then by the length of their encoding, then bytewise.
pub fn compareKeys(a: []const u8, b: []const u8) std.math.Order {
    const ma = a[0] >> 5;
    const mb = b[0] >> 5;
    if (ma != mb) return std.math.order(ma, mb);
    if (a.len != b.len) return std.math.order(a.len, b.len);
    return std.mem.order(u8, a, b);
}

/// A map whose keys are not known in order ahead (extension outputs): each
/// entry's key and value are encoded apart, and `finish` writes the map with
/// its keys sorted (`compareKeys`).
pub const MapBuilder = struct {
    allocator: Allocator,
    entries: std.ArrayListUnmanaged(Entry) = .empty,

    const Entry = struct { key: []u8, value: []u8 };

    pub fn init(allocator: Allocator) MapBuilder {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *MapBuilder) void {
        for (self.entries.items) |entry| {
            self.allocator.free(entry.key);
            self.allocator.free(entry.value);
        }
        self.entries.deinit(self.allocator);
    }

    /// An entry whose key is text, and whose value the caller has encoded.
    pub fn putTextKey(self: *MapBuilder, key: []const u8, encoded_value: []const u8) Allocator.Error!void {
        var key_bytes: std.ArrayListUnmanaged(u8) = .empty;
        errdefer key_bytes.deinit(self.allocator);
        try (Writer{ .allocator = self.allocator, .out = &key_bytes }).text(key);
        const value = try self.allocator.dupe(u8, encoded_value);
        errdefer self.allocator.free(value);
        const owned_key = try key_bytes.toOwnedSlice(self.allocator);
        errdefer self.allocator.free(owned_key);
        try self.entries.append(self.allocator, .{ .key = owned_key, .value = value });
    }

    pub fn count(self: *const MapBuilder) usize {
        return self.entries.items.len;
    }

    /// Writes the map, keys in canonical order.
    pub fn finish(self: *MapBuilder, writer: Writer) Allocator.Error!void {
        std.mem.sort(Entry, self.entries.items, {}, struct {
            fn lessThan(_: void, a: Entry, b: Entry) bool {
                return compareKeys(a.key, b.key) == .lt;
            }
        }.lessThan);
        try writer.mapHeader(self.entries.items.len);
        for (self.entries.items) |entry| {
            try writer.raw(entry.key);
            try writer.raw(entry.value);
        }
    }
};

// ============================================================================
// Decoding
// ============================================================================

pub const DecodeError = error{ Malformed, Unsupported, TooDeep, OutOfMemory };

/// A decoded item. Byte and text strings borrow the input; arrays and maps
/// are allocated with the decoder's allocator (an arena, typically).
pub const Value = union(enum) {
    unsigned: u64,
    /// The integer -1 - n, for a major type 1 argument n.
    negative: u64,
    bytes: []const u8,
    text: []const u8,
    array: []const Value,
    map: []const Pair,
    boolean: bool,
    null,
    /// Simple value 23.
    undef,

    pub const Pair = struct { key: Value, value: Value };

    /// The value of `key` (an integer) in a map, or null.
    pub fn getInt(self: Value, key: i64) ?Value {
        if (self != .map) return null;
        for (self.map) |pair| {
            if (pair.key.asInt()) |k| if (k == key) return pair.value;
        }
        return null;
    }

    /// The value of `key` (a text string) in a map, or null.
    pub fn getText(self: Value, key: []const u8) ?Value {
        if (self != .map) return null;
        for (self.map) |pair| {
            if (pair.key == .text and std.mem.eql(u8, pair.key.text, key)) return pair.value;
        }
        return null;
    }

    /// The integer, when it fits an i64.
    pub fn asInt(self: Value) ?i64 {
        return switch (self) {
            .unsigned => |n| if (n <= std.math.maxInt(i64)) @intCast(n) else null,
            .negative => |n| if (n <= std.math.maxInt(i64)) -@as(i64, @intCast(n)) - 1 else null,
            else => null,
        };
    }
};

pub const max_depth = 16;

/// Decodes the one item `input` holds; bytes after it are an error.
pub fn decode(allocator: Allocator, input: []const u8) DecodeError!Value {
    var reader: Reader = .{ .allocator = allocator, .input = input };
    const value = try reader.item(0);
    if (reader.pos != input.len) return error.Malformed;
    return value;
}

/// Decodes the first item of `input`; `consumed` is set to its length.
pub fn decodePrefix(allocator: Allocator, input: []const u8, consumed: *usize) DecodeError!Value {
    var reader: Reader = .{ .allocator = allocator, .input = input };
    const value = try reader.item(0);
    consumed.* = reader.pos;
    return value;
}

const Reader = struct {
    allocator: Allocator,
    input: []const u8,
    pos: usize = 0,

    fn byte(self: *Reader) DecodeError!u8 {
        if (self.pos >= self.input.len) return error.Malformed;
        const b = self.input[self.pos];
        self.pos += 1;
        return b;
    }

    fn take(self: *Reader, n: u64) DecodeError![]const u8 {
        if (n > self.input.len - self.pos) return error.Malformed;
        const len: usize = @intCast(n);
        const slice = self.input[self.pos..][0..len];
        self.pos += len;
        return slice;
    }

    /// RFC 8949 3: the argument of a head whose additional information is
    /// `info`. Indefinite lengths (31) are not CTAP2's.
    fn argument(self: *Reader, info: u5) DecodeError!u64 {
        return switch (info) {
            0...23 => info,
            24 => try self.byte(),
            25 => std.mem.readInt(u16, (try self.take(2))[0..2], .big),
            26 => std.mem.readInt(u32, (try self.take(4))[0..4], .big),
            27 => std.mem.readInt(u64, (try self.take(8))[0..8], .big),
            28, 29, 30 => error.Malformed,
            31 => error.Unsupported,
        };
    }

    fn item(self: *Reader, depth: usize) DecodeError!Value {
        if (depth > max_depth) return error.TooDeep;
        const initial = try self.byte();
        const major: MajorType = @fromBackingInt(@intCast(initial >> 5));
        const info: u5 = @intCast(initial & 0x1f);
        switch (major) {
            .unsigned => return .{ .unsigned = try self.argument(info) },
            .negative => return .{ .negative = try self.argument(info) },
            .bytes => return .{ .bytes = try self.take(try self.argument(info)) },
            .text => {
                const s = try self.take(try self.argument(info));
                if (!std.unicode.utf8ValidateSlice(s)) return error.Malformed;
                return .{ .text = s };
            },
            .array => {
                const n = try self.argument(info);
                // Every item takes at least one byte.
                if (n > self.input.len - self.pos) return error.Malformed;
                const items = try self.allocator.alloc(Value, @intCast(n));
                for (items) |*slot| slot.* = try self.item(depth + 1);
                return .{ .array = items };
            },
            .map => {
                const n = try self.argument(info);
                if (n > (self.input.len - self.pos) / 2) return error.Malformed;
                const pairs = try self.allocator.alloc(Value.Pair, @intCast(n));
                for (pairs) |*pair| {
                    pair.key = try self.item(depth + 1);
                    pair.value = try self.item(depth + 1);
                }
                return .{ .map = pairs };
            },
            .tag => return error.Unsupported,
            .simple => return switch (info) {
                20 => .{ .boolean = false },
                21 => .{ .boolean = true },
                22 => .null,
                23 => .undef,
                else => error.Unsupported,
            },
        }
    }
};

// ============================================================================
// Tests
// ============================================================================

fn encodeWith(comptime f: anytype, args: anytype) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(std.testing.allocator);
    const w: Writer = .{ .allocator = std.testing.allocator, .out = &out };
    try @call(.auto, f, .{w} ++ args);
    return out.toOwnedSlice(std.testing.allocator);
}

test "integers take the shortest head (RFC 8949 Appendix A)" {
    const cases = [_]struct { value: i64, encoded: []const u8 }{
        .{ .value = 0, .encoded = "\x00" },
        .{ .value = 23, .encoded = "\x17" },
        .{ .value = 24, .encoded = "\x18\x18" },
        .{ .value = 100, .encoded = "\x18\x64" },
        .{ .value = 1000, .encoded = "\x19\x03\xe8" },
        .{ .value = 1000000, .encoded = "\x1a\x00\x0f\x42\x40" },
        .{ .value = 1000000000000, .encoded = "\x1b\x00\x00\x00\xe8\xd4\xa5\x10\x00" },
        .{ .value = -1, .encoded = "\x20" },
        .{ .value = -7, .encoded = "\x26" },
        .{ .value = -10, .encoded = "\x29" },
        .{ .value = -100, .encoded = "\x38\x63" },
        .{ .value = -257, .encoded = "\x39\x01\x00" },
        .{ .value = -1000, .encoded = "\x39\x03\xe7" },
    };
    for (cases) |case| {
        const encoded = try encodeWith(Writer.int, .{case.value});
        defer std.testing.allocator.free(encoded);
        try std.testing.expectEqualSlices(u8, case.encoded, encoded);
        const decoded = try decode(std.testing.allocator, encoded);
        try std.testing.expectEqual(case.value, decoded.asInt().?);
    }
}

test "strings, booleans and a canonical map round-trip" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var out: std.ArrayListUnmanaged(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    const w: Writer = .{ .allocator = std.testing.allocator, .out = &out };
    // {"fmt": "none", "attStmt": {}, "authData": h'0102'} in canonical order:
    // keys by length - "fmt" (3), "attStmt" (7), "authData" (8).
    try w.mapHeader(3);
    try w.text("fmt");
    try w.text("none");
    try w.text("attStmt");
    try w.mapHeader(0);
    try w.text("authData");
    try w.bytes("\x01\x02");
    try std.testing.expectEqualSlices(u8, "\xa3\x63fmt\x64none\x67attStmt\xa0\x68authData\x42\x01\x02", out.items);

    const value = try decode(arena.allocator(), out.items);
    try std.testing.expectEqualStrings("none", value.getText("fmt").?.text);
    try std.testing.expectEqual(@as(usize, 0), value.getText("attStmt").?.map.len);
    try std.testing.expectEqualSlices(u8, "\x01\x02", value.getText("authData").?.bytes);
    try std.testing.expect(value.getText("x5c") == null);

    const t = try encodeWith(Writer.boolean, .{true});
    defer std.testing.allocator.free(t);
    try std.testing.expectEqualSlices(u8, "\xf5", t);
}

test "MapBuilder sorts text keys by length, then bytewise (CTAP2 canonical)" {
    var builder = MapBuilder.init(std.testing.allocator);
    defer builder.deinit();
    try builder.putTextKey("largeBlobKey", "\xf5");
    try builder.putTextKey("credProtect", "\x01");
    try builder.putTextKey("hmac-secret", "\xf5");
    try builder.putTextKey("credBlob", "\xf4");
    var out: std.ArrayListUnmanaged(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    try builder.finish(.{ .allocator = std.testing.allocator, .out = &out });
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const value = try decode(arena.allocator(), out.items);
    const order = [_][]const u8{ "credBlob", "credProtect", "hmac-secret", "largeBlobKey" };
    try std.testing.expectEqual(order.len, value.map.len);
    for (order, value.map) |want, pair| try std.testing.expectEqualStrings(want, pair.key.text);
}

test "compareKeys puts unsigned before negative before text" {
    try std.testing.expectEqual(std.math.Order.lt, compareKeys("\x01", "\x03"));
    try std.testing.expectEqual(std.math.Order.lt, compareKeys("\x03", "\x20"));
    try std.testing.expectEqual(std.math.Order.lt, compareKeys("\x21", "\x22"));
    try std.testing.expectEqual(std.math.Order.lt, compareKeys("\x22", "\x61a"));
    try std.testing.expectEqual(std.math.Order.lt, compareKeys("\x18\x18", "\x20"));
}

test "the decoder refuses truncated, indefinite and trailing input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.Malformed, decode(a, "\x42\x01"));
    try std.testing.expectError(error.Malformed, decode(a, "\x00\x00"));
    try std.testing.expectError(error.Unsupported, decode(a, "\x5f\x41\x01\xff"));
    try std.testing.expectError(error.Malformed, decode(a, "\x9a\xff\xff\xff\xff"));
    try std.testing.expectError(error.Malformed, decode(a, ""));
    var deep: [max_depth + 2]u8 = @splat(0x81);
    deep[deep.len - 1] = 0x00;
    try std.testing.expectError(error.TooDeep, decode(a, &deep));
}
