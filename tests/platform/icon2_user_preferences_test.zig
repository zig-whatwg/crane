//! userPreferences (docs/platform-protocol.md 6.10.4) answers the embedder's
//! BrowserOptions.preferences (3.1) on every platform: light, no-preference
//! and no forced colors when the embedder gives none, and never what the
//! operating system's appearance says (main's ruling icon2-1, 2026-11-29: no
//! OS reads; the darwin adapter read AppleInterfaceStyle and the linux one
//! GTK_THEME, 8701bfc69).
const std = @import("std");
const platform = @import("platform");
const testing = std.testing;

fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

test "userPreferences with no embedder preferences: light, no-preference, no forced colors" {
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser);
    const got = platform.userPreferences(browser);
    try testing.expectEqual(platform.ColorScheme.light, got.color_scheme);
    try testing.expectEqual(platform.ReducedMotion.no_preference, got.reduced_motion);
    try testing.expectEqual(platform.Contrast.no_preference, got.contrast);
    try testing.expectEqual(platform.ReducedTransparency.no_preference, got.reduced_transparency);
    try testing.expect(!got.forced_colors);
}

test "userPreferences answers the embedder's preferences, each Browser its own" {
    const dark = try platform.createBrowserPlatform(testing.allocator, &.{ .preferences = .{
        .color_scheme = .dark,
        .reduced_motion = .reduce,
        .contrast = .less,
        .reduced_transparency = .reduce,
        .forced_colors = true,
    } }, no_events);
    defer platform.destroyBrowserPlatform(dark);
    const light = try platform.createBrowserPlatform(testing.allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(light);

    const got = platform.userPreferences(dark);
    try testing.expectEqual(platform.ColorScheme.dark, got.color_scheme);
    try testing.expectEqual(platform.ReducedMotion.reduce, got.reduced_motion);
    try testing.expectEqual(platform.Contrast.less, got.contrast);
    try testing.expectEqual(platform.ReducedTransparency.reduce, got.reduced_transparency);
    try testing.expect(got.forced_colors);
    try testing.expectEqual(platform.ColorScheme.light, platform.userPreferences(light).color_scheme);
}
