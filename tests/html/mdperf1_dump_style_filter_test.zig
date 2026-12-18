//! GitHub #557: the HTML engine's dumps read computed style for the
//! elements they walk - the Markdown dump for each one it visits, fit mode's
//! scoring for the whole tree, the link dump for each link - and in a
//! document with no animations no style update has run before them, so each
//! read is that element's first resolution. Resolved one by one with no
//! ancestor filter (dom.style.ancestor_filter, Blink's SelectorFilter), every
//! descendant-combinator rule whose rightmost compound matches an element was
//! matched by walking its ancestors: 87% of the Markdown dump of a 113 KB
//! documentation page (7,251 elements) was style resolution, its selector
//! matching alone 141 M instructions of the dump's 297 M (perf record, Linux
//! release crane, lane mdperf1).
//!
//! The dumps read through one dom.style.engine.TreeStyleReader each, which
//! resolves with the update walk's ancestor filter. These tests count the
//! candidates the filter rejected (the engine's Rare
//! `ancestor_filter_rejections`, debug builds, where every rejected
//! candidate is matched too and a rejection of a matching rule panics):
//! `.zz .item` is a candidate for each of 200 items and matches only the one
//! inside the `.zz`, so a dump that resolves the items with the filter
//! rejects it at least 199 times; one that matches it unfiltered rejects it
//! none.
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const page_dump = browser_mod.page_dump;
const dom = @import("dom");

const base_url = "https://md.test/docs/items.html";

/// 200 items, the first inside a `.zz`. No transition or animation: nothing
/// runs a style update, so the dump's reads are the items' first resolutions.
/// The media query list gives the document's style engine its Rare state,
/// where the debug counter lives.
fn itemsPage(comptime item: []const u8) []const u8 {
    comptime var body: []const u8 = "<div class=\"zz\"><p>" ++ item ++ "</p></div>";
    comptime {
        @setEvalBranchQuota(100_000);
        var i = 1;
        while (i < 200) : (i += 1) body = body ++ "<div><p>" ++ item ++ "</p></div>";
    }
    return "<!doctype html><head><style>.item { color: rgb(1, 2, 3) } .zz .item { color: rgb(9, 9, 9) }</style>" ++
        "<script>window.mql = matchMedia('all');</script></head><body>" ++ body ++ "</body>";
}

const Page = struct {
    browser: *Browser,

    fn open(markup: []const u8) !Page {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoContext;
        try context.loadHTML(markup, .{ .base_url = base_url });
        return .{ .browser = browser };
    }

    fn close(self: *Page) void {
        self.browser.deinit();
    }

    fn rejections(self: *Page) !usize {
        return (try self.counts()).rejections;
    }

    /// The engine's debug counters a dump moves: the candidates the filter
    /// rejected, the checks of the active sheets (`ensureActive`), and the
    /// lineage entries the reads walked.
    const Counts = struct { rejections: usize, active_checks: usize, lineage_entries: usize };

    fn counts(self: *Page) !Counts {
        const document = self.browser.current_context.?.document_instance.?;
        const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
        const rare = engine.rare orelse return error.NoRareState;
        return .{ .rejections = rare.ancestor_filter_rejections, .active_checks = rare.active_checks, .lineage_entries = rare.lineage_entries };
    }

    /// The counters' moves over one dump, and its text.
    fn dumpCounting(self: *Page, request: page_dump.Request) !struct { text: []u8, moved: Counts } {
        const before = try self.counts();
        var result = try page_dump.dumpTraversable(self.browser, self.browser.hostTraversableId().?, testing.allocator, request);
        errdefer result.deinit(testing.allocator);
        const after = try self.counts();
        return .{ .text = result.text, .moved = .{
            .rejections = after.rejections - before.rejections,
            .active_checks = after.active_checks - before.active_checks,
            .lineage_entries = after.lineage_entries - before.lineage_entries,
        } };
    }

    /// The dump's text, and how many candidates the filter rejected while
    /// it ran.
    fn dump(self: *Page, request: page_dump.Request) !struct { text: []u8, rejected: usize } {
        const before = try self.rejections();
        var result = try page_dump.dumpTraversable(self.browser, self.browser.hostTraversableId().?, testing.allocator, request);
        errdefer result.deinit(testing.allocator);
        return .{ .text = result.text, .rejected = (try self.rejections()) - before };
    }
};

test "the Markdown dump resolves the elements it visits with the ancestor filter: a rule whose ancestors 199 of 200 items lack is rejected, not matched" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var page = try Page.open(comptime itemsPage("<span class=\"item\">x</span>"));
    defer page.close();
    const out = try page.dump(.{ .format = .markdown });
    defer testing.allocator.free(out.text);
    if (out.rejected < 199) std.debug.print("the Markdown dump: the ancestor filter rejected {d} candidates\n", .{out.rejected});
    try testing.expect(out.rejected >= 199);
    // Every item is in the dump, one paragraph each.
    try testing.expectEqual(@as(usize, 200), std.mem.count(u8, out.text, "x\n"));
}

test "fit mode's scoring walk reads style with the ancestor filter too" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var page = try Page.open(comptime itemsPage("<span class=\"item\">a sentence of article text long enough to read as prose</span>"));
    defer page.close();
    const out = try page.dump(.{ .format = .markdown, .markdown = .{ .mode = .fit } });
    defer testing.allocator.free(out.text);
    if (out.rejected < 199) std.debug.print("fit mode: the ancestor filter rejected {d} candidates\n", .{out.rejected});
    try testing.expect(out.rejected >= 199);
}

test "the link dump reads each link's style with the ancestor filter" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var page = try Page.open(comptime itemsPage("<a class=\"item\" href=\"/i\">x</a>"));
    defer page.close();
    const out = try page.dump(.{ .format = .links });
    defer testing.allocator.free(out.text);
    if (out.rejected < 199) std.debug.print("the link dump: the ancestor filter rejected {d} candidates\n", .{out.rejected});
    try testing.expect(out.rejected >= 199);
    // The page record and 200 links.
    try testing.expectEqual(@as(usize, 201), std.mem.count(u8, out.text, "\n"));
}

// GitHub #557, the reads' own cost: with every style cached, 40% of a warm
// get_page_markdown was setup that cannot change while a dump runs (it runs no
// script) - each read checked the active sheets again (ensureActive: the
// media values, the environment, the property registry) and rebuilt its
// element's flat-tree lineage from the root. The reader prepares the first
// once per dump and walks each read's lineage from the nearest ancestor it
// already read.

/// `depth` nested divs, 200 spans in the innermost.
fn deepPage(comptime depth: usize) []const u8 {
    comptime {
        @setEvalBranchQuota(200_000);
        var open: []const u8 = "";
        var close: []const u8 = "";
        for (0..depth) |_| {
            open = open ++ "<div>";
            close = close ++ "</div>";
        }
        var spans: []const u8 = "";
        for (0..200) |_| spans = spans ++ "<span class=\"item\">x</span> ";
        return "<!doctype html><head><style>.item { color: rgb(1, 2, 3) }</style>" ++
            "<script>window.mql = matchMedia('all');</script></head><body>" ++ open ++ spans ++ close ++ "</body>";
    }
}

test "a Markdown dump checks the active sheets once, not once per element it reads" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var page = try Page.open(comptime itemsPage("<span class=\"item\">x</span>"));
    defer page.close();
    const out = try page.dumpCounting(.{ .format = .markdown });
    defer testing.allocator.free(out.text);
    if (out.moved.active_checks > 2) std.debug.print("the Markdown dump: {d} checks of the active sheets\n", .{out.moved.active_checks});
    // About 600 elements read; one check, when the dump's reader prepares.
    try testing.expect(out.moved.active_checks <= 2);
    try testing.expectEqual(@as(usize, 200), std.mem.count(u8, out.text, "x\n"));
}

test "a Markdown dump walks each read's lineage from the nearest ancestor it read, not from the root" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var page = try Page.open(comptime deepPage(40));
    defer page.close();
    const out = try page.dumpCounting(.{ .format = .markdown });
    defer testing.allocator.free(out.text);
    // html, body, 40 divs and 200 spans: 243 reads. From the root each span's
    // lineage is 43 entries (about 9,500 in all); from its parent, one or two.
    const reads = 243;
    if (out.moved.lineage_entries > 3 * reads) std.debug.print("the Markdown dump: {d} lineage entries for {d} reads\n", .{ out.moved.lineage_entries, reads });
    try testing.expect(out.moved.lineage_entries <= 3 * reads);
    try testing.expectEqual(@as(usize, 200), std.mem.count(u8, out.text, "x"));
}
