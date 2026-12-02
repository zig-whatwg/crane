//! Lane mcp4 batch E1 ([ruling mcp4-11]): --experimentalStructuredContent,
//! as chrome-devtools-mcp v1.13.0 answers it - ToolHandler puts McpResponse.
//! format's structuredContent on a tools/call result only under the flag
//! (src/ToolHandler.ts), built beside the text section by section
//! (src/McpResponse.ts format: message, emulation, dialog, pages, snapshot,
//! networkRequest(s), consoleMessage(s), pagination, webauthnAuthenticator,
//! errorMessage; formatters' toJSON / toJSONDetailed), and a slim tool's is
//! its text content item (src/SlimMcpResponse.ts). The differential's "structured: ..."
//! cases compare every member against the reference.

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;

/// tools/call's result object.
fn call(h: *Harness, name: []const u8, arguments: []const u8) !std.json.ObjectMap {
    const a = h.arena.allocator();
    const answer = try h.send("tools/call", try std.fmt.allocPrint(a, "{{\"name\":\"{s}\",\"arguments\":{s}}}", .{ name, arguments }));
    return (answer.object.get("result") orelse return error.NoResult).object;
}

/// The result's structuredContent object.
fn structured(h: *Harness, name: []const u8, arguments: []const u8) !std.json.ObjectMap {
    const result = try call(h, name, arguments);
    const value = result.get("structuredContent") orelse {
        std.log.err("{s}: no structuredContent", .{name});
        return error.TestUnexpectedResult;
    };
    return value.object;
}

fn str(o: std.json.ObjectMap, key: []const u8) []const u8 {
    const v = o.get(key) orelse return "";
    return if (v == .string) v.string else "";
}

fn int(o: std.json.ObjectMap, key: []const u8) ?i64 {
    const v = o.get(key) orelse return null;
    return if (v == .integer) v.integer else null;
}

fn boolean(o: std.json.ObjectMap, key: []const u8) ?bool {
    const v = o.get(key) orelse return null;
    return if (v == .bool) v.bool else null;
}

test "without the flag a result has no structuredContent" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    try testing.expect((try call(&h, "list_pages", "{}")).get("structuredContent") == null);
}

test "pages, message, emulation, console messages with their pagination, a detailed message, a snapshot, an error" {
    var h: Harness = .{ .options = .{ .experimental_structured_content = true } };
    try h.start();
    defer h.stop();

    const listed = try structured(&h, "list_pages", "{}");
    try testing.expect(listed.get("message") == null);
    const pages = listed.get("pages").?.array.items;
    try testing.expectEqual(@as(usize, 1), pages.len);
    try testing.expectEqual(@as(?i64, 1), int(pages[0].object, "id"));
    try testing.expectEqual(@as(?bool, true), boolean(pages[0].object, "selected"));
    try testing.expect(pages[0].object.get("url") != null and pages[0].object.get("title") != null);

    const url = "data:text/html,<title>T</title><button>Go</button><script>console.log('hi')</script>";
    const navigated = try structured(&h, "navigate_page", "{\"pageId\":1,\"url\":\"" ++ url ++ "\"}");
    try testing.expectEqualStrings("Successfully navigated to " ++ url ++ ".", str(navigated, "message"));
    try testing.expectEqualStrings("T", str(navigated.get("pages").?.array.items[0].object, "title"));

    const emulated = try structured(&h, "emulate", "{\"pageId\":1,\"userAgent\":\"Agent/1\",\"colorScheme\":\"dark\"}");
    try testing.expectEqualStrings("Agent/1", str(emulated, "userAgent"));
    try testing.expectEqualStrings("dark", str(emulated, "colorScheme"));

    const console = try structured(&h, "list_console_messages", "{\"pageId\":1}");
    const messages = console.get("consoleMessages").?.array.items;
    try testing.expectEqual(@as(usize, 1), messages.len);
    try testing.expectEqualStrings("log", str(messages[0].object, "type"));
    try testing.expectEqualStrings("hi", str(messages[0].object, "text"));
    try testing.expectEqual(@as(?i64, 1), int(messages[0].object, "argsCount"));
    try testing.expectEqual(@as(?i64, 1), int(messages[0].object, "id"));
    const pagination = console.get("pagination").?.object;
    try testing.expectEqual(@as(?i64, 0), int(pagination, "currentPage"));
    try testing.expectEqual(@as(?i64, 1), int(pagination, "totalPages"));
    try testing.expectEqual(@as(?bool, false), boolean(pagination, "hasNextPage"));
    try testing.expectEqual(@as(?bool, false), boolean(pagination, "hasPreviousPage"));
    try testing.expectEqual(@as(?i64, 0), int(pagination, "startIndex"));
    try testing.expectEqual(@as(?i64, 1), int(pagination, "endIndex"));
    try testing.expectEqual(@as(?bool, false), boolean(pagination, "invalidPage"));

    const detail = (try structured(&h, "get_console_message", "{\"pageId\":1,\"msgid\":1}")).get("consoleMessage").?.object;
    try testing.expectEqual(@as(?i64, 1), int(detail, "id"));
    try testing.expectEqualStrings("hi", str(detail, "text"));

    const snapshot = (try structured(&h, "take_snapshot", "{\"pageId\":1}")).get("snapshot").?.object;
    try testing.expectEqualStrings("RootWebArea", str(snapshot, "role"));
    try testing.expectEqualStrings("T", str(snapshot, "name"));
    try testing.expect(snapshot.get("id") != null and snapshot.get("children") != null);

    // An error the response carries (a page id that names no page; the
    // differential's "structured: pages: new, select, close" call 6): its
    // errorMessage, with isError.
    const failed = try call(&h, "close_page", "{\"pageId\":9}");
    try testing.expect(failed.get("isError").?.bool);
    try testing.expect(str(failed.get("structuredContent").?.object, "errorMessage").len != 0);
    // A failure of McpResponse.handle's own lookup is ToolHandler's
    // errorResult: the message alone, no structuredContent.
    const lookup = try call(&h, "get_console_message", "{\"pageId\":1,\"msgid\":99}");
    try testing.expect(lookup.get("isError").?.bool);
    try testing.expect(lookup.get("structuredContent") == null);
}

test "a slim tool's structuredContent is its text content item" {
    var h: Harness = .{ .options = .{ .experimental_structured_content = true, .slim = true } };
    try h.start();
    defer h.stop();
    const result = try call(&h, "navigate", "{\"url\":\"data:text/html,<title>S</title>\"}");
    const text = result.get("content").?.array.items[0].object.get("text").?.string;
    const item = result.get("structuredContent").?.object;
    try testing.expectEqualStrings("text", str(item, "type"));
    try testing.expectEqualStrings(text, str(item, "text"));
}
