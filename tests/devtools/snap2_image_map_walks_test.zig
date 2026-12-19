//! GitHub #624: building the Accessibility domain's tree (getFullAXTree,
//! what chrome-devtools-mcp's take_snapshot reads) asks image-map questions
//! for every <area> - is it focusable (focus.isImageMapAreaFocusable: the
//! images whose map holds it), is it hidden (accessibility.imageForArea: its
//! image) - and for every <img usemap> - which areas are its children
//! (accessibility_tree findMap: its map). Each question walked the document
//! from its root, so on a page whose image map comes late the call cost areas
//! times nodes (100 areas after 10,000 paragraphs tripled it). The document's
//! image maps are one index at its tree version (dom.image_maps). This test
//! counts every image-map walk of the document (and the questions the index
//! answers) over one getFullAXTree, through the command a client sends - the
//! questions' real caller.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const dom = @import("dom");
const interfaces = @import("interfaces");
const browser_mod = @import("browser");
const Harness = @import("cdpd1_harness.zig").Harness;

/// The tab's document's image-map counts, read on the Browser's thread.
const Counts = struct {
    counts: dom.image_maps.Counts = .{},
    ok: bool = false,
    tab: u64 = 0,

    fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
        const self: *Counts = @ptrCast(@alignCast(ctx.?));
        const window = b.traversableWindow(self.tab) orelse return;
        const document = interfaces.Window.get_document(window) catch return;
        self.counts = dom.tree_ordered_map.imageMapCounts(document);
        self.ok = true;
    }

    fn of(h: *Harness) !dom.image_maps.Counts {
        var c: Counts = .{ .tab = h.tab };
        try h.host.call(&c, Counts.run);
        if (!c.ok) return error.NoCounters;
        return c.counts;
    }
};

/// 500 paragraphs, then an image and its map of 50 areas: the map comes
/// last, where a walk from the root to the image is longest.
const late_map_page = blk: {
    @setEvalBranchQuota(100_000);
    var body: []const u8 = "";
    for (0..500) |_| body = body ++ "<p>text</p>";
    body = body ++ "<img usemap='%23m' alt=m><map name=m>";
    for (0..50) |_| body = body ++ "<area href='%23a' alt='an area' shape=rect coords='0,0,1,1'>";
    break :blk "data:text/html,<!doctype html><title>areas</title><body>" ++ body ++ "</map>";
};

test "one Accessibility.getFullAXTree of a page with 50 areas walks the document at most once for its image maps" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(late_map_page);
    const before = try Counts.of(&h);
    const answer = try h.call("Accessibility.getFullAXTree", "{}");
    const after = try Counts.of(&h);
    // Every area is in the tree, a link named by its alt.
    const nodes = answer.object.get("nodes").?.array.items;
    var links: usize = 0;
    for (nodes) |node| {
        const role = node.object.get("role") orelse continue;
        if (std.mem.eql(u8, role.object.get("value").?.string, "link")) links += 1;
    }
    const walks = after.walks - before.walks;
    const lookups = after.lookups - before.lookups;
    if (links != 50 or walks > 1 or lookups < 50) std.debug.print("getFullAXTree, 50 areas: {d} links, {d} walks of the document for image maps, {d} questions the index answered\n", .{ links, walks, lookups });
    try testing.expectEqual(@as(usize, 50), links);
    // The index answered each area's questions (it engaged) ...
    try testing.expect(lookups >= 50);
    // ... from one walk of the document.
    try testing.expect(walks <= 1);
}
