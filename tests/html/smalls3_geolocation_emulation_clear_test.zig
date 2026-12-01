//! Geolocation 12 "set emulated position data" step 3.2: setting it - to
//! null too - is "a significant change" for every watch's "wait for a
//! significant change of geographic position" (lane smalls3 item 5c, ruling
//! smalls3-7). A watch whose emulated position is cleared acquires the
//! position again, from the platform: Chromium does the same
//! (services/device/geolocation/geolocation_impl.cc GeolocationImpl::
//! ClearOverride listens to the provider again, whose next update reaches
//! the watch).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const Browser = browser_mod.Browser;

fn evaluateString(browser: *Browser, script: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(script, testing.allocator);
}

/// Spin the event loop until `condition_js` evaluates to `"true"` (up to 5 s).
fn spinUntil(browser: *Browser, condition_js: []const u8) !void {
    for (0..500) |_| {
        _ = try browser.runEventLoopBlocking(10);
        const done = try evaluateString(browser, condition_js);
        defer testing.allocator.free(done);
        if (std.mem.eql(u8, done, "true")) return;
    }
    return error.TimedOutWaitingForCondition;
}

test "clearing the emulated position is a significant change: a watch acquires the platform's position" {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML("<!doctype html>", .{ .base_url = "https://example.test/" });

    const realm = browser.getRealm() orelse return error.NoRealm;
    const bp = html.platform_state.of(realm) orelse return error.NoBrowserPlatform;
    platform.adapter.setGeolocationPermission(bp, .granted);
    platform.adapter.setGeolocationMode(bp, .{ .fixed = .{
        .error_code = .none,
        .latitude = 10.0,
        .longitude = 20.0,
        .accuracy = 15.0,
    } });
    const bc = browser.current_context.?.browsing_context.?;
    html.geolocation.setEmulatedPositionData(bc, 7, .{ .coordinates = .{
        .latitude = 52.5,
        .longitude = 13.4,
        .accuracy = 1.0,
    } });

    const armed = try evaluateString(browser,
        \\globalThis.clearLog = [];
        \\navigator.geolocation.watchPosition(
        \\  (p) => globalThis.clearLog.push(p.coords.latitude + ',' + p.coords.longitude),
        \\  (e) => globalThis.clearLog.push('e:' + e.code)
        \\);
        \\'armed'
    );
    defer testing.allocator.free(armed);
    try spinUntil(browser, "String(globalThis.clearLog.length >= 1)");

    // Step 3.2: null is set too, and is a significant change.
    html.geolocation.setEmulatedPositionData(bc, 7, null);
    try spinUntil(browser, "String(globalThis.clearLog.length >= 2)");

    const out = try evaluateString(browser, "globalThis.clearLog.join('|')");
    defer testing.allocator.free(out);
    try testing.expectEqualStrings("52.5,13.4|10,20", out);
}
