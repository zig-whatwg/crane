//! GH #396, geolocation: a position request's platform Reply may complete
//! after its Browser ended (docs/platform-protocol.md section 4) - an
//! embedder's position source that answers after the page went. The late
//! completion must touch nothing of that Browser.
//!
//! The testing platform holds the request (`setGeolocationMode(.pending)`)
//! and the test takes its Reply (`takePendingGeolocationReply`).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const Browser = browser_mod.Browser;

/// Run `body` on a thread of its own: each test starts its own Browser, and a
/// test directory is one process (AGENTS.md "A test directory is one
/// executable").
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
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn browserPlatformOf(browser: *Browser) !*platform.BrowserPlatform {
    const realm = browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

const Completion = enum { deliver, drop };

fn completedAfterBrowserEnd(completion: Completion) !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html>", .{ .base_url = "https://example.test/" });
    const bp = try browserPlatformOf(browser);
    platform.adapter.setGeolocationPermission(bp, .granted);
    platform.adapter.setGeolocationMode(bp, .pending);

    const armed = try page.evaluateScriptToString(
        \\navigator.geolocation.getCurrentPosition(() => {}, () => {});
        \\'armed'
    , testing.allocator);
    defer testing.allocator.free(armed);
    try testing.expectEqualStrings("armed", armed);
    // The request reaches the platform from a task.
    var turns: usize = 0;
    while (platform.adapter.pendingGeolocationRequestCount(bp) == 0 and turns < 500) : (turns += 1) {
        _ = try browser.runEventLoopBlocking(10);
    }
    const reply = platform.adapter.takePendingGeolocationReply(bp) orelse return error.NoPendingRequest;

    browser_alive = false;
    browser.deinit();

    // The embedder's position source answers after the Browser ended.
    switch (completion) {
        .deliver => {
            const result: platform.PositionResult = .{ .error_code = .none, .latitude = 40.7128, .longitude = -74.006, .accuracy = 12.5 };
            reply.deliver(reply.context, &result);
        },
        .drop => reply.drop(reply.context),
    }
}

fn deliveredAfterBrowserEnd() !void {
    try completedAfterBrowserEnd(.deliver);
}

fn droppedAfterBrowserEnd() !void {
    try completedAfterBrowserEnd(.drop);
}

test "a position reply delivered after its Browser ended touches nothing of that Browser" {
    try onFreshThread(deliveredAfterBrowserEnd);
}

test "a position reply dropped after its Browser ended touches nothing of that Browser" {
    try onFreshThread(droppedAfterBrowserEnd);
}
