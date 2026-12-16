//! Lane md1 (GitHub #465, [ruling md1-1]): Crane's MCP tool
//! get_page_markdown, driven as an MCP client drives it - listed in Crane's
//! own "content" category after chrome-devtools-mcp's tools, its answer the
//! HTML engine's Markdown of the live page (the same bytes the CLI's
//! --html-dump=markdown prints for the page and mode), scoped by a
//! take_snapshot uid or a selector, capped by maxBytes, with its declared
//! structuredContent - and the private CDP method behind it, answered only
//! on the MCP server's in-process link.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const mcp1 = @import("mcp1_harness.zig");
const cdpd1 = @import("cdpd1_harness.zig");
const replay = @import("cdpr_replay.zig");

const page_url = "data:text/html,<title>MD page</title><header><nav><a href=https://e.test/a>Home</a> <a href=https://e.test/b>Docs</a></nav></header>" ++
    "<main><h1>Guide</h1><p>Read <a href=https://e.test/x>this</a> first.</p><ul><li>One</li><li>Two</li></ul>" ++
    "<section id=s><h2>Part</h2><p>Body text.</p></section></main><footer>Footer text</footer>";

const content_markdown =
    \\# Guide
    \\
    \\Read [this](https://e.test/x) first.
    \\
    \\- One
    \\- Two
    \\
    \\## Part
    \\
    \\Body text.
    \\
;

const full_markdown =
    \\[Home](https://e.test/a) [Docs](https://e.test/b)
    \\
    \\# Guide
    \\
    \\Read [this](https://e.test/x) first.
    \\
    \\- One
    \\- Two
    \\
    \\## Part
    \\
    \\Body text.
    \\
    \\Footer text
    \\
;

fn open(h: *mcp1.Harness) !void {
    const r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page_url ++ "\"}");
    try testing.expect(!r.is_error);
}

/// tools/call `get_page_markdown` with `arguments`: its result object.
fn call(h: *mcp1.Harness, arguments: []const u8) !std.json.ObjectMap {
    const a = h.arena.allocator();
    const answer = try h.send("tools/call", try std.fmt.allocPrint(a, "{{\"name\":\"get_page_markdown\",\"arguments\":{s}}}", .{arguments}));
    return (answer.object.get("result") orelse return error.NoResult).object;
}

fn textOf(result: std.json.ObjectMap) []const u8 {
    return result.get("content").?.array.items[0].object.get("text").?.string;
}

fn isError(result: std.json.ObjectMap) bool {
    const e = result.get("isError") orelse return false;
    return e == .bool and e.bool;
}

test "get_page_markdown is listed after chrome-devtools-mcp's tools, in Crane's content category, read-only, with its output schema" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    const listed = try h.listed();
    // Chrome's 32 default tools, then Crane's content tools.
    try testing.expectEqual(@as(usize, 33), listed.len);
    try testing.expectEqualStrings("get_page_markdown", listed[listed.len - 1].object.get("name").?.string);
    const definition = (try h.definition("get_page_markdown")).?.object;
    const annotations = definition.get("annotations").?.object;
    try testing.expectEqualStrings("content", annotations.get("category").?.string);
    try testing.expect(annotations.get("readOnlyHint").?.bool);
    const properties = definition.get("inputSchema").?.object.get("properties").?.object;
    for ([_][]const u8{ "pageId", "mode", "uid", "selector", "maxBytes" }) |name| try testing.expect(properties.get(name) != null);
    const output = definition.get("outputSchema").?.object.get("required").?.array.items;
    try testing.expectEqual(@as(usize, 5), output.len);
}

test "get_page_markdown: --no-category-content leaves it out, and a call to it is disabled" {
    var h: mcp1.Harness = .{ .options = .{ .categories = .{ .content = false } } };
    try h.start();
    defer h.stop();
    try testing.expect((try h.definition("get_page_markdown")) == null);
    try testing.expectEqual(@as(usize, 32), (try h.listed()).len);
    try testing.expectEqualStrings("Tool get_page_markdown disabled", (try h.callError("get_page_markdown", "{\"pageId\":1}")).?);
}

test "get_page_markdown: the live page in content mode by default and in full, with its structuredContent" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);

    const content = try call(&h, "{\"pageId\":1}");
    try testing.expect(!isError(content));
    try testing.expectEqualStrings(content_markdown, textOf(content));
    const structured = content.get("structuredContent").?.object;
    try testing.expectEqualStrings(page_url, structured.get("url").?.string);
    try testing.expectEqualStrings("MD page", structured.get("title").?.string);
    try testing.expectEqual(@as(i64, content_markdown.len), structured.get("bytes").?.integer);
    try testing.expect(!structured.get("truncated").?.bool);
    try testing.expectEqualStrings("content", structured.get("mode").?.string);

    const full = try call(&h, "{\"pageId\":1,\"mode\":\"full\"}");
    try testing.expectEqualStrings(full_markdown, textOf(full));
    try testing.expectEqualStrings("full", full.get("structuredContent").?.object.get("mode").?.string);

    // The live DOM at the moment of the call: script's changes are read.
    try h.evaluateBetweenCalls("document.querySelector('#s p').textContent = 'Changed by script.'");
    const changed = try call(&h, "{\"pageId\":1,\"selector\":\"#s\"}");
    try testing.expectEqualStrings("## Part\n\nChanged by script.\n", textOf(changed));
}

test "get_page_markdown: maxBytes cuts the Markdown and says so" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);
    const capped = try call(&h, "{\"pageId\":1,\"maxBytes\":20}");
    try testing.expectEqualStrings("# Guide\n\n[truncated]\n", textOf(capped));
    const structured = capped.get("structuredContent").?.object;
    try testing.expect(structured.get("truncated").?.bool);
    try testing.expectEqual(@as(i64, 21), structured.get("bytes").?.integer);
    // The schema refuses a cap that is not a positive integer.
    const refused = try call(&h, "{\"pageId\":1,\"maxBytes\":0}");
    try testing.expect(isError(refused));
}

test "get_page_markdown: scoped by a take_snapshot uid; an unknown uid and an unmatched selector are errors" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);
    const snapshot = try h.tool("take_snapshot", "{\"pageId\":1}");
    try testing.expect(!snapshot.is_error);
    const uid = try uidOfHeading(snapshot.text, "Part");
    const a = h.arena.allocator();
    const scoped = try call(&h, try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{uid}));
    try testing.expectEqualStrings("## Part\n", textOf(scoped));

    const unknown = try call(&h, "{\"pageId\":1,\"uid\":\"9_999\"}");
    try testing.expect(isError(unknown));
    try testing.expectEqualStrings("Error: Element uid \"9_999\" not found on page 1.", textOf(unknown));

    const nothing = try call(&h, "{\"pageId\":1,\"selector\":\".nope\"}");
    try testing.expect(isError(nothing));
    try testing.expectEqualStrings("Error: No element matches the selector \".nope\".", textOf(nothing));
}

/// The uid on the snapshot line of the heading named `name`.
fn uidOfHeading(text: []const u8, name: []const u8) ![]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, "heading") == null or std.mem.indexOf(u8, line, name) == null) continue;
        const at = std.mem.indexOf(u8, line, "uid=") orelse continue;
        const rest = line[at + "uid=".len ..];
        return rest[0 .. std.mem.indexOfScalar(u8, rest, ' ') orelse rest.len];
    }
    std.debug.print("no heading {s} in:\n{s}\n", .{ name, text });
    return error.NoLine;
}

test "get_page_markdown answers the same Markdown the CLI's dump prints for the page and mode" {
    var h: mcp1.Harness = .{};
    try h.start();
    defer h.stop();
    try open(&h);
    const Dumped = struct {
        allocator: std.mem.Allocator,
        mode: browser_mod.page_dump.MarkdownOptions,
        text: ?[]u8 = null,
        fn run(context: ?*anyopaque, b: *browser_mod.Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const id = b.hostTraversableId() orelse return;
            const dump = browser_mod.page_dump.dumpTraversable(b, id, self.allocator, .{ .format = .markdown, .markdown = self.mode }) catch return;
            self.text = dump.text;
        }
    };
    const a = h.arena.allocator();
    for ([_]struct { []const u8, browser_mod.page_dump.MarkdownOptions }{
        .{ "{\"pageId\":1}", .{ .mode = .fit } },
        .{ "{\"pageId\":1,\"mode\":\"full\"}", .{ .mode = .raw } },
    }) |case| {
        var dumped: Dumped = .{ .allocator = a, .mode = case[1] };
        try h.host.call(&dumped, Dumped.run);
        try testing.expectEqualStrings(dumped.text.?, textOf(try call(&h, case[0])));
    }
}

test "Crane._craneDumpDocument is answered only on the in-process link: a CDP client is told it wasn't found" {
    var gpa = replay.LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var h: cdpd1.Harness = undefined;
    try h.init(gpa.allocator());
    defer h.deinit();
    try h.load(cdpd1.page);
    const id = try h.sendOn(0, "Crane._craneDumpDocument", "{\"format\":\"markdown\"}");
    try testing.expectEqualStrings("'Crane._craneDumpDocument' wasn't found", try h.errorMessage(id));
}
