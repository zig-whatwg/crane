//! crane takes Chrome's switches (decision D2; lane cdpt): what
//! Puppeteer's launch passes (PUPPETEER_EXECUTABLE_PATH) and chromedriver's
//! (goog:chromeOptions.args) - remote debugging on a port or the pipe, the
//! allowed origins, the profile directory, --headless - and, with remote
//! debugging asked for, every other Chrome switch accepted and ignored.
//!
//! Written in the CDP phase (user directive 2026-11-21 5:48 PM ET: implement
//! now, run every test in one later pass) against the console's parser; the
//! console and crane shared it (tools/browser_cli.zig), and these moved to
//! crane's when the console was retired (lane norepl1, GitHub #549).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");

test "Puppeteer's command line: the switches crane needs, the rest ignored, the URL kept" {
    var bad: []const u8 = "";
    // puppeteer-core 25.11.0 ChromeLauncher's defaults, abridged.
    const options = try crane.parseOptions(&.{
        "--allow-pre-commit-input",
        "--disable-background-networking",
        "--disable-features=Translate,AcceptCHFrame",
        "--enable-automation",
        "--headless=new",
        "--hide-scrollbars",
        "--mute-audio",
        "--no-sandbox",
        "about:blank",
        "--remote-debugging-port=0",
        "--user-data-dir=/tmp/puppeteer_dev_profile-x",
    }, &bad);
    try testing.expect(options.remoteDebugging());
    try testing.expectEqual(@as(?u16, 0), options.remote_debugging_port);
    try testing.expect(options.headless);
    try testing.expectEqualStrings("/tmp/puppeteer_dev_profile-x", options.user_data_dir.?);
    try testing.expectEqualStrings("about:blank", options.url);
}

test "the pipe, the allowed origins, and a port that is no number" {
    var bad: []const u8 = "";
    const pipe = try crane.parseOptions(&.{ "--remote-debugging-pipe", "--remote-allow-origins=http://localhost:3000,*" }, &bad);
    try testing.expect(pipe.remote_debugging_pipe);
    try testing.expect(pipe.remote_debugging_port == null);
    try testing.expectEqualStrings("http://localhost:3000,*", pipe.remote_allow_origins.?);
    try testing.expectError(error.InvalidPort, crane.parseOptions(&.{"--remote-debugging-port=nine"}, &bad));
}

test "without remote debugging an unknown switch is still refused" {
    var bad: []const u8 = "";
    try testing.expectError(error.UnknownOption, crane.parseOptions(&.{"--no-sandbox"}, &bad));
    try testing.expectEqualStrings("--no-sandbox", bad);
}

// [ruling norepl1-1] Q2 (lane norepl1, GitHub #549): a Chrome launcher's
// command line - remote debugging asked for, no MCP switch (Puppeteer,
// Playwright, chromedriver) - is Chrome's, and Chrome opens no MCP
// listener: crane takes 9223 only when it is started as crane - bare, or
// with an MCP switch. Two launched cranes no longer contend for 9223.
test "a Chrome launch opens no MCP listener; bare crane keeps CDP and MCP; an MCP switch keeps MCP" {
    var bad: []const u8 = "";
    // Puppeteer's and Playwright's command lines.
    const port = try crane.parseOptions(&.{ "--headless=new", "--remote-debugging-port=0", "--user-data-dir=/tmp/p", "about:blank" }, &bad);
    try testing.expectEqual(@as(?u16, 0), port.remote_debugging_port);
    try testing.expectEqual(@as(?u16, null), port.mcp_port);
    const pipe = try crane.parseOptions(&.{ "--remote-debugging-pipe", "--no-startup-window" }, &bad);
    try testing.expectEqual(@as(?u16, null), pipe.mcp_port);
    // Bare crane: both listeners on their defaults.
    const bare = try crane.parseOptions(&.{}, &bad);
    try testing.expectEqual(@as(?u16, 9222), bare.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9223), bare.mcp_port);
    // A URL alone is no Chrome launch: both still.
    const url = try crane.parseOptions(&.{"https://example.com/"}, &bad);
    try testing.expectEqual(@as(?u16, 9223), url.mcp_port);
    // An MCP switch beside remote debugging: crane's own command line.
    const both = try crane.parseOptions(&.{ "--remote-debugging-port=9333", "--mcp-port=9444" }, &bad);
    try testing.expectEqual(@as(?u16, 9333), both.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9444), both.mcp_port);
    const mcp_off = try crane.parseOptions(&.{ "--remote-debugging-port=0", "--mcp-port=off" }, &bad);
    try testing.expectEqual(@as(?u16, null), mcp_off.mcp_port);
    // Any MCP switch says so - its host, its TLS, its token - not only its port.
    for ([_][]const u8{ "--mcp-host=127.0.0.1", "--mcp-tls", "--mcp-token-file=/tmp/t" }) |mcp_switch| {
        const named = try crane.parseOptions(&.{ "--remote-debugging-port=0", mcp_switch }, &bad);
        try testing.expectEqual(@as(?u16, 9223), named.mcp_port);
    }
    // Remote debugging turned off is no Chrome launch: MCP keeps its default.
    const cdp_off = try crane.parseOptions(&.{"--remote-debugging-port=off"}, &bad);
    try testing.expectEqual(@as(?u16, null), cdp_off.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9223), cdp_off.mcp_port);
}
