//! A Browser's user preferences (Media Queries 5 section 12) are its
//! embedder's: BrowserConfig.preferences, or the C ABI's color_scheme, given
//! to the platform as BrowserOptions.preferences (docs/platform-protocol.md
//! 3.1, 6.10.4) - never read from the operating system. The default is light,
//! no-preference and no forced colors on every OS (main's ruling icon2-1,
//! 2026-11-29: deterministic, host-supplied, CDP overrides it). Headless
//! Chrome on Linux answers the same: its headless Ozone platform makes no
//! LinuxUiDelegate (ui/ozone/platform/headless/ozone_platform_headless.cc), so
//! no GTK theme is ever read (ui/linux/linux_ui_factory.cc GetLinuxUi). The
//! darwin and linux adapters read AppleInterfaceStyle and GTK_THEME before
//! (8701bfc69); that read is gone.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const capi = browser_mod.capi;

const preference_queries =
    \\[
    \\  matchMedia('(prefers-color-scheme: dark)').matches,
    \\  matchMedia('(prefers-reduced-motion: reduce)').matches,
    \\  matchMedia('(prefers-contrast: more)').matches,
    \\  matchMedia('(prefers-reduced-transparency: reduce)').matches,
    \\  matchMedia('(forced-colors: active)').matches,
    \\].join(',')
;

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn expectPreferences(browser: *Browser, expected: []const u8) !void {
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(preference_queries, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "a Browser's preferences are light, no-preference and no forced colors by default, whatever the OS says" {
    try onFreshThread(struct {
        fn run() !void {
            const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try expectPreferences(browser, "false,false,false,false,false");
        }
    }.run);
}

test "BrowserConfig.preferences is what the media queries answer" {
    try onFreshThread(struct {
        fn run() !void {
            const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .preferences = .{
                .color_scheme = .dark,
                .reduced_motion = .reduce,
                .contrast = .more,
                .reduced_transparency = .reduce,
                .forced_colors = true,
            } });
            defer browser.deinit();
            try expectPreferences(browser, "true,true,true,true,true");
        }
    }.run);
}

fn evaluateDark(handle: ?*capi.Handle) ![]const u8 {
    var tab: u64 = 0;
    try testing.expectEqual(capi.Status.ok, capi.crane_tab_create(handle, null, false, &tab));
    const source = "matchMedia('(prefers-color-scheme: dark)').matches";
    var result: capi.EvaluateResult = .{};
    try testing.expectEqual(capi.Status.ok, capi.crane_tab_evaluate(handle, tab, source.ptr, source.len, 0, &result));
    defer capi.crane_evaluate_result_free(&result);
    if (std.mem.eql(u8, std.mem.span(result.json.?), "{\"type\":\"boolean\",\"value\":true}")) return "dark";
    if (std.mem.eql(u8, std.mem.span(result.json.?), "{\"type\":\"boolean\",\"value\":false}")) return "light";
    return error.UnexpectedResult;
}

test "a C embedder supplies the color scheme; an older options struct keeps light" {
    try testing.expectEqual(capi.Status.ok, capi.crane_process_init(null));
    {
        const options: capi.BrowserOptions = .{ .struct_size = @sizeOf(capi.BrowserOptions), .color_scheme = @backingInt(capi.ColorScheme.dark) };
        var handle: ?*capi.Handle = null;
        try testing.expectEqual(capi.Status.ok, capi.crane_browser_create(&options, &handle));
        defer capi.crane_browser_destroy(handle);
        try testing.expectEqualStrings("dark", try evaluateDark(handle));
    }
    {
        // The struct as it was before color_scheme: up to focus_mode.
        const options: capi.BrowserOptions = .{ .struct_size = @offsetOf(capi.BrowserOptions, "color_scheme"), .color_scheme = @backingInt(capi.ColorScheme.dark) };
        var handle: ?*capi.Handle = null;
        try testing.expectEqual(capi.Status.ok, capi.crane_browser_create(&options, &handle));
        defer capi.crane_browser_destroy(handle);
        try testing.expectEqualStrings("light", try evaluateDark(handle));
    }
    {
        const options: capi.BrowserOptions = .{ .struct_size = @sizeOf(capi.BrowserOptions), .color_scheme = 7 };
        var handle: ?*capi.Handle = null;
        try testing.expectEqual(capi.Status.invalid_argument, capi.crane_browser_create(&options, &handle));
    }
}
