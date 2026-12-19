//! crane-webdriver's --enable-test-utils (GitHub #601, lane tu1): the
//! TestUtils Standard's testing API is off in every session's Browser
//! unless the server was started with the switch - the same launch option
//! crane and the C API take (BrowserConfig.enable_test_utils), which a
//! wptrunner product passes on this server's command line (its
//! webdriver_args), as Chromium's passes --js-flags=--expose-gc to Chrome.
const std = @import("std");
const testing = std.testing;
const webdriver = @import("webdriver");

test "crane-webdriver's command line: --enable-test-utils turns the switch on, beside --port and --host; off without it" {
    switch (webdriver.Config.parse(&.{ "--port", "4444", "--enable-test-utils", "--host", "0.0.0.0" })) {
        .run => |config| {
            try testing.expect(config.enable_test_utils);
            try testing.expectEqual(@as(u16, 4444), config.port);
            try testing.expectEqualStrings("0.0.0.0", config.host);
        },
        else => return error.NotRun,
    }
    switch (webdriver.Config.parse(&.{})) {
        .run => |config| try testing.expect(!config.enable_test_utils),
        else => return error.NotRun,
    }
    // What it refused before stays refused.
    try testing.expectEqualStrings("--enable-test-utilz", webdriver.Config.parse(&.{"--enable-test-utilz"}).unknown);
    try testing.expectEqualStrings("x", webdriver.Config.parse(&.{ "--port", "x" }).bad_port);
    try testing.expectEqualStrings("--port", webdriver.Config.parse(&.{"--port"}).missing_value);
    try testing.expect(webdriver.Config.parse(&.{"--help"}) == .help);
}

test "crane-webdriver's --help lists --enable-test-utils" {
    try testing.expect(std.mem.indexOf(u8, webdriver.Config.usage, "--enable-test-utils") != null);
}

/// What `return typeof TestUtils` answers in a new session's page, its
/// SessionManager launching Browsers with the switch `on`.
fn typeofTestUtils(on: bool) ![]u8 {
    var sessions = webdriver.SessionManager.init(testing.allocator);
    defer sessions.deinit();
    sessions.enable_test_utils = on;
    const session = try sessions.createSession();
    const path = try std.fmt.allocPrint(testing.allocator, "/session/{s}/execute/sync", .{session.id});
    defer testing.allocator.free(path);
    const result = try webdriver.commands.handleCommand(.{
        .allocator = testing.allocator,
        .sessions = &sessions,
        .method = .POST,
        .path = path,
        .body = "{\"script\":\"return typeof TestUtils;\",\"args\":[]}",
    });
    const body: []u8 = @constCast(result.body);
    defer testing.allocator.free(body);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, body, .{});
    defer parsed.deinit();
    const value = parsed.value.object.get("value") orelse return error.NoValue;
    return testing.allocator.dupe(u8, value.string);
}

test "a session of a server started without the switch has no TestUtils; with it, its page has TestUtils" {
    const off = try typeofTestUtils(false);
    defer testing.allocator.free(off);
    try testing.expectEqualStrings("undefined", off);
    const on = try typeofTestUtils(true);
    defer testing.allocator.free(on);
    try testing.expectEqualStrings("object", on);
}
