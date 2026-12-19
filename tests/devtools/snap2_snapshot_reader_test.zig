//! GitHub #618: take_snapshot - Crane's MCP page snapshot - asks the page for
//! its accessibility tree as chrome-devtools-mcp does, a CDP client calling
//! Accessibility.getFullAXTree, and prints the nodes Puppeteer keeps. Parsing
//! that answer into generic JSON values was 72-76% of the snapshot's cost
//! over the tree it prints (124 instructions a byte; the answer is 7.1 MB on
//! the documentation page). The MCP client keeps the answer's text and reads
//! it in one pass into the fields Puppeteer's AXNode reads; what it builds
//! from the text never outlives it.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;

/// 400 paragraphs, each a StaticText line of the snapshot.
const items_url = blk: {
    @setEvalBranchQuota(400_000);
    var body: []const u8 = "";
    for (0..400) |i| body = body ++ std.fmt.comptimePrint("<p>item {d}</p>", .{i});
    break :blk "data:text/html,<!doctype html><title>items</title><body>" ++ body;
};

test "take_snapshot reads its getFullAXTree answer as text in one pass, never parsed into JSON values" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const nav = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ items_url ++ "\"}");
    try testing.expect(!nav.is_error);
    const client = &h.mcp_server.session.client;
    const before = client.counts;
    const snap = try h.tool("take_snapshot", "{\"pageId\":1}");
    try testing.expect(!snap.is_error);
    const after = client.counts;
    try testing.expectEqual(@as(usize, 400), std.mem.count(u8, snap.text, "\"item "));
    const text_answers = after.text_answers - before.text_answers;
    const text_bytes = after.text_answer_bytes - before.text_answer_bytes;
    const parsed = after.parsed_bytes - before.parsed_bytes;
    if (text_answers != 1 or text_bytes < 100 * 1024 or parsed >= 32 * 1024) {
        std.debug.print("take_snapshot: {d} answer(s) read as text ({d} bytes), {d} bytes parsed into JSON values\n", .{ text_answers, text_bytes, parsed });
    }
    // The tree's one answer was read as text: the reader engaged ...
    try testing.expectEqual(@as(usize, 1), text_answers);
    try testing.expect(text_bytes >= 100 * 1024);
    // ... and what the call parsed into JSON values is only the small
    // messages around it (the frame tree, events).
    try testing.expect(parsed < 32 * 1024);
}

/// The uid on the snapshot line of the first node with `role`.
fn uidOf(text: []const u8, role: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trimStart(u8, line, " ");
        if (!std.mem.startsWith(u8, trimmed, "uid=")) continue;
        const space = std.mem.indexOfScalar(u8, trimmed, ' ') orelse continue;
        const rest = trimmed[space + 1 ..];
        if (!std.mem.startsWith(u8, rest, role) or rest.len == role.len or rest[role.len] != ' ') continue;
        return trimmed["uid=".len..space];
    }
    return null;
}

test "the snapshot's text, its structured tree and its uids' targets outlive the answer they were read from" {
    // The answer's strings are read in place; the answer is freed - and,
    // under the harness's allocator, poisoned - when the snapshot returns.
    // Everything that stays (the text, structuredContent's tree, each uid's
    // target with a select's option names) is a copy.
    var h: Harness = .{ .options = .{ .experimental_structured_content = true } };
    try h.start();
    defer h.stop();
    const page = "data:text/html,<!doctype html><title>Plain title</title><button>Go now</button>" ++
        "<select aria-label=Color><option>Red</option><option>Blue</option></select><p>plain text</p>";
    const nav = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page ++ "\"}");
    try testing.expect(!nav.is_error);
    const a = h.arena.allocator();
    const answer = try h.send("tools/call", "{\"name\":\"take_snapshot\",\"arguments\":{\"pageId\":1}}");
    const result = answer.object.get("result").?.object;
    const text = result.get("content").?.array.items[0].object.get("text").?.string;
    for ([_][]const u8{ "RootWebArea \"Plain title\"", "button \"Go now\"", "combobox \"Color\"", "option \"Red\"", "option \"Blue\"", "\"plain text\"" }) |want| {
        if (std.mem.indexOf(u8, text, want) == null) {
            std.debug.print("missing {s} in:\n{s}\n", .{ want, text });
            return error.TestUnexpectedResult;
        }
    }
    const tree = result.get("structuredContent").?.object.get("snapshot").?.object;
    try testing.expectEqualStrings("Plain title", tree.get("name").?.string);
    var names: std.ArrayList(u8) = .empty;
    for (tree.get("children").?.array.items) |child| {
        if (child.object.get("name")) |n| try names.print(a, "{s};", .{n.string});
    }
    try testing.expectEqualStrings("Go now;Color;plain text;", names.items);
    // The combobox's uid resolves its option by the name kept for it.
    const uid = uidOf(text, "combobox") orelse return error.NoCombobox;
    const fill = try h.tool("fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"Blue\"}}", .{uid}));
    if (fill.is_error) std.debug.print("fill: {s}\n", .{fill.text});
    try testing.expect(!fill.is_error);
    const value = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => document.querySelector('select').value\"}");
    try testing.expect(std.mem.indexOf(u8, value.text, "\"Blue\"") != null);
}
