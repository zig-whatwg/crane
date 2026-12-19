//! GitHub #624, its parsing half: an <img usemap> names its map by HTML's
//! "rules for parsing a hash-name reference" (2.3.9) - what follows the
//! first "#", untrimmed, when that is not empty - which Chrome and Safari
//! pass in every case of WPT's hash-name-reference.html (168 of 168 on the
//! stable runs of 2026-12-18) and which the three engines' accessibility
//! trees use for an image's map (Blink TreeScope::GetImageMap, WebKit
//! TreeScope::getImageMap, Gecko nsImageFrame::GetImageMap ->
//! nsImageLoadingContent::FindImageMap). The Accessibility domain's tree
//! gives an image its map's areas as children (AXImageMapLink); it parsed
//! the usemap its own way (whitespace trimmed, "#" first), unlike focus,
//! the hit test and the spec. One parser now: dom.image_maps.hashName.

const std = @import("std");
const testing = std.testing;
const Harness = @import("cdpd1_harness.zig").Harness;

/// Five images, each with a map of one area (named A to E): usemap
/// "page.html#m1" (text before the "#"), "# " (a map named " "), "#m3 "
/// (no map is named "m3 ": its map is "m3"), "m4" (no "#"), " #m5" (a space
/// before the "#").
const page = "data:text/html,<!doctype html><title>usemaps</title><body>" ++
    "<img usemap='page.html%23m1' alt=one><map name=m1><area href='%23a' alt=A></map>" ++
    "<img usemap='%23 ' alt=two><map name=' '><area href='%23b' alt=B></map>" ++
    "<img usemap='%23m3 ' alt=three><map name=m3><area href='%23c' alt=C></map>" ++
    "<img usemap='m4' alt=four><map name=m4><area href='%23d' alt=D></map>" ++
    "<img usemap=' %23m5' alt=five><map name=m5><area href='%23e' alt=E></map>";

test "getFullAXTree gives an image its map's areas by the spec's hash-name rule: text before the '#' and an untrimmed name" {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    const answer = try h.call("Accessibility.getFullAXTree", "{}");
    var names: std.ArrayList(u8) = .empty;
    defer names.deinit(testing.allocator);
    for (answer.object.get("nodes").?.array.items) |node| {
        const role = node.object.get("role") orelse continue;
        if (!std.mem.eql(u8, role.object.get("value").?.string, "link")) continue;
        const name = node.object.get("name") orelse continue;
        try names.print(testing.allocator, "{s};", .{name.object.get("value").?.string});
    }
    // A ("page.html#m1"), B ("# ") and E (" #m5"); not C ("#m3 " names
    // "m3 ") or D (no "#").
    try testing.expectEqualStrings("A;B;E;", names.items);
}
