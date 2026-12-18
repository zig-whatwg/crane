//! crane honours Chrome's --disable-back-forward-cache (GitHub #591, lane
//! bfm1): with it, the Browser keeps no page in its back/forward cache - a
//! traversal back loads the page again (pageshow persisted false) and its not
//! restored reasons say "masked", as Chrome reports a cache its command line
//! disabled (back_forward_cache_can_store_document_result.cc,
//! kBackForwardCacheDisabledByCommandLine). Crane accepted the switch and
//! ignored it on a Chrome launcher's command line, and refused it on its own.
//!
//! Chrome reads it process-wide (content/common/content_navigation_policy.cc,
//! IsBackForwardCacheDisabledByCommandLine), so it holds for every Browser
//! the command line makes: the default one and every browser context's - the
//! Browsers CDP's Target.createBrowserContext and MCP's isolated contexts
//! make from the server's context_config, which is the same BrowserConfig
//! (browser_cli.browserConfigWith). Playwright launches Chrome with it.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");

const Config = @TypeOf(crane.browser_cli.browserConfig(.{}, null));

test "--disable-back-forward-cache: every mode takes it, and the Browser it makes keeps no page" {
    var bad: []const u8 = "";
    const cases = [_][]const []const u8{
        // crane's own command line.
        &.{"--disable-back-forward-cache"},
        &.{ "--disable-back-forward-cache", "https://example.com/" },
        // A Chrome launcher's: Playwright's, Puppeteer's, chromedriver's.
        &.{ "--headless=new", "--remote-debugging-port=0", "--disable-back-forward-cache", "about:blank" },
        &.{ "--remote-debugging-pipe", "--no-startup-window", "--disable-back-forward-cache" },
        // MCP's, isolated or on a port.
        &.{ "--mcp", "--isolated", "--disable-back-forward-cache" },
        &.{ "--mcp-port=0", "--disable-back-forward-cache" },
        // A dump's.
        &.{ "--dump-dom", "--disable-back-forward-cache", "https://example.com/" },
    };
    for (cases) |args| {
        const options = crane.parseOptions(args, &bad) catch |err| {
            std.debug.print("{any}: {t} at {s}\n", .{ args, err, bad });
            return err;
        };
        const config = crane.browser_cli.browserConfig(options, null);
        try testing.expectEqual(@as(usize, 0), config.back_forward_cache_size);
    }
}

test "without --disable-back-forward-cache the Browser keeps the default cache: 8 pages for 600 s" {
    var bad: []const u8 = "";
    const defaults: Config = .{};
    const options = try crane.parseOptions(&.{}, &bad);
    const config = crane.browser_cli.browserConfig(options, null);
    try testing.expectEqual(defaults.back_forward_cache_size, config.back_forward_cache_size);
    try testing.expectEqual(defaults.back_forward_cache_ttl_seconds, config.back_forward_cache_ttl_seconds);
    try testing.expectEqual(@as(usize, 8), config.back_forward_cache_size);
}

test "--help lists --disable-back-forward-cache" {
    try testing.expect(std.mem.indexOf(u8, crane.usage, "--disable-back-forward-cache") != null);
}
