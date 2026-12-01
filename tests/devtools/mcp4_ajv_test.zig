//! Lane mcp4 ([ruling mcp4-4]): execute_3p_developer_tool checks a page
//! tool's params against the tool's inputSchema as chrome-devtools-mcp
//! v1.13.0 does - with its bundled ajv 6.15.0 (`new ajv()`, its defaults:
//! the first error, ajv's data paths and English messages, errorsText). The
//! table's texts are ajv 6.15.0's own, printed by the reference install's
//! bundle under Node v25.2.1 on chat.local, 2026-12-01 (tmp/mcp4/ajv_probe.mjs
//! in the lane's scratch: `new ajv().compile(schema)(data)`, then
//! `errorsText`); the differential's third-party case, call 10, is the same
//! check against the reference server.

const std = @import("std");
const testing = std.testing;
const devtools = @import("devtools");
const ajv = devtools.mcp.ajv;
const Harness = @import("mcp1_harness.zig").Harness;

const Case = struct { schema: []const u8, data: []const u8, text: ?[]const u8 };

const cases = [_]Case{
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"number\"},\"b\":{\"type\":\"number\"}},\"required\":[\"a\",\"b\"]}", .data = "{}", .text = "data should have required property 'a'" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"number\"}},\"required\":[\"a\"]}", .data = "{\"a\":\"x\"}", .text = "data.a should be number" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{}},\"required\":[\"a\",\"b-c\"]}", .data = "{}", .text = "data should have required property '.a'" },
    .{ .schema = "{\"type\":\"object\",\"required\":[\"z\"]}", .data = "{}", .text = "data should have required property '.z'" },
    .{ .schema = "{\"type\":\"object\",\"required\":[\"it's\"]}", .data = "{}", .text = "data should have required property '['it\\'s']'" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"string\"}},\"additionalProperties\":false}", .data = "{\"a\":\"x\",\"b\":1}", .text = "data should NOT have additional properties" },
    .{ .schema = "{\"type\":\"object\",\"additionalProperties\":{\"type\":\"string\"}}", .data = "{\"x-y\":1}", .text = "data['x-y'] should be string" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"o\":{\"type\":\"object\",\"properties\":{\"n\":{\"type\":\"integer\"}}}}}", .data = "{\"o\":{\"n\":1.5}}", .text = "data.o.n should be integer" },
    .{ .schema = "{\"type\":\"string\"}", .data = "5", .text = "data should be string" },
    .{ .schema = "{\"type\":[\"string\",\"null\"]}", .data = "5", .text = "data should be string,null" },
    .{ .schema = "{\"type\":\"integer\"}", .data = "\"x\"", .text = "data should be integer" },
    .{ .schema = "{\"type\":\"number\",\"minimum\":3}", .data = "1", .text = "data should be >= 3" },
    .{ .schema = "{\"type\":\"number\",\"maximum\":3,\"exclusiveMaximum\":3}", .data = "3", .text = "data should be < 3" },
    .{ .schema = "{\"exclusiveMinimum\":2}", .data = "2", .text = "data should be > 2" },
    .{ .schema = "{\"maximum\":5,\"exclusiveMaximum\":4}", .data = "4.5", .text = "data should be < 4" },
    .{ .schema = "{\"maximum\":3,\"exclusiveMaximum\":9}", .data = "4", .text = "data should be <= 3" },
    .{ .schema = "{\"multipleOf\":0.5}", .data = "0.3", .text = "data should be multiple of 0.5" },
    .{ .schema = "{\"type\":\"string\",\"maxLength\":2}", .data = "\"abc\"", .text = "data should NOT be longer than 2 characters" },
    .{ .schema = "{\"minLength\":3}", .data = "\"😀a\"", .text = "data should NOT be shorter than 3 characters" },
    .{ .schema = "{\"type\":\"string\",\"minimum\":5,\"maxLength\":1}", .data = "1", .text = "data should be >= 5" },
    .{ .schema = "{\"type\":\"array\",\"items\":{\"type\":\"number\"}}", .data = "[1,\"x\",3]", .text = "data[1] should be number" },
    .{ .schema = "{\"type\":\"array\",\"items\":[{\"type\":\"number\"}],\"additionalItems\":false}", .data = "[1,2]", .text = "data should NOT have more than 1 items" },
    .{ .schema = "{\"minItems\":2}", .data = "[1]", .text = "data should NOT have fewer than 2 items" },
    .{ .schema = "{\"maxItems\":1}", .data = "[1,2]", .text = "data should NOT have more than 1 items" },
    .{ .schema = "{\"uniqueItems\":true}", .data = "[1,2,1,3,2]", .text = "data should NOT have duplicate items (items ## 1 and 4 are identical)" },
    .{ .schema = "{\"uniqueItems\":true,\"items\":{\"type\":\"object\"}}", .data = "[{\"a\":1},{\"b\":2},{\"a\":1}]", .text = "data should NOT have duplicate items (items ## 0 and 2 are identical)" },
    .{ .schema = "{\"uniqueItems\":true,\"items\":{\"type\":\"number\"}}", .data = "[1,2,1,3,2]", .text = "data should NOT have duplicate items (items ## 4 and 1 are identical)" },
    .{ .schema = "{\"contains\":{\"type\":\"string\"}}", .data = "[1,2]", .text = "data should contain a valid item" },
    .{ .schema = "{\"maxProperties\":1}", .data = "{\"a\":1,\"b\":2}", .text = "data should NOT have more than 1 properties" },
    .{ .schema = "{\"minProperties\":2}", .data = "{\"a\":1}", .text = "data should NOT have fewer than 2 properties" },
    .{ .schema = "{\"enum\":[1,\"a\",{\"x\":1}]}", .data = "{\"x\":2}", .text = "data should be equal to one of the allowed values" },
    .{ .schema = "{\"const\":{\"x\":[1,2]}}", .data = "{\"x\":[1,3]}", .text = "data should be equal to constant" },
    .{ .schema = "{\"not\":{\"type\":\"string\"}}", .data = "\"s\"", .text = "data should NOT be valid" },
    .{ .schema = "{\"anyOf\":[{\"type\":\"string\"},{\"type\":\"number\"}]}", .data = "true", .text = "data should be string, data should be number, data should match some schema in anyOf" },
    .{ .schema = "{\"oneOf\":[{\"type\":\"number\"},{\"type\":\"integer\"}]}", .data = "1", .text = "data should match exactly one schema in oneOf" },
    .{ .schema = "{\"oneOf\":[{\"type\":\"string\"},{\"type\":\"boolean\"}]}", .data = "1", .text = "data should be string, data should be boolean, data should match exactly one schema in oneOf" },
    .{ .schema = "{\"allOf\":[{\"type\":\"number\"},{\"minimum\":5}]}", .data = "1", .text = "data should be >= 5" },
    .{ .schema = "{\"if\":{\"type\":\"string\"},\"then\":{\"minLength\":3},\"else\":{\"type\":\"number\"}}", .data = "\"a\"", .text = "data should NOT be shorter than 3 characters" },
    .{ .schema = "{\"if\":{\"type\":\"string\"},\"then\":{\"minLength\":3},\"else\":{\"type\":\"number\"}}", .data = "true", .text = "data should be number" },
    .{ .schema = "{\"dependencies\":{\"a\":[\"b\",\"c\"]}}", .data = "{\"a\":1}", .text = "data should have properties b, c when property a is present" },
    .{ .schema = "{\"dependencies\":{\"a\":[\"b\"]}}", .data = "{\"a\":1,\"c\":1}", .text = "data should have property b when property a is present" },
    .{ .schema = "{\"dependencies\":{\"a\":{\"required\":[\"q\"]}}}", .data = "{\"a\":1}", .text = "data should have required property '.q'" },
    .{ .schema = "{\"$ref\":\"#/definitions/n\",\"definitions\":{\"n\":{\"type\":\"number\"}},\"type\":\"string\"}", .data = "\"x\"", .text = "data should be number" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"10\":{\"type\":\"string\"},\"b\":{\"type\":\"string\"},\"2\":{\"type\":\"string\"}}}", .data = "{\"b\":1,\"10\":1,\"2\":1}", .text = "data['2'] should be string" },
    .{ .schema = "{\"type\":\"object\",\"additionalProperties\":false}", .data = "{\"b\":1,\"10\":1,\"2\":1}", .text = "data should NOT have additional properties" },
    .{ .schema = "false", .data = "1", .text = "data boolean schema is false" },
    .{ .schema = "{\"properties\":{\"a\":false}}", .data = "{\"a\":1}", .text = "data.a boolean schema is false" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{\"type\":\"number\"}},\"required\":[\"a\"]}", .data = "[]", .text = "data should be object" },
    .{ .schema = "{\"type\":\"object\",\"properties\":{\"a\":{\"description\":\"d\"}},\"required\":[\"a\"]}", .data = "{}", .text = "data should have required property '.a'" },
    .{ .schema = "{\"anyOf\":[{\"type\":\"string\"},{}]}", .data = "1", .text = null },
    .{ .schema = "{\"type\":\"number\"}", .data = "1", .text = null },
    .{ .schema = "{\"properties\":{\"a\":{\"type\":\"array\",\"items\":{\"type\":\"object\",\"required\":[\"k\"]}}}}", .data = "{\"a\":[{},{\"k\":1}]}", .text = "data.a[0] should have required property '.k'" },
};

test "ajv 6's errorsText for each keyword, data path and composite form" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failures: usize = 0;
    for (cases) |case| {
        const schema = try std.json.parseFromSliceLeaky(std.json.Value, arena, case.schema, .{});
        const data = try std.json.parseFromSliceLeaky(std.json.Value, arena, case.data, .{});
        const got = try ajv.errorsText(arena, schema, data);
        const same = if (case.text) |want| (got != null and std.mem.eql(u8, got.?, want)) else got == null;
        if (!same) {
            failures += 1;
            std.log.err("{s} on {s}: expected {?s}, got {?s}", .{ case.schema, case.data, case.text, got });
        }
    }
    try testing.expectEqual(@as(usize, 0), failures);
}

test "execute_3p_developer_tool with no params: the page tool's schema check is ajv's" {
    var h: Harness = .{ .options = .{ .category_experimental_third_party = true } };
    try h.start();
    defer h.stop();
    const page_url =
        "data:text/html,<script>window.addEventListener('devtoolstooldiscovery', (e) => { e.respondWith({name: 'F', description: 'T', tools: [{name: 'sum', description: 'Adds', inputSchema: {type: 'object', properties: {a: {type: 'number'}, b: {type: 'number'}}, required: ['a', 'b']}, execute: (p) => p.a + p.b}]}); });</script>";
    _ = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page_url ++ "\"}");
    const r = try h.tool("execute_3p_developer_tool", "{\"pageId\":1,\"toolName\":\"sum\",\"params\":\"\"}");
    try testing.expect(r.is_error);
    try testing.expectEqualStrings("Error: Invalid parameters for tool sum: data should have required property 'a'", r.text);
}
