//! Lane md1 batch 2 (GitHub #465 "Crawling"): the HTML engine's link dump -
//! every link of the full page as JSON lines, nav and footer included, each
//! with its region, rel, same-origin/site and hiddenness, after one page
//! record of crawl signals - and `--html-with-frames`, which puts a frame's
//! document inline in the Markdown and its links in the dump.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const page_dump = browser_mod.page_dump;

const base_url = "https://md.test/docs/page.html";

const Page = struct {
    browser: *Browser,

    fn init() !Page {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        return .{ .browser = browser };
    }

    fn deinit(self: *Page) void {
        self.browser.deinit();
    }

    fn id(self: *Page) u64 {
        return self.browser.hostTraversableId().?;
    }

    /// Load `markup` and run the loop until its load event (which waits for
    /// its frames).
    fn load(self: *Page, markup: []const u8) !void {
        const context = self.browser.current_context orelse return error.NoContext;
        try context.loadHTML(markup, .{ .base_url = base_url });
        const Goal = struct {
            browser: *Browser,
            id: u64,
            fn met(opaque_self: *anyopaque) bool {
                const goal: *@This() = @ptrCast(@alignCast(opaque_self));
                const state = goal.browser.traversableState(goal.id) orelse return true;
                return state.loaded;
            }
        };
        var goal: Goal = .{ .browser = self.browser, .id = self.id() };
        _ = try self.browser.spinEventLoopUntil(.{ .context = &goal, .met = Goal.met }, 10_000);
    }

    fn dump(self: *Page, request: page_dump.Request) !page_dump.Dump {
        return page_dump.dumpTraversable(self.browser, self.id(), testing.allocator, request);
    }
};

const Records = struct {
    arena: std.heap.ArenaAllocator,
    page: std.json.ObjectMap,
    links: []std.json.ObjectMap,

    fn parse(text: []const u8) !Records {
        var arena = std.heap.ArenaAllocator.init(testing.allocator);
        errdefer arena.deinit();
        const a = arena.allocator();
        var links: std.ArrayList(std.json.ObjectMap) = .empty;
        var page: ?std.json.ObjectMap = null;
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, text, "\n"), '\n');
        while (lines.next()) |line| {
            const value = try std.json.parseFromSliceLeaky(std.json.Value, a, line, .{});
            const kind = value.object.get("kind").?.string;
            if (std.mem.eql(u8, kind, "page")) {
                try testing.expect(page == null);
                try testing.expect(links.items.len == 0);
                page = value.object;
            } else {
                try testing.expectEqualStrings("link", kind);
                try links.append(a, value.object);
            }
        }
        return .{ .arena = arena, .page = page orelse return error.NoPageRecord, .links = links.items };
    }

    fn deinit(self: *Records) void {
        self.arena.deinit();
    }

    fn find(self: *const Records, url: []const u8) ?std.json.ObjectMap {
        for (self.links) |l| if (std.mem.eql(u8, l.get("url").?.string, url)) return l;
        return null;
    }

    fn expectLink(self: *const Records, url: []const u8, want: struct {
        text: []const u8,
        tag: []const u8 = "a",
        region: []const u8,
        rel: []const []const u8 = &.{},
        same_origin: bool = true,
        same_site: bool = true,
        hidden: bool = false,
        hreflang: ?[]const u8 = null,
        type: ?[]const u8 = null,
        frame: ?[]const u8 = null,
    }) !void {
        const l = self.find(url) orelse {
            std.debug.print("no link record for {s}\n", .{url});
            return error.TestUnexpectedResult;
        };
        errdefer std.debug.print("link {s}\n", .{url});
        try testing.expectEqualStrings(want.text, l.get("text").?.string);
        try testing.expectEqualStrings(want.tag, l.get("tag").?.string);
        try testing.expectEqualStrings(want.region, l.get("region").?.string);
        const rel = l.get("rel").?.array.items;
        try testing.expectEqual(want.rel.len, rel.len);
        for (want.rel, rel) |w, r| try testing.expectEqualStrings(w, r.string);
        try testing.expectEqual(want.same_origin, l.get("same_origin").?.bool);
        try testing.expectEqual(want.same_site, l.get("same_site").?.bool);
        try testing.expectEqual(want.hidden, l.get("hidden").?.bool);
        if (want.hreflang) |h| try testing.expectEqualStrings(h, l.get("hreflang").?.string) else try testing.expect(l.get("hreflang") == null);
        if (want.type) |t| try testing.expectEqualStrings(t, l.get("type").?.string) else try testing.expect(l.get("type") == null);
        if (want.frame) |f| try testing.expectEqualStrings(f, l.get("frame").?.string) else try testing.expect(l.get("frame") == null);
    }
};

const links_page =
    \\<!doctype html><html lang="en"><head><title>Links</title>
    \\<link rel="canonical" href="/canon">
    \\<link rel="alternate" hreflang="fr" href="/fr/page" type="text/html">
    \\<link rel="next" href="/page2">
    \\<link rel="stylesheet" href="/style.css">
    \\<link rel="sitemap" href="/sitemap.xml" type="application/xml">
    \\<meta name="robots" content="noindex, NoFollow">
    \\<style>.collapsed{display:none}</style>
    \\</head><body>
    \\<header><a href="/">Home</a><nav><a href="/docs">Docs</a><ul class="collapsed"><li><a href="/hidden-item">Hidden item</a></li></ul></nav></header>
    \\<main><article><header><a href="/byline">Author</a></header>
    \\<p>Read <a href="https://other.md.test/x" rel="nofollow ugc">a sibling site</a> and <a href="https://elsewhere.test/y" rel="Sponsored">an ad</a>.</p>
    \\<p><a href="/img-link"><img src="/i.png" alt="Pic"></a> <a href="/labelled" aria-label="Labelled link">x</a> <a href="javascript:void(0)">js</a> <a href="#sec">Section</a></p>
    \\<img src="/map.png" usemap="#m" alt="Map"><map name="m"><area href="/area" alt="Area"></map>
    \\<iframe src="/frame.html" title="Frame"></iframe>
    \\<div id="host"><template shadowrootmode="open"><a href="/shadow">Shadow link</a></template></div>
    \\</article></main>
    \\<aside><a href="/related">Related</a></aside>
    \\<footer><a href="/privacy">Privacy</a></footer>
    \\<div role="navigation"><a href="/rolenav">Role nav</a></div>
    \\</body></html>
;

test "links: every link of the full page with its region, rel, origin and hiddenness, after the page's crawl signals" {
    var page = try Page.init();
    defer page.deinit();
    try page.load(links_page);
    var dump = try page.dump(.{ .format = .links });
    defer dump.deinit(testing.allocator);
    var records = try Records.parse(dump.text);
    defer records.deinit();

    const p = records.page;
    try testing.expectEqualStrings(base_url, p.get("url").?.string);
    try testing.expect(p.get("status").? == .integer);
    try testing.expectEqualStrings("https://md.test/canon", p.get("canonical").?.string);
    const robots = p.get("robots").?.array.items;
    try testing.expectEqual(@as(usize, 2), robots.len);
    try testing.expectEqualStrings("noindex", robots[0].string);
    try testing.expectEqualStrings("nofollow", robots[1].string);
    // No X-Robots-Tag: a document no response with the header made has none
    // (tests/cli/md1_dump_run_test.zig serves one).
    try testing.expect(p.get("x_robots_tag") == null);
    try testing.expectEqualStrings("en", p.get("lang").?.string);

    // In tree order: the head's link elements first; a stylesheet is no link.
    try testing.expectEqualStrings("https://md.test/canon", records.links[0].get("url").?.string);
    try testing.expect(records.find("https://md.test/style.css") == null);
    try records.expectLink("https://md.test/canon", .{ .text = "", .tag = "link", .region = "other", .rel = &.{"canonical"} });
    try records.expectLink("https://md.test/fr/page", .{ .text = "", .tag = "link", .region = "other", .rel = &.{"alternate"}, .hreflang = "fr", .type = "text/html" });
    try records.expectLink("https://md.test/page2", .{ .text = "", .tag = "link", .region = "other", .rel = &.{"next"} });
    try records.expectLink("https://md.test/sitemap.xml", .{ .text = "", .tag = "link", .region = "other", .rel = &.{"sitemap"}, .type = "application/xml" });
    // The page's own header is the banner; one inside an article is not.
    try records.expectLink("https://md.test/", .{ .text = "Home", .region = "header" });
    try records.expectLink("https://md.test/docs", .{ .text = "Docs", .region = "nav" });
    // A collapsed menu's link is reported, marked hidden.
    try records.expectLink("https://md.test/hidden-item", .{ .text = "Hidden item", .region = "nav", .hidden = true });
    try records.expectLink("https://md.test/byline", .{ .text = "Author", .region = "main" });
    try records.expectLink("https://other.md.test/x", .{ .text = "a sibling site", .region = "main", .rel = &.{ "nofollow", "ugc" }, .same_origin = false, .same_site = true });
    try records.expectLink("https://elsewhere.test/y", .{ .text = "an ad", .region = "main", .rel = &.{"sponsored"}, .same_origin = false, .same_site = false });
    // The text is the accessible name: an image's alt, an aria-label.
    try records.expectLink("https://md.test/img-link", .{ .text = "Pic", .region = "main" });
    try records.expectLink("https://md.test/labelled", .{ .text = "Labelled link", .region = "main" });
    try records.expectLink("https://md.test/docs/page.html#sec", .{ .text = "Section", .region = "main" });
    try records.expectLink("https://md.test/area", .{ .text = "Area", .tag = "area", .region = "main" });
    try records.expectLink("https://md.test/frame.html", .{ .text = "Frame", .tag = "iframe", .region = "main" });
    // The flat tree: a shadow root's links, in their host's region.
    try records.expectLink("https://md.test/shadow", .{ .text = "Shadow link", .region = "main" });
    try records.expectLink("https://md.test/related", .{ .text = "Related", .region = "aside" });
    try records.expectLink("https://md.test/privacy", .{ .text = "Privacy", .region = "footer" });
    try records.expectLink("https://md.test/rolenav", .{ .text = "Role nav", .region = "nav" });
    // A javascript: URL is no link to follow.
    for (records.links) |l| try testing.expect(!std.mem.startsWith(u8, l.get("url").?.string, "javascript:"));
    try testing.expectEqual(@as(usize, 19), records.links.len);
}

test "links: the whole page whatever fit mode drops; a selector scopes the links, not the page record" {
    var page = try Page.init();
    defer page.deinit();
    try page.load(links_page);
    var fit = try page.dump(.{ .format = .links, .markdown = .{ .mode = .fit } });
    defer fit.deinit(testing.allocator);
    var raw = try page.dump(.{ .format = .links });
    defer raw.deinit(testing.allocator);
    try testing.expectEqualStrings(raw.text, fit.text);

    var scoped = try page.dump(.{ .format = .links, .selector = "aside" });
    defer scoped.deinit(testing.allocator);
    var records = try Records.parse(scoped.text);
    defer records.deinit();
    try testing.expectEqual(@as(usize, 1), records.links.len);
    try records.expectLink("https://md.test/related", .{ .text = "Related", .region = "aside" });
}

const frames_page =
    \\<!doctype html><body><p>Top</p><iframe srcdoc="<a href='https://md.test/in-frame'>In frame</a><p>Frame text</p>"></iframe><p>Bottom</p></body>
;

test "--html-with-frames: a frame's document inline under a heading naming its URL, and its links in the dump" {
    var page = try Page.init();
    defer page.deinit();
    try page.load(frames_page);
    {
        var markdown = try page.dump(.{ .format = .markdown });
        defer markdown.deinit(testing.allocator);
        // No src: without frames nothing names the frame.
        try testing.expectEqualStrings("Top\n\nBottom\n", markdown.text);
    }
    {
        var markdown = try page.dump(.{ .format = .markdown, .with_frames = true });
        defer markdown.deinit(testing.allocator);
        try testing.expectEqualStrings(
            \\Top
            \\
            \\## Frame: about:srcdoc
            \\
            \\[In frame](https://md.test/in-frame)
            \\
            \\Frame text
            \\
            \\Bottom
            \\
        , markdown.text);
    }
    {
        var links = try page.dump(.{ .format = .links });
        defer links.deinit(testing.allocator);
        var records = try Records.parse(links.text);
        defer records.deinit();
        try testing.expectEqual(@as(usize, 0), records.links.len);
    }
    {
        var links = try page.dump(.{ .format = .links, .with_frames = true });
        defer links.deinit(testing.allocator);
        var records = try Records.parse(links.text);
        defer records.deinit();
        try testing.expectEqual(@as(usize, 1), records.links.len);
        try records.expectLink("https://md.test/in-frame", .{ .text = "In frame", .region = "other", .frame = "about:srcdoc" });
    }
}
