//! Lane mcp4 (queue item 37): --screenshotFormat changes take_screenshot's
//! listed schema - the format's default and "Default is \"<format>\"" in its
//! description - as chrome-devtools-mcp v1.13.0 builds the definition from
//! the server's arguments (src/tools/screenshot.ts: `defaultFormat =
//! screenshotFormat ?? 'png'`). The capture itself needs a renderer, so the
//! call still answers take_screenshot's needs-renderer error. The
//! differential's "flags: screenshot options" case lists the definition on
//! both servers.

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;

fn formatProperty(h: *Harness) !std.json.ObjectMap {
    const d = (try h.definition("take_screenshot")) orelse return error.TestUnexpectedResult;
    return d.object.get("inputSchema").?.object.get("properties").?.object.get("format").?.object;
}

test "take_screenshot's format default follows --screenshotFormat" {
    {
        var h: Harness = .{};
        try h.start();
        defer h.stop();
        const format = try formatProperty(&h);
        try testing.expectEqualStrings("png", format.get("default").?.string);
        try testing.expectEqualStrings("Type of format to save the screenshot as. Default is \"png\"", format.get("description").?.string);
    }
    var h: Harness = .{ .options = .{ .screenshot_format = "webp", .screenshot_quality = 50, .screenshot_max_width = 800 } };
    try h.start();
    defer h.stop();
    const format = try formatProperty(&h);
    try testing.expectEqualStrings("webp", format.get("default").?.string);
    try testing.expectEqualStrings("Type of format to save the screenshot as. Default is \"webp\"", format.get("description").?.string);
    // The enum and the other properties are untouched.
    try testing.expectEqual(@as(usize, 3), format.get("enum").?.array.items.len);
    const r = try h.tool("take_screenshot", "{\"pageId\":1}");
    try testing.expect(r.is_error);
    try testing.expect(std.mem.indexOf(u8, r.text, "has no renderer") != null);
}
