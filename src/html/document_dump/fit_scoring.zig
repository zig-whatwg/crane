//! Fit mode's block scoring (GitHub #465 "Fit mode only": "Then blocks are
//! scored and dropped on a combined score of text density and link density,
//! tag weight and class/id patterns ... A block holding most of the page's
//! text is never dropped"). After the chrome elements and landmark roles
//! (markdown.zig `fitRemoves`), each remaining block gets a score; a low
//! one is page chrome the landmarks did not name - a sidebar in a div, a
//! menu in a bare list, a cookie banner, Wikipedia's edit-section links.
//!
//! The score, from one bottom-up pass over the flat tree (`Scorer.init`)
//! of each element's visible text and the part of it inside links:
//!   tag weight     article +30, p +10, form -10, div and span -5, else 0;
//!   class/id words +25 when one says content (article, content, main,
//!                  post, entry, story, prose, markdown, blog, body, text),
//!                  else -30 when one says chrome (`negative_words`);
//!   link density   -50 x (link text / text), when the block has two links
//!                  or more (one link in a sentence is prose);
//!   length         +1 per 100 bytes of text, at most +25.
//! A block scoring below -20 is dropped, unless it holds half the page's
//! text or more. The weights are lane md1's, set on the shapes #465 names
//! and pinned by tests/html/md1_fit_scoring_test.zig; their reasons are at
//! each line. Elements fit mode always keeps (main, article, an element
//! with role=main, a heading, a list item, a table cell) are not scored.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const dom = @import("dom");
const NodeBase = dom.NodeBase;
const flat_tree = @import("flat_tree.zig");

pub const Stats = struct {
    /// Visible text bytes (not white space).
    text: u32 = 0,
    /// Of them, inside a link.
    link_text: u32 = 0,
    /// Links (a[href]) inside.
    links: u32 = 0,
};

/// Words of class and id tokens that name page chrome (#465's list: nav,
/// menu, footer, sidebar, ads, cookie or consent banners, newsletter,
/// share or social bars, related or trending lists, breadcrumbs, paywalls,
/// popups and overlays, Wikipedia's edit-section links, navboxes and
/// category links). A word matches a whole token piece, or a piece's start
/// for the `prefix_words`.
const negative_words = [_][]const u8{
    "nav",       "navbar",      "navigation",    "menu",        "menubar",     "footer",     "sidebar",     "ad",
    "ads",       "advert",      "advertisement", "advertising", "adsbygoogle", "sponsor",    "sponsored",   "promo",
    "promotion", "cookie",      "cookies",       "consent",     "gdpr",        "newsletter", "subscribe",   "subscription",
    "signup",    "share",       "sharing",       "social",      "related",     "trending",   "breadcrumb",  "breadcrumbs",
    "paywall",   "popup",       "modal",         "overlay",     "toolbar",     "widget",     "editsection", "navbox",
    "catlinks",  "printfooter",
};
const prefix_words = [_][]const u8{ "nav", "menu", "sidebar", "breadcrumb", "advert", "sponsor", "cookie", "social", "share", "newsletter", "popup" };
const positive_words = [_][]const u8{ "article", "content", "main", "post", "entry", "story", "prose", "markdown", "blog", "body", "text" };

/// Below this a block is dropped.
const drop_below: i32 = -20;

pub const Scorer = struct {
    stats: std.AutoHashMapUnmanaged(*NodeBase, Stats) = .empty,
    page_text: u32 = 0,

    pub fn deinit(self: *Scorer, allocator: Allocator) void {
        self.stats.deinit(allocator);
    }

    /// One pass over `root`'s flat tree: every element's visible text and
    /// link text, bottom-up. What every mode leaves out (script, style,
    /// template, head...) and what computed style hides counts nothing.
    /// `styles`: the dump's reader of computed style (markdown.zig), so the
    /// walk resolves each element with the ancestor filter (GitHub #557).
    pub fn init(allocator: Allocator, root: *NodeBase, styles: *dom.style.engine.TreeStyleReader) !Scorer {
        var self: Scorer = .{};
        errdefer self.deinit(allocator);
        var open: std.ArrayList(struct { node: *NodeBase, stats: Stats, link: bool }) = .empty;
        defer open.deinit(allocator);
        var links_open: u32 = 0;
        var walk = flat_tree.Walk.init(allocator, root);
        defer walk.deinit();
        var root_stats: Stats = .{};
        while (try walk.next()) |event| switch (event) {
            .enter => |node| {
                const element = instanceOf(node) orelse {
                    walk.skip();
                    try open.append(allocator, .{ .node = node, .stats = .{}, .link = false });
                    continue;
                };
                const hidden = invisible(styles, element);
                if (hidden) walk.skip();
                const link = isLink(element);
                if (link) links_open += 1;
                try open.append(allocator, .{ .node = node, .stats = .{}, .link = link });
            },
            .text => |node| {
                const element = instanceOf(node) orelse continue;
                const data = dom.character_data.dataOf(element) orelse continue;
                var n: u32 = 0;
                for (data) |c| if (!(c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c)) {
                    n += 1;
                };
                const top = if (open.items.len > 0) &open.items[open.items.len - 1].stats else &root_stats;
                top.text += n;
                if (links_open > 0) top.link_text += n;
            },
            .exit => {
                const done = open.pop().?;
                if (done.link) links_open -= 1;
                var stats = done.stats;
                if (done.link) stats.links += 1;
                try self.stats.put(allocator, done.node, stats);
                const parent = if (open.items.len > 0) &open.items[open.items.len - 1].stats else &root_stats;
                parent.text += stats.text;
                parent.link_text += stats.link_text;
                parent.links += stats.links;
            },
        };
        self.page_text = root_stats.text;
        if (self.stats.get(root)) |s| self.page_text = s.text;
        return self;
    }

    pub fn statsOf(self: *const Scorer, node: *NodeBase) Stats {
        return self.stats.get(node) orelse .{};
    }

    /// Whether fit mode drops `node`, an element of HTML `local` name, laid
    /// out as a block (`block`: its computed display is block-level or an
    /// inline atom) or inline.
    pub fn drops(self: *const Scorer, node: *NodeBase, element: *runtime.Instance, local: []const u8, block: bool) bool {
        if (neverScored(element, local)) return false;
        const stats = self.statsOf(node);
        if (stats.text == 0) return false;
        // Never the block that holds most of the page's text.
        if (2 * @as(u64, stats.text) >= self.page_text) return false;
        const words = classWords(element);
        // An inline element is scored only when its class or id names
        // chrome (Wikipedia's edit-section span, a share link): an inline
        // run of links in prose is prose.
        if (!block and words != .negative) return false;
        var score: i32 = tagWeight(local);
        score += switch (words) {
            .positive => 25,
            .negative => -30,
            .none => 0,
        };
        if (stats.links >= 2) {
            const density = @as(f64, @floatFromInt(stats.link_text)) / @as(f64, @floatFromInt(stats.text));
            score -= @intFromFloat(@round(50.0 * density));
        }
        score += @intCast(@min(stats.text / 100, 25));
        return score < drop_below;
    }
};

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return dom.instance_bridge.getInstanceTyped(runtime.Instance, node);
}

fn attribute(element: *runtime.Instance, name: []const u8) []const u8 {
    const data = dom.element_data.of(element) orelse return "";
    return dom.element_data.getAttributeValue(data, name, null);
}

fn localName(element: *runtime.Instance) []const u8 {
    const names = dom.node_creation.elementNames(element) orelse return "";
    return names.local_name;
}

fn isLink(element: *runtime.Instance) bool {
    if (!std.mem.eql(u8, localName(element), "a")) return false;
    const data = dom.element_data.of(element) orelse return false;
    return dom.element_data.hasAttribute(data, "href");
}

/// What counts no text: the elements every mode leaves out, `hidden`,
/// `inert`, `aria-hidden`, and computed `display: none` or `visibility:
/// hidden | collapse` (markdown.zig's own rules).
fn invisible(styles: *dom.style.engine.TreeStyleReader, element: *runtime.Instance) bool {
    const names = dom.node_creation.elementNames(element) orelse return true;
    const ns = names.namespace orelse "";
    if (std.mem.eql(u8, ns, "http://www.w3.org/2000/svg")) return true;
    for ([_][]const u8{ "script", "style", "template", "noscript", "head", "title", "select", "textarea", "button", "canvas", "object", "embed", "audio", "video", "map" }) |n| {
        if (std.mem.eql(u8, names.local_name, n)) return true;
    }
    const data = dom.element_data.of(element) orelse return false;
    if (dom.element_data.hasAttribute(data, "hidden") or dom.element_data.hasAttribute(data, "inert")) return true;
    if (std.ascii.eqlIgnoreCase(dom.element_data.getAttributeValue(data, "aria-hidden", null), "true")) return true;
    const held = (styles.computedStyle(element) catch return false) orelse return false;
    defer held.release();
    return held.style.display().box == .none or held.style.keyword(.visibility) != .visible;
}

/// Kept by fit mode whatever their score: the page's content landmarks
/// and the parts of blocks scored as a whole (a list item with its list, a
/// cell with its table, a heading with the main heading rule).
fn neverScored(element: *runtime.Instance, local: []const u8) bool {
    for ([_][]const u8{ "html", "body", "main", "article", "h1", "h2", "h3", "h4", "h5", "h6", "li", "dt", "dd", "tr", "td", "th", "thead", "tbody", "tfoot", "caption", "pre", "code", "figure", "picture", "img" }) |n| {
        if (std.mem.eql(u8, local, n)) return true;
    }
    var roles = std.mem.tokenizeAny(u8, attribute(element, "role"), " \t\n\r\x0c");
    if (roles.next()) |role| if (std.ascii.eqlIgnoreCase(role, "main")) return true;
    if (std.mem.indexOf(u8, attribute(element, "itemprop"), "articleBody") != null) return true;
    return false;
}

fn tagWeight(local: []const u8) i32 {
    if (std.mem.eql(u8, local, "article")) return 30;
    if (std.mem.eql(u8, local, "p")) return 10;
    if (std.mem.eql(u8, local, "form")) return -10;
    if (std.mem.eql(u8, local, "div") or std.mem.eql(u8, local, "span")) return -5;
    return 0;
}

const Words = enum { none, positive, negative };

/// What the class and id say: a content word wins over a chrome word (a
/// `content-sidebar` wrapper holds content).
fn classWords(element: *runtime.Instance) Words {
    var negative = false;
    for ([_][]const u8{ attribute(element, "class"), attribute(element, "id") }) |value| {
        var pieces = Pieces{ .text = value };
        while (pieces.next()) |piece| {
            if (matchesAny(piece, &positive_words, &.{})) return .positive;
            if (matchesAny(piece, &negative_words, &prefix_words)) negative = true;
        }
    }
    return if (negative) .negative else .none;
}

fn matchesAny(piece: []const u8, words: []const []const u8, prefixes: []const []const u8) bool {
    for (words) |w| if (std.ascii.eqlIgnoreCase(piece, w)) return true;
    for (prefixes) |p| if (piece.len > p.len and std.ascii.startsWithIgnoreCase(piece, p)) return true;
    return false;
}

/// The words of a class or id value: split at anything but a letter or a
/// digit, and at a lowercase-to-uppercase step ("siteNav" is site, Nav).
const Pieces = struct {
    text: []const u8,
    i: usize = 0,

    fn next(self: *Pieces) ?[]const u8 {
        while (self.i < self.text.len and !std.ascii.isAlphanumeric(self.text[self.i])) self.i += 1;
        if (self.i >= self.text.len) return null;
        const start = self.i;
        self.i += 1;
        while (self.i < self.text.len and std.ascii.isAlphanumeric(self.text[self.i])) : (self.i += 1) {
            if (std.ascii.isUpper(self.text[self.i]) and std.ascii.isLower(self.text[self.i - 1])) break;
        }
        return self.text[start..self.i];
    }
};

test "class and id words: content wins, chrome by word or prefix, camelCase split" {
    var pieces = Pieces{ .text = "siteNav mw-editsection  layout_with-sidebar2" };
    const want = [_][]const u8{ "site", "Nav", "mw", "editsection", "layout", "with", "sidebar2" };
    for (want) |w| try std.testing.expectEqualStrings(w, pieces.next().?);
    try std.testing.expect(pieces.next() == null);
    try std.testing.expect(matchesAny("Nav", &negative_words, &prefix_words));
    try std.testing.expect(matchesAny("navigation", &negative_words, &prefix_words));
    try std.testing.expect(matchesAny("sidebar2", &negative_words, &prefix_words));
    try std.testing.expect(!matchesAny("address", &negative_words, &prefix_words));
    try std.testing.expect(!matchesAny("header", &negative_words, &prefix_words));
    try std.testing.expect(!matchesAny("adapter", &negative_words, &prefix_words));
    try std.testing.expect(matchesAny("ads", &negative_words, &prefix_words));
}
