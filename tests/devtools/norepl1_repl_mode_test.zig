//! CDP Runtime.evaluate with `replMode` (js_protocol.pdl: "enables `let`
//! re-declaration and top-level `await`"), the way DevTools' console - and
//! every harness that replaced Crane's retired console (tools/crane_cdp.zig:
//! the framework matrix, console parity, React's Jest suite) - evaluates
//! what a person types. Runtime.evaluate is the agent's V8 inspector's own.
//!
//! The retired console's tests of its REPL evaluation
//! (tests/repl/console_test.zig) went with it (lane norepl1, GitHub #549);
//! the engine's REPL mode itself is tests/v8/repl_script_test.zig's. These
//! hold what a CDP client is promised.
const std = @import("std");
const testing = std.testing;
const Harness = @import("cdpd1_harness.zig").Harness;

const page = "data:text/html,<title>repl mode</title>";

/// Runtime.evaluate `expression` in REPL mode, its promise awaited: the
/// command's result (`result`, and `exceptionDetails` when it threw).
fn evaluate(h: *Harness, expression: []const u8) !std.json.Value {
    var params: std.Io.Writer.Allocating = .init(h.arena());
    try params.writer.print("{{\"expression\":{f},\"replMode\":true,\"awaitPromise\":true}}", .{std.json.fmt(expression, .{})});
    return h.call("Runtime.evaluate", params.written());
}

/// The RemoteObject's `value` of an evaluation that did not throw.
fn valueOf(answer: std.json.Value) !std.json.Value {
    if (answer.object.get("exceptionDetails")) |details| {
        std.debug.print("threw: {f}\n", .{std.json.fmt(details, .{})});
        return error.TestThrew;
    }
    return answer.object.get("result").?.object.get("value") orelse error.TestNoValue;
}

fn expectInteger(h: *Harness, expression: []const u8, expected: i64) !void {
    const value = try valueOf(try evaluate(h, expression));
    try testing.expectEqual(expected, value.integer);
}

test "replMode: a let declared again replaces the earlier binding, and a later evaluation reads it" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    try expectInteger(&h, "let x = 1; x", 1);
    try expectInteger(&h, "let x = 2; x", 2);
    try expectInteger(&h, "x", 2);
}

test "replMode: a top-level await of a timer's promise settles on the page's loop" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    try expectInteger(&h, "await new Promise((resolve) => setTimeout(() => resolve(7), 10))", 7);
}

test "replMode: a destructuring declaration of an awaited value binds its names for later evaluations" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    _ = try evaluate(&h, "const { a, b } = await Promise.resolve({ a: 1, b: 2 })");
    try expectInteger(&h, "a + b", 3);
}

test "replMode: a string literal that says await is a string" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    const value = try valueOf(try evaluate(&h, "'await'"));
    try testing.expectEqualStrings("await", value.string);
}

test "replMode: an awaited promise that rejects answers with its exception" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    const answer = try evaluate(&h, "await Promise.reject(new Error('nobody caught'))");
    const details = answer.object.get("exceptionDetails") orelse return error.TestDidNotThrow;
    const description = details.object.get("exception").?.object.get("description").?.string;
    try testing.expect(std.mem.startsWith(u8, description, "Error: nobody caught"));
}
