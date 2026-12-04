//! A ByteString longer than the binding's 256-code-unit stack buffer, both
//! ways (issue #115's value: 400 code units U+00FF).
//!
//! WebIDL 3.2.11: converting a JavaScript string to ByteString keeps each
//! code unit - none above 0xFF, else a TypeError - as one byte; a ByteString
//! becomes a string with one code unit per byte. byteStringToV8 writes up to
//! 256 code units on the stack and a longer value's on the agent's
//! allocator (protocol_agents.allocatorOf); xw1_byte_string_values_test
//! stops at 256, so this file covers the longer branch, on an agent's
//! isolate (a raw isolate has no agent allocator to ask).
//!
//! The bytes are checked on each side of the boundary, never by a round
//! trip alone: two wrong conversions can cancel
//! (docs/lessons/testing-two-wrong-string-conversions-can-cancel.md). A
//! guard: green at main, as the issue's 800 came from its page's encoding
//! (docs/lessons/testing-a-probes-literal-non-ascii-is-decoded-by-the-pages-encoding.md).

const std = @import("std");
const test_process = @import("test_process.zig");
const v8 = @import("v8");
const ffi = v8.ffi;
const testing = std.testing;

/// The test's own agent, ended with the test (test_process.TestAgent).
var test_agent: test_process.TestAgent = .{};

/// A string of `units`' code units, OWNED by the caller.
fn stringOf(isolate: *ffi.Isolate, units: []const u16) !*ffi.Value {
    return ffi.v8_Value_StringFromTwoByte(isolate, units.ptr, @intCast(units.len)) orelse error.NoString;
}

/// `value`'s code units as UTF-8, OWNED by the testing allocator. Each code
/// unit U+0080..U+00FF is two UTF-8 bytes, so a string of 400 such code
/// units is 800 bytes here - and one of 800 code units (a value kept as its
/// UTF-8 bytes, each returned as a code unit) would be 1,600.
fn utf8Of(context: *ffi.Context, value: *ffi.Value) ![]u8 {
    const string = ffi.v8_Value_ToString(value, context) orelse return error.NotAString;
    defer ffi.v8_String_Dispose(string);
    const length = ffi.v8_String_Utf8Length(string);
    if (length < 0) return error.NoLength;
    const buffer = try testing.allocator.alloc(u8, @intCast(length));
    errdefer testing.allocator.free(buffer);
    if (ffi.v8_String_WriteUtf8(string, buffer.ptr, length) != length) return error.ShortWrite;
    return buffer;
}

test "small9 400 code units U+0080..U+00FF are 400 bytes in, and 400 code units out (the heap branch)" {
    defer test_agent.close();
    const isolate = try test_agent.open(.{});
    const context = test_agent.context.?;

    var units: [400]u16 = undefined;
    var expected: [400]u8 = undefined;
    for (&units, &expected, 0..) |*unit, *byte, i| {
        byte.* = @intCast(0x80 + i % 0x80);
        unit.* = byte.*;
    }
    // In: one byte per code unit.
    const input = try stringOf(isolate, &units);
    defer ffi.v8_Value_Dispose(input);
    const bytes = try v8.conversions.fromV8ByteString(testing.allocator, isolate, context, input);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &expected, bytes);

    // Out: one code unit per byte - the string's UTF-8 is exactly the UTF-8
    // of those 400 code units.
    const output = try v8.conversions.byteStringToV8([]const u8, isolate, &expected);
    defer ffi.v8_Value_Dispose(output);
    const text = try utf8Of(context, output);
    defer testing.allocator.free(text);
    var want: [800]u8 = undefined;
    var at: usize = 0;
    for (expected) |byte| at += try std.unicode.utf8Encode(byte, want[at..]);
    try testing.expectEqual(@as(usize, 800), at);
    try testing.expectEqualStrings(want[0..at], text);
}

test "small9 a value of 400 U+00FF code units reads back as 400 U+00FF code units, nullable result included" {
    defer test_agent.close();
    const isolate = try test_agent.open(.{});
    const context = test_agent.context.?;

    var units: [400]u16 = undefined;
    @memset(&units, 0xFF);
    const input = try stringOf(isolate, &units);
    defer ffi.v8_Value_Dispose(input);
    const bytes = try v8.conversions.fromV8ByteString(testing.allocator, isolate, context, input);
    defer testing.allocator.free(bytes);
    try testing.expectEqual(@as(usize, 400), bytes.len);
    for (bytes) |byte| try testing.expectEqual(@as(u8, 0xFF), byte);

    const nullable: ?[]const u8 = bytes;
    const output = try v8.conversions.byteStringToV8(?[]const u8, isolate, nullable);
    defer ffi.v8_Value_Dispose(output);
    const text = try utf8Of(context, output);
    defer testing.allocator.free(text);
    try testing.expectEqual(@as(usize, 800), text.len);
    var i: usize = 0;
    while (i < text.len) : (i += 2) try testing.expectEqualSlices(u8, "\xc3\xbf", text[i .. i + 2]);
}

test "small9 a code unit above U+00FF anywhere in a long value is a TypeError" {
    defer test_agent.close();
    const isolate = try test_agent.open(.{});
    const context = test_agent.context.?;

    var units: [400]u16 = undefined;
    @memset(&units, 0xFF);
    for ([_]usize{ 0, 255, 256, 399 }) |at| {
        units[at] = 0x100;
        defer units[at] = 0xFF;
        const input = try stringOf(isolate, &units);
        defer ffi.v8_Value_Dispose(input);
        try testing.expectError(error.TypeError, v8.conversions.fromV8ByteString(testing.allocator, isolate, context, input));
    }
}
