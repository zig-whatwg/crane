//! Lane mcpflags1: chrome-devtools-mcp v1.13.0's default-on tool categories
//! (src/config/category-options.ts: input, navigation, emulation,
//! performance, network, debugging, memory - every ToolCategory without
//! offByDefault), each turned off by `--no-category-<name>`. The reference
//! decides per tool from its definition's `annotations.category`
//! (src/ToolHandler.ts getDisabledReason: `if (!serverArgs[flag])`), after
//! the --slim mode check and before the tool's conditions; a tool so
//! disabled is hidden from tools/list (registeredTool.disable(), since the
//! server is not started --viaCli) and a tools/call to it is the JSON-RPC
//! error InvalidParams "Tool <name> disabled" (ToolHandler.handle, viaMcp).

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;

fn category(definition: std.json.Value) []const u8 {
    return definition.object.get("annotations").?.object.get("category").?.string;
}

fn name(definition: std.json.Value) []const u8 {
    return definition.object.get("name").?.string;
}

test "--no-category-emulation: emulate and resize_page leave tools/list, a call is 'Tool <name> disabled', the other categories stay" {
    var on: Harness = .{};
    try on.start();
    defer on.stop();
    const all = try on.listed();

    var h: Harness = .{ .options = .{ .categories = .{ .emulation = false } } };
    try h.start();
    defer h.stop();
    try testing.expect(try h.definition("emulate") == null);
    try testing.expect(try h.definition("resize_page") == null);
    try testing.expectEqualStrings("Tool emulate disabled", (try h.callError("emulate", "{\"pageId\":1}")).?);
    try testing.expectEqualStrings("Tool resize_page disabled", (try h.callError("resize_page", "{\"pageId\":1,\"width\":100,\"height\":100}")).?);
    var expected: usize = 0;
    for (all) |d| {
        if (std.mem.eql(u8, category(d), "emulation")) continue;
        expected += 1;
        if (try h.definition(name(d)) == null) {
            std.log.err("{s} ({s}) left tools/list", .{ name(d), category(d) });
            return error.TestUnexpectedResult;
        }
    }
    try testing.expectEqual(expected, (try h.listed()).len);
    // Unknown stays unknown.
    try testing.expectEqualStrings("Tool nope not found", (try h.callError("nope", "{}")).?);
}

test "every default-on category off: only the off-by-default categories' tools remain, and every default tool is 'disabled'" {
    var on: Harness = .{};
    try on.start();
    defer on.stop();
    const defaults = try on.listed();
    try testing.expect(defaults.len > 0);

    var h: Harness = .{ .options = .{
        .categories = .{ .input = false, .navigation = false, .emulation = false, .performance = false, .network = false, .debugging = false, .memory = false, .content = false },
        .memory_debugging = true,
        .category_network_mocks = true,
        .category_experimental_third_party = true,
        .experimental_vision = true,
    } };
    try h.start();
    defer h.stop();
    const listed = try h.listed();
    try testing.expect(listed.len > 0);
    for (listed) |d| {
        const c = category(d);
        if (!std.mem.eql(u8, c, "networkMocks") and !std.mem.eql(u8, c, "experimentalThirdParty")) {
            std.log.err("{s} ({s}) is still listed", .{ name(d), c });
            return error.TestUnexpectedResult;
        }
    }
    for (defaults) |d| {
        const message = (try h.callError(name(d), "{}")) orelse {
            std.log.err("{s}: no JSON-RPC error", .{name(d)});
            return error.TestUnexpectedResult;
        };
        const want = try std.fmt.allocPrint(h.arena.allocator(), "Tool {s} disabled", .{name(d)});
        try testing.expectEqualStrings(want, message);
    }
    // A memory tool behind --memoryDebugging is off with its category too.
    try testing.expect(try h.definition("get_heapsnapshot_summary") == null);
    try testing.expect(try h.definition("click_at") == null);
}

test "--slim with a category off: the slim tools are filtered by their own categories" {
    var h: Harness = .{ .options = .{ .slim = true, .categories = .{ .debugging = false } } };
    try h.start();
    defer h.stop();
    const listed = try h.listed();
    try testing.expectEqual(@as(usize, 1), listed.len);
    try testing.expectEqualStrings("navigate", name(listed[0]));
    try testing.expectEqualStrings("Tool evaluate disabled", (try h.callError("evaluate", "{\"script\":\"1\"}")).?);
    try testing.expectEqualStrings("Tool screenshot disabled", (try h.callError("screenshot", "{}")).?);

    var n: Harness = .{ .options = .{ .slim = true, .categories = .{ .navigation = false } } };
    try n.start();
    defer n.stop();
    try testing.expect(try n.definition("navigate") == null);
    try testing.expect(try n.definition("evaluate") != null);
    try testing.expect(try n.definition("screenshot") != null);
}
