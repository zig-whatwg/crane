//! Fetch "determine the network partition key": a request's client carries
//! its environment's top-level site (HTML "obtain a site" of the top-level
//! origin), which keys the per-Browser CORS-preflight cache and authentication
//! entries (Codex row 44, ANSWER Q4). A Window's is its top-level window's
//! origin's site; a frame's is its top's, not its own. An opaque top-level
//! origin is its own site (HTML "obtain a site" step 1), so its requests carry
//! a key unique to that origin, which no other page's and no client-less
//! request's is (GitHub #627, [ruling opq1-1]); before, it had none.
//!
//! Before, nothing filled `RequestClient.top_level_site`, so every request's
//! key was null and both stores were bypassed for every request.

const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const dom = @import("dom");

fn siteOfPage(html: []const u8, url: []const u8, frame_script: ?[]const u8) !?[]u8 {
    const sites = try sitesOfPage(html, url, frame_script);
    if (sites.top) |site| testing.allocator.free(site);
    return sites.client;
}

/// The page's top-level window's request client site, and the requested
/// client's (the frame's, when `frame_script` names one): both OWNED.
fn sitesOfPage(html: []const u8, url: []const u8, frame_script: ?[]const u8) !struct { top: ?[]u8, client: ?[]u8 } {
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(html, .{ .base_url = url });
    _ = try browser.runEventLoopBlocking(50);
    const window = page.window_instance orelse return error.NoWindow;
    const global = if (frame_script) |script| blk: {
        // The frame's window, as script reaches it.
        const result = try page.evaluateScriptToString(script, testing.allocator);
        defer testing.allocator.free(result);
        try testing.expectEqualStrings("ok", result);
        const context = dom.browser_state.browsingContextOf(window) orelse return error.NoContext;
        if (context.children.items.len == 0) return error.NoFrames;
        const frame = context.children.items[0].getActiveWindow() orelse return error.NoFrameWindow;
        break :blk @as(*@import("runtime").Instance, @ptrCast(@alignCast(frame)));
    } else window;
    const top = try clientSite(window);
    errdefer if (top) |site| testing.allocator.free(site);
    return .{ .top = top, .client = try clientSite(global) };
}

/// `global`'s request client's top-level site, OWNED; null for none.
fn clientSite(global: *@import("runtime").Instance) !?[]u8 {
    var client = try dom.global_settings.requestClient(global);
    defer client.deinit();
    const site = client.request.top_level_site orelse return null;
    return try testing.allocator.dupe(u8, site);
}

test "a top-level window's requests carry its origin's site, not its origin" {
    const site = (try siteOfPage("<!doctype html><body>", "http://sub.inst.test:8000/p.html", null)) orelse return error.NoSite;
    defer testing.allocator.free(site);
    try testing.expectEqualStrings("http://inst.test", site);
}

test "an opaque top-level origin is its own site: its requests carry a key unique to that origin" {
    const first = (try siteOfPage("<!doctype html><body>", "data:text/html,x", null)) orelse return error.NoSite;
    defer testing.allocator.free(first);
    const second = (try siteOfPage("<!doctype html><body>", "data:text/html,x", null)) orelse return error.NoSite;
    defer testing.allocator.free(second);
    // Not the bare serialization "null", which every opaque origin shares,
    // and never a tuple site ("scheme://host").
    try testing.expect(!std.mem.eql(u8, first, "null"));
    try testing.expect(std.mem.indexOf(u8, first, "://") == null);
    // Another opaque origin - another page at the same URL - has another.
    try testing.expect(!std.mem.eql(u8, first, second));
}

test "a frame of an opaque top-level page carries that page's own key" {
    const sites = try sitesOfPage(
        "<!doctype html><body><iframe></iframe>",
        "data:text/html,x",
        "frames.length === 1 ? 'ok' : 'no frame'",
    );
    const top = sites.top orelse return error.NoSite;
    defer testing.allocator.free(top);
    const frame = sites.client orelse return error.NoSite;
    defer testing.allocator.free(frame);
    try testing.expect(!std.mem.eql(u8, top, "null"));
    try testing.expectEqualStrings(top, frame);
}

test "a frame's requests carry its top-level window's site" {
    const site = (try siteOfPage(
        "<!doctype html><body><iframe></iframe>",
        "http://www.top.test:8000/p.html",
        "frames.length === 1 ? 'ok' : 'no frame'",
    )) orelse return error.NoSite;
    defer testing.allocator.free(site);
    try testing.expectEqualStrings("http://top.test", site);
}
