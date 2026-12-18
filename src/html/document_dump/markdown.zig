//! Markdown built directly from the live DOM (GitHub #465): a walk of the
//! flat tree that writes CommonMark (plus GFM's tables, task items and
//! strikethrough) into one output, with no HTML serialized and no second
//! parse. The HTML engine's dump operation (root.zig) calls it; nothing
//! outside the HTML engine reaches it.
//!
//! - THE FLAT TREE (CSS Scoping 1 section 2.2): a shadow host's children are
//!   its shadow root's - open or closed, as a reader sees both ([ruling
//!   md1-1] Q5) - and a slot's are its assigned nodes, or its own children
//!   when none are assigned; a host's unassigned light children are not in
//!   it.
//! - VISIBILITY comes from computed style, not attributes guessed at: an
//!   element is skipped when its computed `display` is `none`, its
//!   `visibility` is `hidden` or `collapse` (#465 skips the subtree, where
//!   CSS would still show a `visible` descendant), its contents when
//!   `content-visibility` skips them; and, by attribute, `inert`, `hidden`
//!   and `aria-hidden="true"`. Computed `white-space-collapse` decides
//!   whether text collapses or is kept (markdown_writer.WhiteSpace).
//! - URLS are the elements' own resolved URLs (the `href` getter, the image's
//!   `currentSrc`), absolute, with tracking parameters stripped.
//! - ITERATIVE: an explicit stack of frames, not recursion, so a deep tree
//!   cannot overflow the native stack (lane crash1 b2's 100,000-deep tree).
//!   Formatting that wraps its content (emphasis, links, list items, quotes)
//!   nests at most `max_nesting` deep; past it an element's text still comes
//!   out, unwrapped.
//!
//! The element mapping and what is left out are #465's tables; where the
//! issue leaves a choice, the choice and its reason are at the code that
//! makes it.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const NodeBase = dom.NodeBase;
const css = dom.style.css;
const Keyword = css.style_values.Keyword;
const Display = css.style_values.Display;
const writer = @import("markdown_writer.zig");
const fit_scoring = @import("fit_scoring.zig");
const focus = @import("../focus.zig");
const Sink = writer.Sink;
const WhiteSpace = writer.WhiteSpace;

/// The `--html-markdown-*` options (#465), as the CLI and MCP pass them.
pub const Options = struct {
    mode: Mode = .raw,
    links: Links = .@"inline",
    images: Images = .keep,
    /// A YAML header: title, url, canonical, lang, description.
    front_matter: bool = false,
    /// `--html-with-frames`: each frame's document inline, under a heading
    /// naming its URL (#465).
    with_frames: bool = false,
};

/// Frames inside frames are written this deep.
pub const max_frame_depth = 4;

/// `raw` keeps all visible content; `fit` also removes page chrome
/// (MCP: `full` and `content`, [ruling md1-1] Q3).
pub const Mode = enum { raw, fit };
pub const Links = enum { @"inline", references, none };
pub const Images = enum { keep, alt, none };

pub const Output = struct {
    /// OWNED by the allocator `write` took.
    text: []u8,
    /// Fit mode would have removed most of the page's text, so the page came
    /// out raw (#465: "falls back to raw for that page and says so").
    fell_back_to_raw: bool = false,
};

/// Markup nested deeper than this is written as plain text.
pub const max_nesting = 64;

/// Fit mode falls back to raw when what it removed is more than this many
/// times what it kept: "most of the page's text" read as three quarters, so
/// a docs page whose sidebar outweighs its article (MDN's) keeps fit mode.
const fit_fallback_ratio = 3;

/// The Markdown of `root` - a document, or an element of one - in
/// `document`. OWNED by `allocator`.
pub fn write(allocator: Allocator, document: *runtime.Instance, root: *runtime.Instance, options: Options) anyerror!Output {
    var walker = try Walker.init(allocator, document, options);
    defer walker.deinit();
    const is_document = root == document;
    try walker.run(root, is_document);
    if (options.mode == .fit and walker.removed_chars > fit_fallback_ratio * @max(walker.kept_chars, 1)) {
        var raw_options = options;
        raw_options.mode = .raw;
        var output = try write(allocator, document, root, raw_options);
        output.fell_back_to_raw = true;
        return output;
    }
    return .{ .text = try walker.finish(is_document) };
}

const html_namespace = "http://www.w3.org/1999/xhtml";
const svg_namespace = "http://www.w3.org/2000/svg";
const mathml_namespace = "http://www.w3.org/1998/Math/MathML";

/// The HTML elements the walk tells apart; everything else is `other`, laid
/// out by its computed display.
const Tag = enum {
    a,
    address,
    area,
    article,
    aside,
    audio,
    b,
    base,
    blockquote,
    br,
    button,
    canvas,
    caption,
    code,
    col,
    colgroup,
    datalist,
    dd,
    del,
    details,
    dialog,
    dl,
    dt,
    em,
    embed,
    figcaption,
    figure,
    footer,
    form,
    frame,
    frameset,
    h1,
    h2,
    h3,
    h4,
    h5,
    h6,
    head,
    header,
    hgroup,
    hr,
    i,
    iframe,
    img,
    input,
    kbd,
    label,
    li,
    link,
    listing,
    main,
    map,
    menu,
    meta,
    nav,
    noembed,
    noframes,
    noscript,
    object,
    ol,
    optgroup,
    option,
    p,
    param,
    picture,
    plaintext,
    pre,
    q,
    s,
    samp,
    script,
    search,
    select,
    source,
    strike,
    strong,
    style,
    summary,
    table,
    tbody,
    td,
    template,
    textarea,
    tfoot,
    th,
    thead,
    title,
    tr,
    track,
    tt,
    ul,
    video,
    wbr,
    xmp,
    // Phrasing elements whose flex or grid item box is read as an inline
    // atom (see `Walker.classify`).
    abbr,
    bdi,
    bdo,
    big,
    cite,
    data,
    dfn,
    font,
    ins,
    mark,
    small,
    span,
    sub,
    sup,
    time,
    u,
    @"var",
    other,
};

const tags = std.StaticStringMap(Tag).initComptime(blk: {
    const fields = @typeInfo(Tag).@"enum".field_names;
    var list: [fields.len - 1]struct { []const u8, Tag } = undefined;
    var n: usize = 0;
    for (fields) |name| {
        if (std.mem.eql(u8, name, "other")) continue;
        list[n] = .{ name, @field(Tag, name) };
        n += 1;
    }
    break :blk list;
});

fn isPhrasing(tag: Tag) bool {
    return switch (tag) {
        .a, .abbr, .b, .bdi, .bdo, .big, .cite, .code, .data, .del, .dfn, .em, .font, .i, .img, .ins, .kbd, .label, .mark, .q, .s, .samp, .small, .span, .strike, .strong, .sub, .sup, .time, .tt, .u, .@"var" => true,
        else => false,
    };
}

/// #465 "What is left out: always": content no reader sees, non-content
/// embeds, form controls and interactive chrome.
fn alwaysDropped(tag: Tag) bool {
    return switch (tag) {
        .script, .style, .template, .noscript, .noembed, .noframes, .head, .meta, .link, .title, .base => true,
        .canvas, .object, .embed, .audio, .video, .map, .area, .source, .track, .param => true,
        .select, .option, .optgroup, .datalist, .textarea, .button => true,
        .col, .colgroup, .frameset, .wbr => true,
        else => false,
    };
}

/// fit mode's landmark roles (#465 "Fit mode only").
const chrome_roles = [_][]const u8{ "navigation", "banner", "contentinfo", "complementary", "search", "dialog", "alertdialog", "menu", "menubar" };

const Style = struct {
    display: Display,
    visible: bool,
    white_space: WhiteSpace,
    skips_contents: bool,
    alignment: Alignment,
};

const Alignment = enum { none, left, center, right };

/// The reader of computed style a dump keeps for all of its reads (GitHub
/// #557): each element's style resolved with the ancestor filter, as the
/// style update resolves it (dom.style.engine.TreeStyleReader).
const StyleReader = dom.style.engine.TreeStyleReader;

/// The element's computed style, copied out (no held style outlives the
/// read: resolving a descendant's can evict an ancestor's). Null for an
/// element with none (not in the flat tree of a rendered document).
fn readStyle(styles: *StyleReader, element: *runtime.Instance) !?Style {
    const held = (try styles.computedStyle(element)) orelse return null;
    defer held.release();
    const style = held.style;
    return .{
        .display = style.display(),
        .visible = style.keyword(.visibility) == .visible,
        .white_space = switch (style.keyword(.white_space_collapse)) {
            .preserve, .break_spaces, .preserve_spaces => .preserve,
            .preserve_breaks => .preserve_breaks,
            else => .collapse,
        },
        .skips_contents = dom.style.content_visibility.contentsSkipped(element, style),
        .alignment = switch (style.keyword(.text_align)) {
            .left, ._webkit_left => .left,
            .right, ._webkit_right => .right,
            .center, ._webkit_center => .center,
            else => .none,
        },
    };
}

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

const Names = struct { tag: Tag, namespace: enum { html, svg, mathml, other }, local: []const u8 };

/// An element's names; null for any other node (a document, a fragment, a
/// shadow root: the walk's parents are not all elements).
fn namesOf(element: *runtime.Instance) ?Names {
    const node = dom.instance_bridge.getNodeBase(element) orelse return null;
    if (node.node_type != NodeBase.ELEMENT_NODE) return null;
    const names = dom.node_creation.elementNames(element) orelse return null;
    const ns = names.namespace orelse "";
    if (std.mem.eql(u8, ns, html_namespace)) return .{ .tag = tags.get(names.local_name) orelse .other, .namespace = .html, .local = names.local_name };
    if (std.mem.eql(u8, ns, svg_namespace)) return .{ .tag = .other, .namespace = .svg, .local = names.local_name };
    if (std.mem.eql(u8, ns, mathml_namespace)) return .{ .tag = .other, .namespace = .mathml, .local = names.local_name };
    return .{ .tag = .other, .namespace = .other, .local = names.local_name };
}

/// Whether `value`'s space-separated tokens include `token` (ASCII case-
/// insensitively, as `rel` and `role` compare).
fn hasToken(value: []const u8, token: []const u8) bool {
    var it = std.mem.tokenizeAny(u8, value, " \t\n\r\x0c");
    while (it.next()) |t| if (std.ascii.eqlIgnoreCase(t, token)) return true;
    return false;
}

/// A string an IDL getter returned (a DOMString, or a USVString the
/// getter allocated from the instance's allocator), copied into
/// `allocator` and the getter's freed.
fn ownString(allocator: Allocator, element: *runtime.Instance, value: anytype) ![]u8 {
    if (@TypeOf(value) == runtime.DOMString) {
        var string = value;
        defer string.deinit(element.ctx.allocator);
        return allocator.dupe(u8, string.asSlice());
    }
    defer element.ctx.allocator.free(value);
    return allocator.dupe(u8, value);
}

// ============================================================================
// The tree walk
// ============================================================================

const Emphasis = enum { strong, em, del };

const Kind = union(enum) {
    /// The root: the document or the element a dump names.
    root,
    /// An inline element with no Markdown of its own.
    transparent,
    /// A block: a blank line before and after.
    block,
    /// An inline atom - a flex or grid item, an inline-block, a layout
    /// table's cell: a space before and after, so two that touch do not
    /// read as one word (#465's "Get started" + "Request a demo").
    spaced,
    heading: u8,
    list: struct { ordered: bool, next: i64, step: i64, written: u32 = 0 },
    item: struct { task: ?bool = null },
    quote,
    code_block: struct { language: ?[]u8 },
    inline_code,
    emphasis: Emphasis,
    link: struct { url: []u8, title: []u8 },
    q,
    table: *Table,
    row: struct { header_section: bool },
    cell: struct { header: bool, colspan: u32, rowspan: u32, alignment: Alignment },
    caption,
    term,
    summary,
    figure: struct { caption: std.ArrayList(u8) = .empty },
    figcaption,
    /// A frame's document, written under a heading naming its URL.
    frame_document: struct { url: []u8 },
};

const Children = union(enum) {
    none,
    siblings: ?*NodeBase,
    assigned: struct { slot: *NodeBase, index: usize },
};

/// What a frame's descendants inherit.
const Inherited = struct {
    /// Inside a code block (flattened to its text) or inline code.
    code: enum { none, span, block } = .none,
    link: bool = false,
    heading: bool = false,
    strong: bool = false,
    em: bool = false,
    del: bool = false,
    /// Inside `article` or `main` (fit mode keeps their `header`).
    article_or_main: bool = false,
    /// The nearest data table's, list's, item's and figure's frames.
    table: ?u32 = null,
    list: ?u32 = null,
    item: ?u32 = null,
    figure: ?u32 = null,
    /// Sinks opened by wrapping frames above (for `max_nesting`).
    depth: u16 = 0,
    /// Frame documents above (for `max_frame_depth`).
    frames: u8 = 0,
};

const Frame = struct {
    node: *NodeBase,
    /// The element's tag, found once when it was entered (`other` for a
    /// document's frame): its children's inheritance reads it.
    tag: Tag = .other,
    kind: Kind,
    children: Children,
    white_space: WhiteSpace,
    /// The children are flex or grid items.
    flex_container: bool = false,
    owns_sink: bool = false,
    in: Inherited,
    /// What the last child was, for #465's touching inline elements.
    previous: enum { none, text, atom, other } = .none,
};

const Table = struct {
    rows: std.ArrayList(Row) = .empty,
    caption: std.ArrayList(u8) = .empty,

    const Row = struct {
        cells: std.ArrayList(Cell) = .empty,
        header: bool,
    };
    const Cell = struct {
        text: []u8,
        header: bool,
        colspan: u32,
        rowspan: u32,
        alignment: Alignment,
    };

    fn deinit(self: *Table, allocator: Allocator) void {
        for (self.rows.items) |*row| {
            for (row.cells.items) |cell| allocator.free(cell.text);
            row.cells.deinit(allocator);
        }
        self.rows.deinit(allocator);
        self.caption.deinit(allocator);
    }
};

const Reference = struct { url: []u8, title: []u8 };

/// A link's destination and title, borrowed.
const LinkTarget = struct { url: []const u8, title: []const u8 };

const Walker = struct {
    allocator: Allocator,
    document: *runtime.Instance,
    options: Options,
    /// The document's URL, for same-page links (fragment links to a
    /// heading, skip links). OWNED.
    document_url: []u8,
    frames: std.ArrayList(Frame) = .empty,
    sinks: std.ArrayList(Sink) = .empty,
    references: std.ArrayList(Reference) = .empty,
    /// Fit mode's measure: text bytes written, and in subtrees fit removed.
    kept_chars: usize = 0,
    removed_chars: usize = 0,
    /// Fit mode's main heading (the first rendered h1), and whether the walk
    /// wrote it.
    main_heading: ?*NodeBase = null,
    main_heading_written: bool = false,
    /// A language caption read beside a code block (#465 source 3), for the
    /// `pre` it stands before.
    caption_language: ?struct { pre: *NodeBase, language: []u8 } = null,
    /// Fit mode's block scores (fit_scoring.zig).
    scorer: ?fit_scoring.Scorer = null,
    /// Every computed style the walk and its scoring read.
    styles: StyleReader,

    fn init(allocator: Allocator, document: *runtime.Instance, options: Options) !Walker {
        const url = try ownString(allocator, document, try interfaces.Document.get_URL(document));
        return .{ .allocator = allocator, .document = document, .options = options, .document_url = url, .styles = .init(allocator) };
    }

    fn deinit(self: *Walker) void {
        while (self.frames.items.len > 0) {
            var frame = self.frames.pop().?;
            self.freeKind(&frame.kind);
        }
        self.frames.deinit(self.allocator);
        for (self.sinks.items) |*s| s.deinit(self.allocator);
        self.sinks.deinit(self.allocator);
        for (self.references.items) |r| {
            self.allocator.free(r.url);
            self.allocator.free(r.title);
        }
        self.references.deinit(self.allocator);
        self.allocator.free(self.document_url);
        if (self.caption_language) |c| self.allocator.free(c.language);
        if (self.scorer) |*s| s.deinit(self.allocator);
        self.styles.deinit();
    }

    fn freeKind(self: *Walker, kind: *Kind) void {
        switch (kind.*) {
            .code_block => |c| if (c.language) |l| self.allocator.free(l),
            .link => |l| {
                self.allocator.free(l.url);
                self.allocator.free(l.title);
            },
            .table => |t| {
                t.deinit(self.allocator);
                self.allocator.destroy(t);
            },
            .figure => |*f| f.caption.deinit(self.allocator),
            .frame_document => |f| self.allocator.free(f.url),
            else => {},
        }
        kind.* = .transparent;
    }

    fn sink(self: *Walker) *Sink {
        return &self.sinks.items[self.sinks.items.len - 1];
    }

    fn pushSink(self: *Walker, context: writer.Context) !void {
        try self.sinks.append(self.allocator, .init(context));
    }

    fn run(self: *Walker, root: *runtime.Instance, is_document: bool) !void {
        try self.pushSink(.block);
        const root_node = dom.instance_bridge.getNodeBase(root) orelse return;
        if (self.options.mode == .fit and is_document) self.main_heading = firstRenderedH1(&self.styles, root_node);
        if (self.options.mode == .fit) self.scorer = try fit_scoring.Scorer.init(self.allocator, root_node, &self.styles);
        if (is_document) {
            try self.frames.append(self.allocator, .{
                .node = root_node,
                .kind = .root,
                .children = .{ .siblings = root_node.firstChild() },
                .white_space = .collapse,
                .in = .{},
            });
        } else {
            try self.enter(root_node, null);
        }
        while (self.frames.items.len > 0) {
            const index = self.frames.items.len - 1;
            const child = self.nextChild(index) orelse {
                try self.exit();
                continue;
            };
            switch (child.node_type) {
                NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => try self.textNode(child, index),
                NodeBase.ELEMENT_NODE => try self.enter(child, index),
                else => {},
            }
        }
    }

    fn nextChild(self: *Walker, index: usize) ?*NodeBase {
        const frame = &self.frames.items[index];
        switch (frame.children) {
            .none => return null,
            .siblings => |next| {
                const node = next orelse return null;
                frame.children = .{ .siblings = node.next_sibling };
                return node;
            },
            .assigned => |*assigned| {
                const state = dom.slot_helpers.slotState(assigned.slot) orelse return null;
                while (assigned.index < state.assigned_nodes.items.len) {
                    const ref = state.assigned_nodes.items[assigned.index];
                    assigned.index += 1;
                    if (ref.get()) |node| return node;
                }
                return null;
            },
        }
    }

    /// The flat-tree children of `node`.
    fn childrenOf(node: *NodeBase, element: *runtime.Instance, tag: Tag) Children {
        if (tag == .template) return .none;
        if (node.is_shadow_host) {
            if (dom.shadow_hosts.rootForHost(element)) |shadow| {
                const shadow_node = dom.instance_bridge.getNodeBase(shadow) orelse return .none;
                return .{ .siblings = shadow_node.firstChild() };
            }
        }
        if (dom.slot_helpers.slotState(node)) |state| {
            if (state.hasAssignedNodes()) return .{ .assigned = .{ .slot = node, .index = 0 } };
        }
        return .{ .siblings = node.firstChild() };
    }

    fn textNode(self: *Walker, node: *NodeBase, parent_index: usize) !void {
        const parent = &self.frames.items[parent_index];
        const instance = instanceOf(node) orelse return;
        const data = dom.character_data.dataOf(instance) orelse return;
        // White space between a list's items or a table's parts is the
        // markup's, not text (CSS Tables drops it; a list's has no box).
        switch (parent.kind) {
            .list, .table, .row => if (isAllWhiteSpace(data)) return,
            else => {},
        }
        parent.previous = .text;
        self.kept_chars += try self.sink().text(self.allocator, data, parent.white_space);
    }

    fn enter(self: *Walker, node: *NodeBase, parent_index: ?usize) !void {
        const element = instanceOf(node) orelse return;
        const names = namesOf(element) orelse return;
        const parent_in: Inherited = if (parent_index) |i| self.childInherited(i) else .{};
        const is_root = parent_index == null;

        // SVG: a non-content embed. MathML: its TeX, alttext or text.
        if (names.namespace == .svg) return;
        if (names.namespace == .mathml) {
            if (std.mem.eql(u8, names.local, "math")) try self.math(element, node);
            return;
        }
        const tag = names.tag;
        if (alwaysDropped(tag)) return;
        if (tag == .dialog and !hasAttribute(element, "open")) return;
        if (hasAttribute(element, "hidden") or hasAttribute(element, "inert")) return;
        if (std.ascii.eqlIgnoreCase(attribute(element, "aria-hidden"), "true")) return;
        if (tag == .label and parent_in.item == null) return;
        if (self.options.mode == .fit and !is_root and fitRemoves(element, tag, parent_in.article_or_main)) {
            self.removed_chars += visibleTextLength(&self.styles, node);
            return;
        }
        if (tag == .a and self.notContentLink(element, parent_in)) return;
        if (self.besideCodeBlock(element, node, tag)) return;

        const style = (try readStyle(&self.styles, element)) orelse defaultStyle(tag);
        if (style.display.box == .none or !style.visible) return;
        // Fit mode's scoring (fit_scoring.zig): chrome the landmarks did not
        // name. Never inside code, whose text is the code's.
        if (self.scorer) |*scorer| if (!is_root and parent_in.code == .none and names.namespace == .html) {
            const block = isBlockLevel(style.display) or (style.display.box == .normal and style.display.inner != .flow);
            if (scorer.drops(node, element, names.local, block)) {
                self.removed_chars += scorer.statsOf(node).text;
                return;
            }
        };

        switch (tag) {
            .br => return self.lineBreak(parent_in),
            .hr => {
                if (parent_in.code != .none or parent_in.heading) return;
                return self.sink().block(self.allocator, "---", 2);
            },
            .img => return self.image(element, parent_index),
            .input => return self.input(element, parent_in),
            .iframe, .frame => return self.iframe(element, tag, parent_in),
            else => {},
        }

        const kind = try self.classify(element, node, tag, style, parent_index, parent_in);
        var frame: Frame = .{
            .node = node,
            .tag = tag,
            .kind = kind,
            .children = if (style.skips_contents) .none else childrenOf(node, element, tag),
            .white_space = style.white_space,
            .flex_container = style.display.box == .normal and (style.display.inner == .flex or style.display.inner == .grid),
            .in = parent_in,
        };
        errdefer self.freeKind(&frame.kind);
        if (parent_index) |i| {
            const parent = &self.frames.items[i];
            const atom = frame.kind == .link or frame.kind == .spaced;
            if (atom and parent.previous == .atom) self.sink().space();
            parent.previous = if (atom) .atom else .other;
        }
        try self.open(&frame);
        try self.frames.append(self.allocator, frame);
    }

    /// What `parent_index`'s children inherit.
    fn childInherited(self: *Walker, parent_index: usize) Inherited {
        const parent = &self.frames.items[parent_index];
        var in = parent.in;
        const index: u32 = @intCast(parent_index);
        switch (parent.kind) {
            .code_block => in.code = .block,
            .inline_code => if (in.code == .none) {
                in.code = .span;
            },
            .link => in.link = true,
            .heading => in.heading = true,
            .emphasis => |e| switch (e) {
                .strong => in.strong = true,
                .em => in.em = true,
                .del => in.del = true,
            },
            .table => in.table = index,
            .list => in.list = index,
            .item => in.item = index,
            .figure => in.figure = index,
            else => {},
        }
        if (parent.tag == .article or parent.tag == .main) in.article_or_main = true;
        if (parent.owns_sink) in.depth += 1;
        return in;
    }

    /// The Markdown an element makes (#465's element mapping), from its
    /// tag, then its computed display.
    fn classify(self: *Walker, element: *runtime.Instance, node: *NodeBase, tag: Tag, style: Style, parent_index: ?usize, in: Inherited) !Kind {
        const too_deep = in.depth >= max_nesting;
        // Inside code everything is the code's text: a block-level element
        // is a line of it.
        if (in.code != .none) return if (in.code == .block and isBlockLevel(style.display)) .block else .transparent;
        switch (tag) {
            .h1, .h2, .h3, .h4, .h5, .h6 => {
                if (in.heading or in.table != null or too_deep) return .block;
                return .{ .heading = switch (tag) {
                    .h1 => 1,
                    .h2 => 2,
                    .h3 => 3,
                    .h4 => 4,
                    .h5 => 5,
                    else => 6,
                } };
            },
            .p, .address, .hgroup => return .block,
            .ul, .ol, .menu => {
                if (too_deep) return .block;
                const ordered = tag == .ol;
                const reversed = ordered and hasAttribute(element, "reversed");
                var start: i64 = 1;
                if (ordered) {
                    if (std.fmt.parseInt(i64, std.mem.trim(u8, attribute(element, "start"), " \t\n\r\x0c"), 10)) |s| {
                        start = s;
                    } else |_| if (reversed) {
                        start = @intCast(countItems(node));
                    }
                }
                return .{ .list = .{ .ordered = ordered, .next = start, .step = if (reversed) -1 else 1 } };
            },
            .li => return if (too_deep or in.heading or in.table != null) .block else .{ .item = .{} },
            .blockquote => return if (too_deep or in.heading or in.table != null) .block else .quote,
            .pre, .listing, .xmp, .plaintext => return if (in.heading or in.table != null) .block else .{ .code_block = .{ .language = try self.codeLanguage(element, node) } },
            .code, .kbd, .samp, .tt => {
                // A block-level code element that keeps its white space is a
                // code block whatever its tag (#465: computed white-space
                // decides, "whatever the tag").
                if (tag == .code and isBlockLevel(style.display) and style.white_space == .preserve and !in.heading and in.table == null)
                    return .{ .code_block = .{ .language = try self.codeLanguage(element, node) } };
                return .inline_code;
            },
            .strong, .b => return if (in.strong or too_deep) .transparent else .{ .emphasis = .strong },
            .em, .i => return if (in.em or too_deep) .transparent else .{ .emphasis = .em },
            .del, .s, .strike => return if (in.del or too_deep) .transparent else .{ .emphasis = .del },
            .a => return self.link(element, in),
            .q => return .q,
            .table => {
                if (in.table == null and !too_deep and isDataTable(node, element)) {
                    const table = try self.allocator.create(Table);
                    table.* = .{};
                    return .{ .table = table };
                }
                return .block;
            },
            .tr => return if (in.table != null and directTableRow(self, node, in)) .{ .row = .{ .header_section = parentTag(node) == .thead } } else .block,
            .td, .th => {
                if (in.table != null and directTableRow(self, node.parent_node orelse node, in)) {
                    const colspan = std.fmt.parseInt(u32, attribute(element, "colspan"), 10) catch 1;
                    const rowspan = std.fmt.parseInt(u32, attribute(element, "rowspan"), 10) catch 1;
                    // The cell's align attribute, else its computed
                    // text-align (#465). A th's computed `center` is the
                    // user agent's (html.css `-internal-th-center`, which
                    // computes to center), indistinguishable there from an
                    // author's: only the attribute says center for a th.
                    var alignment = alignmentOf(attribute(element, "align"));
                    if (alignment == .none) alignment = style.alignment;
                    if (tag == .th and alignment == .center and alignmentOf(attribute(element, "align")) != .center) alignment = .none;
                    return .{ .cell = .{ .header = tag == .th, .colspan = std.math.clamp(colspan, 1, 1000), .rowspan = std.math.clamp(rowspan, 0, 65534), .alignment = alignment } };
                }
                return .spaced;
            },
            .caption => return if (in.table != null) .caption else .block,
            .thead, .tbody, .tfoot => return if (in.table != null) .transparent else .block,
            .dl, .dd, .details => return .block,
            .dt => return if (in.heading or in.table != null or too_deep) .block else .term,
            .summary => return if (in.heading or in.table != null or too_deep) .block else .summary,
            .figure => return .{ .figure = .{} },
            .figcaption => return if (in.figure != null and !too_deep) .figcaption else .block,
            .label, .picture => return .transparent,
            else => {},
        }
        // Everything else by its computed display (CSS Display 3): a
        // block-level box is a block; an inline-level box that is not plain
        // inline flow (inline-block, inline-flex, a table cell) is an atom.
        // A phrasing element that is a flex or grid item was blockified
        // (Display 3 section 2.7), but reads as the inline atom it sits
        // beside: a row of buttons or tags is not a column of paragraphs.
        const flex_item = if (parent_index) |i| self.frames.items[i].flex_container else false;
        if (flex_item and isPhrasing(tag)) return .spaced;
        if (style.display.box == .contents) return .transparent;
        if (isBlockLevel(style.display)) return .block;
        if (style.display.box == .internal and style.display.internal == .table_cell) return .spaced;
        if (style.display.box == .normal and style.display.inner != .flow) return .spaced;
        return .transparent;
    }

    /// Open the frame's Markdown: a block boundary, a sink of its own.
    fn open(self: *Walker, frame: *Frame) !void {
        switch (frame.kind) {
            .root, .transparent => {},
            .block => self.sink().boundary(if (frame.in.code == .block) 1 else 2),
            .spaced => self.sink().space(),
            .heading, .term, .summary, .caption, .figcaption => try self.openSink(frame, .line),
            .list => self.sink().boundary(if (frame.in.item != null and self.sink().context == .block and self.itemSinkIsTop(frame.in)) 1 else 2),
            .item, .quote => try self.openSink(frame, .block),
            .code_block => try self.openSink(frame, .verbatim),
            .inline_code => try self.openSink(frame, .code),
            .emphasis => try self.openSink(frame, .inline_),
            .link => {
                try self.openSink(frame, .inline_);
                self.sink().escape_close_bracket = true;
            },
            .q => try self.sink().markup(self.allocator, "\""),
            .table => self.sink().boundary(2),
            .row => {
                const table = self.tableOf(frame.in) orelse return;
                try table.rows.append(self.allocator, .{ .header = frame.kind.row.header_section });
            },
            .cell => try self.openSink(frame, .cell),
            .figure => self.sink().boundary(2),
            .frame_document => try self.openSink(frame, .block),
        }
    }

    fn openSink(self: *Walker, frame: *Frame, context: writer.Context) !void {
        try self.pushSink(context);
        frame.owns_sink = true;
    }

    /// Whether the sink on top is the nearest list item's own (a nested
    /// list directly in the item's content).
    fn itemSinkIsTop(self: *Walker, in: Inherited) bool {
        const item = in.item orelse return false;
        var i = self.frames.items.len;
        while (i > item + 1) {
            i -= 1;
            if (self.frames.items[i].owns_sink) return false;
        }
        return true;
    }

    fn tableOf(self: *Walker, in: Inherited) ?*Table {
        const index = in.table orelse return null;
        return switch (self.frames.items[index].kind) {
            .table => |t| t,
            else => null,
        };
    }

    /// Close the top frame: its Markdown written into the sink below.
    fn exit(self: *Walker) !void {
        var frame = self.frames.pop().?;
        defer self.freeKind(&frame.kind);
        var own: ?Sink = if (frame.owns_sink) self.sinks.pop().? else null;
        defer if (own) |*s| s.deinit(self.allocator);
        const a = self.allocator;
        switch (frame.kind) {
            .root, .transparent => {},
            .block => self.sink().boundary(if (frame.in.code == .block) 1 else 2),
            .spaced => self.sink().space(),
            .heading => |level| {
                const content = std.mem.trim(u8, own.?.bytes.items, " ");
                if (content.len == 0) return self.sink().boundary(2);
                var line: std.ArrayList(u8) = .empty;
                defer line.deinit(a);
                try line.appendNTimes(a, '#', level);
                try line.append(a, ' ');
                try line.appendSlice(a, content);
                try self.sink().block(a, line.items, 2);
                if (frame.node == self.main_heading) self.main_heading_written = true;
            },
            .term, .summary => {
                const content = std.mem.trim(u8, own.?.bytes.items, " ");
                if (content.len == 0) return self.sink().boundary(2);
                var line: std.ArrayList(u8) = .empty;
                defer line.deinit(a);
                try line.appendSlice(a, "**");
                try line.appendSlice(a, content);
                try line.appendSlice(a, "**");
                try self.sink().block(a, line.items, 2);
            },
            .caption => {
                const content = std.mem.trim(u8, own.?.bytes.items, " ");
                if (self.tableOf(frame.in)) |table| {
                    if (table.caption.items.len > 0 and content.len > 0) try table.caption.append(a, ' ');
                    try table.caption.appendSlice(a, content);
                }
            },
            .frame_document => |f| {
                const content = own.?.bytes.items;
                if (std.mem.trim(u8, content, " \n").len == 0) return;
                var heading: std.ArrayList(u8) = .empty;
                defer heading.deinit(a);
                try heading.appendSlice(a, "## Frame: ");
                try writer.appendEscaped(a, &heading, f.url, .{});
                try self.sink().block(a, heading.items, 2);
                try self.sink().block(a, content, 2);
            },
            .figcaption => {
                const content = std.mem.trim(u8, own.?.bytes.items, " ");
                if (frame.in.figure) |index| switch (self.frames.items[index].kind) {
                    .figure => |*f| {
                        if (f.caption.items.len > 0 and content.len > 0) try f.caption.append(a, ' ');
                        try f.caption.appendSlice(a, content);
                    },
                    else => {},
                };
            },
            .figure => |f| {
                self.sink().boundary(2);
                if (f.caption.items.len > 0) {
                    var line: std.ArrayList(u8) = .empty;
                    defer line.deinit(a);
                    try line.append(a, '*');
                    try line.appendSlice(a, f.caption.items);
                    try line.append(a, '*');
                    try self.sink().block(a, line.items, 2);
                }
            },
            .list => self.sink().boundary(2),
            .item => |item| try self.writeItem(&frame, &own.?, item.task),
            .quote => {
                const content = own.?.bytes.items;
                if (content.len == 0) return self.sink().boundary(2);
                var lines: std.ArrayList(u8) = .empty;
                defer lines.deinit(a);
                try writer.blockQuote(a, &lines, content);
                try self.sink().block(a, lines.items, 2);
            },
            .code_block => |c| {
                const code = std.mem.trimEnd(u8, own.?.bytes.items, "\n");
                if (std.mem.trim(u8, code, " \t\n").len == 0) return self.sink().boundary(2);
                var lines: std.ArrayList(u8) = .empty;
                defer lines.deinit(a);
                try writer.codeFence(a, &lines, c.language, code);
                try self.sink().block(a, lines.items, 2);
            },
            .inline_code => {
                const s = &own.?;
                const code = std.mem.trim(u8, s.bytes.items, " ");
                if (code.len == 0) {
                    if (s.leading_space or s.owed_spaces > 0) self.sink().space();
                    return;
                }
                if (s.leading_space) self.sink().space();
                var span: std.ArrayList(u8) = .empty;
                defer span.deinit(a);
                try writer.codeSpan(a, &span, code);
                try self.sink().markup(a, span.items);
                if (s.owed_spaces > 0) self.sink().space();
            },
            .emphasis => |e| {
                const marker = switch (e) {
                    .strong => "**",
                    .em => "*",
                    .del => "~~",
                };
                try self.unwrapInline(&own.?, marker, null);
            },
            .link => |l| try self.unwrapInline(&own.?, "", .{ .url = l.url, .title = l.title }),
            .q => try self.sink().markup(a, "\""),
            .table => |t| try self.writeTable(t),
            .row => {},
            .cell => |c| {
                const table = self.tableOf(frame.in) orelse return;
                if (table.rows.items.len == 0) try table.rows.append(a, .{ .header = false });
                const row = &table.rows.items[table.rows.items.len - 1];
                const content = try a.dupe(u8, std.mem.trim(u8, own.?.bytes.items, " "));
                errdefer a.free(content);
                try row.cells.append(a, .{ .text = content, .header = c.header, .colspan = c.colspan, .rowspan = c.rowspan, .alignment = c.alignment });
            },
        }
    }

    /// An inline wrapper's end: emphasis markers or a link around its
    /// content, its edge white space and block boundaries moved outside.
    fn unwrapInline(self: *Walker, own: *Sink, marker: []const u8, link_target: ?LinkTarget) !void {
        const a = self.allocator;
        const below = self.sink();
        if (own.leading_breaks > 0) below.boundary(own.leading_breaks);
        if (own.leading_space) below.space();
        const content = std.mem.trimEnd(u8, own.bytes.items, " ");
        if (content.len > 0) {
            var out: std.ArrayList(u8) = .empty;
            defer out.deinit(a);
            const newline = std.mem.indexOfScalar(u8, content, '\n');
            if (link_target) |target| {
                // A link around blocks (a card: a heading and a summary in
                // one `a`): the link wraps the first line's text, after its
                // block marker; the rest stays as it is.
                const first_end = newline orelse content.len;
                const first = content[0..first_end];
                const prefix_len = blockPrefixLength(first);
                if (prefix_len < first.len) {
                    try out.appendSlice(a, first[0..prefix_len]);
                    try self.appendLink(&out, first[prefix_len..], target);
                    try out.appendSlice(a, content[first_end..]);
                } else {
                    try out.appendSlice(a, content);
                }
            } else if (newline != null) {
                // Emphasis across blocks cannot be written: the text alone.
                try out.appendSlice(a, content);
            } else {
                try out.appendSlice(a, marker);
                try out.appendSlice(a, content);
                try out.appendSlice(a, marker);
            }
            if (newline != null and below.context == .block) {
                below.boundary(1);
            }
            try below.markup(a, out.items);
        }
        if (own.owed_breaks > 0) below.boundary(own.owed_breaks) else if (own.owed_hard_break) below.hardBreak() else if (own.owed_spaces > 0) below.space();
    }

    fn appendLink(self: *Walker, out: *std.ArrayList(u8), text: []const u8, target: LinkTarget) !void {
        const a = self.allocator;
        try out.append(a, '[');
        try out.appendSlice(a, text);
        try out.append(a, ']');
        switch (self.options.links) {
            .references => {
                const n = try self.referenceNumber(target.url, target.title);
                try out.print(a, "[{d}]", .{n});
            },
            else => {
                try out.append(a, '(');
                try writer.appendDestination(a, out, target.url);
                if (target.title.len > 0) try writer.appendTitle(a, out, target.title);
                try out.append(a, ')');
            },
        }
    }

    fn referenceNumber(self: *Walker, url: []const u8, title: []const u8) !usize {
        for (self.references.items, 1..) |r, n| {
            if (std.mem.eql(u8, r.url, url) and std.mem.eql(u8, r.title, title)) return n;
        }
        const u = try self.allocator.dupe(u8, url);
        errdefer self.allocator.free(u);
        const t = try self.allocator.dupe(u8, title);
        errdefer self.allocator.free(t);
        try self.references.append(self.allocator, .{ .url = u, .title = t });
        return self.references.items.len;
    }

    fn writeItem(self: *Walker, frame: *Frame, own: *Sink, task: ?bool) !void {
        const a = self.allocator;
        var marker_buffer: [32]u8 = undefined;
        var marker: []const u8 = "- ";
        var list_written: ?*u32 = null;
        if (frame.in.list) |index| switch (self.frames.items[index].kind) {
            .list => |*list| {
                list_written = &list.written;
                if (list.ordered) {
                    const element = instanceOf(frame.node).?;
                    var number = list.next;
                    // HTML 4.4.8: an li's value attribute is its ordinal
                    // value, and the following items count on from it.
                    if (std.fmt.parseInt(i64, std.mem.trim(u8, attribute(element, "value"), " \t\n\r\x0c"), 10)) |v| number = v else |_| {}
                    list.next = number + list.step;
                    // CommonMark 5.2: an ordered list marker is 0-9 digits.
                    marker = try std.fmt.bufPrint(&marker_buffer, "{d}. ", .{std.math.clamp(number, 0, 999_999_999)});
                }
            },
            else => {},
        };
        const content = own.bytes.items;
        // #465 drops empty list items.
        if (content.len == 0 and task == null) return;
        var lines: std.ArrayList(u8) = .empty;
        defer lines.deinit(a);
        try writer.listItem(a, &lines, marker, task, content);
        const below = self.sink();
        // A list's items are one line apart; its first comes after the
        // boundary the list opened with.
        if (list_written) |written| {
            if (written.* > 0) below.boundary(1);
            written.* += 1;
        } else below.boundary(2);
        try below.markup(a, lines.items);
        below.boundary(if (list_written != null) 1 else 2);
    }

    fn writeTable(self: *Walker, table: *Table) !void {
        const a = self.allocator;
        // The grid: a colspan's cells repeat as empty ones (#465); a rowspan
        // leaves empty cells in the rows below.
        var grid: std.ArrayList(std.ArrayList(?usize)) = .empty;
        defer {
            for (grid.items) |*row| row.deinit(a);
            grid.deinit(a);
        }
        var cells: std.ArrayList(*const Table.Cell) = .empty;
        defer cells.deinit(a);
        var columns: usize = 0;
        for (table.rows.items, 0..) |row, r| {
            while (grid.items.len <= r) try grid.append(a, .empty);
            var column: usize = 0;
            for (row.cells.items) |*cell| {
                while (column < grid.items[r].items.len and grid.items[r].items[column] != null) column += 1;
                const span_rows: usize = if (cell.rowspan == 0) table.rows.items.len - r else cell.rowspan;
                for (0..span_rows) |dr| {
                    const rr = r + dr;
                    if (rr >= table.rows.items.len) break;
                    while (grid.items.len <= rr) try grid.append(a, .empty);
                    for (0..cell.colspan) |dc| {
                        const cc = column + dc;
                        while (grid.items[rr].items.len <= cc) try grid.items[rr].append(a, null);
                        // The cell's text in its first slot; an index past
                        // `cells` (maxInt) marks a slot it spans, written empty.
                        grid.items[rr].items[cc] = if (dr == 0 and dc == 0) cells.items.len else std.math.maxInt(usize);
                    }
                }
                try cells.append(a, cell);
                column += cell.colspan;
            }
            columns = @max(columns, grid.items[r].items.len);
        }
        if (columns == 0) return;
        var any_text = table.caption.items.len > 0;
        for (cells.items) |cell| if (cell.text.len > 0) {
            any_text = true;
        };
        if (!any_text) return;
        // The header row: the first row when it is the table's header (in
        // thead, or every cell a th); else GFM's required header row is
        // left empty rather than invented from the data.
        const first_is_header = table.rows.items.len > 0 and (table.rows.items[0].header or allHeaderCells(table.rows.items[0]));
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(a);
        const alignment_row: ?usize = if (grid.items.len > 0) 0 else null;
        if (first_is_header) {
            try self.tableRow(&out, grid.items[0].items, cells.items, columns);
        } else {
            try self.tableRow(&out, &.{}, cells.items, columns);
        }
        try out.append(a, '\n');
        // The delimiter row, aligned by the header cells' align or computed
        // text-align (#465); a th's user-agent centering is no choice.
        try out.append(a, '|');
        for (0..columns) |c| {
            var alignment: Alignment = .none;
            if (alignment_row) |ar| if (c < grid.items[ar].items.len) if (grid.items[ar].items[c]) |ci| if (ci < cells.items.len) {
                alignment = cells.items[ci].alignment;
            };
            try out.appendSlice(a, switch (alignment) {
                .none => " --- |",
                .left => " :--- |",
                .right => " ---: |",
                .center => " :---: |",
            });
        }
        for (grid.items[@intFromBool(first_is_header)..]) |row| {
            try out.append(a, '\n');
            try self.tableRow(&out, row.items, cells.items, columns);
        }
        const below = self.sink();
        if (table.caption.items.len > 0) try below.block(a, table.caption.items, 2);
        try below.block(a, out.items, 2);
    }

    fn tableRow(self: *Walker, out: *std.ArrayList(u8), row: []const ?usize, cells: []const *const Table.Cell, columns: usize) !void {
        const a = self.allocator;
        try out.append(a, '|');
        for (0..columns) |c| {
            const text: []const u8 = if (c < row.len) (if (row[c]) |ci| (if (ci < cells.len) cells[ci].text else "") else "") else "";
            try out.append(a, ' ');
            try out.appendSlice(a, text);
            try out.appendSlice(a, " |");
        }
    }

    fn lineBreak(self: *Walker, in: Inherited) void {
        const s = self.sink();
        switch (s.context) {
            // A newline inside code; a space where a line must stay one line.
            .verbatim => s.hardBreak(),
            .code, .line, .cell => s.space(),
            else => if (in.code == .none) s.hardBreak() else s.space(),
        }
    }

    fn image(self: *Walker, element: *runtime.Instance, parent_index: ?usize) !void {
        if (self.options.images == .none) return;
        const a = self.allocator;
        if (parent_index) |i| {
            const parent = &self.frames.items[i];
            if (parent.previous == .atom) self.sink().space();
            parent.previous = .atom;
        }
        const has_alt = hasAttribute(element, "alt");
        const alt = attribute(element, "alt");
        // alt="" marks an image as decorative (HTML 4.8.4.4.13): no reader
        // is told of it.
        if (has_alt and std.mem.trim(u8, alt, " \t\n\r\x0c").len == 0) return;
        if (self.sink().context == .code or self.sink().context == .verbatim) return;
        // The source the image element selected (srcset, picture): its
        // currentSrc; before a selection, its src.
        var src = try ownString(a, element, try interfaces.HTMLImageElement.get_currentSrc(element));
        defer a.free(src);
        if (src.len == 0) {
            a.free(src);
            src = try ownString(a, element, try interfaces.HTMLImageElement.get_src(element));
        }
        const usable = src.len > 0 and !std.ascii.startsWithIgnoreCase(src, "data:");
        if (self.options.images == .alt or !usable) {
            // The alt text, as text (#465 drops data: URLs).
            self.kept_chars += try self.sink().text(a, alt, .collapse);
            return;
        }
        const url = try writer.stripTracking(a, src);
        defer a.free(url);
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(a);
        try out.appendSlice(a, "![");
        try writer.appendEscaped(a, &out, std.mem.trim(u8, alt, " \t\n\r\x0c"), .{ .close_bracket = true });
        try out.append(a, ']');
        const title = attribute(element, "title");
        if (self.options.links == .references) {
            try out.print(a, "[{d}]", .{try self.referenceNumber(url, title)});
        } else {
            try out.append(a, '(');
            try writer.appendDestination(a, &out, url);
            if (title.len > 0) try writer.appendTitle(a, &out, title);
            try out.append(a, ')');
        }
        try self.sink().markup(a, out.items);
    }

    /// A checkbox in a list item is the item's GFM task box, from its
    /// current checkedness (#465); every other input is left out.
    fn input(self: *Walker, element: *runtime.Instance, in: Inherited) !void {
        if (!std.ascii.eqlIgnoreCase(attribute(element, "type"), "checkbox")) return;
        const index = in.item orelse return;
        switch (self.frames.items[index].kind) {
            .item => |*item| if (item.task == null) {
                item.task = try interfaces.HTMLInputElement.get_checked(element);
            },
            else => {},
        }
    }

    /// An iframe (or frame): with --html-with-frames its document inline,
    /// under a heading naming its URL; else left out, or with links a link
    /// to its source (#465).
    fn iframe(self: *Walker, element: *runtime.Instance, tag: Tag, in: Inherited) !void {
        if (self.options.with_frames and in.frames < max_frame_depth and in.code == .none) {
            if (focus.contentDocumentOf(element)) |child| {
                const child_node = dom.instance_bridge.getNodeBase(child) orelse return;
                const url = try ownString(self.allocator, child, try interfaces.Document.get_URL(child));
                var frame: Frame = .{
                    .node = child_node,
                    .kind = .{ .frame_document = .{ .url = url } },
                    .children = .{ .siblings = child_node.firstChild() },
                    .white_space = .collapse,
                    .in = .{ .depth = in.depth, .frames = in.frames + 1, .link = in.link },
                };
                errdefer self.freeKind(&frame.kind);
                try self.open(&frame);
                try self.frames.append(self.allocator, frame);
                return;
            }
        }
        if (self.options.links == .none) return;
        const a = self.allocator;
        const src = try ownString(a, element, if (tag == .frame) try interfaces.HTMLFrameElement.get_src(element) else try interfaces.HTMLIFrameElement.get_src(element));
        defer a.free(src);
        if (!std.ascii.startsWithIgnoreCase(src, "http:") and !std.ascii.startsWithIgnoreCase(src, "https:")) return;
        const url = try writer.stripTracking(a, src);
        defer a.free(url);
        const title = std.mem.trim(u8, attribute(element, "title"), " \t\n\r\x0c");
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(a);
        if (title.len == 0 and self.options.links == .@"inline") {
            try out.append(a, '<');
            try out.appendSlice(a, url);
            try out.append(a, '>');
        } else {
            var text: std.ArrayList(u8) = .empty;
            defer text.deinit(a);
            try writer.appendEscaped(a, &text, if (title.len > 0) title else url, .{ .close_bracket = true });
            try self.appendLink(&out, text.items, .{ .url = url, .title = "" });
        }
        try self.sink().block(a, out.items, 2);
    }

    /// MathML (#465): its TeX annotation as `$...$` (`$$...$$` for display
    /// math), else its alttext, else its text.
    fn math(self: *Walker, element: *runtime.Instance, node: *NodeBase) !void {
        const a = self.allocator;
        const display_block = std.ascii.eqlIgnoreCase(attribute(element, "display"), "block");
        var it = TreeIterator.init(node);
        while (it.next()) |descendant| {
            const e = instanceOf(descendant) orelse continue;
            const names = namesOf(e) orelse continue;
            if (names.namespace != .mathml or !std.mem.eql(u8, names.local, "annotation")) continue;
            if (!std.ascii.eqlIgnoreCase(attribute(e, "encoding"), "application/x-tex")) continue;
            var tex: std.ArrayList(u8) = .empty;
            defer tex.deinit(a);
            try appendTextContent(a, &tex, descendant);
            const trimmed = std.mem.trim(u8, tex.items, " \t\n\r\x0c");
            if (trimmed.len == 0) break;
            var out: std.ArrayList(u8) = .empty;
            defer out.deinit(a);
            const fence = if (display_block) "$$" else "$";
            try out.appendSlice(a, fence);
            try out.appendSlice(a, trimmed);
            try out.appendSlice(a, fence);
            self.kept_chars += trimmed.len;
            if (display_block) return self.sink().block(a, out.items, 2);
            return self.sink().markup(a, out.items);
        }
        const alttext = attribute(element, "alttext");
        if (alttext.len > 0) {
            self.kept_chars += try self.sink().text(a, alttext, .collapse);
            return;
        }
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(a);
        try appendTextContent(a, &text, node);
        self.kept_chars += try self.sink().text(a, text.items, .collapse);
    }

    /// `a[href]` is a link (#465), resolved by its own `href` getter, unless
    /// it is in another link, in code, or the options drop URLs.
    fn link(self: *Walker, element: *runtime.Instance, in: Inherited) !Kind {
        if (in.link or in.code != .none or self.options.links == .none) return .transparent;
        if (in.depth >= max_nesting) return .transparent;
        if (!hasAttribute(element, "href")) return .transparent;
        const a = self.allocator;
        const href = try ownString(a, element, try interfaces.HTMLAnchorElement.get_href(element));
        defer a.free(href);
        // `href="#"` and `javascript:` links point at no content (#465): the
        // link is left out, its words kept - a script-driven link's text can
        // be a title a reader reads, and the chrome among them is fit mode's
        // to remove.
        if (std.ascii.startsWithIgnoreCase(href, "javascript:")) return .transparent;
        if (std.mem.eql(u8, std.mem.trim(u8, attribute(element, "href"), " \t\n\r\x0c"), "#")) return .transparent;
        // A heading's link to its own section (MDN's heading self-links):
        // the heading text stands without it.
        if (in.heading and self.isSamePage(href)) return .transparent;
        const url = try writer.stripTracking(a, href);
        errdefer a.free(url);
        const title = try a.dupe(u8, attribute(element, "title"));
        return .{ .link = .{ .url = url, .title = title } };
    }

    /// Links left out whole (#465): "skip to content" links, heading
    /// permalink anchors (a `#`, `¶`, `§` or link symbol), widget links
    /// ("Open in CodeSandbox").
    fn notContentLink(self: *Walker, element: *runtime.Instance, in: Inherited) bool {
        if (!hasAttribute(element, "href")) return false;
        const raw = std.mem.trim(u8, attribute(element, "href"), " \t\n\r\x0c");
        var text_buffer: [96]u8 = undefined;
        const text = shortText(element, &text_buffer) orelse return false;
        if (raw.len > 0 and raw[0] == '#') {
            if (startsWithAny(text, &.{ "skip to", "skip navigation", "skip to main", "jump to content", "jump to main", "skip to content" })) return true;
        }
        const same_page = raw.len > 0 and raw[0] == '#' or blk: {
            const href = interfaces.HTMLAnchorElement.get_href(element) catch break :blk false;
            defer element.ctx.allocator.free(href);
            break :blk self.isSamePage(href);
        };
        if (same_page) {
            const symbol = std.mem.trim(u8, text, " ");
            if (symbol.len == 0 or eqlAny(symbol, &.{ "#", "\u{b6}", "\u{a7}", "\u{1f517}", "link", "permalink", "anchor" })) {
                if (in.heading or isHeadingAnchorPlacement(element)) return true;
            }
        }
        if (startsWithAny(text, &.{ "open in codesandbox", "open in stackblitz", "edit in codesandbox", "edit on codesandbox", "edit in stackblitz", "edit on stackblitz", "open in codepen", "edit on codepen", "edit in jsfiddle", "open in playground", "open in jsfiddle" })) return true;
        return false;
    }

    fn isSamePage(self: *Walker, url: []const u8) bool {
        const hash = std.mem.indexOfScalar(u8, url, '#') orelse return false;
        const base_end = std.mem.indexOfScalar(u8, self.document_url, '#') orelse self.document_url.len;
        return std.mem.eql(u8, url[0..hash], self.document_url[0..base_end]);
    }

    /// The language of a code block, read only from markup (#465): (1) the
    /// `data-lang`, `data-language` or `lang` attribute of the `code` or the
    /// `pre`; (2) a `language-x`, `lang-x`, `highlight-x`,
    /// `highlight-source-x`, `prism-language-x` or `brush: x` class on the
    /// code, the pre or the highlighter's wrapper div; (3) a language caption
    /// beside the block (`besideCodeBlock`). Never guessed from the code.
    fn codeLanguage(self: *Walker, element: *runtime.Instance, node: *NodeBase) !?[]u8 {
        const code = soleCodeChild(node);
        const code_element = if (code) |c| instanceOf(c) else null;
        for ([_]?*runtime.Instance{ code_element, element }) |candidate| {
            const e = candidate orelse continue;
            for ([_][]const u8{ "data-lang", "data-language", "lang" }) |name| {
                if (try languageName(self.allocator, attribute(e, name))) |l| return l;
            }
        }
        var wrappers: [2]?*runtime.Instance = .{ null, null };
        var parent = node.parent_node;
        for (&wrappers) |*w| {
            const p = parent orelse break;
            const pe = instanceOf(p) orelse break;
            const names = namesOf(pe) orelse break;
            if (names.tag != .other or !std.ascii.eqlIgnoreCase(names.local, "div")) break;
            w.* = pe;
            parent = p.parent_node;
        }
        for ([_]?*runtime.Instance{ code_element, element, wrappers[0], wrappers[1] }) |candidate| {
            const e = candidate orelse continue;
            if (try classLanguage(self.allocator, attribute(e, "class"))) |l| return l;
        }
        if (self.caption_language) |c| if (c.pre == node) {
            self.caption_language = null;
            return c.language;
        };
        return null;
    }

    /// Whether `element` stands beside a code block as its language caption
    /// or copy button (#465: both dropped; the caption's language is source
    /// 3). Only an element whose class says so: a `lang`/`language` caption
    /// of one short word, a `copy` button.
    fn besideCodeBlock(self: *Walker, element: *runtime.Instance, node: *NodeBase, tag: Tag) bool {
        switch (tag) {
            .pre, .code, .listing, .xmp, .plaintext, .kbd, .samp, .tt => return false,
            else => {},
        }
        const class = attribute(element, "class");
        if (class.len == 0) return false;
        if (codeBlockIn(node) != null) return false;
        const caption = containsIgnoreCase(class, "lang");
        const copy = containsIgnoreCase(class, "copy");
        if (!caption and !copy) return false;
        const next = nextElementSibling(node);
        const previous = previousElementSibling(node);
        const next_pre = if (next) |n| codeBlockIn(n) else null;
        const previous_pre = if (previous) |p| codeBlockIn(p) else null;
        if (next_pre == null and previous_pre == null) return false;
        var text_buffer: [96]u8 = undefined;
        const text = shortText(element, &text_buffer) orelse return false;
        if (copy and text.len <= 24) return true;
        if (caption and next_pre != null and text.len > 0 and text.len <= 24 and std.mem.indexOfScalar(u8, text, ' ') == null) {
            const language = languageName(self.allocator, text) catch return false;
            if (language) |l| {
                if (self.caption_language) |old| self.allocator.free(old.language);
                self.caption_language = .{ .pre = next_pre.?, .language = l };
            }
            return true;
        }
        return false;
    }

    /// The finished document: post-processed, the main heading kept in fit
    /// mode, references listed, front matter first. OWNED.
    fn finish(self: *Walker, is_document: bool) ![]u8 {
        const a = self.allocator;
        const body = try writer.postProcess(a, self.sinks.items[0].bytes.items);
        defer a.free(body);
        var out: std.ArrayList(u8) = .empty;
        errdefer out.deinit(a);
        if (self.options.front_matter and is_document) try self.frontMatter(&out);
        // Fit mode never drops the page's main heading: the first h1, or the
        // title when there is none (#465).
        if (self.options.mode == .fit and is_document and !self.main_heading_written) {
            if (self.main_heading) |heading| {
                try self.headingLine(&out, heading);
            } else {
                const title = try ownString(a, self.document, try interfaces.Document.get_title(self.document));
                defer a.free(title);
                var sink_ = Sink.init(.line);
                defer sink_.deinit(a);
                _ = try sink_.text(a, title, .collapse);
                if (sink_.bytes.items.len > 0) {
                    try out.appendSlice(a, "# ");
                    try out.appendSlice(a, sink_.bytes.items);
                    try out.appendSlice(a, "\n\n");
                }
            }
        }
        try out.appendSlice(a, body);
        if (self.references.items.len > 0) {
            if (out.items.len > 0) try out.appendSlice(a, "\n\n");
            for (self.references.items, 1..) |r, n| {
                try out.print(a, "[{d}]: ", .{n});
                try writer.appendDestination(a, &out, r.url);
                if (r.title.len > 0) try writer.appendTitle(a, &out, r.title);
                try out.append(a, '\n');
            }
            out.items.len -= 1;
        }
        if (out.items.len > 0 and out.items[out.items.len - 1] != '\n') try out.append(a, '\n');
        return out.toOwnedSlice(a);
    }

    /// The main heading fit mode removed with its chrome, written alone.
    fn headingLine(self: *Walker, out: *std.ArrayList(u8), heading: *NodeBase) !void {
        const a = self.allocator;
        const element = instanceOf(heading) orelse return;
        var sub = try Walker.init(a, self.document, .{ .mode = .raw, .links = .none, .images = .none });
        defer sub.deinit();
        try sub.run(element, false);
        const text = std.mem.trim(u8, sub.sinks.items[0].bytes.items, " \n");
        if (text.len == 0) return;
        try out.appendSlice(a, text);
        try out.appendSlice(a, "\n\n");
    }

    /// #465's front matter: YAML whose values are JSON strings (a JSON
    /// string is a YAML double-quoted scalar), each only when the document
    /// has it.
    fn frontMatter(self: *Walker, out: *std.ArrayList(u8)) !void {
        const a = self.allocator;
        const document = self.document;
        try out.appendSlice(a, "---\n");
        const title = try ownString(a, document, try interfaces.Document.get_title(document));
        defer a.free(title);
        try yamlField(a, out, "title", title);
        try yamlField(a, out, "url", self.document_url);
        var canonical: ?[]u8 = null;
        defer if (canonical) |c| a.free(c);
        var description: []const u8 = "";
        var lang: []const u8 = "";
        if (dom.instance_bridge.getNodeBase(document)) |doc_node| {
            var it = TreeIterator.init(doc_node);
            while (it.next()) |n| {
                if (n.node_type != NodeBase.ELEMENT_NODE) continue;
                const e = instanceOf(n) orelse continue;
                const names = namesOf(e) orelse continue;
                if (names.namespace != .html) continue;
                switch (names.tag) {
                    .link => if (canonical == null and hasToken(attribute(e, "rel"), "canonical") and hasAttribute(e, "href")) {
                        canonical = try ownString(a, e, try interfaces.HTMLLinkElement.get_href(e));
                    },
                    .meta => if (description.len == 0 and std.ascii.eqlIgnoreCase(attribute(e, "name"), "description")) {
                        description = attribute(e, "content");
                    },
                    .other => if (lang.len == 0 and std.mem.eql(u8, names.local, "html")) {
                        lang = attribute(e, "lang");
                    },
                    else => {},
                }
            }
        }
        if (canonical) |c| try yamlField(a, out, "canonical", c);
        try yamlField(a, out, "lang", lang);
        try yamlField(a, out, "description", std.mem.trim(u8, description, " \t\n\r\x0c"));
        try out.appendSlice(a, "---\n\n");
    }
};

fn yamlField(allocator: Allocator, out: *std.ArrayList(u8), name: []const u8, value: []const u8) !void {
    if (value.len == 0) return;
    try out.appendSlice(allocator, name);
    try out.appendSlice(allocator, ": ");
    var aw: std.Io.Writer.Allocating = .init(allocator);
    defer aw.deinit();
    try std.json.Stringify.encodeJsonString(value, .{}, &aw.writer);
    try out.appendSlice(allocator, aw.written());
    try out.append(allocator, '\n');
}

/// A style for an element that has none computed (a document with no style
/// engine): blocks by tag, white space kept in `pre`.
fn defaultStyle(tag: Tag) Style {
    const block = switch (tag) {
        .p, .h1, .h2, .h3, .h4, .h5, .h6, .ul, .ol, .menu, .li, .blockquote, .pre, .listing, .xmp, .plaintext, .table, .tr, .dl, .dd, .dt, .details, .summary, .figure, .figcaption, .hr, .article, .aside, .footer, .header, .main, .nav, .search, .form, .caption, .thead, .tbody, .tfoot => true,
        .other => true,
        else => false,
    };
    return .{
        .display = if (block) Display.block_flow else Display.inline_flow,
        .visible = true,
        .white_space = switch (tag) {
            .pre, .listing, .xmp, .plaintext => .preserve,
            else => .collapse,
        },
        .skips_contents = false,
        .alignment = .none,
    };
}

fn isBlockLevel(display: Display) bool {
    return switch (display.box) {
        .normal => display.outer == .block or display.list_item,
        .internal => display.internal != .table_cell and display.internal != .ruby_base and display.internal != .ruby_text and
            display.internal != .ruby_base_container and display.internal != .ruby_text_container and
            display.internal != .table_column and display.internal != .table_column_group,
        else => false,
    };
}

fn alignmentOf(value: []const u8) Alignment {
    const v = std.mem.trim(u8, value, " \t\n\r\x0c");
    if (std.ascii.eqlIgnoreCase(v, "left")) return .left;
    if (std.ascii.eqlIgnoreCase(v, "right")) return .right;
    if (std.ascii.eqlIgnoreCase(v, "center") or std.ascii.eqlIgnoreCase(v, "middle")) return .center;
    return .none;
}

fn isAllWhiteSpace(data: []const u8) bool {
    for (data) |c| if (!(c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c)) return false;
    return true;
}

fn eqlAny(text: []const u8, options: []const []const u8) bool {
    for (options) |o| if (std.ascii.eqlIgnoreCase(text, o)) return true;
    return false;
}

fn startsWithAny(text: []const u8, prefixes: []const []const u8) bool {
    for (prefixes) |p| if (std.ascii.startsWithIgnoreCase(text, p)) return true;
    return false;
}

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

/// The length of a Markdown line's block marker: `#`s and a space, a list
/// marker, `> `.
fn blockPrefixLength(line: []const u8) usize {
    var i: usize = 0;
    while (true) {
        const start = i;
        while (i < line.len and line[i] == ' ') i += 1;
        if (i < line.len and line[i] == '>') {
            i += 1;
            if (i < line.len and line[i] == ' ') i += 1;
            continue;
        }
        if (i + 1 < line.len and (line[i] == '-' or line[i] == '*' or line[i] == '+') and line[i + 1] == ' ') {
            i += 2;
            continue;
        }
        var d = i;
        while (d < line.len and std.ascii.isDigit(line[d])) d += 1;
        if (d > i and d + 1 < line.len and (line[d] == '.' or line[d] == ')') and line[d + 1] == ' ') {
            i = d + 2;
            continue;
        }
        var h = i;
        while (h < line.len and line[h] == '#') h += 1;
        if (h > i and h < line.len and line[h] == ' ') return h + 1;
        if (i == start) return i;
    }
}

fn parentTag(node: *NodeBase) Tag {
    const parent = node.parent_node orelse return .other;
    const e = instanceOf(parent) orelse return .other;
    const names = namesOf(e) orelse return .other;
    return names.tag;
}

/// Whether `row`'s table is the data table frame `in.table` names (rows of
/// a table nested in a cell belong to that table, not this one).
fn directTableRow(self: *Walker, row: *NodeBase, in: Inherited) bool {
    const index = in.table orelse return false;
    const table_node = self.frames.items[index].node;
    var parent = row.parent_node;
    while (parent) |p| : (parent = p.parent_node) {
        if (p == table_node) return true;
        const e = instanceOf(p) orelse return false;
        const names = namesOf(e) orelse return false;
        switch (names.tag) {
            .thead, .tbody, .tfoot => {},
            else => return false,
        }
    }
    return false;
}

fn allHeaderCells(row: Table.Row) bool {
    if (row.cells.items.len == 0) return false;
    for (row.cells.items) |c| if (!c.header) return false;
    return true;
}

/// A data table, as #465 tells data from layout: not `role=presentation`
/// or `none`, no table nested in it, and a header (th, thead, caption) or
/// at least two rows of at least two columns. Otherwise it is layout,
/// unwrapped: a line per row, its cells joined by a space.
fn isDataTable(node: *NodeBase, element: *runtime.Instance) bool {
    const role = attribute(element, "role");
    if (hasToken(role, "presentation") or hasToken(role, "none")) return false;
    var rows: usize = 0;
    var columns: usize = 0;
    var header = false;
    var it = TreeIterator.init(node);
    while (it.next()) |n| {
        if (n.node_type != NodeBase.ELEMENT_NODE) continue;
        const e = instanceOf(n) orelse continue;
        const names = namesOf(e) orelse continue;
        switch (names.tag) {
            .table => return false,
            .thead, .caption => header = true,
            .tr => {
                rows += 1;
                var cells: usize = 0;
                var child = n.firstChild();
                while (child) |c| : (child = c.next_sibling) {
                    const ce = instanceOf(c) orelse continue;
                    const cn = namesOf(ce) orelse continue;
                    if (cn.tag == .td or cn.tag == .th) cells += 1;
                    if (cn.tag == .th) header = true;
                }
                columns = @max(columns, cells);
            },
            else => {},
        }
    }
    if (rows == 0) return false;
    return header or (rows >= 2 and columns >= 2);
}

/// How many `li` children a list has (a reversed list's default start).
fn countItems(list: *NodeBase) usize {
    var count: usize = 0;
    var child = list.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        const e = instanceOf(c) orelse continue;
        const names = namesOf(e) orelse continue;
        if (names.tag == .li) count += 1;
    }
    return count;
}

/// The `code` element that is a `pre`'s only content (white space aside).
fn soleCodeChild(pre: *NodeBase) ?*NodeBase {
    var found: ?*NodeBase = null;
    var child = pre.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type == NodeBase.TEXT_NODE) {
            const e = instanceOf(c) orelse continue;
            if (!isAllWhiteSpace(dom.character_data.dataOf(e) orelse "")) return null;
            continue;
        }
        if (c.node_type != NodeBase.ELEMENT_NODE) continue;
        if (found != null) return null;
        const e = instanceOf(c) orelse return null;
        const names = namesOf(e) orelse return null;
        if (names.tag != .code) return null;
        found = c;
    }
    return found;
}

/// A language name read from markup: lowercase letters, digits and
/// `+#._-`, at most 32; "none" and highlighters' "no highlight" names mean
/// none. OWNED.
fn languageName(allocator: Allocator, raw: []const u8) !?[]u8 {
    const value = std.mem.trim(u8, raw, " \t\n\r\x0c");
    if (value.len == 0 or value.len > 32) return null;
    for (value) |c| if (!(std.ascii.isAlphanumeric(c) or c == '+' or c == '#' or c == '.' or c == '_' or c == '-')) return null;
    if (eqlAny(value, &.{ "none", "nohighlight", "no-highlight", "plain" })) return null;
    const out = try allocator.dupe(u8, value);
    for (out) |*c| c.* = std.ascii.toLower(c.*);
    return out;
}

/// A highlighter's class naming a language (source 2), in #465's forms.
fn classLanguage(allocator: Allocator, class: []const u8) !?[]u8 {
    var it = std.mem.tokenizeAny(u8, class, " \t\n\r\x0c");
    var after_brush = false;
    while (it.next()) |token| {
        if (after_brush) {
            if (try languageName(allocator, token)) |l| return l;
            after_brush = false;
        }
        if (std.ascii.eqlIgnoreCase(token, "brush:")) {
            after_brush = true;
            continue;
        }
        const prefixes = [_][]const u8{ "brush:", "prism-language-", "language-", "lang-", "highlight-source-", "highlight-" };
        for (prefixes) |prefix| {
            if (token.len > prefix.len and std.ascii.startsWithIgnoreCase(token, prefix)) {
                if (try languageName(allocator, token[prefix.len..])) |l| return l;
                break;
            }
        }
    }
    return null;
}

fn nextElementSibling(node: *NodeBase) ?*NodeBase {
    var n = node.next_sibling;
    while (n) |s| : (n = s.next_sibling) if (s.node_type == NodeBase.ELEMENT_NODE) return s;
    return null;
}

fn previousElementSibling(node: *NodeBase) ?*NodeBase {
    var n = node.previousSibling();
    while (n) |s| : (n = s.previousSibling()) if (s.node_type == NodeBase.ELEMENT_NODE) return s;
    return null;
}

/// `node` when it is a `pre`, or the `pre` a wrapper holds as its first
/// element (a highlighter's `div`).
fn codeBlockIn(node: *NodeBase) ?*NodeBase {
    var n: ?*NodeBase = node;
    var depth: usize = 0;
    while (n) |current| : (depth += 1) {
        if (depth > 3) return null;
        const e = instanceOf(current) orelse return null;
        const names = namesOf(e) orelse return null;
        if (names.tag == .pre) return current;
        n = firstElementChild(current);
    }
    return null;
}

fn firstElementChild(node: *NodeBase) ?*NodeBase {
    var n = node.firstChild();
    while (n) |c| : (n = c.next_sibling) if (c.node_type == NodeBase.ELEMENT_NODE) return c;
    return null;
}

/// An element's text when it is short (at most the buffer), white space
/// collapsed: what a link or caption check reads. Null when longer.
fn shortText(element: *runtime.Instance, buffer: []u8) ?[]const u8 {
    const node = dom.instance_bridge.getNodeBase(element) orelse return null;
    var len: usize = 0;
    var space = false;
    var it = TreeIterator.init(node);
    while (it.next()) |n| {
        if (n.node_type != NodeBase.TEXT_NODE) continue;
        const e = instanceOf(n) orelse continue;
        const data = dom.character_data.dataOf(e) orelse continue;
        for (data) |c| {
            if (c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c) {
                space = len > 0;
                continue;
            }
            if (space) {
                if (len == buffer.len) return null;
                buffer[len] = ' ';
                len += 1;
                space = false;
            }
            if (len == buffer.len) return null;
            buffer[len] = c;
            len += 1;
        }
    }
    return buffer[0..len];
}

/// Whether a symbol-only same-page link sits where docs generators put
/// heading permalinks: first or last element of a heading's parent next to
/// it, or inside a heading (checked by the caller).
fn isHeadingAnchorPlacement(element: *runtime.Instance) bool {
    const node = dom.instance_bridge.getNodeBase(element) orelse return false;
    for ([_]?*NodeBase{ previousElementSibling(node), nextElementSibling(node), node.parent_node }) |candidate| {
        const n = candidate orelse continue;
        const e = instanceOf(n) orelse continue;
        const names = namesOf(e) orelse continue;
        switch (names.tag) {
            .h1, .h2, .h3, .h4, .h5, .h6 => return true,
            else => {},
        }
    }
    return false;
}

/// #465 fit mode: page chrome around the main content. `nav`, `footer`,
/// `aside`; a `header` outside `article` and `main`; small forms (search,
/// login, newsletter); `aria-modal="true"`; a chrome landmark role.
fn fitRemoves(element: *runtime.Instance, tag: Tag, in_article_or_main: bool) bool {
    switch (tag) {
        .nav, .footer, .aside, .search => return true,
        .header => if (!in_article_or_main) return true,
        .form => if (isSmallForm(element)) return true,
        else => {},
    }
    if (std.ascii.eqlIgnoreCase(attribute(element, "aria-modal"), "true")) return true;
    const role = attribute(element, "role");
    if (role.len > 0) for (chrome_roles) |r| if (hasToken(role, r)) return true;
    return false;
}

/// A form that is a search, login or newsletter box: role=search, a
/// search, password or email field, or under 200 bytes of text (the whole
/// page in one form, as ASP.NET pages are, is not small).
fn isSmallForm(element: *runtime.Instance) bool {
    if (hasToken(attribute(element, "role"), "search")) return true;
    const node = dom.instance_bridge.getNodeBase(element) orelse return false;
    var text: usize = 0;
    var it = TreeIterator.init(node);
    while (it.next()) |n| {
        if (n.node_type == NodeBase.TEXT_NODE) {
            const e = instanceOf(n) orelse continue;
            const data = dom.character_data.dataOf(e) orelse continue;
            for (data) |c| if (!(c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c)) {
                text += 1;
            };
            continue;
        }
        if (n.node_type != NodeBase.ELEMENT_NODE) continue;
        const e = instanceOf(n) orelse continue;
        const names = namesOf(e) orelse continue;
        if (names.tag == .input) {
            const t = attribute(e, "type");
            if (eqlAny(t, &.{ "search", "password", "email" })) return true;
        }
    }
    return text < 200;
}

/// The bytes of text (not white space) a subtree fit mode removed would
/// have shown: its text nodes outside `display: none`, `visibility:
/// hidden`, and the elements every mode leaves out.
fn visibleTextLength(styles: *StyleReader, root: *NodeBase) usize {
    var total: usize = 0;
    var it = TreeIterator.init(root);
    while (it.next()) |n| {
        switch (n.node_type) {
            NodeBase.TEXT_NODE => {
                const e = instanceOf(n) orelse continue;
                const data = dom.character_data.dataOf(e) orelse continue;
                for (data) |c| if (!(c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c)) {
                    total += 1;
                };
            },
            NodeBase.ELEMENT_NODE => {
                const e = instanceOf(n) orelse continue;
                const names = namesOf(e) orelse continue;
                const hidden = alwaysDropped(names.tag) or names.namespace == .svg or blk: {
                    const style = (readStyle(styles, e) catch null) orelse break :blk false;
                    break :blk style.display.box == .none or !style.visible;
                };
                if (hidden) it.skipChildren();
            },
            else => {},
        }
    }
    return total;
}

/// The first `h1` that is being rendered, in tree order: fit mode's main
/// heading.
fn firstRenderedH1(styles: *StyleReader, root: *NodeBase) ?*NodeBase {
    var it = TreeIterator.init(root);
    while (it.next()) |n| {
        if (n.node_type != NodeBase.ELEMENT_NODE) continue;
        const e = instanceOf(n) orelse continue;
        const names = namesOf(e) orelse continue;
        if (names.namespace != .html or names.tag != .h1) continue;
        if (styles.isBeingRendered(e) catch false) return n;
    }
    return null;
}

/// The text of a subtree (its text nodes, in tree order).
fn appendTextContent(allocator: Allocator, out: *std.ArrayList(u8), root: *NodeBase) !void {
    var it = TreeIterator.init(root);
    while (it.next()) |n| {
        if (n.node_type != NodeBase.TEXT_NODE and n.node_type != NodeBase.CDATA_SECTION_NODE) continue;
        const e = instanceOf(n) orelse continue;
        try out.appendSlice(allocator, dom.character_data.dataOf(e) orelse "");
    }
}

/// A subtree's nodes in tree order (DOM children, not the flat tree), the
/// root excluded, without recursion.
const TreeIterator = struct {
    root: *NodeBase,
    current: ?*NodeBase,
    skip: bool = false,

    fn init(root: *NodeBase) TreeIterator {
        return .{ .root = root, .current = root };
    }

    /// Do not visit the children of the node `next` returned last.
    fn skipChildren(self: *TreeIterator) void {
        self.skip = true;
    }

    fn next(self: *TreeIterator) ?*NodeBase {
        const node = self.current orelse return null;
        const skip = self.skip;
        self.skip = false;
        if (!skip) if (node.firstChild()) |child| {
            self.current = child;
            return child;
        };
        var n = node;
        while (n != self.root) {
            if (n.next_sibling) |sibling| {
                self.current = sibling;
                return sibling;
            }
            n = n.parent_node orelse break;
        }
        self.current = null;
        return null;
    }
};
