//! GitHub #597: the whole-tree readers a DevTools client calls - the
//! Accessibility domain's tree (getFullAXTree: what chrome-devtools-mcp's
//! take_snapshot reads), the rendered text innerText walks, and
//! DOMSnapshot.captureSnapshot's computed styles - read the style of every
//! element they visit, several times each. In a document with no animations
//! no style update runs before them, so a read is that element's first
//! resolution, and each read paid its own setup: the active sheets checked
//! again (`ensureActive`), the registered properties looked up, and the
//! element's flat-tree lineage walked from the root (GitHub #557, lesson
//! performance-a-whole-tree-read-of-style-pays-a-cascade-and-a-setup-per-element.md).
//!
//! Each reader now reads through one dom.style.engine.TreeStyleReader for
//! its walk: the inputs prepared once, each read started below the nearest
//! ancestor it read, and every resolution matched with the ancestor filter.
//! These tests count what one call moves, in the engine's debug counters
//! (Rare: `active_checks`, `style_reads`, `lineage_entries`,
//! `ancestor_filter_rejections`), through the command a client sends - the
//! reader's real caller.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const dom = @import("dom");
const interfaces = @import("interfaces");
const browser_mod = @import("browser");
const Harness = @import("cdpd1_harness.zig").Harness;

/// The engine's debug counters for the tab's document, read on the
/// Browser's thread.
const Counts = struct {
    active_checks: usize = 0,
    reads: usize = 0,
    lineage_entries: usize = 0,
    rejections: usize = 0,
    ok: bool = false,
    tab: u64 = 0,

    fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
        const self: *Counts = @ptrCast(@alignCast(ctx.?));
        const window = b.traversableWindow(self.tab) orelse return;
        const document = interfaces.Window.get_document(window) catch return;
        const engine = dom.style.engine.engineOf(document) orelse return;
        const rare = engine.rare orelse return;
        self.active_checks = rare.active_checks;
        self.reads = rare.style_reads;
        self.lineage_entries = rare.lineage_entries;
        self.rejections = rare.ancestor_filter_rejections;
        self.ok = true;
    }

    fn of(h: *Harness) !Counts {
        var c: Counts = .{ .tab = h.tab };
        try h.host.call(&c, Counts.run);
        if (!c.ok) return error.NoCounters;
        return c;
    }
};

/// A command a client sends that walks the whole document.
const Reader = struct {
    name: []const u8,
    method: []const u8,
    params: []const u8,
};

const ax_tree: Reader = .{ .name = "Accessibility.getFullAXTree", .method = "Accessibility.getFullAXTree", .params = "{}" };
const inner_text: Reader = .{ .name = "innerText", .method = "Runtime.evaluate", .params = "{\"expression\":\"document.body.innerText.length\",\"returnByValue\":true}" };
const dom_snapshot: Reader = .{ .name = "DOMSnapshot.captureSnapshot", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[\"color\",\"display\"]}" };

/// The media query list gives the document's style engine its Rare state,
/// where the debug counters live.
const rare_state = "<script>window.mql = matchMedia('all');</script>";

/// 200 items, the first inside a `.zz`: `.zz .item` is a candidate for each
/// and matches only the first, so a walk that resolves the items with the
/// ancestor filter rejects it at least 199 times; one that matches it
/// unfiltered rejects it none. No transition or animation: nothing runs a
/// style update, so the walk's reads are the items' first resolutions.
const items_page = blk: {
    @setEvalBranchQuota(100_000);
    var body: []const u8 = "<div class=zz><p><span class=item>x</span></p></div>";
    for (1..200) |_| body = body ++ "<div><p><span class=item>x</span></p></div>";
    break :blk "data:text/html,<!doctype html><head><style>.item { color: rgb(1, 2, 3) } .zz .item { color: rgb(9, 9, 9) }</style>" ++
        rare_state ++ "</head><body>" ++ body ++ "</body>";
};

/// `depth` nested divs, 200 copies of `item` in the innermost.
fn nestedPage(comptime depth: usize, comptime item: []const u8) []const u8 {
    comptime {
        @setEvalBranchQuota(400_000);
        var open: []const u8 = "";
        var close: []const u8 = "";
        for (0..depth) |_| {
            open = open ++ "<div>";
            close = close ++ "</div>";
        }
        var items: []const u8 = "";
        for (0..200) |_| items = items ++ item ++ " ";
        return "data:text/html,<!doctype html><head><style>.item { color: rgb(1, 2, 3) }</style>" ++
            rare_state ++ "</head><body>" ++ open ++ items ++ close ++ "</body>";
    }
}

/// From the root, each span's lineage is 43 entries.
const deep_page = nestedPage(40, "<span class=item>x</span>");

/// The counters' moves over one call of `reader` on `page`.
fn moved(reader: Reader, page: []const u8) !Counts {
    var h: Harness = undefined;
    try h.init(testing.allocator);
    defer h.deinit();
    try h.load(page);
    const before = try Counts.of(&h);
    _ = try h.call(reader.method, reader.params);
    const after = try Counts.of(&h);
    return .{
        .active_checks = after.active_checks - before.active_checks,
        .reads = after.reads - before.reads,
        .lineage_entries = after.lineage_entries - before.lineage_entries,
        .rejections = after.rejections - before.rejections,
    };
}

fn expectOneCheck(reader: Reader) !void {
    const got = try moved(reader, items_page);
    if (got.active_checks > 2) std.debug.print("{s}: {d} checks of the active sheets\n", .{ reader.name, got.active_checks });
    // About 600 elements read, most several times: one check, when the
    // walk's reader prepares.
    try testing.expect(got.active_checks <= 2);
}

fn expectFiltered(reader: Reader) !void {
    const got = try moved(reader, items_page);
    if (got.rejections < 199) std.debug.print("{s}: the ancestor filter rejected {d} candidates\n", .{ reader.name, got.rejections });
    try testing.expect(got.rejections >= 199);
}

fn expectLineageBounded(reader: Reader) !void {
    const got = try moved(reader, deep_page);
    // Started below the nearest ancestor read, a read walks one entry or
    // two; from the root, a span's read walks 43.
    if (got.lineage_entries > 2 * got.reads) std.debug.print("{s}: {d} lineage entries for {d} reads\n", .{ reader.name, got.lineage_entries, got.reads });
    try testing.expect(got.reads > 200);
    try testing.expect(got.lineage_entries <= 2 * got.reads);
}

test "Accessibility.getFullAXTree checks the active sheets once, not once per style it reads" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectOneCheck(ax_tree);
}

test "Accessibility.getFullAXTree resolves the styles it reads with the ancestor filter" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectFiltered(ax_tree);
}

test "Accessibility.getFullAXTree walks each read's lineage from the nearest ancestor it read" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectLineageBounded(ax_tree);
}

test "innerText checks the active sheets once, not once per element" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectOneCheck(inner_text);
}

test "innerText resolves the styles it reads with the ancestor filter" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectFiltered(inner_text);
}

test "innerText walks each read's lineage from the nearest ancestor it read" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectLineageBounded(inner_text);
}

test "DOMSnapshot.captureSnapshot checks the active sheets once, not once per element" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectOneCheck(dom_snapshot);
}

test "DOMSnapshot.captureSnapshot resolves the styles it reads with the ancestor filter" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectFiltered(dom_snapshot);
}

test "DOMSnapshot.captureSnapshot walks each read's lineage from the nearest ancestor it read" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    try expectLineageBounded(dom_snapshot);
}

// The accessibility tree's READS, not only their cost: AccName's hidden
// check (dom/accessibility.zig displayHidden) read the style of every
// ancestor of the node it checked, for every check, so the tree's reads grew
// with depth times elements - 65% of them on a 21,000-element article. One
// read answers it now (dom.style.engine.displayNoneInFlatTree): the
// ancestors' cached styles are current after the node's own read.

test "Accessibility.getFullAXTree's reads do not grow with the tree's depth" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    // Buttons, named from their contents: each name checks whether the
    // button and its span are hidden. (An ignored span is never named.)
    const button = "<button><span class=item>x</span></button>";
    const shallow = try moved(ax_tree, comptime nestedPage(4, button));
    const deep = try moved(ax_tree, comptime nestedPage(40, button));
    // 36 more divs beside 200 buttons and their spans, each with its own
    // reads: under 1.2 times. A read per ancestor per check is about three
    // times.
    if (deep.reads * 2 > shallow.reads * 3) std.debug.print("getFullAXTree: {d} reads 4 deep, {d} reads 40 deep\n", .{ shallow.reads, deep.reads });
    try testing.expect(deep.reads * 2 <= shallow.reads * 3);
}
