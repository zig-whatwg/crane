//! GitHub #597: take_snapshot - Crane's MCP server's page snapshot, the
//! accessibility tree as chrome-devtools-mcp prints it - is built from the
//! Accessibility domain's getFullAXTree, whose walk reads the style of every
//! element it visits. Through the tool an agent calls (the reader's real
//! caller), one snapshot checks the active sheets once and resolves its
//! styles with the ancestor filter (treeread1_reader_style_test.zig counts
//! the CDP command itself).

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const dom = @import("dom");
const interfaces = @import("interfaces");
const browser_mod = @import("browser");
const Harness = @import("mcp1_harness.zig").Harness;

/// The engine's debug counters for the active tab's document, read on the
/// Browser's thread.
const Counts = struct {
    active_checks: usize = 0,
    rejections: usize = 0,
    ok: bool = false,

    fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
        const self: *Counts = @ptrCast(@alignCast(ctx.?));
        const window = b.traversableWindow(b.activeTab() orelse return) orelse return;
        const document = interfaces.Window.get_document(window) catch return;
        const engine = dom.style.engine.engineOf(document) orelse return;
        const rare = engine.rare orelse return;
        self.active_checks = rare.active_checks;
        self.rejections = rare.ancestor_filter_rejections;
        self.ok = true;
    }

    fn of(h: *Harness) !Counts {
        var c: Counts = .{};
        try h.host.call(&c, Counts.run);
        if (!c.ok) return error.NoCounters;
        return c;
    }
};

/// 200 items, the first inside a `.zz` (treeread1_reader_style_test.zig's
/// page): `.zz .item` is a candidate for each, matched only by the first.
/// The media query list gives the style engine its Rare state.
const items_url = blk: {
    @setEvalBranchQuota(100_000);
    var body: []const u8 = "<div class=zz><p><span class=item>x</span></p></div>";
    for (1..200) |_| body = body ++ "<div><p><span class=item>x</span></p></div>";
    break :blk "data:text/html,<!doctype html><head><style>.item { color: rgb(1, 2, 3) } .zz .item { color: rgb(9, 9, 9) }</style>" ++
        "<script>window.mql = matchMedia('all');</script></head><body>" ++ body ++ "</body>";
};

test "take_snapshot reads the page's styles through one reader: one check of the active sheets, the ancestor filter engaged" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const nav = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ items_url ++ "\"}");
    try testing.expect(!nav.is_error);
    const before = try Counts.of(&h);
    const snap = try h.tool("take_snapshot", "{\"pageId\":1}");
    try testing.expect(!snap.is_error);
    const after = try Counts.of(&h);
    const checks = after.active_checks - before.active_checks;
    const rejections = after.rejections - before.rejections;
    // Every item is in the snapshot, its text "x" named.
    try testing.expectEqual(@as(usize, 200), std.mem.count(u8, snap.text, "\"x\""));
    if (checks > 2 or rejections < 199) std.debug.print("take_snapshot: {d} checks of the active sheets, {d} candidates rejected\n", .{ checks, rejections });
    try testing.expect(checks <= 2);
    try testing.expect(rejections >= 199);
}
