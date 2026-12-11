//! What may follow the close delimiter of a zero-part multipart/form-data
//! body: RFC 2046's `transport-padding [CRLF epilogue]`, by the browsers'
//! case-by-case majority (src/xhr/multipart_parser.zig,
//! closeDelimiterEndsBeforeEpilogue; crane/fa3-owner-blockers.html "A
//! multipart close delimiter must end before its epilogue").

const std = @import("std");
const xhr = @import("xhr");

fn parse(body: []const u8) !usize {
    const allocator = std.testing.allocator;
    const entries = try xhr.multipart_parser.parseMultipartFormData(allocator, body, "boundary");
    defer {
        for (entries) |*entry| entry.deinit(allocator);
        allocator.free(entries);
    }
    return entries.len;
}

test "a zero-part close delimiter is followed by padding, then CRLF or the end" {
    // Chrome and Firefox take each of these (Safari only the first and last).
    for ([_][]const u8{
        "--boundary--\r\n",
        "--boundary--",
        "--boundary--\r",
        "--boundary-- \t \r\n",
        "--boundary--  ",
        "--boundary--\r\nepilogue",
    }) |body| {
        try std.testing.expectEqual(@as(usize, 0), try parse(body));
    }
}

test "a zero-part close delimiter followed by anything else is invalid" {
    // Chrome and Safari refuse each of these (Firefox takes them).
    for ([_][]const u8{
        "--boundary--boundary--\r\n",
        "--boundary--x",
        "--boundary-- x\r\n",
        "--boundary--\rx",
        "--boundary--\n",
    }) |body| {
        try std.testing.expectError(error.InvalidMultipartBody, parse(body));
    }
}

test "after a part the close delimiter's tail is not checked" {
    // Safari and Firefox take a part's body with garbage after its close
    // delimiter; only Chrome refuses it.
    const body = "--boundary\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\n1\r\n--boundary--garbage";
    try std.testing.expectEqual(@as(usize, 1), try parse(body));
}
