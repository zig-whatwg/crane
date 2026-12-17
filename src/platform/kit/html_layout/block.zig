//! Block layout: block formatting contexts, widths, heights and margins
//! (CSS 2 8.3.1, 9.4.1, 10.3.3, 10.4, 10.6.3, 10.7; CSS Sizing 3 3.1-3.3,
//! 5; CSS Box 4), and shrink-to-fit widths (CSS 2 10.3.5, 10.3.7, 10.3.9).
//!
//! Positions are relative: a box's x and y are its border box's offsets from
//! the content box of the box it is laid out in (its block container, or for
//! a box in line boxes the block container of the inline formatting
//! context), and stay so (box_tree.Tree.absolute resolves them on read).
//!
//! A box keeps what it was last laid out in (box_tree.Cache): laid out again
//! in the same, with nothing in its subtree changed, it answers what it
//! answered (`cacheHit`; GitHub #547), so a relayout of a parent walks its
//! children, not their subtrees.
//!
//! Margin collapsing (8.3.1) is carried as margin struts - the largest
//! positive and the most negative adjoining margins (8.3.1's final rule) -
//! as Blink LayoutNG's NGMarginStrut does (third_party/blink/renderer/core/
//! layout/ng/ng_margin_strut.h, read for the design; no code taken): each
//! block reports the strut that collapses at its top edge (its own top
//! margin, and its first child's when no border, padding or BFC separates
//! them) and the one at its bottom edge, and whether its top and bottom
//! adjoin (it collapses through).
//!
//! APPROXIMATIONS (phase 2 of GitHub #53; phase 3 replaces them): flex and
//! grid containers stack their items as blocks; floats take their
//! shrink-to-fit size at the current position and shorten no line;
//! absolutely positioned boxes are placed by their insets against their
//! containing block's padding box, else at their static position.

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const source_mod = @import("source.zig");
const style_mod = @import("style.zig");
const replaced = @import("replaced.zig");
const inline_layout = @import("inline.zig");
const text_metrics = @import("text_metrics.zig");

const Box = box_tree.Box;
const Index = box_tree.Index;
const Tree = box_tree.Tree;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

const top = style_mod.top;
const right = style_mod.right;
const bottom = style_mod.bottom;
const left = style_mod.left;

pub const Strut = box_tree.Strut;
pub const Result = box_tree.Result;
pub const WidthMode = box_tree.WidthMode;

pub const Context = struct {
    tree: *Tree,
    /// What text boxes are read through (box_tree.textOf).
    reader: source_mod.Reader,
    /// The Browser's general allocator: what outlives one formatting
    /// context - the tree's lists (box_tree.Tree), a block formatting
    /// context's floats, the positioned queue.
    allocator: Allocator,
    /// Where a formatting context's working lists go ([rulings geo2-21,
    /// geo2-23]): an arena per nesting depth, reset when the context is done.
    scratch: *Scratch,
    viewport: platform.Size,
    quirks: platform.QuirksMode,
};

/// The working memory of a layout pass's formatting contexts: one arena per
/// nesting depth. An inline formatting context or an intrinsic measurement
/// takes the arena of its depth (`enter`), allocates its pieces, lines and
/// spans there by bumping, and resets it when it is done (`Level.leave`),
/// keeping at most `retained` bytes for the next context at that depth; a
/// context laid out inside it (an inline-block's own lines) takes the next
/// depth, so the outer context's lists stay where they are. In the
/// document's arena the working lists stayed until the next layout (3.8 KB
/// per element, [ruling geo2-20]); on the general allocator each list was a
/// malloc and a free of its own, tens of thousands a relayout ([ruling
/// geo2-23]). Each depth's arena is an allocation of its own, so a deeper
/// depth's arrival never moves a shallower one's.
pub const Scratch = struct {
    allocator: Allocator,
    levels: std.ArrayList(*std.heap.ArenaAllocator) = .empty,
    depth: usize = 0,

    /// What an arena keeps for its depth's next context when one is done.
    pub const retained = 64 * 1024;

    pub fn init(allocator: Allocator) Scratch {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Scratch) void {
        for (self.levels.items) |arena| {
            arena.deinit();
            self.allocator.destroy(arena);
        }
        self.levels.deinit(self.allocator);
        self.* = .init(self.allocator);
    }

    /// Between passes (DocumentLayout keeps its Scratch): each depth's
    /// arena keeps at most `limit` bytes - enough for the next pass's small
    /// contexts, little for a document that waits.
    pub fn trim(self: *Scratch, limit: usize) void {
        for (self.levels.items) |arena| _ = arena.reset(.{ .retain_with_limit = limit });
    }

    /// The arena of the next depth, for one formatting context or
    /// measurement: `leave` it when that is done (LIFO, as the contexts
    /// nest).
    pub fn enter(self: *Scratch) Allocator.Error!Level {
        if (self.depth == self.levels.items.len) {
            const arena = try self.allocator.create(std.heap.ArenaAllocator);
            errdefer self.allocator.destroy(arena);
            arena.* = .init(self.allocator);
            try self.levels.append(self.allocator, arena);
        }
        const arena = self.levels.items[self.depth];
        self.depth += 1;
        return .{ .scratch = self, .arena = arena };
    }

    pub const Level = struct {
        scratch: *Scratch,
        arena: *std.heap.ArenaAllocator,

        pub fn allocator(self: Level) Allocator {
            return self.arena.allocator();
        }

        pub fn leave(self: Level) void {
            _ = self.arena.reset(.{ .retain_with_limit = retained });
            self.scratch.depth -= 1;
        }
    };
};

/// What a containing block offers a box laid out in it.
pub const Available = struct {
    width: f64,
    /// Definite height, or null (percentages of it are auto: CSS 2 10.5).
    height: ?f64,
    /// The block formatting context's floats (null: a context of its own).
    floats: ?*FloatContext = null,
    /// Where the containing block's content box's left edge is, in the
    /// float context's coordinates.
    bfc_x: f64 = 0,
    /// Given to layoutBlockLevel: where the box's border box's top is
    /// (estimated before its margins collapse); given to a box's contents:
    /// its content box's top - in the float context's coordinates.
    bfc_y: f64 = 0,
    /// Quirks Mode 3.5's containing block height for a percentage height:
    /// the content height of the nearest ancestor block container whose
    /// height is not auto, or the initial containing block's; null where
    /// the walk stops at an auto height (an absolutely positioned box, a box
    /// that is not a block container, a table cell's UA-defined value).
    quirk_height: ?f64 = null,
};

/// A block formatting context's floats (CSS 2 9.5): their margin boxes, in
/// the coordinates of the context root's content box. Blink LayoutNG keeps
/// them as an NGExclusionSpace of exclusion rects queried for a layout
/// opportunity, Gecko as nsFloatManager's float list with band queries
/// (GetFlowArea), WebKit (LayoutNG-era) as a FloatingObjects set per
/// formatting context: all three hold rects per context and answer "the
/// band at y"; a list of rects is that design at this approximation's
/// scale (read for the design; no code taken).
pub const FloatContext = struct {
    items: std.ArrayList(Float) = .empty,

    pub const Side = enum { left, right };
    pub const Float = struct { side: Side, x0: f64, x1: f64, y0: f64, y1: f64 };

    /// The room between the floats beside [y0, y1), within [left, right).
    pub fn band(self: *const FloatContext, y0: f64, y1: f64, left_edge: f64, right_edge: f64) struct { f64, f64 } {
        var l = left_edge;
        var r = right_edge;
        for (self.items.items) |f| {
            if (!(f.y0 < y1 and f.y1 > y0)) continue;
            switch (f.side) {
                .left => l = @max(l, f.x1),
                .right => r = @min(r, f.x0),
            }
        }
        return .{ l, r };
    }

    /// CSS 2 9.5.1: a float of margin box `w` x `h` placed as high as it
    /// can be (no higher than `y_min` nor an earlier float's top), then as
    /// far to its side as it can, below the floats it does not fit beside.
    pub fn deinit(self: *FloatContext, allocator: Allocator) void {
        self.items.deinit(allocator);
    }

    pub fn place(self: *FloatContext, allocator: Allocator, side: Side, w: f64, h: f64, y_min: f64, left_edge: f64, right_edge: f64) Allocator.Error!struct { f64, f64 } {
        var y = y_min;
        for (self.items.items) |f| y = @max(y, f.y0);
        var tries: usize = 0;
        var x: f64 = undefined;
        while (true) : (tries += 1) {
            const l, const r = self.band(y, y + @max(h, 0.01), left_edge, right_edge);
            x = if (side == .left) l else r - w;
            if (r - l >= w - 0.001 or tries > self.items.items.len) break;
            // Down to the next float bottom beside it.
            var next: ?f64 = null;
            for (self.items.items) |f| {
                if (f.y0 < y + @max(h, 0.01) and f.y1 > y) next = if (next) |n| @min(n, f.y1) else f.y1;
            }
            y = next orelse break;
        }
        try self.items.append(allocator, .{ .side = side, .x0 = x, .x1 = x + w, .y0 = y, .y1 = y + h });
        return .{ x, y };
    }

    /// The bottom a box with `clear` must clear (CSS 2 9.5.2); null when
    /// no float of those sides is placed.
    pub fn clearance(self: *const FloatContext, clear: LayoutStyle.Clear) ?f64 {
        var y: ?f64 = null;
        for (self.items.items) |f| {
            const applies = switch (clear) {
                .none => false,
                .left => f.side == .left,
                .right => f.side == .right,
                .both => true,
            };
            if (applies) y = if (y) |v| @max(v, f.y1) else f.y1;
        }
        return y;
    }

    pub fn lowest(self: *const FloatContext) ?f64 {
        var y: ?f64 = null;
        for (self.items.items) |f| y = if (y) |v| @max(v, f.y1) else f.y1;
        return y;
    }
};

/// The direction of `box`'s containing block (its parent box's; the root's
/// is ltr).
fn containerDirection(tree: *const Tree, box: *const Box) LayoutStyle.Direction {
    if (box.parent == box_tree.none) return .ltr;
    return tree.get(box.parent).style.direction;
}

/// CSS Sizing 4 aspect-ratio for a non-replaced box: the content width an
/// auto width takes from a definite height through the ratio, which
/// relates the box-sizing box's sides.
fn ratioWidth(style: *const LayoutStyle, cb_height: ?f64, extra_h: f64) ?f64 {
    if (style.aspect_ratio <= 0) return null;
    // `height` is the box-sizing box's height; so is the width the ratio
    // gives, less its frame (extra_h, 0 for content-box).
    const height = style_mod.resolve(style.height, cb_height) orelse return null;
    return @max(0, height * style.aspect_ratio - extra_h);
}

/// The content height an auto height takes from the content width through
/// the preferred aspect ratio.
fn ratioHeight(style: *const LayoutStyle, content_width: f64, extra_h: f64, extra_v: f64) ?f64 {
    if (style.aspect_ratio <= 0) return null;
    return @max(0, (content_width + extra_h) / style.aspect_ratio - extra_v);
}

/// Whether `box` establishes a new block formatting context (CSS 2 9.4.1;
/// CSS Display 4 2.3): its children's margins never collapse with its own.
pub fn establishesBfc(tree: *const Tree, box: *const Box) bool {
    if (box.parent == box_tree.none) return true;
    if (box.out_of_flow != .no or box.kind == .atomic_inline) return true;
    const style = box.style;
    if (style.display.inner != .flow) return true;
    if (style.display.box == .internal) return true;
    if (style.overflow_x != .visible and style.overflow_x != .clip) return true;
    if (style.overflow_y != .visible and style.overflow_y != .clip) return true;
    if (box.kind == .anonymous_block) return false;
    // A flex or grid item.
    const parent = tree.get(box.parent);
    if (parent.style.display.inner == .flex or parent.style.display.inner == .grid) return true;
    return false;
}

/// Lay out the document from its root box (the initial containing block is
/// the viewport: CSS 2 10.1), then its positioned boxes.
pub fn layoutDocument(ctx: *Context) Allocator.Error!void {
    if (ctx.tree.root == box_tree.none) return;
    try layoutRoot(ctx);
    try layoutPositioned(ctx);
}

/// Lay out the root box in the initial containing block.
pub fn layoutRoot(ctx: *Context) Allocator.Error!void {
    const tree = ctx.tree;
    const root = tree.root;
    const available: Available = .{ .width = ctx.viewport.width, .height = ctx.viewport.height, .quirk_height = ctx.viewport.height };
    _ = try layoutBlockLevel(ctx, root, available, .normal);
    const box = tree.get(root);
    // The root's margins do not collapse (8.3.1).
    box.x = box.margin[left];
    box.y = box.margin[top];
}

/// Whether box `index`, laid out before, may answer what it answered: its
/// subtree unchanged (no `needs_layout` in it reached it: incremental.zig
/// marks the changed box and lays out from there up), offered the same, and
/// not reading what a parent's floats or a quirk would change.
fn cacheHit(ctx: *const Context, index: Index, available: Available, mode: WidthMode) bool {
    const box = ctx.tree.get(index);
    if (!box.flags.laid_out or box.flags.needs_layout) return false;
    if (box.flags.mode_shrink != (mode == .shrink)) return false;
    const cache = &box.cache;
    if (cache.width != available.width) return false;
    if (!sameOptional(cache.height, available.height)) return false;
    if (ctx.quirks == .quirks) {
        if (!sameOptional(cache.quirk_height, available.quirk_height)) return false;
        // Quirks Mode 3.7: the body's fill reads its parent's frame.
        if (box.html_role == .body) return false;
    }
    // A box in its parent's formatting context, beside floats or placing
    // some: where they are moves it.
    if (available.floats) |floats| if (!establishesBfc(ctx.tree, box)) {
        if (floats.items.items.len > 0 or box.flags.placed_floats or box.flags.beside_floats) return false;
    };
    return true;
}

/// `cacheHit` for an in-flow block child offered its parent's room in a
/// context with no floats (the caller checked): the same answer, with no
/// formatting-context test - a box that met no floats and placed none reads
/// none.
inline fn quickHit(ctx: *const Context, box: *const Box, available: Available) bool {
    const flags = box.flags;
    if (!flags.laid_out or flags.needs_layout or flags.mode_shrink or flags.placed_floats or flags.beside_floats) return false;
    if (ctx.quirks == .quirks) return false;
    return box.cache.width == available.width and sameOptional(box.cache.height, available.height);
}

fn sameOptional(stored: f64, offered: ?f64) bool {
    const value = offered orelse return std.math.isNan(stored);
    return !std.math.isNan(stored) and stored == value;
}

fn optional(value: ?f64) f64 {
    return value orelse std.math.nan(f64);
}

/// Lay out block-level (or atomic) box `index` in `available`: its used
/// width, margins, borders, paddings, its contents and its height.
pub fn layoutBlockLevel(ctx: *Context, index: Index, available: Available, mode: WidthMode) Allocator.Error!Result {
    const tree = ctx.tree;
    if (cacheHit(ctx, index, available, mode)) return tree.get(index).result();
    tree.layouts += 1;
    const box = tree.get(index);
    // A block-level or atomic box has no fragments: an inline box an
    // earlier layout gave some is a block now (block-in-inline).
    tree.fragment_garbage += box.fragment_count;
    box.fragment_count = 0;
    const style = box.style;
    const cb_width = available.width;
    const border = box.border();
    box.padding = style_mod.paddings(style, cb_width);
    const margins = style_mod.margins(style, cb_width);
    const extra_h = style_mod.sizingExtra(style, box.padding, border, true);
    const extra_v = style_mod.sizingExtra(style, box.padding, border, false);
    const frame_h = box.padding[left] + box.padding[right] + border[left] + border[right];
    const frame_v = box.padding[top] + box.padding[bottom] + border[top] + border[bottom];
    box.flags.shrink = false;

    var content_width: f64 = undefined;
    var replaced_height: ?f64 = null;
    if (box.replaced != .no) {
        const size = replaced.contentSize(box, tree.naturals.get(index), cb_width, available.height, extra_h, extra_v, mode == .normal);
        content_width = size[0];
        replaced_height = size[1];
    } else if (style_mod.contentSize(style, style.width, cb_width, extra_h)) |w| {
        content_width = style_mod.clamp(w, style.min_width, style.max_width, cb_width, extra_h);
    } else if (ratioWidth(style, available.height, extra_h)) |w| {
        // CSS Sizing 4 aspect-ratio: an auto width from a definite height
        // through the preferred aspect ratio (the box-sizing box's).
        content_width = style_mod.clamp(w, style.min_width, style.max_width, cb_width, extra_h);
    } else {
        const margin_sum = (margins[left] orelse 0) + (margins[right] orelse 0);
        const fill = @max(0, cb_width - margin_sum - frame_h);
        // A table's auto width is its content's (CSS Tables 3 3.9.2,
        // approximated): shrink-to-fit.
        const width_mode: WidthMode = if (style.display.inner == .table) .shrink else mode;
        content_width = switch (width_mode) {
            .normal => switch (style.width.kind) {
                .min_content, .max_content, .fit_content => try shrinkToFit(ctx, index, fill, style.width.kind),
                else => fill,
            },
            .shrink => try shrinkToFit(ctx, index, fill, .fit_content),
        };
        // From its content: a change inside it may change its width
        // (incremental.zig lays it out again).
        box.flags.shrink = width_mode == .shrink or switch (style.width.kind) {
            .min_content, .max_content, .fit_content => true,
            else => false,
        };
        content_width = style_mod.clamp(content_width, style.min_width, style.max_width, cb_width, extra_h);
    }
    // 10.3.3's constraint: auto margins take what is left (both: centred);
    // over-constrained, the end margin gives (ltr: the right one).
    box.margin = .{ margins[top] orelse 0, margins[right] orelse 0, margins[bottom] orelse 0, margins[left] orelse 0 };
    if (mode == .normal and box.out_of_flow == .no) {
        const rest = cb_width - content_width - frame_h;
        if (margins[left] == null and margins[right] == null) {
            const each = @max(0, rest) / 2;
            box.margin[left] = each;
            box.margin[right] = rest - each;
        } else if (margins[left] == null) {
            box.margin[left] = rest - box.margin[right];
        } else if (margins[right] == null) {
            box.margin[right] = rest - box.margin[left];
        } else if (containerDirection(tree, box) == .rtl) {
            // Over-constrained: the containing block's direction says which
            // margin gives (CSS 2 10.3.3) - not the box's own.
            box.margin[left] = rest - box.margin[right];
        } else {
            box.margin[right] = rest - box.margin[left];
        }
    }
    box.width = content_width + frame_h;

    // The height a percentage of the children resolves against; an auto
    // height with a preferred aspect ratio is the width's through it (CSS
    // Sizing 4), as a minimum the content may exceed (its automatic minimum).
    const height_basis = percentHeightBasis(ctx, box, available);
    const ratio_height = if (replaced_height == null and style_mod.isAuto(style.height, height_basis)) ratioHeight(style, content_width, extra_h, extra_v) else null;
    const specified_height = if (replaced_height) |h| h else style_mod.contentSize(style, style.height, height_basis, extra_v);
    const bfc = establishesBfc(tree, box);
    // A box that establishes a formatting context keeps its own floats
    // (CSS 2 9.4.1), the rest share their context's.
    var own_floats: FloatContext = .{};
    defer own_floats.deinit(ctx.allocator);
    const shares = !bfc and available.floats != null;
    const floats_before = if (shares) available.floats.?.items.items.len else 0;
    const definite_height = if (specified_height orelse ratio_height) |h| style_mod.clamp(h, style.min_height, style.max_height, height_basis, extra_v) else null;
    const child_available: Available = .{
        .width = content_width,
        .height = definite_height,
        .floats = if (shares) available.floats else &own_floats,
        .bfc_x = if (shares) available.bfc_x + box.margin[left] + border[left] + box.padding[left] else 0,
        .bfc_y = if (shares) available.bfc_y + border[top] + box.padding[top] else 0,
        // Quirks Mode 3.5 steps 3-5: a height that is not auto ends the
        // walk here; an auto-height block container passes its own
        // ancestor's on; anything else (absolutely positioned, not a block
        // container, a table cell) stops it at auto.
        .quirk_height = definite_height orelse if (passesQuirkHeight(box)) available.quirk_height else null,
    };

    var result: Result = .{ .top = Strut.of(box.margin[top]), .bottom = Strut.of(box.margin[bottom]) };
    var content_height: f64 = 0;
    const top_separated = bfc or border[top] > 0 or box.padding[top] > 0 or box.replaced != .no;
    const bottom_separated = bfc or border[bottom] > 0 or box.padding[bottom] > 0 or specified_height != null or box.replaced != .no or style_mod.resolveOr(style.min_height, available.height, 0) > 0;
    // CSS 2 8.3.1: a box collapses through - its own top and bottom margins
    // adjoin - when it establishes no formatting context, has zero
    // min-height, a zero or auto height, no border or padding and no in-flow
    // content. A zero height does not stop it, though any height stops the
    // last child's bottom margin adjoining the box's (bottom_separated).
    const zero_height = (specified_height orelse 0) == 0 and style_mod.resolveOr(style.min_height, available.height, 0) <= 0;
    const may_collapse_through = !top_separated and zero_height and frame_v == 0;
    box.baseline = std.math.nan(f64);

    if (box.replaced != .no) {
        content_height = replaced_height.?;
    } else if (hasOnlyInlineChildren(tree, index)) {
        const lines = try inline_layout.layout(ctx, index, content_width, child_available);
        content_height = lines.height;
        if (lines.first_baseline) |b| box.baseline = border[top] + box.padding[top] + b;
        if (!lines.has_lines and style.line_if_empty) {
            // An empty editing host keeps one line, the strut's (its
            // out-of-flow children are no content): Blink's
            // LayoutBlock::HasLineIfEmpty; Gecko and WebKit give an empty
            // editable block a line too, for the caret.
            const font = text_metrics.Font.of(style);
            const line_height = style_mod.lineHeight(style, font);
            content_height = line_height;
            const half_leading = (line_height - (font.ascent() + font.descent())) / 2;
            box.baseline = border[top] + box.padding[top] + half_leading + font.ascent();
        } else if (lines.height <= 0 and !lines.has_lines and may_collapse_through) {
            // Line boxes separate the top margin from the bottom one; with
            // none (or only zero-height ones: CSS 2 9.4.2) the box may
            // collapse through.
            result.collapses_through = true;
        }
    } else {
        const flow = try layoutBlockChildren(ctx, index, child_available, top_separated, &result.top);
        content_height = flow.end;
        const through = flow.collapses_through and may_collapse_through;
        if (!bottom_separated or through) {
            result.bottom = result.bottom.join(flow.trailing);
        } else {
            content_height += flow.trailing.sum();
        }
        content_height = @max(0, content_height);
        if (through) {
            result.collapses_through = true;
            result.bottom = result.bottom.join(result.top);
        }
        box.baseline = if (flow.first_baseline) |b| b + border[top] + box.padding[top] else std.math.nan(f64);
    }
    // CSS 2 10.6.7: a formatting context root's auto height contains its
    // floats.
    if (bfc and specified_height == null) if (own_floats.lowest()) |bottom_edge| {
        content_height = @max(content_height, bottom_edge);
    };
    // CSS Contain 2 3.2: size containment lays the contents out but sizes
    // the box as if it had none - its auto height is contain-intrinsic-
    // height (CSS Sizing 4 5.1), else 0.
    if (style.size_containment == .size and box.replaced == .no) {
        content_height = @max(0, style.contain_intrinsic_height);
        box.baseline = std.math.nan(f64);
    }
    if (specified_height) |h| content_height = h;
    if (ratio_height) |h| content_height = @max(content_height, h);
    content_height = style_mod.clamp(content_height, style.min_height, style.max_height, available.height, extra_v);
    // Quirks Mode 3.6 and 3.7: the root fills the viewport, the body the
    // root - each at least its normal size.
    if (quirkFill(ctx, index, available)) |fill| content_height = @max(content_height, fill - frame_v);
    box.height = content_height + frame_v;
    if (box.height > 0 or frame_v > 0) result.collapses_through = false;
    box.flags.placed_floats = shares and available.floats.?.items.items.len > floats_before;
    box.flags.beside_floats = shares and floats_before > 0;
    box.flags.bfc_floats = bfc and own_floats.items.items.len > 0;
    box.flags.laid_out = true;
    box.flags.needs_layout = false;
    box.flags.overflow_valid = false;
    box.flags.mode_shrink = mode == .shrink;
    box.flags.collapses_through = result.collapses_through;
    box.cache = .{ .width = available.width, .height = optional(available.height), .quirk_height = optional(available.quirk_height), .top = result.top, .bottom = result.bottom };
    return result;
}

/// The basis a percentage `height` of `box` resolves against: its
/// containing block's definite height, or in quirks mode, for a box that is
/// not absolutely positioned or table-internal, Quirks Mode 3.5's walk to
/// the nearest ancestor whose height is not auto (Available.quirk_height).
fn percentHeightBasis(ctx: *const Context, box: *const Box, available: Available) ?f64 {
    if (available.height) |h| return h;
    if (ctx.quirks != .quirks or !box.style.height.has_percent) return null;
    if (box.out_of_flow == .absolute or box.out_of_flow == .fixed) return null;
    if (box.style.display.box == .internal) return null;
    return available.quirk_height;
}

/// Whether Quirks Mode 3.5's walk goes on past auto-height `box`: a block
/// container (not replaced, flow or flow-root inside) that is not
/// absolutely positioned and not a table cell.
fn passesQuirkHeight(box: *const Box) bool {
    if (box.replaced != .no) return false;
    if (box.out_of_flow == .absolute or box.out_of_flow == .fixed) return false;
    if (box.style.display.box == .internal) return false;
    return box.style.display.inner == .flow or box.style.display.inner == .flow_root;
}

/// The border-box height Quirks Mode 3.6 or 3.7 gives box `index` (its
/// margins already resolved), or null where neither applies. Horizontal
/// writing modes only: a vertical one would fill the width (TODO: phase 3
/// lays out vertical writing modes).
fn quirkFill(ctx: *const Context, index: Index, available: Available) ?f64 {
    if (ctx.quirks != .quirks) return null;
    const tree = ctx.tree;
    const box = tree.get(index);
    const style = box.style;
    if (style.height.kind != .auto or style.writing_mode != .horizontal_tb) return null;
    switch (box.html_role) {
        // 3.6 The html element fills the viewport quirk: 1. margins, its
        // top and bottom; 2. size, the initial containing block's height
        // less them; 3. the bigger of size and the normal height (the
        // caller's max).
        .root => return rootFill(ctx, box),
        // 3.7 The body element fills the html element quirk: the document's
        // body (the root's body child) when it is not positioned out of
        // flow, not floated and not inline-level (a multi-column spanner
        // cannot be one here: no multicol yet).
        .body => {
            if (box.parent == box_tree.none or tree.get(box.parent).html_role != .root) return null;
            if (box.out_of_flow != .no or box.kind != .block) return null;
            // 1. margins; 2. size, the parent's content box height less
            // them - the root's, which is its own quirk's fill, else its
            // definite height; 3. the caller's max.
            const parent = tree.get(box.parent);
            const parent_border = parent.border();
            const parent_frame = parent.padding[top] + parent.padding[bottom] + parent_border[top] + parent_border[bottom];
            const parent_content = if (rootFill(ctx, parent)) |fill| fill - parent_frame else available.height orelse return null;
            return parent_content - box.margin[top] - box.margin[bottom];
        },
        else => return null,
    }
}

/// Quirks Mode 3.6's size for the root `box`, when it applies.
fn rootFill(ctx: *const Context, box: *const Box) ?f64 {
    if (ctx.quirks != .quirks or box.html_role != .root) return null;
    if (box.style.height.kind != .auto or box.style.writing_mode != .horizontal_tb) return null;
    return ctx.viewport.height - box.margin[top] - box.margin[bottom];
}

const FlowResult = struct {
    /// Where the last in-flow child's bottom border edge is (or 0), from the
    /// content box's top.
    end: f64,
    /// The margins below that edge, not yet resolved.
    trailing: Strut,
    /// No child separated the box's top from its bottom.
    collapses_through: bool,
    first_baseline: ?f64,
};

/// Lay out the block-level children of `index` (CSS 2 9.4.1): stacked
/// from the content box's top, their adjoining margins collapsed. When the
/// box's top is not separated from its first child's, the first child's
/// top strut joins `parent_top` and the child sits at the content box's
/// top.
fn layoutBlockChildren(ctx: *Context, index: Index, available: Available, top_separated: bool, parent_top: *Strut) Allocator.Error!FlowResult {
    const tree = ctx.tree;
    const trim = tree.get(index).style;
    var cursor: f64 = 0;
    var pending: Strut = .{};
    var at_top = !top_separated;
    var collapses_through = true;
    var first_baseline: ?f64 = null;
    var trimming_start = trim.margin_trim_block_start;
    // The self-collapsing children after the last child with content: where
    // margin-trim block-end puts them when it discards their margins.
    var trailing_through: std.ArrayList(Index) = .empty;
    defer trailing_through.deinit(ctx.allocator);
    var it = tree.children(index);
    while (it.next()) |child| {
        const c = tree.get(child);
        if (c.out_of_flow != .no) {
            try layoutOutOfFlow(ctx, child, index, available, cursor + pending.sum());
            continue;
        }
        var shift: f64 = 0;
        // A child that did not change, offered what it was offered, with no
        // float in its context: what it answered (cacheHit's test, the
        // common case of a parent laid out again around one changed child -
        // a thousand siblings' worth per read in layout.thrash-1000).
        const no_floats = if (available.floats) |floats| floats.items.items.len == 0 else true;
        const hit = no_floats and quickHit(ctx, c, available);
        // Its place alone when nothing collapses or trims around it: below
        // the content so far and the margins pending, as the general steps
        // below would put it.
        if (hit and !at_top and !trimming_start and !c.flags.collapses_through and c.style.clear == .none) {
            const own_top = c.cache.top;
            c.x = c.margin[left];
            c.y = cursor + pending.join(own_top).sum();
            trailing_through.clearRetainingCapacity();
            if (first_baseline == null) {
                if (c.baselineOrNull()) |b| first_baseline = c.y + b;
            }
            collapses_through = false;
            cursor = c.y + c.height;
            pending = c.cache.bottom;
            continue;
        }
        var r = if (hit) c.result() else blk: {
            // The child's border-box top as its margins would put it, for
            // the floats beside it (its own collapse may move it later).
            const estimated = cursor + pending.join(Strut.of(style_mod.resolveOr(c.style.margin[top], available.width, 0))).sum();
            var child_available = available;
            child_available.bfc_y = available.bfc_y + estimated;
            // CSS 2 9.5: a box that establishes a formatting context does
            // not overlap the floats beside it: its room shrinks to the band.
            if (available.floats) |floats| if (floats.items.items.len > 0 and establishesBfc(tree, c)) {
                const l, const r = floats.band(child_available.bfc_y, child_available.bfc_y + 1, available.bfc_x, available.bfc_x + available.width);
                shift = l - available.bfc_x;
                child_available.width = @max(0, r - l);
                child_available.bfc_x = l;
            };
            break :blk try layoutBlockLevel(ctx, child, child_available, .normal);
        };
        // CSS Box 4 3.3.1 margin-trim: block-start discards the first
        // block-level child's block-start margin and every margin collapsed
        // with it - its strut; a self-collapsing child's bottom collapses
        // with its top, and the next child's top with both, so the trim goes
        // on through a run of self-collapsing children to the first child
        // with content.
        if (trimming_start) {
            r.top = .{};
            if (r.collapses_through) r.bottom = .{} else trimming_start = false;
        }
        const cb = tree.get(child);
        cb.x = cb.margin[left] + shift;
        // CSS 2 9.5.2: clearance puts the border box below the floats it
        // clears; the margins above it then do not collapse with it.
        if (c.style.clear != .none) if (available.floats) |floats| if (floats.clearance(c.style.clear)) |bottom_edge| {
            const clear_y = bottom_edge - available.bfc_y;
            if (cursor + pending.join(r.top).sum() < clear_y) {
                cb.y = clear_y;
                at_top = false;
                collapses_through = false;
                cursor = cb.y + cb.height;
                pending = r.bottom;
                trailing_through.clearRetainingCapacity();
                continue;
            }
        };
        if (r.collapses_through) {
            const through = r.top.join(r.bottom);
            if (at_top) {
                parent_top.* = parent_top.join(through);
                cb.y = 0;
            } else {
                // Placed as if it had a bottom border (8.3.1).
                cb.y = cursor + pending.join(r.top).sum();
                pending = pending.join(through);
            }
            if (trim.margin_trim_block_end) try trailing_through.append(ctx.allocator, child);
            continue;
        }
        trailing_through.clearRetainingCapacity();
        if (at_top) {
            parent_top.* = parent_top.join(r.top);
            cb.y = 0;
        } else {
            cb.y = cursor + pending.join(r.top).sum();
        }
        if (first_baseline == null) {
            if (cb.baselineOrNull()) |b| first_baseline = cb.y + b;
        }
        at_top = false;
        collapses_through = false;
        cursor = cb.y + cb.height;
        pending = r.bottom;
    }
    // A box collapsed through at the top keeps its strut with the parent's
    // top: nothing trails.
    if (at_top) pending = .{};
    // margin-trim block-end: the last block-level child's block-end margin
    // and those collapsed with it - what trails, the self-collapsing
    // children's margins too - are discarded (3.3.1): those children sit at
    // the last content edge.
    if (trim.margin_trim_block_end) {
        pending = .{};
        if (!at_top) for (trailing_through.items) |t| {
            tree.get(t).y = cursor;
        };
    }
    return .{ .end = cursor, .trailing = pending, .collapses_through = collapses_through, .first_baseline = first_baseline };
}

/// A float or an absolutely positioned child of block container `parent`,
/// met at `static_y` of its content box.
pub fn layoutOutOfFlow(ctx: *Context, child: Index, parent: Index, available: Available, static_y: f64) Allocator.Error!void {
    const tree = ctx.tree;
    const c = tree.get(child);
    switch (c.out_of_flow) {
        .no => {},
        .float_left, .float_right => try placeFloat(ctx, child, available, static_y),
        .absolute, .fixed => try recordStatic(ctx, child, .{ .origin_box = parent, .x = 0, .y = static_y }),
    }
}

/// A float met at `static_y` of its containing block's content box (whose
/// content-box top, in the float context, is `available.bfc_y`): its
/// shrink-to-fit size, then its place beside the floats before it (CSS 2
/// 9.5.1); x and y relative to the containing block's content box.
pub fn placeFloat(ctx: *Context, child: Index, available: Available, static_y: f64) Allocator.Error!void {
    const tree = ctx.tree;
    var float_available = available;
    float_available.floats = null;
    _ = try layoutBlockLevel(ctx, child, float_available, .shrink);
    const f = tree.get(child);
    const w = f.width + f.margin[left] + f.margin[right];
    const h = f.height + f.margin[top] + f.margin[bottom];
    const side: FloatContext.Side = if (f.out_of_flow == .float_left) .left else .right;
    if (available.floats) |floats| {
        // A float's own clear keeps it below the floats it clears (CSS 2
        // 9.5.1 rule 10).
        var y_min = available.bfc_y + static_y;
        if (floats.clearance(f.style.clear)) |bottom_edge| y_min = @max(y_min, bottom_edge);
        const x, const y = try floats.place(ctx.allocator, side, w, h, y_min, available.bfc_x, available.bfc_x + available.width);
        f.x = x - available.bfc_x + f.margin[left];
        f.y = y - available.bfc_y + f.margin[top];
    } else {
        f.y = static_y + f.margin[top];
        f.x = if (side == .left) f.margin[left] else available.width - f.width - f.margin[right];
    }
}

fn hasOnlyInlineChildren(tree: *const Tree, index: Index) bool {
    var it = tree.children(index);
    while (it.next()) |child| {
        const c = tree.get(child);
        if (c.out_of_flow == .no and c.isBlockLevel()) return false;
    }
    return true;
}

/// Shrink-to-fit (CSS 2 10.3.5): min(max(min-content, available),
/// max-content); `fit-content`, `min-content` and `max-content` widths
/// (CSS Sizing 3 3.2) take the one they name.
fn shrinkToFit(ctx: *Context, index: Index, available: f64, kind: platform.LayoutLength.Kind) Allocator.Error!f64 {
    const sizes = try intrinsicContent(ctx, index);
    return switch (kind) {
        .min_content => sizes.min,
        .max_content => sizes.max,
        else => @min(@max(sizes.min, available), sizes.max),
    };
}

pub const Intrinsic = struct { min: f64 = 0, max: f64 = 0 };

/// The min-content and max-content widths of `index`'s content box (CSS
/// Sizing 3 5.1).
pub fn intrinsicContent(ctx: *Context, index: Index) Allocator.Error!Intrinsic {
    const tree = ctx.tree;
    const box = tree.get(index);
    if (box.replaced != .no) {
        const size = replaced.contentSize(box, tree.naturals.get(index), 0, null, 0, 0, false);
        return .{ .min = size[0], .max = size[0] };
    }
    // CSS Contain 2 3.2, 3.3: under size or inline-size containment the
    // inline size is the empty box's - contain-intrinsic-width (CSS Sizing
    // 4 5.1), else 0.
    if (box.style.size_containment != .none) {
        const width = @max(0, box.style.contain_intrinsic_width);
        return .{ .min = width, .max = width };
    }
    if (hasOnlyInlineChildren(tree, index)) return inline_layout.intrinsic(ctx, index);
    var out: Intrinsic = .{};
    var it = tree.children(index);
    while (it.next()) |child| {
        const c = tree.get(child);
        if (c.out_of_flow == .absolute or c.out_of_flow == .fixed) continue;
        const outer = try intrinsicOuter(ctx, child);
        out.min = @max(out.min, outer.min);
        out.max = @max(out.max, outer.max);
    }
    return out;
}

/// A box's min- and max-content contributions: its margin box's.
pub fn intrinsicOuter(ctx: *Context, index: Index) Allocator.Error!Intrinsic {
    const box = ctx.tree.get(index);
    const style = box.style;
    const pad = style_mod.paddings(style, 0);
    const margins = style_mod.margins(style, 0);
    const frame = pad[left] + pad[right] + style.border[left] + style.border[right];
    const outer_margins = (margins[left] orelse 0) + (margins[right] orelse 0);
    if (box.replaced == .no) {
        if (style_mod.contentSize(style, style.width, null, style_mod.sizingExtra(style, pad, style.border, true))) |w| {
            const width = w + frame + outer_margins;
            return .{ .min = width, .max = width };
        }
    }
    const inner = try intrinsicContent(ctx, index);
    return .{ .min = inner.min + frame + outer_margins, .max = inner.max + frame + outer_margins };
}

/// Where positioned box `box` was met in its flow this pass (CSS 2 10.3.7's
/// static position): its record (Tree.positioned) takes it.
pub fn recordStatic(ctx: *Context, box: Index, static: box_tree.Static) Allocator.Error!void {
    try ctx.tree.positioned.put(ctx.allocator, box, static);
}

/// CSS 2 10.3.7 and 10.6.4, simplified: each absolutely positioned box,
/// after the flow is laid out, in the padding box of its containing block -
/// the nearest positioned ancestor, else the initial containing block
/// (fixed: the viewport, which is the initial containing block until
/// scrolling, phase 4) - at its static position where its insets are auto.
/// Every positioned box of the document, each pass (a box whose containing
/// block and content did not change answers from its cache and stays where
/// it was), in rounds: a box once every positioned box it is in has been
/// placed in an earlier round - whose layout may move the boxes it is placed
/// from, or meet it for the first time - and by depth within a round. A box
/// a pass placed before kept its static position, so a round never takes
/// it before its positioned ancestors' layouts (the order a whole layout,
/// which meets it only in their layouts, has).
pub fn layoutPositioned(ctx: *Context) Allocator.Error!void {
    const tree = ctx.tree;
    if (tree.positioned.count() == 0) return;
    const Order = struct { depth: u32, box: Index };
    var order: std.ArrayList(Order) = .empty;
    defer order.deinit(ctx.allocator);
    var placed: std.AutoHashMapUnmanaged(Index, void) = .empty;
    defer placed.deinit(ctx.allocator);
    while (true) {
        order.clearRetainingCapacity();
        var waiting = false;
        for (tree.positioned.keys()) |box| {
            if (placed.contains(box)) continue;
            var depth: u32 = 0;
            var ready = true;
            var at = tree.get(box).parent;
            while (at != box_tree.none) : (at = tree.get(at).parent) {
                depth += 1;
                const a = tree.get(at);
                if ((a.out_of_flow == .absolute or a.out_of_flow == .fixed) and !placed.contains(at)) ready = false;
            }
            if (!ready) {
                waiting = true;
                continue;
            }
            try order.append(ctx.allocator, .{ .depth = depth, .box = box });
        }
        // A box under a positioned one no layout met (none: every positioned
        // box is recorded when its parent lays out) is placed as it is.
        if (order.items.len == 0 and waiting) for (tree.positioned.keys()) |box| {
            if (placed.contains(box)) continue;
            var depth: u32 = 0;
            var at = tree.get(box).parent;
            while (at != box_tree.none) : (at = tree.get(at).parent) depth += 1;
            try order.append(ctx.allocator, .{ .depth = depth, .box = box });
        };
        if (order.items.len == 0) return;
        std.mem.sort(Order, order.items, {}, struct {
            fn lessThan(_: void, a: Order, b: Order) bool {
                if (a.depth != b.depth) return a.depth < b.depth;
                return a.box < b.box;
            }
        }.lessThan);
        for (order.items) |entry| {
            try placed.put(ctx.allocator, entry.box, {});
            try placePositioned(ctx, entry.box);
        }
    }
}

fn placePositioned(ctx: *Context, index: Index) Allocator.Error!void {
    const tree = ctx.tree;
    var cb_x: f64 = 0;
    var cb_y: f64 = 0;
    var cb_w: f64 = ctx.viewport.width;
    var cb_h: f64 = ctx.viewport.height;
    if (tree.get(index).out_of_flow == .absolute) {
        var at = tree.get(index).parent;
        while (at != box_tree.none) : (at = tree.get(at).parent) {
            const a = tree.get(at);
            if (a.style.position != .static and (a.kind != .inline_box)) {
                const ax, const ay = tree.absolute(at);
                const a_border = a.border();
                cb_x = ax + a_border[left];
                cb_y = ay + a_border[top];
                cb_w = a.width - a_border[left] - a_border[right];
                cb_h = a.height - a_border[top] - a_border[bottom];
                break;
            }
        }
    }
    const box = tree.get(index);
    const old = .{ box.x, box.y, box.width, box.height };
    const style = box.style;
    const inset_left = style_mod.resolve(style.inset[left], cb_w);
    const inset_right = style_mod.resolve(style.inset[right], cb_w);
    const inset_top = style_mod.resolve(style.inset[top], cb_h);
    const inset_bottom = style_mod.resolve(style.inset[bottom], cb_h);
    var available_width = cb_w;
    if (inset_left != null and inset_right != null and style.width.kind == .auto) available_width = @max(0, cb_w - inset_left.? - inset_right.?);
    _ = try layoutBlockLevel(ctx, index, .{ .width = available_width, .height = cb_h }, .shrink);
    if (inset_left != null and inset_right != null and style.width.kind == .auto) {
        // Stretched between its insets.
        const frame = box.margin[left] + box.margin[right];
        const fill = @max(0, cb_w - inset_left.? - inset_right.? - frame);
        if (fill > box.width) box.width = fill;
    }
    if (inset_top != null and inset_bottom != null and style.height.kind == .auto) {
        const fill = @max(0, cb_h - inset_top.? - inset_bottom.? - box.margin[top] - box.margin[bottom]);
        box.height = fill;
    }
    // The static position: where it was met in its parent's flow.
    const static = tree.positioned.get(index).?;
    const origin_x, const origin_y = tree.contentOrigin(static.origin_box);
    const static_x = origin_x + static.x;
    const static_y = origin_y + static.y;
    const x = if (inset_left) |l| cb_x + l + box.margin[left] else if (inset_right) |r| cb_x + cb_w - r - box.width - box.margin[right] else static_x + box.margin[left];
    const y = if (inset_top) |t| cb_y + t + box.margin[top] else if (inset_bottom) |b| cb_y + cb_h - b - box.height - box.margin[bottom] else static_y + box.margin[top];
    // Kept relative to its frame, as every box.
    const frame_x, const frame_y = tree.contentOrigin(tree.frameOf(index));
    box.x = x - frame_x;
    box.y = y - frame_y;
    const moved = old[0] != box.x or old[1] != box.y or old[2] != box.width or old[3] != box.height;
    if (moved or !box.flags.overflow_valid) if (box.parent != box_tree.none) tree.invalidateOverflow(box.parent);
}

/// The font of a box's text: text_metrics' face for its style.
pub fn fontOf(style: *const LayoutStyle) text_metrics.Font {
    return text_metrics.Font.of(style);
}
