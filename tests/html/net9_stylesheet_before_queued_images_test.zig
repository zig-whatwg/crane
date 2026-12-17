//! A page's stylesheet is not held behind the images it queued earlier for
//! the same host (GH #561). With the host's six HTTP/1.1 connections held by
//! the page's first six images, its next images wait for one; a stylesheet
//! asked for after them waits too, and the first connection that frees is
//! the stylesheet's: a release hands it to the destination's most urgent
//! waiter, the oldest of its urgency (network_context.ConnectionSlots;
//! Chromium's socket pool and Gecko's pending queue keep the same order).
//! A stylesheet is HIGHEST (RFC 9218 urgency 0), an image LOWEST (3):
//! load_priority.compute, Fetch "fetch" step 15's internal priority.
//!
//! Every request is held at the server until the test releases its route,
//! so exactly one request can reach the server when one image is let go:
//! the test reads WHICH one from the server's counts. The signals are the
//! server's counts and the Browser's count of transfers waiting for a slot,
//! never a clock; a wait gives up only at give_up's limit, which turns a
//! hang into a failure.
const std = @import("std");
const Browser = @import("browser").Browser;
const fetch = @import("fetch");
const give_up = @import("give_up");
const http = @import("module1_http_server.zig");

const six = fetch.network.network_context.max_connections_per_host;

const held_images = [six][]const u8{ "/h1.png", "/h2.png", "/h3.png", "/h4.png", "/h5.png", "/h6.png" };
const late_images = [_][]const u8{ "/late1.png", "/late2.png", "/late3.png" };
const stylesheet = "/style.css";

const routes = blk: {
    var all: [held_images.len + late_images.len + 1]http.Route = undefined;
    for (held_images, 0..) |path, i| all[i] = .{ .path = path, .content_type = "image/png", .body = "not a png", .held = true };
    for (late_images, 0..) |path, i| all[held_images.len + i] = .{ .path = path, .content_type = "image/png", .body = "not a png", .held = true };
    all[all.len - 1] = .{ .path = stylesheet, .content_type = "text/css", .body = "p { color: green }", .held = true };
    break :blk all;
};

const page_url = "http://net9.test/page.html";

/// The page: its first six images, each held at the server.
const page = "<!doctype html><head></head><body>" ++
    "<img src='/h1.png'><img src='/h2.png'><img src='/h3.png'>" ++
    "<img src='/h4.png'><img src='/h5.png'><img src='/h6.png'>";

fn run(browser: *Browser, source: []const u8) !void {
    const current = browser.current_context orelse return error.NoPage;
    const result = try current.evaluateScriptToString(source, browser.allocator);
    browser.allocator.free(result);
}

fn arrived(server: *const http.Server, paths: []const []const u8) u32 {
    var n: u32 = 0;
    for (paths) |path| n += server.count(path);
    return n;
}

/// Turn the Browser's event loop until `done` holds, or give up.
fn turnUntil(browser: *Browser, context: anytype, comptime done: fn (@TypeOf(context)) bool) !void {
    const deadline = give_up.Deadline.default();
    while (!done(context)) {
        if (deadline.expired()) return error.GaveUp;
        _ = try browser.runEventLoopBlocking(5);
    }
}

const Rig = struct {
    server: *http.Server,
    network: *fetch.network.NetworkContext,

    fn heldArrived(self: Rig) bool {
        return arrived(self.server, &held_images) == six;
    }
    fn twoWait(self: Rig) bool {
        return self.network.waitingForConnectionSlot() == 2;
    }
    fn fourWait(self: Rig) bool {
        return self.network.waitingForConnectionSlot() == 4;
    }
    fn oneMoreArrived(self: Rig) bool {
        return arrived(self.server, &late_images) + self.server.count(stylesheet) >= 1;
    }
};

test "a stylesheet asked for after the images a page queued for its host is handed the first connection that frees (GH #561)" {
    const server = try http.Server.start(std.testing.allocator, &routes);
    defer server.stop();
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const browser = try Browser.init(std.testing.allocator, .{
        .snapshot_path = "",
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const current = browser.current_context orelse return error.NoPage;
    const network = browser.scope.existing(fetch.network.NetworkContext) orelse return error.NoNetwork;
    const rig: Rig = .{ .server = server, .network = network };

    // The six images hold the host's six connections.
    try current.loadHTML(page, .{ .base_url = page_url });
    try turnUntil(browser, rig, Rig.heldArrived);
    // Two more images wait for one...
    try run(browser, "for (const n of [1, 2]) { const img = new Image(); img.src = '/late' + n + '.png'; document.body.append(img); }");
    try turnUntil(browser, rig, Rig.twoWait);
    // ...then a stylesheet, then a third image.
    try run(browser,
        \\const link = document.createElement('link');
        \\link.rel = 'stylesheet';
        \\link.href = '/style.css';
        \\document.head.append(link);
        \\const img = new Image();
        \\img.src = '/late3.png';
        \\document.body.append(img);
    );
    try turnUntil(browser, rig, Rig.fourWait);
    try std.testing.expectEqual(@as(u32, 0), arrived(server, &late_images) + server.count(stylesheet));

    // One image ends: one connection frees, and the one request it carries
    // is the stylesheet's - in arrival order it was the first late image's.
    server.release(held_images[0]);
    try turnUntil(browser, rig, Rig.oneMoreArrived);
    try std.testing.expectEqual(@as(u32, 1), server.count(stylesheet));
    try std.testing.expectEqual(@as(u32, 0), arrived(server, &late_images));
    try std.testing.expectEqual(@as(usize, 3), network.waitingForConnectionSlot());
}
