//! crane's --enable-test-utils (GitHub #601, lane tu1): the run-time switch
//! that exposes the TestUtils Standard's TestUtils namespace - off unless it
//! is given, as the Standard's section 3 asks of a shipping configuration.
//!
//! It is a launch option of the Browser, as Chrome's --js-flags=--expose-gc
//! (V8's expose_gc, default false; Chromium's run_wpt_tests passes it,
//! blinkpy/wpt_tests/product.py) and Gecko's pref
//! dom.testing.testutils.enabled (default false; true in its WPT profile)
//! are. Every Browser the command line makes takes it: the default one, each
//! renderer of the default context and its Profile (defaultProfile), and the
//! Browsers CDP's Target.createBrowserContext and MCP make from the same
//! BrowserConfig (browser_cli.browserConfigWith).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");

const Config = @TypeOf(crane.browser_cli.browserConfig(.{}, null));

test "--enable-test-utils: every mode takes it, and the Browser it makes has the switch on" {
    var bad: []const u8 = "";
    const cases = [_][]const []const u8{
        // crane's own command line.
        &.{"--enable-test-utils"},
        &.{ "--enable-test-utils", "https://example.com/" },
        // A Chrome launcher's.
        &.{ "--headless=new", "--remote-debugging-port=0", "--enable-test-utils", "about:blank" },
        &.{ "--remote-debugging-pipe", "--no-startup-window", "--enable-test-utils" },
        // MCP's, isolated or on a port.
        &.{ "--mcp", "--isolated", "--enable-test-utils" },
        &.{ "--mcp-port=0", "--enable-test-utils" },
        // A dump's.
        &.{ "--dump-dom", "--enable-test-utils", "https://example.com/" },
    };
    for (cases) |args| {
        const options = crane.parseOptions(args, &bad) catch |err| {
            std.debug.print("{any}: {t} at {s}\n", .{ args, err, bad });
            return err;
        };
        const config = crane.browser_cli.browserConfig(options, null);
        try testing.expect(config.enable_test_utils);
    }
}

test "without --enable-test-utils the Browser has the switch off, as a BrowserConfig nobody set" {
    var bad: []const u8 = "";
    const defaults: Config = .{};
    try testing.expect(!defaults.enable_test_utils);
    const options = try crane.parseOptions(&.{}, &bad);
    try testing.expect(!crane.browser_cli.browserConfig(options, null).enable_test_utils);
}

test "the default context's Profile takes the switch the command line gives its Browsers" {
    var bad: []const u8 = "";
    inline for (.{ false, true }) |on| {
        const args: []const []const u8 = if (on) &.{ "--renderer-process-limit=2", "--enable-test-utils" } else &.{"--renderer-process-limit=2"};
        const options = try crane.parseOptions(args, &bad);
        const profile = (try crane.browser_cli.defaultProfile(testing.allocator, options)) orelse return error.NoProfile;
        defer profile.release();
        try testing.expectEqual(on, profile.scope.test_utils);
        try testing.expectEqual(on, crane.browser_cli.browserConfigWith(options, null, profile).enable_test_utils);
    }
}

test "--help lists --enable-test-utils" {
    try testing.expect(std.mem.indexOf(u8, crane.usage, "--enable-test-utils") != null);
}
