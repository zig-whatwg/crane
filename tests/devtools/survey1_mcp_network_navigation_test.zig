//! GH #306 item 8: list_network_requests after a navigation lists the new
//! document's requests only. A page stays the active document - and keeps
//! starting requests - until the next document commits, so between the
//! navigation's request and its commit the old document's requests come
//! after the navigation request. Chrome DevTools' network log keeps, at a
//! main-frame navigation, only the requests whose loader is the new main
//! frame's (devtools-frontend front_end/models/logs/NetworkLog.ts,
//! onMainFrameNavigated); the old document's requests stay with its own
//! navigation, listed with includePreservedRequests. Real-site shape: the
//! network list of a tab navigated from Airbnb to Reddit held Airbnb's
//! image requests.

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");
const Harness = @import("mcp1_harness.zig").Harness;
const nav_site = @import("survey1_nav_site.zig");

test "after a navigation, list_network_requests lists the new document's requests, not those the old document started while the navigation waited" {
    try listsTheNewDocumentsRequests(.{});
}

test "the old document's requests are kept apart even when the navigation's request reaches the site after another of them (GH #507)" {
    try listsTheNewDocumentsRequests(.{ .late_navigation = true });
}

fn listsTheNewDocumentsRequests(options: nav_site.Options) !void {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try nav_site.Site.start(h.gpa.allocator(), options);
    defer site.stop();
    const a = h.arena.allocator();
    const a_url = try site.url(a, "/a.html");
    const b_url = try site.url(a, "/b.html");

    var r = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{a_url}));
    try testing.expect(!r.is_error);
    // A's timer has started its first request (counted at the site).
    const started: give_up.Deadline = .default();
    while (site.hangs.load(.acquire) == 0) {
        try started.check("A's first image request");
        try h.settle(10);
    }

    // B answers once A, still the active document, has started
    // b_after_hangs requests while the navigation waited for it (the
    // site's `w` images, started after A's beforeunload).
    r = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{b_url}));
    try testing.expect(!r.is_error);

    // The list, once B's response is in it.
    const b_line = try std.fmt.allocPrint(a, " GET {s} [200]", .{b_url});
    const listed: give_up.Deadline = .default();
    while (true) {
        r = try h.tool("list_network_requests", "{\"pageId\":1}");
        if (std.mem.indexOf(u8, r.text, b_line) != null) break;
        try listed.check("B's response in list_network_requests");
        try h.settle(10);
    }
    var lines = std.mem.splitScalar(u8, r.text, '\n');
    try testing.expectEqualStrings("## Network requests", lines.next().?);
    _ = lines.next().?; // "Showing 1-N of N (Page 1 of 1)."
    var saw_b = false;
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, "/hang?") != null) {
            std.log.err("the old document's request is listed with the new document's: {s}\n{s}", .{ line, r.text });
            return error.TestUnexpectedResult;
        }
        if (std.mem.indexOf(u8, line, b_line) != null) saw_b = true;
    }
    try testing.expect(saw_b);

    // The old document's requests are not lost: they stay with A's
    // navigation, which the preserved list shows first.
    r = try h.tool("list_network_requests", "{\"pageId\":1,\"includePreservedRequests\":true}");
    const a_at = std.mem.indexOf(u8, r.text, try std.fmt.allocPrint(a, " GET {s} [200]", .{a_url})) orelse return error.TestUnexpectedResult;
    const b_at = std.mem.indexOf(u8, r.text, try std.fmt.allocPrint(a, " GET {s} [200]", .{b_url})) orelse return error.TestUnexpectedResult;
    const last_hang = std.mem.lastIndexOf(u8, r.text, "/hang?w") orelse return error.TestUnexpectedResult;
    try testing.expect(a_at < last_hang and last_hang < b_at);
}
