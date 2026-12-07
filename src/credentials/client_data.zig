//! WebAuthn 5.8.1 CollectedClientData and its JSON-compatible serialization
//! (5.8.1.1), and the hash of the serialized client data (SHA-256 of the
//! bytes, 5.8.1).

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;

pub const CollectedClientData = struct {
    /// "webauthn.create" or "webauthn.get".
    type: []const u8,
    /// The base64url encoding of the challenge.
    challenge: []const u8,
    /// The serialization of the caller's origin.
    origin: []const u8,
    /// The inverse of sameOriginWithAncestors.
    cross_origin: bool,
    /// The serialization of the caller's top-level origin, when cross-origin.
    top_origin: ?[]const u8 = null,
};

/// 5.8.1.1 "the JSON-compatible serialization of client data". Caller owns
/// the bytes. CollectedClientData has no member beyond the five, so step 12's
/// temporary copy is always empty here and step 13 closes the object.
pub fn serialize(allocator: Allocator, data: CollectedClientData) Allocator.Error![]u8 {
    // 1. "Let result be an empty byte string."
    var result: std.ArrayListUnmanaged(u8) = .empty;
    errdefer result.deinit(allocator);
    // 2-3. {"type": CCDToString(type)
    try result.appendSlice(allocator, "{\"type\":");
    try ccdToString(allocator, &result, data.type);
    // 4-5. ,"challenge": CCDToString(challenge)
    try result.appendSlice(allocator, ",\"challenge\":");
    try ccdToString(allocator, &result, data.challenge);
    // 6-7. ,"origin": CCDToString(origin)
    try result.appendSlice(allocator, ",\"origin\":");
    try ccdToString(allocator, &result, data.origin);
    // 8-10. ,"crossOrigin": false | true
    try result.appendSlice(allocator, ",\"crossOrigin\":");
    try result.appendSlice(allocator, if (data.cross_origin) "true" else "false");
    // 11. ,"topOrigin": CCDToString(topOrigin), when present.
    if (data.top_origin) |top| {
        try result.appendSlice(allocator, ",\"topOrigin\":");
        try ccdToString(allocator, &result, top);
    }
    // 12-13. No other fields remain: "}".
    try result.append(allocator, '}');
    // 15.
    return result.toOwnedSlice(allocator);
}

/// 5.8.1.1 CCDToString: a JSON string whose escapes are exactly these -
/// U+0022 and U+005C escaped with a backslash, every code point outside
/// {U+0020, U+0021, U+0023-U+005B, U+005D-U+10FFFF} as \u and four
/// lowercase hex digits. `text` is UTF-8 (a USVString's conversion).
fn ccdToString(allocator: Allocator, out: *std.ArrayListUnmanaged(u8), text: []const u8) Allocator.Error!void {
    try out.append(allocator, '"');
    var i: usize = 0;
    while (i < text.len) {
        const length = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        const end = @min(text.len, i + length);
        const cp: u21 = std.unicode.utf8Decode(text[i..end]) catch 0xfffd;
        switch (cp) {
            0x22 => try out.appendSlice(allocator, "\\\""),
            0x5c => try out.appendSlice(allocator, "\\\\"),
            0x20, 0x21, 0x23...0x5b, 0x5d...0x10ffff => {
                if (cp == 0xfffd and (end - i) != 3) {
                    // A malformed sequence: its replacement character.
                    try out.appendSlice(allocator, "\xef\xbf\xbd");
                } else try out.appendSlice(allocator, text[i..end]);
            },
            else => {
                var buf: [6]u8 = undefined;
                _ = std.fmt.bufPrint(&buf, "\\u{x:0>4}", .{cp}) catch |err| invariant.unexpected(err, @src());
                try out.appendSlice(allocator, &buf);
            },
        }
        i = end;
    }
    try out.append(allocator, '"');
}

/// The hash of the serialized client data.
pub fn hash(client_data_json: []const u8) [32]u8 {
    var out: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(client_data_json, &out, .{});
    return out;
}

test "the serialization's exact bytes (WebAuthn 5.8.1.1)" {
    const a = std.testing.allocator;
    const same = try serialize(a, .{
        .type = "webauthn.create",
        .challenge = "Y2xpbWIgdGhlIG1vdW50YWlu",
        .origin = "https://web-platform.test:8444",
        .cross_origin = false,
    });
    defer a.free(same);
    try std.testing.expectEqualStrings("{\"type\":\"webauthn.create\",\"challenge\":\"Y2xpbWIgdGhlIG1vdW50YWlu\",\"origin\":\"https://web-platform.test:8444\",\"crossOrigin\":false}", same);
    const cross = try serialize(a, .{
        .type = "webauthn.get",
        .challenge = "AA",
        .origin = "https://www1.web-platform.test:8444",
        .cross_origin = true,
        .top_origin = "https://web-platform.test:8444",
    });
    defer a.free(cross);
    try std.testing.expectEqualStrings("{\"type\":\"webauthn.get\",\"challenge\":\"AA\",\"origin\":\"https://www1.web-platform.test:8444\",\"crossOrigin\":true,\"topOrigin\":\"https://web-platform.test:8444\"}", cross);
}

test "CCDToString escapes quote, backslash and control characters only" {
    const a = std.testing.allocator;
    var out: std.ArrayListUnmanaged(u8) = .empty;
    defer out.deinit(a);
    try ccdToString(a, &out, "a\"b\\c\x01\x7f\xc3\xa9/");
    try std.testing.expectEqualStrings("\"a\\\"b\\\\c\\u0001\x7f\xc3\xa9/\"", out.items);
}
