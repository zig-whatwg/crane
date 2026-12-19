//! GitHub #629: a page reached a non-finite number in getFullAXTree's answer.
//! The accessibility tree read aria-valuenow, -valuemin and -valuemax with
//! Zig's std.fmt.parseFloat, which also takes "inf", "Infinity", "nan", hex
//! ("0x10") and digit separators ("1_0"); the CDP encoder, std.json.Stringify's
//! rule, then wrote an infinity bare - `"value":inf`, not JSON - so no client
//! could read the answer, and chrome-devtools-mcp's take_snapshot failed on
//! the page. Blink (AXObject::AriaFloatAttribute: WTF StringToFloat), WebKit
//! (String::toFloat) and Gecko (LocalAccessible::AttrNumericValue:
//! nsTStringRepr::ToDouble) read these attributes with double-conversion, no
//! infinity or NaN symbol and no hex: none of those spellings is a number.
//! None takes a trailing space either. What is no number is no value, and
//! the slider takes its role's defaults (ARIA's author-error table, as
//! Gecko reads it): now 50, min 0, max 100.

const std = @import("std");
const testing = std.testing;
const CdpHarness = @import("cdpd1_harness.zig").Harness;
const McpHarness = @import("mcp1_harness.zig").Harness;

/// Sliders A-C: every range attribute a non-finite spelling. D: none set.
/// E-H and N: other spellings no engine reads as a number (N: a trailing
/// space). I-M: decimal numbers the engines read (a sign, a fraction alone,
/// a trailing dot, an exponent, leading whitespace).
const page = "data:text/html,<!doctype html><title>ranges</title><body>" ++
    "<div role=slider aria-label=A aria-valuenow=Infinity aria-valuemin=-inf aria-valuemax=nan></div>" ++
    "<div role=slider aria-label=B aria-valuenow=-inf aria-valuemin=nan aria-valuemax=Infinity></div>" ++
    "<div role=slider aria-label=C aria-valuenow=nan aria-valuemin=INF aria-valuemax=-Infinity></div>" ++
    "<div role=slider aria-label=D></div>" ++
    "<div role=slider aria-label=E aria-valuenow=0x10></div>" ++
    "<div role=slider aria-label=F aria-valuenow=1_0></div>" ++
    "<div role=slider aria-label=G aria-valuenow=1e400></div>" ++
    "<div role=slider aria-label=H aria-valuenow=5px></div>" ++
    "<div role=slider aria-label=I aria-valuenow=+8></div>" ++
    "<div role=slider aria-label=J aria-valuenow=.5></div>" ++
    "<div role=slider aria-label=K aria-valuenow=9.></div>" ++
    "<div role=slider aria-label=L aria-valuenow=1e1></div>" ++
    "<div role=slider aria-label=M aria-valuenow=' 7'></div>" ++
    "<div role=slider aria-label=N aria-valuenow='7 '></div>";

/// Each slider's value, minimum and maximum as the snapshot prints them.
const expected = [_]struct { name: []const u8, line: []const u8 }{
    .{ .name = "A", .line = "slider \"A\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "B", .line = "slider \"B\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "C", .line = "slider \"C\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "D", .line = "slider \"D\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "E", .line = "slider \"E\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "F", .line = "slider \"F\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "G", .line = "slider \"G\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "H", .line = "slider \"H\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "I", .line = "slider \"I\" orientation=\"horizontal\" value=\"8\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "J", .line = "slider \"J\" orientation=\"horizontal\" value=\"0.5\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "K", .line = "slider \"K\" orientation=\"horizontal\" value=\"9\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "L", .line = "slider \"L\" orientation=\"horizontal\" value=\"10\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "M", .line = "slider \"M\" orientation=\"horizontal\" value=\"7\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
    .{ .name = "N", .line = "slider \"N\" orientation=\"horizontal\" value=\"50\" valuemax=\"100\" valuemin=\"0\" valuetext=\"\"" },
};

/// A JSON number as the snapshot prints it (an integer, or a decimal).
fn printNumber(out: *std.ArrayList(u8), value: std.json.Value) !void {
    switch (value) {
        .integer => |n| try out.print(testing.allocator, "{d}", .{n}),
        .float => |f| try out.print(testing.allocator, "{d}", .{f}),
        else => try out.print(testing.allocator, "<{t}>", .{value}),
    }
}

test "getFullAXTree answers sliders whose range attributes are Infinity, -inf or nan with JSON: no such spelling is a number, so each takes its role's defaults" {
    var h: CdpHarness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    // The harness drops a message it cannot parse: an answer that is not
    // JSON is no answer (error.Timeout).
    const answer = try h.call("Accessibility.getFullAXTree", "{}");
    var got: std.ArrayList(u8) = .empty;
    defer got.deinit(testing.allocator);
    for (answer.object.get("nodes").?.array.items) |node| {
        const role = node.object.get("role") orelse continue;
        if (!std.mem.eql(u8, role.object.get("value").?.string, "slider")) continue;
        try got.print(testing.allocator, "{s}:", .{node.object.get("name").?.object.get("value").?.string});
        try printNumber(&got, node.object.get("value").?.object.get("value").?);
        for (node.object.get("properties").?.array.items) |property| {
            const name = property.object.get("name").?.string;
            if (!std.mem.eql(u8, name, "valuemin") and !std.mem.eql(u8, name, "valuemax")) continue;
            try got.print(testing.allocator, " {s}=", .{name});
            try printNumber(&got, property.object.get("value").?.object.get("value").?);
        }
        try got.append(testing.allocator, ';');
    }
    try testing.expectEqualStrings(
        "A:50 valuemin=0 valuemax=100;B:50 valuemin=0 valuemax=100;C:50 valuemin=0 valuemax=100;D:50 valuemin=0 valuemax=100;" ++
            "E:50 valuemin=0 valuemax=100;F:50 valuemin=0 valuemax=100;G:50 valuemin=0 valuemax=100;H:50 valuemin=0 valuemax=100;" ++
            "I:8 valuemin=0 valuemax=100;J:0.5 valuemin=0 valuemax=100;K:9 valuemin=0 valuemax=100;L:10 valuemin=0 valuemax=100;M:7 valuemin=0 valuemax=100;" ++
            "N:50 valuemin=0 valuemax=100;",
        got.items,
    );
}

test "take_snapshot prints sliders whose range attributes are Infinity, -inf or nan with their role's defaults" {
    var h: McpHarness = .{};
    try h.start();
    defer h.stop();
    const nav = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page ++ "\"}");
    try testing.expect(!nav.is_error);
    const snap = try h.tool("take_snapshot", "{\"pageId\":1}");
    if (snap.is_error) std.debug.print("take_snapshot failed: {s}\n", .{snap.text});
    try testing.expect(!snap.is_error);
    for (expected) |want| {
        if (std.mem.indexOf(u8, snap.text, want.line) == null) {
            std.debug.print("slider {s}: no line `{s}` in the snapshot:\n{s}\n", .{ want.name, want.line, snap.text });
            return error.TestUnexpectedResult;
        }
    }
}
