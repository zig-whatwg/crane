//! WebAuthn 3, "Base64url Encoding": "the base64 encoding using the URL- and
//! filename-safe character set defined in Section 5 of [RFC4648], with all
//! trailing '=' characters omitted (as permitted by Section 3.2) and without
//! the inclusion of any line breaks, whitespace, or other additional
//! characters."
//!
//! Decoding takes the encoding with its padding omitted or present: the
//! WebDriver extension's values (WebAuthn 11.5 "decoding Base64url Encoding")
//! reach Chrome through chromedriver's Base64UrlDecode with
//! IGNORE_PADDING (chrome/test/chromedriver/webauthn_commands.cc,
//! ConvertValueBase64UrlToBase64), which accepts both.

const std = @import("std");
const Allocator = std.mem.Allocator;

const codec = std.base64.url_safe_no_pad;

/// The encoding of `bytes`. Caller owns it.
pub fn encode(allocator: Allocator, bytes: []const u8) Allocator.Error![]u8 {
    const out = try allocator.alloc(u8, codec.Encoder.calcSize(bytes.len));
    _ = codec.Encoder.encode(out, bytes);
    return out;
}

/// The bytes `text` encodes, or `error.Invalid` (WebAuthn's "failure").
/// Caller owns them.
pub fn decode(allocator: Allocator, text: []const u8) (Allocator.Error || error{Invalid})![]u8 {
    var body = text;
    // Up to two '=' of padding, only where they complete a quantum.
    if (body.len % 4 == 0 and body.len >= 4) {
        if (body[body.len - 1] == '=') body = body[0 .. body.len - 1];
        if (body.len > 0 and body[body.len - 1] == '=') body = body[0 .. body.len - 1];
    }
    const size = codec.Decoder.calcSizeForSlice(body) catch return error.Invalid;
    const out = try allocator.alloc(u8, size);
    errdefer allocator.free(out);
    codec.Decoder.decode(out, body) catch return error.Invalid;
    return out;
}

test "base64url round-trips without padding" {
    const a = std.testing.allocator;
    const cases = [_]struct { bytes: []const u8, text: []const u8 }{
        .{ .bytes = "", .text = "" },
        .{ .bytes = "f", .text = "Zg" },
        .{ .bytes = "fo", .text = "Zm8" },
        .{ .bytes = "foo", .text = "Zm9v" },
        .{ .bytes = "\xfb\xff\xfe", .text = "-__-" },
    };
    for (cases) |case| {
        const text = try encode(a, case.bytes);
        defer a.free(text);
        try std.testing.expectEqualStrings(case.text, text);
        const bytes = try decode(a, case.text);
        defer a.free(bytes);
        try std.testing.expectEqualSlices(u8, case.bytes, bytes);
    }
}

test "base64url decoding takes padding, refuses the standard alphabet and junk" {
    const a = std.testing.allocator;
    const padded = try decode(a, "Zg==");
    defer a.free(padded);
    try std.testing.expectEqualStrings("f", padded);
    try std.testing.expectError(error.Invalid, decode(a, "+/+/"));
    try std.testing.expectError(error.Invalid, decode(a, "Z"));
    try std.testing.expectError(error.Invalid, decode(a, "Zm9v!"));
    try std.testing.expectError(error.Invalid, decode(a, "Z==="));
}
