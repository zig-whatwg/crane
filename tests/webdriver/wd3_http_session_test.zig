//! The remote end's commands over the HTTP session (src/webdriver
//! commands.zig + session.zig): each URI template reaches its remote end
//! step on the session's Browser thread, and the answer comes back as
//! WebDriver's response - {"value": data} or {"value": {"error", ...}}.
const std = @import("std");
const testing = std.testing;
const webdriver = @import("webdriver");

const Client = struct {
    sessions: *webdriver.SessionManager,
    id: []const u8,

    /// The response body to `method path body`. OWNED.
    fn send(self: Client, method: std.http.Method, comptime path: []const u8, args: anytype, body: []const u8) ![]u8 {
        const full = try std.fmt.allocPrint(testing.allocator, "/session/{s}" ++ path, .{self.id} ++ args);
        defer testing.allocator.free(full);
        const result = try webdriver.commands.handleCommand(.{
            .allocator = testing.allocator,
            .sessions = self.sessions,
            .method = method,
            .path = full,
            .body = body,
        });
        return @constCast(result.body);
    }
};

/// The `value` of a response, re-serialized. OWNED.
fn valueOf(body: []const u8) ![]u8 {
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, body, .{});
    defer parsed.deinit();
    const value = parsed.value.object.get("value") orelse return error.NoValue;
    return std.json.Stringify.valueAlloc(testing.allocator, value, .{});
}

/// The error code of an error response.
fn errorOf(body: []const u8) ![]u8 {
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, body, .{});
    defer parsed.deinit();
    const value = parsed.value.object.get("value") orelse return error.NoValue;
    const code = value.object.get("error") orelse return error.NotAnError;
    return testing.allocator.dupe(u8, code.string);
}

test "Find Element, Execute Script with an element argument, and Switch To Frame over the HTTP session" {
    var sessions = webdriver.SessionManager.init(testing.allocator);
    defer sessions.deinit();
    const session = try sessions.createSession();
    const client: Client = .{ .sessions = &sessions, .id = session.id };

    const navigated = try client.send(.POST, "/url", .{},
        \\{"url":"data:text/html,<p id=a>first</p><iframe srcdoc='<b id=b>inner</b>'></iframe>"}
    );
    testing.allocator.free(navigated);

    // Find Element: a web element reference.
    const found = try client.send(.POST, "/element", .{}, "{\"using\":\"css selector\",\"value\":\"#a\"}");
    defer testing.allocator.free(found);
    const reference = try valueOf(found);
    defer testing.allocator.free(reference);
    try testing.expect(std.mem.indexOf(u8, reference, "element-6066-11e4-a52e-4f735466cecf") != null);

    // Execute Script takes it as an argument, and answers JSON.
    const script = try std.fmt.allocPrint(testing.allocator, "{{\"script\":\"return arguments[0].textContent + ':' + typeof arguments[1];\",\"args\":[{s},{{\"k\":1}}]}}", .{reference});
    defer testing.allocator.free(script);
    const executed = try client.send(.POST, "/execute/sync", .{}, script);
    defer testing.allocator.free(executed);
    const result = try valueOf(executed);
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("\"first:object\"", result);

    // Execute Async Script answers what the callback is called with.
    const async_result = try client.send(.POST, "/execute/async", .{}, "{\"script\":\"arguments[0](40 + 2);\",\"args\":[]}");
    defer testing.allocator.free(async_result);
    const answered = try valueOf(async_result);
    defer testing.allocator.free(answered);
    try testing.expectEqualStrings("42", answered);

    // Switch To Frame by index, then Find Element inside it.
    const switched = try client.send(.POST, "/frame", .{}, "{\"id\":0}");
    testing.allocator.free(switched);
    const inner = try client.send(.POST, "/element", .{}, "{\"using\":\"css selector\",\"value\":\"#b\"}");
    defer testing.allocator.free(inner);
    const inner_value = try valueOf(inner);
    testing.allocator.free(inner_value);

    // A reference from the top-level document is not known in the frame:
    // no such element, as WebDriver's error response.
    const path = "/element/{s}/elements";
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, reference, .{});
    defer parsed.deinit();
    const id = parsed.value.object.get("element-6066-11e4-a52e-4f735466cecf").?.string;
    const unknown = try client.send(.POST, path, .{id}, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer testing.allocator.free(unknown);
    const code = try errorOf(unknown);
    defer testing.allocator.free(code);
    try testing.expectEqualStrings("no such element", code);

    // Navigate To ends on the top-level browsing context: #a is found again.
    const again = try client.send(.POST, "/url", .{},
        \\{"url":"data:text/html,<p id=a>again</p>"}
    );
    testing.allocator.free(again);
    const top = try client.send(.POST, "/element", .{}, "{\"using\":\"css selector\",\"value\":\"#a\"}");
    defer testing.allocator.free(top);
    const top_value = try valueOf(top);
    testing.allocator.free(top_value);
}
