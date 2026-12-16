//! Box generation: the flat tree, read through the LayoutSource, to boxes
//! (CSS Display 4 sections 2, 2.5 and 2.7; CSS 2 9.2.1.1 and 9.2.2.1).
//!
//! - `display: none` generates no box for the element or its descendants;
//!   `display: contents` none for the element, its children taking its
//!   place (Display 4 2.5).
//! - A block-level element generates a block box; an inline-level one an
//!   inline box (its children continue the inline formatting context), or
//!   an atomic inline when its inner display is not flow (inline-block and
//!   the like) or it is replaced (Display 4 2.1, 2.4).
//! - A block container whose children mix block-level and inline-level
//!   boxes wraps each run of inline-level boxes in an anonymous block box
//!   (CSS 2 9.2.1.1). A run of nothing but collapsible white space
//!   generates nothing: its line boxes would be zero-height (CSS 2 9.4.2,
//!   CSS Text 3 4.1.1).
//! - An inline box that contains a block-level box (block-in-inline,
//!   CSS 2 9.2.1.1's example) is laid out as a block box around it: its
//!   rects then cover the block, as Blink LayoutNG's block-in-inline
//!   fragments do. APPROXIMATION: the inline box is not split.
//! - ::before and ::after are the boxes Crane hands as children (CSS
//!   Pseudo 4); their text is their `content`. ::marker boxes of inside
//!   markers join the inline content; outside markers take no space in their
//!   list item and are kept as boxes of no size.
//! - HTML's rendering section (HTML 15.4, 15.5): replaced elements
//!   (img, video, canvas, iframe, embed, object, input, textarea, select,
//!   svg, audio with controls, meter, progress) are atomic and their
//!   children generate nothing; <br> is a forced line break.
//! - Out of flow: absolutely positioned and floated boxes are blockified by
//!   CSS already (computed display); they are laid out apart from the flow
//!   (block.zig).

const std = @import("std");
const platform = @import("platform");
const source_mod = @import("source.zig");
const style_mod = @import("style.zig");

const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

pub const Index = u32;
pub const none: Index = std.math.maxInt(Index);

pub const Kind = enum(u8) {
    /// A block-level box: a block container, or a replaced block.
    block,
    /// An anonymous block box around a run of inline-level boxes.
    anonymous_block,
    /// A non-atomic inline box (a span); its children are in its line boxes.
    inline_box,
    /// An atomic inline-level box: inline-block and its kin, or replaced.
    atomic_inline,
    /// A run of text: a Text node, or a pseudo-element's generated text.
    text,
    /// <br>: a forced line break (HTML 15.3.6).
    line_break,
};

/// What HTML's rendering section makes of a replaced element (HTML 15.4,
/// 15.5) - replaced.zig sizes each.
pub const Replaced = enum(u8) {
    no,
    image,
    video,
    canvas,
    iframe,
    embed,
    object,
    svg,
    audio,
    text_input,
    checkbox,
    radio,
    range,
    color,
    file,
    image_input,
    textarea,
    select,
    meter,
    progress,
};

pub const OutOfFlow = enum(u8) { no, absolute, fixed, float_left, float_right };

pub const Box = struct {
    /// The element, Text node or pseudo-element box this is; `.none` for an
    /// anonymous box.
    node: LayoutNode,
    /// The box's element for hit testing and offsetParent: itself for an
    /// element, the originating element for a pseudo-element's box, the
    /// parent element for text. `.none` for an anonymous box.
    element: LayoutNode,
    node_kind: platform.LayoutNodeKind,
    kind: Kind,
    style: *const LayoutStyle,
    parent: Index = none,
    first_child: Index = none,
    last_child: Index = none,
    next_sibling: Index = none,
    /// Text boxes: the text, before white-space processing.
    text: []const u8 = "",
    replaced: Replaced = .no,
    /// A replaced element's natural size; an <input>'s or <textarea>'s
    /// size/cols/rows attribute in `natural.width`/`natural.height` when it
    /// has no natural size of its own (replaced.zig). In the arena, for a
    /// replaced box only: null for every other box, which keeps a Box 32
    /// bytes smaller ([ruling geo2-21]).
    natural: ?*const platform.NaturalSize = null,
    /// The element is the HTML root, body, table, td or th (offsetParent).
    html_role: HtmlRole = .other,
    out_of_flow: OutOfFlow = .no,

    // Layout results. Coordinates are the border box's, relative to the
    // containing block's content box while laying out, then absolute (the
    // initial containing block's origin) once placed.
    x: f64 = 0,
    y: f64 = 0,
    width: f64 = 0,
    height: f64 = 0,
    margin: [4]f64 = @splat(0),
    border: [4]f64 = @splat(0),
    padding: [4]f64 = @splat(0),
    /// Inline boxes and text: one rect per line fragment, absolute, in
    /// `Tree.fragments[fragment_start..][0..fragment_count]`.
    fragment_start: u32 = 0,
    fragment_count: u32 = 0,
    /// The box's content overflows: the union of its own and its
    /// descendants' boxes (scrollWidth and scrollHeight).
    overflow_width: f64 = 0,
    overflow_height: f64 = 0,
    /// The first line's baseline, from the border box's top (atomic inline
    /// alignment); null when the box has no line box.
    baseline: ?f64 = null,
    laid_out: bool = false,

    pub fn isBlockLevel(self: *const Box) bool {
        return self.kind == .block or self.kind == .anonymous_block;
    }

    pub fn isInlineLevel(self: *const Box) bool {
        return switch (self.kind) {
            .inline_box, .atomic_inline, .text, .line_break => true,
            else => false,
        };
    }

    pub fn inFlow(self: *const Box) bool {
        return self.out_of_flow == .no;
    }
};

pub const HtmlRole = enum(u8) { other, root, body, table, cell };

/// A document's boxes. Its lists are the Browser's general allocator's, not
/// the document's arena: an arena keeps every buffer a growing list
/// outgrows, and a relayout reuses the lists' memory (`clear`) ([ruling
/// geo2-21] (b)).
pub const Tree = struct {
    boxes: std.ArrayList(Box) = .empty,
    fragments: std.ArrayList(platform.Rect) = .empty,
    /// The root element's box; `none` when the document has no box at all.
    root: Index = none,
    /// Each node's box (its first, for a node the tree splits).
    by_node: std.AutoHashMapUnmanaged(u64, Index) = .empty,

    /// Frees the lists (`allocator` made them).
    pub fn deinit(self: *Tree, allocator: Allocator) void {
        self.boxes.deinit(allocator);
        self.fragments.deinit(allocator);
        self.by_node.deinit(allocator);
        self.* = .{};
    }

    /// Empties the tree for the next layout, keeping the lists' memory.
    pub fn clear(self: *Tree) void {
        self.boxes.clearRetainingCapacity();
        self.fragments.clearRetainingCapacity();
        self.by_node.clearRetainingCapacity();
        self.root = none;
    }

    pub fn get(self: *const Tree, index: Index) *Box {
        return &self.boxes.items[index];
    }

    pub fn of(self: *const Tree, node: LayoutNode) ?Index {
        return self.by_node.get(node.id);
    }

    pub fn fragmentsOf(self: *const Tree, box: *const Box) []platform.Rect {
        return self.fragments.items[box.fragment_start..][0..box.fragment_count];
    }

    pub fn children(self: *const Tree, parent: Index) ChildIterator {
        return .{ .tree = self, .at = self.get(parent).first_child };
    }
};

pub const ChildIterator = struct {
    tree: *const Tree,
    at: Index,

    pub fn next(self: *ChildIterator) ?Index {
        if (self.at == none) return null;
        const current = self.at;
        self.at = self.tree.get(current).next_sibling;
        return current;
    }
};

/// Builds `tree` for `document` from `reader`.
pub const Builder = struct {
    arena: Allocator,
    /// The Browser's general allocator: the tree's lists, and the table of
    /// shared styles, freed by `deinit` once the tree is built.
    allocator: Allocator,
    reader: source_mod.Reader,
    tree: *Tree,
    quirks: platform.QuirksMode = .no_quirks,
    /// One LayoutStyle in the arena per distinct computed value: the
    /// elements that compute the same values share it, so a box's style is
    /// read-only ([ruling geo2-21]; a 3,000-element page held one 600-byte
    /// copy per element).
    // tombstones: short-lived - one tree build, freed by `deinit`; its one
    // removal undoes an insert when the arena's copy fails.
    styles: StyleSet = .empty,

    const StyleSet = std.HashMapUnmanaged(*const LayoutStyle, void, StyleContext, std.hash_map.default_max_load_percentage);

    const StyleContext = struct {
        pub fn hash(_: StyleContext, style: *const LayoutStyle) u64 {
            return style_mod.hashStyle(style);
        }
        pub fn eql(_: StyleContext, a: *const LayoutStyle, b: *const LayoutStyle) bool {
            return style_mod.sameStyle(a, b);
        }
    };

    pub fn deinit(self: *Builder) void {
        self.styles.deinit(self.allocator);
    }

    /// `node`'s computed style, shared with every box whose values are the
    /// same; null when it has none.
    fn styleOf(self: *Builder, node: LayoutNode) Allocator.Error!?*const LayoutStyle {
        var computed: LayoutStyle = undefined;
        if (!self.reader.style(node, &computed)) return null;
        const entry = try self.styles.getOrPut(self.allocator, &computed);
        if (entry.found_existing) return entry.key_ptr.*;
        const kept = self.arena.create(LayoutStyle) catch |err| {
            self.styles.removeByPtr(entry.key_ptr);
            return err;
        };
        kept.* = computed;
        entry.key_ptr.* = kept;
        return kept;
    }

    pub fn build(self: *Builder, document: LayoutNode) Allocator.Error!void {
        const children = try self.reader.children(self.allocator, document);
        defer self.allocator.free(children);
        for (children) |child| {
            if (self.reader.kind(child) != .element) continue;
            const computed = (try self.styleOf(child)) orelse continue;
            if (computed.display.box == .none) continue;
            // The root element's display is blockified (Display 4 2.7), and
            // `contents` on it computes to block - on a copy of its own: the
            // computed style may be another element's too.
            const style = try self.arena.create(LayoutStyle);
            style.* = computed.*;
            style.display = .{ .outer = .block, .inner = if (computed.display.box == .normal and computed.display.inner != .flow) computed.display.inner else .flow_root, .list_item = computed.display.list_item };
            self.tree.root = try self.element(none, child, .element, style, .none);
            break;
        }
        if (self.tree.root != none) try self.fixup(self.tree.root);
    }

    fn append(self: *Builder, parent: Index, box: Box) Allocator.Error!Index {
        const index: Index = @intCast(self.tree.boxes.items.len);
        try self.tree.boxes.append(self.allocator, box);
        if (parent != none) self.link(parent, index);
        return index;
    }

    fn link(self: *Builder, parent: Index, child: Index) void {
        const tree = self.tree;
        const p = tree.get(parent);
        tree.get(child).parent = parent;
        tree.get(child).next_sibling = none;
        if (p.last_child == none) {
            p.first_child = child;
        } else {
            tree.get(p.last_child).next_sibling = child;
        }
        p.last_child = child;
    }

    /// The box of element (or pseudo-element box) `node` with `style`
    /// under `parent`, and its children's.
    fn element(self: *Builder, parent: Index, node: LayoutNode, node_kind: platform.LayoutNodeKind, style: *const LayoutStyle, originating: LayoutNode) Allocator.Error!Index {
        var local: []const u8 = "";
        var html = false;
        if (node_kind == .element) {
            const named = self.reader.name(node);
            local = named[0];
            html = named[1] == .html;
        }
        // `local` is borrowed until the next read: what it decides, first.
        const is_br = html and std.mem.eql(u8, local, "br");
        const role: HtmlRole = if (!html) .other else if (parent == none) .root else if (std.mem.eql(u8, local, "body")) .body else if (std.mem.eql(u8, local, "table")) .table else if (std.mem.eql(u8, local, "td") or std.mem.eql(u8, local, "th")) .cell else .other;
        const foreign_svg = !html and node_kind == .element and std.mem.eql(u8, local, "svg") and parent != none;
        // A customizable select (appearance: base-select) is no replaced
        // box: it lays out its own children (HTML 15.5.16).
        const base_select = html and style.base_select and std.mem.eql(u8, local, "select");
        const replaced: Replaced = if (base_select) .no else if (html) try self.replacedKind(node, local) else if (foreign_svg) .svg else .no;
        const out_of_flow: OutOfFlow = switch (style.position) {
            .absolute => .absolute,
            .fixed => .fixed,
            else => switch (style.float) {
                .left => .float_left,
                .right => .float_right,
                .none => .no,
            },
        };
        var kind: Kind = undefined;
        if (style.display.box == .internal) {
            kind = switch (style.display.internal) {
                .ruby_base, .ruby_text, .ruby_base_container, .ruby_text_container => .inline_box,
                else => .block,
            };
        } else if (style.display.outer == .block or out_of_flow != .no) {
            kind = .block;
        } else if (replaced != .no or style.display.inner != .flow) {
            kind = .atomic_inline;
        } else if (is_br) {
            kind = .line_break;
        } else {
            kind = .inline_box;
        }
        const index = try self.append(parent, .{
            .node = node,
            .element = if (node_kind == .element) node else originating,
            .node_kind = node_kind,
            .kind = kind,
            .style = style,
            .replaced = replaced,
            .html_role = role,
            .out_of_flow = out_of_flow,
        });
        if (!self.tree.by_node.contains(node.id)) try self.tree.by_node.put(self.allocator, node.id, index);
        if (replaced != .no) {
            const natural = try self.arena.create(platform.NaturalSize);
            natural.* = try self.naturalOf(node, replaced);
            self.tree.get(index).natural = natural;
            return index;
        }
        if (style.content_visibility_hidden) return index;
        if (node_kind != .element) {
            // A pseudo-element's generated text.
            const content = try self.reader.text(node);
            if (content.len > 0) _ = try self.append(index, .{ .node = .none, .element = originating, .node_kind = .text, .kind = .text, .style = style, .text = content });
            return index;
        }
        if (base_select) {
            try self.selectChildren(index, node, style);
        } else {
            try self.childrenOf(index, node, style);
        }
        return index;
    }

    /// A customizable select's children (HTML 15.5.16): its first button
    /// child is the select's own content; the rest is its picker's, laid
    /// out only while the picker is open - as an absolutely positioned
    /// anonymous block at its static position below the button, where the
    /// UA's ::picker(select) anchors below the select (Blink, the only
    /// shipping implementation, puts the picker in the top layer; its
    /// options have no box while it is closed).
    fn selectChildren(self: *Builder, parent: Index, node: LayoutNode, style: *const LayoutStyle) Allocator.Error!void {
        var kept_button = false;
        var picker: Index = none;
        const children = try self.reader.children(self.allocator, node);
        defer self.allocator.free(children);
        for (children) |child| {
            const kind = self.reader.kind(child);
            if (!kept_button and kind == .element) {
                const named = self.reader.name(child);
                if (named[1] == .html and std.mem.eql(u8, named[0], "button")) {
                    kept_button = true;
                    try self.childOf(parent, child, style);
                    continue;
                }
            }
            if (!style.picker_open) continue;
            if (picker == none) {
                const picker_style = try self.arena.create(LayoutStyle);
                picker_style.* = anonymousStyle(style);
                picker_style.position = .absolute;
                picker = try self.append(parent, .{ .node = .none, .element = self.tree.get(parent).element, .node_kind = .none, .kind = .block, .style = picker_style, .out_of_flow = .absolute });
            }
            try self.childOf(picker, child, style);
        }
    }

    /// The boxes of `node`'s flat-tree children, under `parent`.
    fn childrenOf(self: *Builder, parent: Index, node: LayoutNode, parent_style: *const LayoutStyle) Allocator.Error!void {
        const children = try self.reader.children(self.allocator, node);
        defer self.allocator.free(children);
        for (children) |child| try self.childOf(parent, child, parent_style);
    }

    /// The boxes of flat-tree child `child`, under `parent`.
    fn childOf(self: *Builder, parent: Index, child: LayoutNode, parent_style: *const LayoutStyle) Allocator.Error!void {
        switch (self.reader.kind(child)) {
            .text => {
                const data = try self.reader.text(child);
                if (data.len == 0) return;
                const index = try self.append(parent, .{ .node = child, .element = self.tree.get(parent).element, .node_kind = .text, .kind = .text, .style = parent_style, .text = data });
                if (!self.tree.by_node.contains(child.id)) try self.tree.by_node.put(self.allocator, child.id, index);
            },
            .element, .before, .after, .marker => |kind| {
                const style = (try self.styleOf(child)) orelse return;
                switch (style.display.box) {
                    .none => return,
                    .contents => {
                        if (kind == .element) try self.childrenOf(parent, child, style);
                        return;
                    },
                    else => {},
                }
                // An outside ::marker sits outside its list item's content
                // box and moves nothing in it.
                if (kind == .marker and style.list_style_position == .outside) return;
                const originating = self.tree.get(parent).element;
                _ = try self.element(parent, child, kind, style, if (kind == .element) child else originating);
            },
            .document, .none => {},
        }
    }

    /// HTML 15.4 and 15.5: which elements are replaced, and as what.
    fn replacedKind(self: *Builder, node: LayoutNode, local: []const u8) Allocator.Error!Replaced {
        const eql = std.mem.eql;
        if (eql(u8, local, "img")) return .image;
        if (eql(u8, local, "video")) return .video;
        if (eql(u8, local, "canvas")) return .canvas;
        if (eql(u8, local, "iframe")) return .iframe;
        if (eql(u8, local, "embed")) return .embed;
        // HTML 15.4.1: an object is replaced unless it represents its
        // nested content, which lays out as an ordinary element.
        if (eql(u8, local, "object")) return if (self.reader.naturalSize(node).nested_content) .no else .object;
        if (eql(u8, local, "audio")) return .audio;
        if (eql(u8, local, "textarea")) return .textarea;
        if (eql(u8, local, "select")) return .select;
        if (eql(u8, local, "meter")) return .meter;
        if (eql(u8, local, "progress")) return .progress;
        if (eql(u8, local, "svg")) return .svg;
        // The attribute read below ends `local`'s borrow.
        if (eql(u8, local, "input")) {
            const type_value = (try self.reader.attribute(node, "type")) orelse "text";
            const Entry = struct { []const u8, Replaced };
            const types = [_]Entry{
                .{ "checkbox", .checkbox }, .{ "radio", .radio }, .{ "range", .range },
                .{ "color", .color },       .{ "file", .file },   .{ "image", .image_input },
                .{ "submit", .no },         .{ "reset", .no },    .{ "button", .no },
            };
            for (types) |entry| {
                if (std.ascii.eqlIgnoreCase(type_value, entry[0])) return entry[1];
            }
            return .text_input;
        }
        return .no;
    }

    /// The natural size a replaced element's layout starts from.
    fn naturalOf(self: *Builder, node: LayoutNode, replaced: Replaced) Allocator.Error!platform.NaturalSize {
        return switch (replaced) {
            .image, .video, .image_input, .svg => self.reader.naturalSize(node),
            .canvas => .{
                .has_width = true,
                .has_height = true,
                .width = try self.number(node, "width", 300),
                .height = try self.number(node, "height", 150),
            },
            .text_input => .{ .width = try self.number(node, "size", 20) },
            .textarea => .{ .width = try self.number(node, "cols", 20), .height = try self.number(node, "rows", 2) },
            .select => .{ .height = try self.number(node, "size", 0) },
            else => .{},
        };
    }

    /// HTML's rules for parsing non-negative integers, for a size attribute;
    /// `default` when absent or invalid (or zero, which these attributes
    /// reject).
    fn number(self: *Builder, node: LayoutNode, name: []const u8, default: f64) Allocator.Error!f64 {
        const raw = (try self.reader.attribute(node, name)) orelse return default;
        const value = std.mem.trimStart(u8, raw, " \t\n\r\x0c");
        var end: usize = 0;
        while (end < value.len and std.ascii.isDigit(value[end])) end += 1;
        if (end == 0) return default;
        const parsed = std.fmt.parseInt(u32, value[0..end], 10) catch return default;
        if (parsed == 0) return default;
        return @floatFromInt(parsed);
    }

    /// CSS 2 9.2.1.1's anonymous block boxes, and block-in-inline, through
    /// the subtree of block container `index`.
    fn fixup(self: *Builder, index: Index) Allocator.Error!void {
        const tree = self.tree;
        // Children first: an inline box that turns out to hold a block is a
        // block before its parent decides what it holds.
        var it = tree.children(index);
        while (it.next()) |child| try self.fixup(child);
        const box = tree.get(index);
        if (box.kind == .text or box.kind == .line_break or box.replaced != .no) return;
        var has_block = false;
        var has_inline = false;
        it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (!c.inFlow()) continue;
            if (c.isBlockLevel()) has_block = true else has_inline = true;
        }
        if (box.kind == .inline_box) {
            // Block-in-inline: laid out as a block around its contents.
            if (has_block) box.kind = .block;
            if (!has_block) return;
        }
        if (box.kind == .atomic_inline or box.kind == .block or box.kind == .anonymous_block) {
            if (has_block and has_inline) try self.wrapInlineRuns(index);
        }
    }

    /// Wrap each run of inline-level children of `index` (and the
    /// out-of-flow boxes inside the run) in an anonymous block box; a run of
    /// only collapsible white space is dropped.
    fn wrapInlineRuns(self: *Builder, index: Index) Allocator.Error!void {
        const tree = self.tree;
        var kids: std.ArrayList(Index) = .empty;
        var it = tree.children(index);
        while (it.next()) |child| try kids.append(self.arena, child);
        // No *Box is held across append: a new wrapper may move the boxes.
        const parent_style = tree.get(index).style;
        const parent_element = tree.get(index).element;
        tree.get(index).first_child = none;
        tree.get(index).last_child = none;
        var i: usize = 0;
        while (i < kids.items.len) {
            const child = kids.items[i];
            if (tree.get(child).isBlockLevel() and tree.get(child).inFlow()) {
                self.link(index, child);
                i += 1;
                continue;
            }
            // A run: up to the next in-flow block-level child.
            var end = i;
            var visible = false;
            while (end < kids.items.len) : (end += 1) {
                const c = tree.get(kids.items[end]);
                if (c.isBlockLevel() and c.inFlow()) break;
                if (c.inFlow() and !collapsibleWhiteSpace(c)) visible = true;
            }
            if (!visible) {
                // Out-of-flow boxes of a dropped run stay the parent's.
                for (kids.items[i..end]) |c| if (!tree.get(c).inFlow()) self.link(index, c);
                i = end;
                continue;
            }
            const style = try self.arena.create(LayoutStyle);
            style.* = anonymousStyle(parent_style);
            const wrapper = try self.append(index, .{ .node = .none, .element = parent_element, .node_kind = .none, .kind = .anonymous_block, .style = style });
            for (kids.items[i..end]) |c| self.link(wrapper, c);
            i = end;
        }
    }
};

/// A text box of nothing but white space that collapses away (CSS Text 3
/// 4.1.1: spaces, tabs and segment breaks under `white-space-collapse:
/// collapse`).
fn collapsibleWhiteSpace(box: *const Box) bool {
    if (box.kind != .text) return false;
    if (box.style.white_space_collapse != .collapse) return false;
    for (box.text) |c| switch (c) {
        ' ', '\t', '\n', '\r', 0x0c => {},
        else => return false,
    };
    return true;
}

/// An anonymous box's style: it inherits the inherited properties of its
/// parent and takes the initial value of the rest (CSS 2 9.2.1.1).
pub fn anonymousStyle(parent: *const LayoutStyle) LayoutStyle {
    var style: LayoutStyle = .{};
    style.display = .{ .outer = .block };
    style.visibility = parent.visibility;
    style.pointer_events_none = parent.pointer_events_none;
    style.font_size = parent.font_size;
    style.line_height = parent.line_height;
    style.font_generic = parent.font_generic;
    style.font_family = parent.font_family;
    style.font_family_len = parent.font_family_len;
    style.font_italic = parent.font_italic;
    style.font_weight = parent.font_weight;
    style.letter_spacing = parent.letter_spacing;
    style.word_spacing = parent.word_spacing;
    style.text_indent = parent.text_indent;
    style.text_align = parent.text_align;
    style.text_transform = parent.text_transform;
    style.white_space_collapse = parent.white_space_collapse;
    style.text_wrap_mode = parent.text_wrap_mode;
    style.word_break = parent.word_break;
    style.overflow_wrap = parent.overflow_wrap;
    style.direction = parent.direction;
    style.writing_mode = parent.writing_mode;
    style.list_style_position = parent.list_style_position;
    return style;
}
