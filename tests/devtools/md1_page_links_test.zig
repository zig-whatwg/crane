//! Lane md1 batch 2 (GitHub #465, [ruling md1-6]): Crane's MCP tool
//! list_page_links - every link of the page, navigation and footers
//! included, as the same JSON lines the CLI's --html-dump=links prints, with
//! the page's crawl signals and the links as structuredContent - beside
//! get_page_markdown in Crane's content category.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const mcp1 = @import("mcp1_harness.zig");

const page_url = "data:text/html,<title>Links page</title><html lang=en><nav><a href=https://e.test/home>Home</a></nav>" ++
    "<main><p>Read <a href=https://e.test/x rel=nofollow>this</a>.</p></main><footer><a href=https://e.test/privacy>Privacy</a></footer>";

fn open(h: *mcp1.Harness) !void {
    const r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page_url ++ "\"}");
    try testing.expect(!r.is_error);
}

fn call(h: *mcp1.Harness, arguments: []const u8) !std.json.ObjectMap {
    const a = h.arena.allocator();
    const answer = try h.send("tools/call", try std.fmt.allocPrint(a, "{{\"name\":\"list_page_links\",\"arguments\":{s}}}", .{arguments}));
    return (answer.object.get("result") orelse return error.NoResult).object;
}

fn textOf(result: std.json.ObjectMap) []const u8 {
    return result.get("content").?.array.items[0].object.get("text").?.string;
}

test "list_page_links is listed after get_page_markdown in Crane's content category, read-only" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    const listed = try h.listed();
    // Chrome's 32 default tools, then Crane's two content tools.
    try testing.expectEqual(@as(usize, 34), listed.len);
    try testing.expectEqualStrings("get_page_markdown", listed[32].object.get("name").?.string);
    try testing.expectEqualStrings("list_page_links", listed[33].object.get("name").?.string);
    const definition = (try h.definition("list_page_links")).?.object;
    try testing.expectEqualStrings("content", definition.get("annotations").?.object.get("category").?.string);
    try testing.expect(definition.get("annotations").?.object.get("readOnlyHint").?.bool);
    try testing.expect(definition.get("outputSchema") != null);
    var off: mcp1.Harness = .{ .options = .{ .categories = .{ .content = false } } };
    try off.start();
    defer off.stop();
    try testing.expectEqualStrings("Tool list_page_links disabled", (try off.callError("list_page_links", "{\"pageId\":1}")).?);
}

test "list_page_links: every link with its region, the page's signals, the CLI's JSON lines" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);
    const result = try call(&h, "{\"pageId\":1}");
    try testing.expect(!(if (result.get("isError")) |e| e.bool else false));
    const text = textOf(result);

    // The same JSON lines the CLI prints, from the same dump.
    const Dumped = struct {
        allocator: std.mem.Allocator,
        text: ?[]u8 = null,
        fn run(context: ?*anyopaque, b: *browser_mod.Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const id = b.hostTraversableId() orelse return;
            const dump = browser_mod.page_dump.dumpTraversable(b, id, self.allocator, .{ .format = .links }) catch return;
            self.text = dump.text;
        }
    };
    var dumped: Dumped = .{ .allocator = h.arena.allocator() };
    try h.host.call(&dumped, Dumped.run);
    try testing.expectEqualStrings(dumped.text.?, text);

    const structured = result.get("structuredContent").?.object;
    try testing.expectEqualStrings(page_url, structured.get("url").?.string);
    try testing.expectEqualStrings("en", structured.get("lang").?.string);
    // A data: URL's response has no X-Robots-Tag (tests/cli/md1_dump_run_test.zig serves one).
    try testing.expect(structured.get("x_robots_tag") == null);
    try testing.expect(!structured.get("truncated").?.bool);
    const links = structured.get("links").?.array.items;
    try testing.expectEqual(@as(usize, 3), links.len);
    try testing.expectEqualStrings("https://e.test/home", links[0].object.get("url").?.string);
    try testing.expectEqualStrings("nav", links[0].object.get("region").?.string);
    try testing.expectEqualStrings("https://e.test/x", links[1].object.get("url").?.string);
    try testing.expectEqualStrings("nofollow", links[1].object.get("rel").?.array.items[0].string);
    try testing.expectEqualStrings("main", links[1].object.get("region").?.string);
    try testing.expectEqualStrings("footer", links[2].object.get("region").?.string);
}

test "list_page_links: maxBytes cuts at a record's end and says so" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);
    const full = textOf(try call(&h, "{\"pageId\":1}"));
    const first_end = std.mem.indexOfScalar(u8, full, '\n').? + 1;
    const capped = try call(&h, try std.fmt.allocPrint(h.arena.allocator(), "{{\"pageId\":1,\"maxBytes\":{d}}}", .{first_end + 5}));
    const text = textOf(capped);
    try testing.expectEqualStrings(full[0..first_end], text[0..first_end]);
    try testing.expectEqualStrings("[truncated]\n", text[first_end..]);
    try testing.expect(capped.get("structuredContent").?.object.get("truncated").?.bool);
}
