//! The HTML engine's link dump (GitHub #465 "Crawling: links come from the
//! whole page, content comes from Markdown"): every link of the loaded page
//! as JSON lines, taken from the complete flat tree - navigation, headers,
//! footers and hidden menus included - independently of any Markdown
//! stripping. A crawler reads the fit Markdown for its model and these
//! records for its frontier, from one page load.
//!
//! The first line is the page record, once per page:
//!   {"kind":"page","url":<the document's URL, after redirects>,
//!    "status":<its navigation's response status, 0 when none>,
//!    "canonical":<link rel=canonical>,"robots":[<meta name=robots directives>],
//!    "x_robots_tag":<the response's X-Robots-Tag>,"lang":<html lang>}
//! (a field with no value is left out). x_robots_tag is the header as the
//! document's response carried it - its values ", "-joined, as Fetch "get"s
//! a header - which the document keeps for its host
//! (dom.document_rare_data.robots_tag): its directives may be scoped to a
//! crawler ("googlebot: noindex"), so the crawler, not the dump, parses it.
//! Then one line per link, in flat-tree order:
//!   {"kind":"link","url","text","tag","rel":[...],"hreflang","type","region",
//!    "same_origin","same_site","hidden","frame"}
//! - sources (#465): a[href] and area[href]; link[rel] for next, prev,
//!   canonical, alternate (with hreflang and type) and sitemap; iframe[src]
//!   and frame[src]. A `javascript:` URL is no address to follow and is left
//!   out; every other scheme is reported (the crawler decides).
//! - url: the element's own resolved URL (its href or src getter), absolute
//!   and exact: the crawler, not the dump, decides what to normalize.
//! - text: the accessible name (AccName, as the accessibility tree computes
//!   it); none for a link element, which names no text.
//! - region: the nearest landmark - nav, header, footer, aside, main - from
//!   elements and ARIA roles, else other. A header or footer is the page's
//!   banner or contentinfo only outside article, aside, main, nav and
//!   section (HTML-AAM), as the accessibility tree maps them.
//! - same_origin / same_site: against the document's origin and site (HTML
//!   "same origin", "same site": the scheme and registrable domain).
//! - hidden: the element is not being rendered (display: none on it or an
//!   ancestor) or its visibility is hidden or collapse. Hidden links are
//!   reported, not dropped. A link element is metadata: never hidden.
//! - frame: with --html-with-frames, a frame's document's links follow its
//!   iframe's own record, each naming the frame document's URL.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const fetch = @import("fetch");
const NodeBase = dom.NodeBase;
const flat_tree = @import("flat_tree.zig");
const accessibility_host = @import("../accessibility_host.zig");
const agent_clusters = @import("../agent_clusters.zig");
const focus = @import("../focus.zig");

pub const Options = struct {
    /// Walk each frame's document too (`--html-with-frames`).
    with_frames: bool = false,
};

/// Frames inside frames are followed this deep.
pub const max_frame_depth = 4;

/// The JSON lines of `root` (the document, or an element of it) in
/// `document`. OWNED by `allocator`.
pub fn write(allocator: Allocator, document: *runtime.Instance, root: *runtime.Instance, options: Options) ![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    try writePage(arena_state.allocator(), &out.writer, document);
    try writeLinks(allocator, &out.writer, document, root, null, 0, options);
    return out.toOwnedSlice();
}

/// The URL of the Markdown version the page links to (#465
/// `--html-markdown-alternate`): the first `link` element of the document's
/// tree whose rel has `alternate` and whose type's essence is text/markdown
/// (ASCII case-insensitive, parameters ignored), with an href - its href
/// getter's URL, resolved against the document's base URL. Null when there
/// is none. OWNED by `allocator`.
pub fn markdownAlternate(allocator: Allocator, document: *runtime.Instance) !?[]u8 {
    const doc_node = dom.instance_bridge.getNodeBase(document) orelse return null;
    var walk = flat_tree.Walk.init(allocator, doc_node);
    defer walk.deinit();
    while (try walk.next()) |event| {
        const node = switch (event) {
            .enter => |n| n,
            else => continue,
        };
        const name = htmlName(node) orelse continue;
        if (!eql(name, "link")) continue;
        const element = instanceOf(node) orelse continue;
        if (!hasToken(attribute(element, "rel"), "alternate") or !hasAttribute(element, "href")) continue;
        const link_type = attribute(element, "type");
        const essence = std.mem.trim(u8, link_type[0 .. std.mem.indexOfScalar(u8, link_type, ';') orelse link_type.len], " \t\n\r\x0c");
        if (!std.ascii.eqlIgnoreCase(essence, "text/markdown")) continue;
        return try ownString(allocator, element, try interfaces.HTMLLinkElement.get_href(element));
    }
    return null;
}

const html_namespace = "http://www.w3.org/1999/xhtml";

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return dom.instance_bridge.getInstanceTyped(runtime.Instance, node);
}

fn attribute(element: *runtime.Instance, name: []const u8) []const u8 {
    const data = dom.element_data.of(element) orelse return "";
    return dom.element_data.getAttributeValue(data, name, null);
}

fn hasAttribute(element: *runtime.Instance, name: []const u8) bool {
    const data = dom.element_data.of(element) orelse return false;
    return dom.element_data.hasAttribute(data, name);
}

/// An HTML element's local name; null for any other node.
fn htmlName(node: *NodeBase) ?[]const u8 {
    if (node.node_type != NodeBase.ELEMENT_NODE) return null;
    const element = instanceOf(node) orelse return null;
    const names = dom.node_creation.elementNames(element) orelse return null;
    if (!std.mem.eql(u8, names.namespace orelse "", html_namespace)) return null;
    return names.local_name;
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn hasToken(value: []const u8, token: []const u8) bool {
    var it = std.mem.tokenizeAny(u8, value, " \t\n\r\x0c");
    while (it.next()) |t| if (std.ascii.eqlIgnoreCase(t, token)) return true;
    return false;
}

/// A string an IDL getter returned (a DOMString, or a USVString allocated
/// from the instance's allocator), copied into `arena`.
fn ownString(arena: Allocator, element: *runtime.Instance, value: anytype) ![]u8 {
    if (@TypeOf(value) == runtime.DOMString) {
        var string = value;
        defer string.deinit(element.ctx.allocator);
        return arena.dupe(u8, string.asSlice());
    }
    defer element.ctx.allocator.free(value);
    return arena.dupe(u8, value);
}

const PageRecord = struct {
    kind: []const u8 = "page",
    url: []const u8,
    status: u16,
    canonical: ?[]const u8 = null,
    robots: []const []const u8,
    x_robots_tag: ?[]const u8 = null,
    lang: ?[]const u8 = null,
};

/// The page record alone - the first line `write` writes, its newline
/// included: the page's crawl signals, which `--json` puts on each URL's
/// object whatever the formats. OWNED by `allocator`.
pub fn pageRecord(allocator: Allocator, document: *runtime.Instance) ![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    try writePage(arena_state.allocator(), &out.writer, document);
    return out.toOwnedSlice();
}

fn writePage(arena: Allocator, w: *std.Io.Writer, document: *runtime.Instance) !void {
    var record: PageRecord = .{
        .url = try ownString(arena, document, try interfaces.Document.get_URL(document)),
        .status = status: {
            const entry = dom.performance_timeline.navigationEntryOf(document.ctx) orelse break :status 0;
            break :status interfaces.PerformanceResourceTiming.get_responseStatus(entry) catch 0;
        },
        .robots = &.{},
        .x_robots_tag = dom.document_rare_data.robotsTagOf(document),
    };
    var robots: std.ArrayList([]const u8) = .empty;
    const doc_node = dom.instance_bridge.getNodeBase(document) orelse return error.NoDocument;
    var walk = flat_tree.Walk.init(arena, doc_node);
    defer walk.deinit();
    while (try walk.next()) |event| {
        const node = switch (event) {
            .enter => |n| n,
            else => continue,
        };
        const name = htmlName(node) orelse continue;
        const element = instanceOf(node) orelse continue;
        if (eql(name, "html")) {
            const lang = std.mem.trim(u8, attribute(element, "lang"), " \t\n\r\x0c");
            if (lang.len > 0) record.lang = try arena.dupe(u8, lang);
        } else if (eql(name, "link")) {
            if (record.canonical == null and hasToken(attribute(element, "rel"), "canonical") and hasAttribute(element, "href")) {
                record.canonical = try ownString(arena, element, try interfaces.HTMLLinkElement.get_href(element));
            }
        } else if (eql(name, "meta")) {
            if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, attribute(element, "name"), " \t\n\r\x0c"), "robots")) continue;
            var directives = std.mem.tokenizeAny(u8, attribute(element, "content"), ", \t\n\r\x0c");
            outer: while (directives.next()) |directive| {
                const lower = try std.ascii.allocLowerString(arena, directive);
                for (robots.items) |seen| if (eql(seen, lower)) continue :outer;
                try robots.append(arena, lower);
            }
        } else if (eql(name, "body")) {
            // The page's signals are its head's metadata: the body is links.
            walk.skip();
        }
    }
    record.robots = robots.items;
    try std.json.Stringify.value(record, .{ .emit_null_optional_fields = false }, w);
    try w.writeByte('\n');
}

const LinkRecord = struct {
    kind: []const u8 = "link",
    url: []const u8,
    text: []const u8,
    tag: []const u8,
    rel: []const []const u8,
    hreflang: ?[]const u8 = null,
    type: ?[]const u8 = null,
    region: []const u8,
    same_origin: bool,
    same_site: bool,
    hidden: bool,
    frame: ?[]const u8 = null,
};

/// The link relations #465 reports from link elements.
const link_relations = [_][]const u8{ "next", "prev", "canonical", "alternate", "sitemap" };

/// The links of `root` in `document` (a frame's when `frame_url` is set),
/// written as records: each frame's arena is its own.
fn writeLinks(allocator: Allocator, w: *std.Io.Writer, document: *runtime.Instance, root: *runtime.Instance, frame_url: ?[]const u8, depth: u8, options: Options) anyerror!void {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const document_origin = try originOf(arena, document);
    const document_site: ?[]const u8 = if (eql(document_origin, "null")) null else agent_clusters.siteOf(arena, document_origin) catch null;
    // One AccName computation for the whole document: its aria-owns map is
    // built once (dom.accessibility.Names).
    var names = try dom.accessibility.Names.init(arena, document, .{ .is_focusable = accessibility_host.options.is_focusable });
    // One reader of computed style for the links' hidden checks: each read
    // with the ancestor filter (GitHub #557).
    var styles = dom.style.engine.TreeStyleReader.init(allocator);
    defer styles.deinit();

    const root_node = dom.instance_bridge.getNodeBase(root) orelse return;
    var walk = flat_tree.Walk.init(arena, root_node);
    defer walk.deinit();
    while (try walk.next()) |event| {
        const node = switch (event) {
            .enter => |n| n,
            else => continue,
        };
        const name = htmlName(node) orelse continue;
        const element = instanceOf(node) orelse continue;
        const is_anchor = eql(name, "a") or eql(name, "area");
        const is_link = eql(name, "link");
        const is_frame = eql(name, "iframe") or eql(name, "frame");
        if (!is_anchor and !is_link and !is_frame) continue;

        var url: ?[]const u8 = null;
        if (is_anchor and hasAttribute(element, "href")) {
            url = try ownString(arena, element, if (eql(name, "a")) try interfaces.HTMLAnchorElement.get_href(element) else try interfaces.HTMLAreaElement.get_href(element));
        } else if (is_link and hasAttribute(element, "href")) {
            const rel = attribute(element, "rel");
            const reported = for (link_relations) |r| {
                if (hasToken(rel, r)) break true;
            } else false;
            if (reported) url = try ownString(arena, element, try interfaces.HTMLLinkElement.get_href(element));
        } else if (is_frame and hasAttribute(element, "src")) {
            url = try ownString(arena, element, if (eql(name, "iframe")) try interfaces.HTMLIFrameElement.get_src(element) else try interfaces.HTMLFrameElement.get_src(element));
        }
        if (url) |u| if (u.len > 0 and !std.ascii.startsWithIgnoreCase(u, "javascript:")) {
            const hidden = if (is_link) false else isHidden(&styles, node, name);
            const origin = try fetch.internal.origins.serializedOriginOf(arena, u);
            const same_origin = !eql(origin, "null") and eql(origin, document_origin);
            const same_site = if (document_site) |ds| blk: {
                if (eql(origin, "null")) break :blk false;
                const site = agent_clusters.siteOf(arena, origin) catch break :blk false;
                break :blk eql(site, ds);
            } else false;
            const record: LinkRecord = .{
                .url = u,
                .text = if (is_link) "" else try nameOf(&names, element, hidden),
                .tag = name,
                .rel = try relTokens(arena, attribute(element, "rel")),
                .hreflang = nonEmpty(attribute(element, "hreflang")),
                .type = if (is_frame) null else nonEmpty(attribute(element, "type")),
                .region = regionOf(node),
                .same_origin = same_origin,
                .same_site = same_site,
                .hidden = hidden,
                .frame = frame_url,
            };
            try std.json.Stringify.value(record, .{ .emit_null_optional_fields = false }, w);
            try w.writeByte('\n');
        };
        if (is_frame and options.with_frames and depth < max_frame_depth) {
            if (focus.contentDocumentOf(element)) |child| {
                const child_url = try ownString(arena, child, try interfaces.Document.get_URL(child));
                try writeLinks(allocator, w, child, child, child_url, depth + 1, options);
            }
        }
    }
}

/// A document's origin, serialized: its Window's (HTML "the origin of the
/// relevant settings object": a srcdoc frame's is its parent's), else its
/// URL's.
fn originOf(arena: Allocator, document: *runtime.Instance) ![]const u8 {
    if (interfaces.Document.get_defaultView(document) catch null) |window| {
        if (interfaces.Window.get_origin(window)) |origin| return try ownString(arena, window, origin) else |_| {}
    }
    const url = try ownString(arena, document, try interfaces.Document.get_URL(document));
    return fetch.internal.origins.serializedOriginOf(arena, url);
}

/// The accessible name. A hidden link is named all the same, its subtree's
/// hiddenness measured against it (as Blink names an aria-hidden button):
/// a crawler wants a collapsed menu's labels.
fn nameOf(names: *dom.accessibility.Names, element: *runtime.Instance, hidden: bool) ![]const u8 {
    if (hidden) return names.nameWithContents(element, true, true);
    return names.nameOf(element);
}

fn nonEmpty(value: []const u8) ?[]const u8 {
    const trimmed = std.mem.trim(u8, value, " \t\n\r\x0c");
    return if (trimmed.len == 0) null else trimmed;
}

/// The rel attribute's tokens, ASCII-lowercased, each once.
fn relTokens(arena: Allocator, rel: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var it = std.mem.tokenizeAny(u8, rel, " \t\n\r\x0c");
    outer: while (it.next()) |token| {
        const lower = try std.ascii.allocLowerString(arena, token);
        for (out.items) |seen| if (eql(seen, lower)) continue :outer;
        try out.append(arena, lower);
    }
    return out.items;
}

/// The nearest landmark above `node`, from elements and ARIA roles.
fn regionOf(node: *NodeBase) []const u8 {
    var current = flat_tree.parentElement(node);
    while (current) |n| : (current = flat_tree.parentElement(n)) {
        const element = instanceOf(n) orelse continue;
        var roles = std.mem.tokenizeAny(u8, attribute(element, "role"), " \t\n\r\x0c");
        if (roles.next()) |role| {
            const landmarks = [_][2][]const u8{ .{ "navigation", "nav" }, .{ "banner", "header" }, .{ "contentinfo", "footer" }, .{ "complementary", "aside" }, .{ "main", "main" } };
            for (landmarks) |l| if (std.ascii.eqlIgnoreCase(role, l[0])) return l[1];
        }
        const name = htmlName(n) orelse continue;
        if (eql(name, "nav")) return "nav";
        if (eql(name, "aside")) return "aside";
        if (eql(name, "main")) return "main";
        if ((eql(name, "header") or eql(name, "footer")) and !inSectioning(n)) return name;
    }
    return "other";
}

/// Whether `node` is inside article, aside, main, nav or section: a header
/// or footer there is no banner or contentinfo (HTML-AAM).
fn inSectioning(node: *NodeBase) bool {
    var current = flat_tree.parentElement(node);
    while (current) |n| : (current = flat_tree.parentElement(n)) {
        const name = htmlName(n) orelse continue;
        for ([_][]const u8{ "article", "aside", "main", "nav", "section" }) |s| if (eql(name, s)) return true;
    }
    return false;
}

/// Whether a reader cannot see `node` (an area: its map's image, so the
/// map itself).
fn isHidden(styles: *dom.style.engine.TreeStyleReader, node: *NodeBase, name: []const u8) bool {
    const target = if (eql(name, "area")) (flat_tree.parentElement(node) orelse node) else node;
    const element = instanceOf(target) orelse return true;
    // Its style first, resolved with the dump's ancestor filter (GitHub
    // #557): the rendered check then reads the lineage's cached styles. No
    // style (an element out of the flat tree) is not being rendered.
    const held = (styles.computedStyle(element) catch return true) orelse return true;
    defer held.release();
    if (!(dom.style.engine.isBeingRenderedOrDelegating(element) catch false)) return true;
    return held.style.keyword(.visibility) != .visible;
}
