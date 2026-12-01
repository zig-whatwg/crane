//! Lane mcp4 (queue item 37): a malformed JSON string parameter is answered
//! with V8's JSON.parse SyntaxError message, as chrome-devtools-mcp v1.13.0
//! answers it under Node v25.2.1 (V8 14.1): execute_3p_developer_tool's `params`
//! (jsonObjectTransform through zodTransform, src/tools/ToolDefinition.ts)
//! and emulate's `extraHttpHeaders` (headerStringTransform,
//! src/tools/emulation.ts). The table's messages are V8 14.1.146.11's
//! (src/json/json-parser.cc, src/common/message-template.h), one per
//! template and per context form, checked against `node -e
//! 'JSON.parse(...)'` on the differential's host; the differential's
//! "third-party tools" call 7 and "emulate: bad header JSON" are the same
//! checks against the reference server.

const std = @import("std");
const testing = std.testing;
const devtools = @import("devtools");
const json_error = devtools.mcp.json_error;
const Harness = @import("mcp1_harness.zig").Harness;

const Case = struct { input: []const u8, message: ?[]const u8 };

const cases = [_]Case{
    // Valid JSON: JSON.parse accepts it.
    .{ .input = "{\"a\":[1,-0,2.5e-3,{\"b\":null}],\"c\":\"\\u00e9\\n\",\"0\":true}", .message = null },
    .{ .input = " \t\r\n[] ", .message = null },
    .{ .input = "\"\u{1F600}\"", .message = null },
    // The reference's own answer (the differential's third-party case, call 7).
    .{ .input = "{", .message = "Expected property name or '}' in JSON at position 1 (line 1 column 2)" },
    .{ .input = "", .message = "Unexpected end of JSON input" },
    .{ .input = "[", .message = "Unexpected end of JSON input" },
    .{ .input = "tru", .message = "Unexpected end of JSON input" },
    .{ .input = "\"\\", .message = "Unexpected end of JSON input" },
    .{ .input = "[1", .message = "Expected ',' or ']' after array element in JSON at position 2 (line 1 column 3)" },
    .{ .input = "[\"a\" \"b\"]", .message = "Expected ',' or ']' after array element in JSON at position 5 (line 1 column 6)" },
    .{ .input = "{\"a\":1", .message = "Expected ',' or '}' after property value in JSON at position 6 (line 1 column 7)" },
    .{ .input = "{\"a\" 1}", .message = "Expected ':' after property name in JSON at position 5 (line 1 column 6)" },
    .{ .input = "{\"a\":1,}", .message = "Expected double-quoted property name in JSON at position 7 (line 1 column 8)" },
    .{ .input = "{'a':1}", .message = "Expected property name or '}' in JSON at position 1 (line 1 column 2)" },
    .{ .input = "01", .message = "Unexpected number in JSON at position 1 (line 1 column 2)" },
    .{ .input = "-01", .message = "Unexpected number in JSON at position 2 (line 1 column 3)" },
    .{ .input = "t1", .message = "Unexpected number in JSON at position 1 (line 1 column 2)" },
    .{ .input = "t\"", .message = "Unexpected string in JSON at position 1 (line 1 column 2)" },
    .{ .input = "-", .message = "No number after minus sign in JSON at position 1 (line 1 column 2)" },
    .{ .input = "1.", .message = "Unterminated fractional number in JSON at position 2 (line 1 column 3)" },
    .{ .input = "1e+", .message = "Exponent part is missing a number in JSON at position 3 (line 1 column 4)" },
    .{ .input = "\"abc", .message = "Unterminated string in JSON at position 4 (line 1 column 5)" },
    .{ .input = "\"\\x\"", .message = "Bad escaped character in JSON at position 2 (line 1 column 3)" },
    .{ .input = "\"\\u12G4\"", .message = "Bad Unicode escape in JSON at position 5 (line 1 column 6)" },
    .{ .input = "\"a\tb\"", .message = "Bad control character in string literal in JSON at position 2 (line 1 column 3)" },
    .{ .input = "1 2", .message = "Unexpected non-whitespace character after JSON at position 2 (line 1 column 3)" },
    .{ .input = "{\"a\":1}}", .message = "Unexpected non-whitespace character after JSON at position 7 (line 1 column 8)" },
    // The four special strings.
    .{ .input = "undefined", .message = "\"undefined\" is not valid JSON" },
    .{ .input = "NaN", .message = "\"NaN\" is not valid JSON" },
    .{ .input = "Infinity", .message = "\"Infinity\" is not valid JSON" },
    .{ .input = "[object Object]", .message = "\"[object Object]\" is not valid JSON" },
    // An unexpected token: the whole source under 21 code units...
    .{ .input = "[1,]", .message = "Unexpected token ']', \"[1,]\" is not valid JSON" },
    .{ .input = "trUe", .message = "Unexpected token 'U', \"trUe\" is not valid JSON" },
    // ...else ten code units of context on each side that has them.
    .{ .input = "xaaaaaaaaaaaaaaaaaaaaaaa", .message = "Unexpected token 'x', \"xaaaaaaaaa\"... is not valid JSON" },
    .{ .input = "[1,2,3,4,5,6,7,x,9,10,11,12]", .message = "Unexpected token 'x', ...\"3,4,5,6,7,x,9,10,11,\"... is not valid JSON" },
    .{ .input = "{\"aaaaaaaaaaaaaaaaaaaa\": x}", .message = "Unexpected token 'x', ...\"aaaaaaa\": x}\" is not valid JSON" },
    // Lines and columns: \r\n is one line terminator.
    .{ .input = "{\n  \"a\": 1,\n}", .message = "Expected double-quoted property name in JSON at position 12 (line 3 column 1)" },
    .{ .input = "[\r\n1\r\n2]", .message = "Expected ',' or ']' after array element in JSON at position 6 (line 3 column 1)" },
    // Positions count UTF-16 code units: U+1F600 is two.
    .{ .input = "\"\u{1F600}", .message = "Unterminated string in JSON at position 3 (line 1 column 4)" },
};

test "V8's JSON.parse message for each error template and context form" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failures: usize = 0;
    for (cases) |case| {
        const got = try json_error.parseError(arena, case.input);
        const same = if (case.message) |want| (got != null and std.mem.eql(u8, got.?, want)) else got == null;
        if (!same) {
            failures += 1;
            std.log.err("JSON.parse({f}): expected {?s}, got {?s}", .{ std.json.fmt(case.input, .{}), case.message, got });
        }
    }
    try testing.expectEqual(@as(usize, 0), failures);
}

test "execute_3p_developer_tool's params and emulate's extraHttpHeaders answer V8's message" {
    var h: Harness = .{ .options = .{ .category_experimental_third_party = true } };
    try h.start();
    defer h.stop();
    const bad_params = try h.tool("execute_3p_developer_tool", "{\"pageId\":1,\"toolName\":\"sum\",\"params\":\"{\"}");
    try testing.expect(bad_params.is_error);
    try testing.expectEqualStrings(
        "Input validation error: Invalid arguments for tool execute_3p_developer_tool: params: Expected property name or '}' in JSON at position 1 (line 1 column 2)",
        bad_params.text,
    );
    const bad_headers = try h.tool("emulate", "{\"pageId\":1,\"extraHttpHeaders\":\"{\\\"a\\\":1,}\"}");
    try testing.expect(bad_headers.is_error);
    try testing.expectEqualStrings(
        "Input validation error: Invalid arguments for tool emulate: extraHttpHeaders: Invalid JSON for headers: Expected double-quoted property name in JSON at position 7 (line 1 column 8)",
        bad_headers.text,
    );
}
