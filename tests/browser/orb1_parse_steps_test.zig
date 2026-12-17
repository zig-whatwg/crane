//! Fetch's opaque-response-safelist check parses a body with the agent's
//! engine (whatwg/fetch#1755 step 15; GitHub #569, [ruling orb1-14]): the
//! process start installs the parse steps (browser/process.zig installHooks,
//! dom.agent_fetches), so a Browser made the way crane and the WPT runner
//! make one - Browser.init, which starts the process - never takes the
//! check's no-parser fallback.
const std = @import("std");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;

test "orb1: a Browser made as crane makes one has the engine as ORB's parser" {
    const browser = try Browser.init(std.testing.allocator, .{});
    defer browser.deinit();
    try std.testing.expect(browser_mod.process.hasOpaqueResponseParser());
}

test "orb1: ORB's parser streams - a body is parsed as it arrives, so one that never ends is still answered ([ruling orb1-17])" {
    const browser = try Browser.init(std.testing.allocator, .{});
    defer browser.deinit();
    try std.testing.expect(browser_mod.process.hasStreamingOpaqueResponseParser());
}
