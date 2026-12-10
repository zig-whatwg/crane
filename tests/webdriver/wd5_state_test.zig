//! The remote end's state commands (src/webdriver/state_commands.zig): the
//! window commands (11.8), the cookie commands (14), computed role and label
//! (12.4.9-12.4.10) and the Permissions specification's Set Permission.
const std = @import("std");
const testing = std.testing;
const h = @import("harness.zig");

const page =
    \\<!doctype html><body>
    \\<button id=named aria-label="Named by ARIA">x</button>
    \\<script>document.cookie = 'flavor=mint; path=/';</script>
    \\</body>
;

fn reference(harness: *h.Harness, selector: []const u8) ![]u8 {
    var params: std.Io.Writer.Allocating = .init(testing.allocator);
    defer params.deinit();
    try params.writer.writeAll("{\"using\":\"css selector\",\"value\":");
    try std.json.Stringify.encodeJsonString(selector, .{}, &params.writer);
    try params.writer.writeByte('}');
    const answer = try harness.send(.find_element, params.written());
    defer answer.deinit();
    return h.referenceOf(try answer.data(), h.element_identifier);
}

fn windows() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const rect = try harness.send(.get_window_rect, "{}");
    defer rect.deinit();
    const parsed = try std.json.parseFromSlice(struct { x: i64, y: i64, width: i64, height: i64 }, testing.allocator, try rect.data(), .{});
    defer parsed.deinit();
    // Minimize Window hides the documents; Set Window Rect restores them.
    const minimized = try harness.send(.minimize_window, "{}");
    defer minimized.deinit();
    _ = try minimized.data();
    const hidden = try harness.eval("return document.visibilityState;");
    defer testing.allocator.free(hidden);
    try testing.expectEqualStrings("\"hidden\"", hidden);
    const restored = try harness.send(.set_window_rect, "{}");
    defer restored.deinit();
    _ = try restored.data();
    const visible = try harness.eval("return document.visibilityState;");
    defer testing.allocator.free(visible);
    try testing.expectEqualStrings("\"visible\"", visible);
}

test "Get Window Rect, Minimize Window and Set Window Rect (11.8)" {
    try h.onFreshThread(windows);
}

fn cookies() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const all = try harness.send(.get_all_cookies, "{}");
    defer all.deinit();
    const list = try std.json.parseFromSlice(std.json.Value, testing.allocator, try all.data(), .{});
    defer list.deinit();
    try testing.expectEqual(@as(usize, 1), list.value.array.items.len);
    const cookie = list.value.array.items[0].object;
    try testing.expectEqualStrings("flavor", cookie.get("name").?.string);
    try testing.expectEqualStrings("mint", cookie.get("value").?.string);
    try testing.expectEqualStrings("Lax", cookie.get("sameSite").?.string);

    const named = try harness.sendTo(.get_named_cookie, "flavor", "{}");
    defer named.deinit();
    try testing.expect(std.mem.indexOf(u8, try named.data(), "\"value\":\"mint\"") != null);
    const missing = try harness.sendTo(.get_named_cookie, "nope", "{}");
    defer missing.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_cookie, try missing.errorCode());

    const deleted = try harness.send(.delete_all_cookies, "{}");
    defer deleted.deinit();
    _ = try deleted.data();
    const none = try harness.send(.get_all_cookies, "{}");
    defer none.deinit();
    try testing.expectEqualStrings("[]", try none.data());
    const script_sees = try harness.eval("return document.cookie;");
    defer testing.allocator.free(script_sees);
    try testing.expectEqualStrings("\"\"", script_sees);
}

test "Get All Cookies, Get Named Cookie and Delete All Cookies (14.1, 14.2, 14.5)" {
    try h.onFreshThread(cookies);
}

fn accessibility() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const named = try reference(&harness, "#named");
    defer testing.allocator.free(named);
    const role = try harness.sendTo(.get_computed_role, named, "{}");
    defer role.deinit();
    try testing.expectEqualStrings("\"button\"", try role.data());
    const label = try harness.sendTo(.get_computed_label, named, "{}");
    defer label.deinit();
    try testing.expectEqualStrings("\"Named by ARIA\"", try label.data());
    const unknown = try harness.sendTo(.get_computed_label, "nope", "{}");
    defer unknown.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try unknown.errorCode());
}

test "Get Computed Role and Get Computed Label (12.4.9, 12.4.10)" {
    try h.onFreshThread(accessibility);
}

fn permissions() !void {
    // A secure context: geolocation is a powerful feature.
    var harness = try h.Harness.startAt(page, "https://wd.test/");
    defer harness.deinit();
    const set = try harness.send(.set_permission, "{\"descriptor\":{\"name\":\"geolocation\"},\"state\":\"granted\"}");
    defer set.deinit();
    try testing.expectEqualStrings("null", try set.data());
    const state = try harness.eval("return navigator.permissions.query({name: 'geolocation'}).then(s => s.state);");
    defer testing.allocator.free(state);
    try testing.expectEqualStrings("\"granted\"", state);
    // A name no remote end sets, a state that is none: invalid argument.
    const bad_name = try harness.send(.set_permission, "{\"descriptor\":{\"name\":\"no-such\"},\"state\":\"granted\"}");
    defer bad_name.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try bad_name.errorCode());
    const bad_state = try harness.send(.set_permission, "{\"descriptor\":{\"name\":\"geolocation\"},\"state\":\"maybe\"}");
    defer bad_state.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try bad_state.errorCode());
}

test "Set Permission, the Permissions specification's extension command (B.1.1)" {
    try h.onFreshThread(permissions);
}
