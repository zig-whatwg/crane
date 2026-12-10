//! SVG path data, read two ways from one grammar (css.path_values): CSS
//! path() takes a string only when the whole of it is valid (CSS Shapes
//! 3.1), and SVG 2's error handling (9.5.4) - which HTML's Path2D(path)
//! constructor reads (4.12.5.1.7 step 4) - keeps every command before the
//! one with the first error (lane canvas1, GitHub #221).
const std = @import("std");
const testing = std.testing;
const path_values = @import("css").path_values;

fn expectPrefix(input: []const u8, want: []const u8) !void {
    const got = try path_values.parsePrefix(testing.allocator, input);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

fn expectWhole(input: []const u8, want: ?[]const u8) !void {
    const got = try path_values.parse(testing.allocator, input);
    if (want) |text| {
        const shared = got orelse return error.TestExpectedValue;
        defer shared.unref();
        try testing.expectEqualStrings(text, shared.bytes);
    } else {
        if (got) |shared| {
            shared.unref();
            return error.TestExpectedNull;
        }
    }
}

test "canvas1 path data: CSS path() still rejects a string with any error" {
    try expectWhole("M 10 10 L 20 20", "M 10 10 L 20 20");
    try expectWhole("M0,0 l10-5z", "M 0 0 l 10 -5 Z");
    try expectWhole("M 10 10 L 20", null);
    try expectWhole("L 10 10", null);
    try expectWhole("M 10 10 L 20 20,", null);
    try expectWhole("M 10 10 Z 5 5", null);
    try expectWhole("", null);
}

test "canvas1 path data: the prefix keeps every command before the first error" {
    // Valid throughout: the whole path, as CSS path() reads it.
    try expectPrefix("M 10 10 L 20 20", "M 10 10 L 20 20");
    try expectPrefix("m0 0 10 10 h 5 v -5 z", "m 0 0 l 10 10 h 5 v -5 Z");
    // An error inside a command drops that command and what follows.
    try expectPrefix("M 10 10 L 20 20 L 30", "M 10 10 L 20 20");
    try expectPrefix("M 10 10 L 20 20 X 1 1 L 5 5", "M 10 10 L 20 20");
    try expectPrefix("M 1 1 A 5 5 0 2 0 9 9", "M 1 1");
    // A trailing comma begins the next command: the last one stays.
    try expectPrefix("M 10 10 L 20 20,", "M 10 10 L 20 20");
    // Numbers after a closepath with no command of their own.
    try expectPrefix("M 0 0 L 5 0 Z 5 5", "M 0 0 L 5 0 Z");
    // No moveto first, or nothing at all: no command is kept.
    try expectPrefix("L 10 10", "");
    try expectPrefix("", "");
    try expectPrefix("   ", "");
    try expectPrefix("M", "");
}

test "canvas1 path data: a prefix reads back as absolute segments" {
    const text = try path_values.parsePrefix(testing.allocator, "m 10 10 l 5 0 v 5 z l 1 1 nonsense");
    defer testing.allocator.free(text);
    var segments = path_values.Absolutizer.init(text);
    var letters: std.ArrayList(u8) = .empty;
    defer letters.deinit(testing.allocator);
    while (try segments.next()) |segment| try letters.append(testing.allocator, segment.command);
    try testing.expectEqualStrings("MLVZL", letters.items);
}
