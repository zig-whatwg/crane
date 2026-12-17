//! Inline layout: line boxes in an inline formatting context (CSS 2 9.4.2,
//! 10.8; CSS Inline 3 2, 5.1; CSS Text 3 4.1, 5, 6.1, 8.1).
//!
//! The context's inline-level content is flattened into pieces - words,
//! spaces, the start and end edges of inline boxes, atomic inlines and
//! forced breaks - after white-space processing (CSS Text 3 4.1.1: a
//! collapsible space following another, or starting a line, is removed;
//! one ending a line hangs and is not measured). Lines are filled greedily
//! and broken at the last soft wrap opportunity (CSS Text 3 5: after a
//! space, after a hyphen, around ideographs and atomic inlines, anywhere
//! under word-break: break-all; nowhere under text-wrap-mode: nowrap); a
//! piece that fits on no line overflows it, or breaks under overflow-wrap.
//!
//! Each line's height is CSS 2 10.8.1's: the strut of the block container
//! and each inline box on the line contribute their font's ascent and
//! descent plus half the leading of their line-height above and below the
//! baseline, an atomic inline its margin box around its own baseline (the
//! last line's, or its bottom margin edge with none: CSS 2 10.8.1
//! inline-block). vertical-align other than baseline: sub and super shift
//! by a fifth and a third of the font size, top/middle/bottom and the rest
//! align as baseline (APPROXIMATION). Text is measured by text_metrics (T1).

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const block = @import("block.zig");
const style_mod = @import("style.zig");
const text_metrics = @import("text_metrics.zig");

const Box = box_tree.Box;
const Index = box_tree.Index;
const Tree = box_tree.Tree;
const Font = text_metrics.Font;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

const top = style_mod.top;
const right = style_mod.right;
const bottom = style_mod.bottom;
const left = style_mod.left;

const PieceKind = enum(u8) { word, space, open, close, atomic, forced_break, out_of_flow };

const Piece = struct {
    kind: PieceKind,
    box: Index,
    width: f64 = 0,
    /// A space that collapses at a line's start and hangs at its end.
    collapsible: bool = false,
    /// A soft wrap opportunity after this piece.
    break_after: bool = false,
    /// Set by line building.
    x: f64 = 0,
    skipped: bool = false,
    /// A float piece already placed (line building may pass a piece twice).
    placed: bool = false,
};

pub const Lines = struct {
    height: f64 = 0,
    first_baseline: ?f64 = null,
    /// A line box that is not zero-height (9.4.2): text, an atomic inline,
    /// a forced break, or an inline box with margins, borders or padding.
    has_lines: bool = false,
};

const Collector = struct {
    ctx: *block.Context,
    /// The formatting context's scratch arena (block.Scratch): the pieces,
    /// and a text-transformed copy while it is segmented.
    allocator: Allocator,
    pieces: std.ArrayList(Piece) = .empty,
    /// The last piece emitted was a collapsible space (or nothing yet):
    /// the next collapsible space is removed (CSS Text 3 4.1.1 phase I).
    after_space: bool = true,
    available: block.Available,
    container_width: f64,

    fn emit(self: *Collector, piece: Piece) Allocator.Error!void {
        try self.pieces.append(self.allocator, piece);
    }

    fn collect(self: *Collector, parent: Index) Allocator.Error!void {
        const tree = self.ctx.tree;
        var it = tree.children(parent);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (c.out_of_flow != .no) {
                try self.emit(.{ .kind = .out_of_flow, .box = child });
                continue;
            }
            // Inline flow content takes its place and fragments from this
            // layout alone: what an earlier one gave it goes (a box on no
            // line has none, at 0, 0).
            switch (c.kind) {
                .text, .line_break, .inline_box => {
                    tree.fragment_garbage += c.fragment_count;
                    c.fragment_count = 0;
                    c.x = 0;
                    c.y = 0;
                    c.width = 0;
                    c.height = 0;
                    // A block an earlier layout made of it (block-in-inline)
                    // left its own; an inline box sets its sides below.
                    c.margin = @splat(0);
                    c.padding = @splat(0);
                    c.baseline = std.math.nan(f64);
                    c.flags.overflow_valid = false;
                },
                else => {},
            }
            switch (c.kind) {
                .text => try self.text(child),
                .line_break => {
                    try self.emit(.{ .kind = .forced_break, .box = child });
                    self.after_space = true;
                },
                .inline_box => {
                    const pad = style_mod.paddings(c.style, self.container_width);
                    const margins = style_mod.margins(c.style, self.container_width);
                    c.padding = pad;
                    const border = c.border();
                    c.margin = .{ 0, margins[right] orelse 0, 0, margins[left] orelse 0 };
                    try self.emit(.{ .kind = .open, .box = child, .width = c.margin[left] + border[left] + c.padding[left] });
                    try self.collect(child);
                    try self.emit(.{ .kind = .close, .box = child, .width = c.margin[right] + border[right] + c.padding[right] });
                },
                .atomic_inline, .block, .anonymous_block => {
                    _ = try block.layoutBlockLevel(self.ctx, child, .{ .width = self.container_width, .height = self.available.height }, .shrink);
                    const a = tree.get(child);
                    try self.emit(.{ .kind = .atomic, .box = child, .width = a.width + a.margin[left] + a.margin[right], .break_after = true });
                    self.after_space = false;
                },
            }
        }
    }

    /// White-space processing and segmentation of one text box.
    fn text(self: *Collector, index: Index) Allocator.Error!void {
        const box = self.ctx.tree.get(index);
        const style = box.style;
        // Read from the source (borrowed until its next read: nothing below
        // reads it again before the text is segmented).
        const source_text = box_tree.textOf(self.ctx.tree, self.ctx.reader, index);
        const font = Font.of(style);
        const collapse = style.white_space_collapse == .collapse or style.white_space_collapse == .preserve_breaks;
        const keep_newlines = style.white_space_collapse != .collapse;
        const wrap = style.text_wrap_mode == .wrap;
        const break_all = style.word_break == .break_all;
        const data = try transformed(self.allocator, source_text, style.text_transform);
        var i: usize = 0;
        var word_start: ?usize = null;
        while (i < data.len) {
            const len = std.unicode.utf8ByteSequenceLength(data[i]) catch 1;
            const n = @min(len, data.len - i);
            const cp: u21 = std.unicode.utf8Decode(data[i .. i + n]) catch 0xFFFD;
            const is_newline = cp == '\n' or cp == '\r';
            const is_space = cp == ' ' or cp == '\t' or cp == 0x0c or (is_newline and !keep_newlines);
            if (is_newline and keep_newlines) {
                if (word_start) |s| try self.word(index, font, data[s..i], false);
                word_start = null;
                try self.emit(.{ .kind = .forced_break, .box = index });
                self.after_space = true;
                i += n;
                continue;
            }
            if (is_space) {
                if (word_start) |s| try self.word(index, font, data[s..i], false);
                word_start = null;
                if (collapse) {
                    if (!self.after_space) try self.emit(.{ .kind = .space, .box = index, .width = font.width(" "), .collapsible = true, .break_after = wrap });
                    self.after_space = true;
                } else {
                    const width = if (cp == '\t') 8 * font.width(" ") else font.width(" ");
                    try self.emit(.{ .kind = .space, .box = index, .width = width, .break_after = wrap });
                    self.after_space = false;
                }
                i += n;
                continue;
            }
            // Ideographs, and every character under break-all, are words
            // of their own; a hyphen ends a word with a break after it.
            const own_word = wrap and (break_all or isIdeographic(cp));
            if (own_word) {
                if (word_start) |s| try self.word(index, font, data[s..i], false);
                word_start = null;
                try self.word(index, font, data[i .. i + n], true);
                i += n;
                continue;
            }
            if (word_start == null) word_start = i;
            i += n;
            if (wrap and cp == '-' and i < data.len) {
                try self.word(index, font, data[word_start.?..i], true);
                word_start = null;
            }
        }
        if (word_start) |s| try self.word(index, font, data[s..], false);
    }

    fn word(self: *Collector, index: Index, font: Font, slice: []const u8, break_after: bool) Allocator.Error!void {
        if (slice.len == 0) return;
        try self.emit(.{ .kind = .word, .box = index, .width = font.width(slice), .break_after = break_after });
        self.after_space = false;
    }
};

fn isIdeographic(cp: u21) bool {
    return (cp >= 0x2E80 and cp <= 0x9FFF) or (cp >= 0xAC00 and cp <= 0xD7A3) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFF00 and cp <= 0xFF60) or (cp >= 0x20000 and cp <= 0x3FFFD);
}

/// CSS Text 3 2.1's text-transform, for ASCII letters (APPROXIMATION: the
/// full Unicode mappings change few widths): `data` itself for none, else a
/// copy in `allocator`.
fn transformed(allocator: Allocator, data: []const u8, transform: LayoutStyle.TextTransform) Allocator.Error![]const u8 {
    if (transform == .none) return data;
    const out = try allocator.dupe(u8, data);
    var word_start = true;
    for (out) |*c| {
        switch (transform) {
            .uppercase => c.* = std.ascii.toUpper(c.*),
            .lowercase => c.* = std.ascii.toLower(c.*),
            .capitalize => {
                if (word_start) c.* = std.ascii.toUpper(c.*);
            },
            .none => {},
        }
        word_start = c.* == ' ' or c.* == '\n' or c.* == '\t';
    }
    return out;
}

const Line = struct {
    start: usize,
    end: usize,
    width: f64,
    /// The band beside the floats the line is in: its left edge and its
    /// room, from the container's content box (CSS 2 9.5: line boxes beside
    /// a float are shortened).
    left: f64 = 0,
    room: f64 = 0,
    top: f64 = 0,
    height: f64 = 0,
    baseline: f64 = 0,
    visible: bool = false,
};

/// Lay out block container `index`'s inline content in `width`: its line
/// boxes, the positions of its atomic inlines and the fragments of its
/// inline boxes and text, relative to its content box.
pub fn layout(ctx: *block.Context, index: Index, width: f64, available: block.Available) Allocator.Error!Lines {
    const tree = ctx.tree;
    const container = tree.get(index);
    // The pieces, lines and spans are this formatting context's working
    // lists, in the arena of its depth until it is laid out ([rulings
    // geo2-21, geo2-23]); an inline-block inside it takes the next depth.
    const level = try ctx.scratch.enter();
    defer level.leave();
    const scratch = level.allocator();
    var collector: Collector = .{ .ctx = ctx, .allocator = scratch, .available = available, .container_width = width };
    // Room for a short paragraph's pieces at once: an arena's list that
    // grows is an allocation and a copy each time it doubles.
    try collector.pieces.ensureTotalCapacity(scratch, 32);
    try collector.collect(index);
    const pieces = collector.pieces.items;
    if (pieces.len == 0) return .{};

    var lines: std.ArrayList(Line) = .empty;
    try lines.ensureTotalCapacity(scratch, 4);
    const strut_height = style_mod.lineHeight(container.style, Font.of(container.style));
    var breaker: Breaker = .{ .ctx = ctx, .allocator = scratch, .available = available, .width = width, .line_estimate = strut_height };
    try breaker.breakLines(pieces, &lines, style_mod.resolveOr(container.style.text_indent, width, 0));

    // Vertical metrics per line, then positions.
    const strut_font = Font.of(container.style);
    const strut = metricsOf(container.style, strut_font);
    var open: std.ArrayList(Index) = .empty;
    var y: f64 = 0;
    var result: Lines = .{};
    for (lines.items, 0..) |*line, line_index| {
        var extent: Extent = .{ .above = strut.above, .below = strut.below };
        var visible = false;
        // Inline boxes still open from earlier lines are on this one too.
        for (open.items) |b| {
            const m = metricsOf(tree.get(b).style, Font.of(tree.get(b).style));
            extent.add(alignOf(tree, b, m.above, m.below), m.above, m.below);
        }
        for (pieces[line.start..line.end]) |*p| {
            if (p.skipped) continue;
            switch (p.kind) {
                .word => visible = true,
                .space => if (!p.collapsible) {
                    visible = true;
                },
                .forced_break => visible = true,
                .open => {
                    const b = tree.get(p.box);
                    const m = metricsOf(b.style, Font.of(b.style));
                    extent.add(alignOf(tree, p.box, m.above, m.below), m.above, m.below);
                    const border = b.border();
                    if (p.width > 0 or border[top] + border[bottom] + b.padding[top] + b.padding[bottom] > 0) visible = true;
                },
                .close => if (p.width > 0) {
                    visible = true;
                },
                .atomic => {
                    visible = true;
                    const a = tree.get(p.box);
                    const outer_height = a.height + a.margin[top] + a.margin[bottom];
                    const base = atomicBaseline(a);
                    extent.add(alignOf(tree, p.box, base, outer_height - base), base, outer_height - base);
                },
                .out_of_flow => {},
            }
        }
        line.visible = visible;
        if (!visible) {
            line.top = y;
            line.height = 0;
            line.baseline = 0;
        } else {
            // CSS 2 10.8: a top- or bottom-aligned subtree taller than the
            // rest of the line grows it from the other edge.
            if (extent.tall_top > extent.above + extent.below) extent.below = extent.tall_top - extent.above;
            if (extent.tall_bottom > extent.above + extent.below) extent.above = extent.tall_bottom - extent.below;
            line.top = y;
            line.height = @max(0, extent.above + extent.below);
            line.baseline = extent.above;
            y += line.height;
            result.has_lines = true;
            if (result.first_baseline == null) result.first_baseline = line.top + line.baseline;
        }
        _ = line_index;
        try place(ctx, scratch, index, pieces, line, &open);
    }
    result.height = y;
    try collectFragments(ctx, scratch, index, pieces, lines.items);
    return result;
}

const Metrics = struct { above: f64, below: f64, ascent: f64, descent: f64 };

/// An inline box's (or the strut's) extent above and below the baseline:
/// its font's ascent and descent and half the leading each side (CSS 2
/// 10.8.1).
fn metricsOf(style: *const LayoutStyle, font: Font) Metrics {
    const ascent = font.ascent();
    const descent = font.descent();
    const line_height = style_mod.lineHeight(style, font);
    const half_leading = (line_height - (ascent + descent)) / 2;
    return .{ .above = ascent + half_leading, .below = descent + half_leading, .ascent = ascent, .descent = descent };
}

/// Where vertical-align puts box `index` (CSS 2 10.8.1), given its extent
/// above and below its own baseline (an inline box's line-height box, an
/// atomic inline's margin box): a shift of its baseline below its
/// parent's - sub lowers, super raises, a length or percentage raises;
/// text-top puts its top at the top of the parent's content area (the
/// parent's ascent above its baseline), text-bottom its bottom at the
/// parent's descent; middle its midpoint half the parent's x-height above
/// the parent's baseline - or, for top and bottom, against the line box's
/// edge (the subtree's height carried).
const Align = union(enum) { shift: f64, top: f64, bottom: f64 };

fn alignOf(tree: *const box_tree.Tree, index: Index, above: f64, below: f64) Align {
    const b = tree.get(index);
    const style = b.style;
    const parent_font = if (b.parent != box_tree.none) Font.of(tree.get(b.parent).style) else Font.of(style);
    return switch (style.vertical_align.kind) {
        .sub => .{ .shift = style.font_size / 5 },
        .super => .{ .shift = -style.font_size / 3 },
        .length => .{ .shift = -style_mod.resolveOr(style.vertical_align.length, style_mod.lineHeight(style, Font.of(style)), 0) },
        .text_top => .{ .shift = above - parent_font.ascent() },
        .text_bottom => .{ .shift = parent_font.descent() - below },
        .middle => .{ .shift = (above - below - parent_font.xHeight()) / 2 },
        .top => .{ .top = above + below },
        .bottom => .{ .bottom = above + below },
        .baseline => .{ .shift = 0 },
    };
}

/// A line's extent above and below its baseline, and the heights of its
/// top- and bottom-aligned subtrees (placed once the line's height is
/// known).
const Extent = struct {
    above: f64,
    below: f64,
    tall_top: f64 = 0,
    tall_bottom: f64 = 0,

    fn add(self: *Extent, alignment: Align, above: f64, below: f64) void {
        switch (alignment) {
            .shift => |s| {
                self.above = @max(self.above, above - s);
                self.below = @max(self.below, below + s);
            },
            .top => |h| self.tall_top = @max(self.tall_top, h),
            .bottom => |h| self.tall_bottom = @max(self.tall_bottom, h),
        }
    }
};

/// The baseline of a box aligned by `alignment` on `line`.
fn baselineOn(line: *const Line, alignment: Align, above: f64, below: f64) f64 {
    return switch (alignment) {
        .shift => |s| line.top + line.baseline + s,
        .top => line.top + above,
        .bottom => line.top + line.height - below,
    };
}

/// An atomic inline's baseline from its top margin edge: its first line's
/// for an inline-block with line boxes and visible overflow (CSS 2 10.8.1),
/// else its bottom margin edge.
fn atomicBaseline(a: *const Box) f64 {
    const outer = a.height + a.margin[top] + a.margin[bottom];
    if (a.replaced != .no) return outer;
    if (a.style.overflow_x != .visible or a.style.overflow_y != .visible) return outer;
    if (a.baselineOrNull()) |b| return a.margin[top] + b;
    return outer;
}

/// Line breaking (CSS Text 3 5) into the bands beside the floats: each
/// line's band is taken at its estimated top (the lines above at the
/// strut's height; APPROXIMATION: a taller line moves the floats' bands by
/// its extra height), and a float met in the content is placed at the line
/// it is met on (CSS 2 9.5.1 rule 8), the lines after it shortened.
const Breaker = struct {
    ctx: *block.Context,
    /// The formatting context's scratch arena: the lines.
    allocator: Allocator,
    available: block.Available,
    width: f64,
    line_estimate: f64,

    /// The band of a line whose top is `y` below the container's content
    /// box's top: its left edge and right edge, from that content box.
    fn band(self: *const Breaker, y: f64) struct { f64, f64 } {
        const floats = self.available.floats orelse return .{ 0, self.width };
        if (floats.items.items.len == 0) return .{ 0, self.width };
        const x0 = self.available.bfc_x;
        const y0 = self.available.bfc_y + y;
        const l, const r = floats.band(y0, y0 + @max(self.line_estimate, 1), x0, x0 + self.width);
        return .{ l - x0, @max(l - x0, r - x0) };
    }

    fn breakLines(self: *Breaker, pieces: []Piece, lines: *std.ArrayList(Line), indent: f64) Allocator.Error!void {
        var start: usize = 0;
        var first = true;
        var y: f64 = 0;
        while (start < pieces.len) {
            var band_left: f64 = undefined;
            var band_right: f64 = undefined;
            var end: usize = pieces.len;
            // A float placed while the line is built shortens the line it
            // is on too: the line is built again in its new band.
            line: while (true) {
                band_left, band_right = self.band(y);
                var x: f64 = band_left + (if (first) indent else 0);
                var has_content = false;
                var last_break: ?usize = null;
                var i = start;
                end = pieces.len;
                while (i < pieces.len) : (i += 1) {
                    const p = &pieces[i];
                    p.skipped = false;
                    switch (p.kind) {
                        .forced_break => {
                            p.x = x;
                            end = i + 1;
                            break;
                        },
                        .space => {
                            if (p.collapsible and !has_content) {
                                p.skipped = true;
                                p.x = x;
                                continue;
                            }
                            p.x = x;
                            x += p.width;
                            if (p.break_after) last_break = i;
                        },
                        .open, .close => {
                            p.x = x;
                            x += p.width;
                        },
                        .out_of_flow => {
                            p.x = x;
                            const o = self.ctx.tree.get(p.box);
                            if (!p.placed and (o.out_of_flow == .float_left or o.out_of_flow == .float_right)) {
                                p.placed = true;
                                var container_available = self.available;
                                container_available.width = self.width;
                                try block.placeFloat(self.ctx, p.box, container_available, y);
                                continue :line;
                            }
                        },
                        .word, .atomic => {
                            // A break before an atomic inline.
                            if (p.kind == .atomic and has_content and i > start) {
                                if (last_break == null or last_break.? < i - 1) last_break = i - 1;
                            }
                            if (has_content and x + p.width > band_right + 0.001 and last_break != null and last_break.? + 1 > start) {
                                end = last_break.? + 1;
                                break;
                            }
                            p.x = x;
                            x += p.width;
                            has_content = true;
                            if (p.break_after) last_break = i;
                        },
                    }
                } else {
                    end = pieces.len;
                }
                break :line;
            }
            // A space ending the line hangs: it is not measured (4.1.2).
            var j = end;
            while (j > start) : (j -= 1) {
                const p = &pieces[j - 1];
                if (p.kind == .space and p.collapsible) {
                    p.skipped = true;
                    continue;
                }
                if (p.kind == .close or p.kind == .out_of_flow or p.kind == .forced_break) continue;
                break;
            }
            // Re-measure the line's pieces up to `end` (a break moved some).
            var w: f64 = band_left + (if (first) indent else 0);
            for (pieces[start..end]) |*p| {
                p.x = w;
                if (!p.skipped and p.kind != .forced_break) w += p.width;
            }
            try lines.append(self.allocator, .{ .start = start, .end = end, .width = w, .left = band_left, .room = band_right - band_left });
            start = end;
            first = false;
            y += self.line_estimate;
        }
    }
};

/// Positions on `line`: x by text-align, each piece's line, atomic boxes'
/// positions; `open` tracks the inline boxes open across lines.
fn place(ctx: *block.Context, scratch: Allocator, index: Index, pieces: []Piece, line: *const Line, open: *std.ArrayList(Index)) Allocator.Error!void {
    const tree = ctx.tree;
    const container = tree.get(index);
    const slack = line.room - (line.width - line.left);
    const shift: f64 = switch (container.style.text_align) {
        .right => slack,
        .center => slack / 2,
        .end => if (container.style.direction == .ltr) slack else 0,
        .start, .match_parent, .justify => if (container.style.direction == .rtl) slack else 0,
        .left => 0,
    };
    for (pieces[line.start..line.end]) |*p| {
        p.x += @max(0, shift);
        switch (p.kind) {
            .open => try open.append(scratch, p.box),
            .close => {
                if (std.mem.lastIndexOfScalar(Index, open.items, p.box)) |at| _ = open.orderedRemove(at);
            },
            .atomic => {
                const a = tree.get(p.box);
                a.x = p.x + a.margin[left];
                const base = atomicBaseline(a);
                const outer_height = a.height + a.margin[top] + a.margin[bottom];
                a.y = baselineOn(line, alignOf(tree, p.box, base, outer_height - base), base, outer_height - base) - base + a.margin[top];
            },
            .out_of_flow => {
                const o = tree.get(p.box);
                switch (o.out_of_flow) {
                    .absolute, .fixed => try block.recordStatic(ctx, p.box, .{ .origin_box = index, .x = p.x, .y = line.top }),
                    // Placed as the lines were built (Breaker).
                    .float_left, .float_right => {},
                    .no => {},
                }
            },
            else => {},
        }
    }
}

/// The fragments of each inline box and text box in the context: one rect
/// per line it is on (CSS 2 9.4.2, CSSOM View 6's getClientRects: the
/// border box of each fragment).
fn collectFragments(ctx: *block.Context, scratch: Allocator, index: Index, pieces: []const Piece, lines: []const Line) Allocator.Error!void {
    const tree = ctx.tree;
    // Per line, a span per box: [first x, last x] - and which boxes were
    // open at its start.
    const Span = struct { box: Index, line: usize, x0: f64, x1: f64, starts: bool, ends: bool };
    var spans: std.ArrayList(Span) = .empty;
    try spans.ensureTotalCapacity(scratch, pieces.len + lines.len);
    var open: std.ArrayList(usize) = .empty; // indexes into spans, per box currently open
    var open_boxes: std.ArrayList(Index) = .empty;
    try open.ensureTotalCapacity(scratch, 8);
    try open_boxes.ensureTotalCapacity(scratch, 8);
    for (lines, 0..) |line, li| {
        // Boxes open from before continue on this line.
        open.clearRetainingCapacity();
        for (open_boxes.items) |b| {
            try spans.append(scratch, .{ .box = b, .line = li, .x0 = std.math.inf(f64), .x1 = -std.math.inf(f64), .starts = false, .ends = false });
            try open.append(scratch, spans.items.len - 1);
        }
        var text_span: ?usize = null;
        for (pieces[line.start..line.end]) |p| {
            switch (p.kind) {
                .open => {
                    const b = tree.get(p.box);
                    try spans.append(scratch, .{ .box = p.box, .line = li, .x0 = p.x + b.margin[left], .x1 = p.x + p.width, .starts = true, .ends = false });
                    try open.append(scratch, spans.items.len - 1);
                    try open_boxes.append(scratch, p.box);
                    text_span = null;
                },
                .close => {
                    const b = tree.get(p.box);
                    var k = open.items.len;
                    while (k > 0) : (k -= 1) {
                        const s = &spans.items[open.items[k - 1]];
                        if (s.box != p.box) continue;
                        s.x0 = @min(s.x0, p.x);
                        s.x1 = @max(s.x1, p.x + p.width - b.margin[right]);
                        s.ends = true;
                        _ = open.orderedRemove(k - 1);
                        break;
                    }
                    if (std.mem.lastIndexOfScalar(Index, open_boxes.items, p.box)) |at| _ = open_boxes.orderedRemove(at);
                    text_span = null;
                },
                .word, .space, .atomic, .forced_break => {
                    if (p.skipped and p.kind != .forced_break) continue;
                    const x1 = p.x + (if (p.kind == .forced_break) 0 else p.width);
                    for (open.items) |si| {
                        const s = &spans.items[si];
                        s.x0 = @min(s.x0, p.x);
                        s.x1 = @max(s.x1, x1);
                    }
                    if (p.kind == .forced_break and tree.get(p.box).kind == .line_break) {
                        // A <br>'s own fragment: zero wide where the line's
                        // content ends, its font's content area tall - Blink
                        // lays a <br> out as a LayoutBR, a text of one
                        // newline (layout_br.cc), Gecko as a BRFrame at the
                        // line's end (BRFrame.cpp), WebKit as a
                        // RenderLineBreak (RenderLineBreak.cpp); each
                        // reports that box from getClientRects.
                        try spans.append(scratch, .{ .box = p.box, .line = li, .x0 = p.x, .x1 = p.x, .starts = true, .ends = true });
                        text_span = null;
                    } else if (p.kind == .word or p.kind == .space) {
                        if (text_span) |ts| if (spans.items[ts].box == p.box) {
                            spans.items[ts].x1 = @max(spans.items[ts].x1, x1);
                            continue;
                        };
                        try spans.append(scratch, .{ .box = p.box, .line = li, .x0 = p.x, .x1 = x1, .starts = true, .ends = true });
                        text_span = spans.items.len - 1;
                    } else {
                        text_span = null;
                    }
                },
                .out_of_flow => {},
            }
        }
    }
    // Fragments in box order: each box's spans, in the order they were
    // met (line by line), become its rects - the spans sorted by box, stably.
    std.mem.sort(Span, spans.items, {}, struct {
        fn lessThan(_: void, a: Span, b: Span) bool {
            return a.box < b.box;
        }
    }.lessThan);
    var rects: std.ArrayList(platform.Rect) = .empty;
    var first: usize = 0;
    while (first < spans.items.len) {
        const box_index = spans.items[first].box;
        var end = first;
        while (end < spans.items.len and spans.items[end].box == box_index) end += 1;
        const own = spans.items[first..end];
        first = end;
        const b = tree.get(box_index);
        rects.clearRetainingCapacity();
        for (own) |sp| {
            const line = lines[sp.line];
            if (!line.visible and b.kind == .text) continue;
            const font = Font.of(b.style);
            const ascent = font.ascent();
            const descent = font.descent();
            const baseline = if (b.kind == .inline_box) inline_baseline: {
                const m = metricsOf(b.style, font);
                break :inline_baseline baselineOn(&line, alignOf(tree, box_index, m.above, m.below), m.above, m.below);
            } else line.top + line.baseline;
            const x0 = if (std.math.isInf(sp.x0)) 0 else sp.x0;
            const x1 = if (std.math.isInf(sp.x1)) x0 else sp.x1;
            var rect: platform.Rect = .{ .x = x0, .y = baseline - ascent, .width = @max(0, x1 - x0), .height = ascent + descent };
            if (b.kind == .inline_box) {
                const border = b.border();
                rect.y -= b.padding[top] + border[top];
                rect.height += b.padding[top] + b.padding[bottom] + border[top] + border[bottom];
            }
            try rects.append(scratch, rect);
        }
        // In the box's own slots while they are enough (Tree.reserveFragments).
        const slots = try tree.reserveFragments(ctx.allocator, box_index, @intCast(rects.items.len));
        @memcpy(slots, rects.items);
        // The inline box's own rectangle (for offset* and hit testing): the
        // union of its fragments.
        if (b.fragment_count > 0) {
            const frags = tree.fragmentsOf(b);
            var x0 = frags[0].x;
            var y0 = frags[0].y;
            var x1 = frags[0].x + frags[0].width;
            var y1 = frags[0].y + frags[0].height;
            for (frags[1..]) |r| {
                x0 = @min(x0, r.x);
                y0 = @min(y0, r.y);
                x1 = @max(x1, r.x + r.width);
                y1 = @max(y1, r.y + r.height);
            }
            b.x = x0;
            b.y = y0;
            b.width = x1 - x0;
            b.height = y1 - y0;
        }
    }
    _ = index;
}

/// The min-content and max-content widths of `index`'s inline content
/// (CSS Sizing 3 5.1): the widest unbreakable run, and the widest line
/// with only forced breaks.
pub fn intrinsic(ctx: *block.Context, index: Index) Allocator.Error!block.Intrinsic {
    const tree = ctx.tree;
    var out: block.Intrinsic = .{};
    // The pieces are the measurement's working list, in the arena of its
    // depth (block.Scratch).
    const level = try ctx.scratch.enter();
    defer level.leave();
    var flat: std.ArrayList(Piece) = .empty;
    try flatten(ctx, level.allocator(), index, &flat);
    var line: f64 = 0;
    var run: f64 = 0;
    var at_line_start = true;
    var trailing_space: f64 = 0;
    for (flat.items) |p| {
        switch (p.kind) {
            .forced_break => {
                out.max = @max(out.max, line - trailing_space);
                line = 0;
                trailing_space = 0;
                out.min = @max(out.min, run);
                run = 0;
                at_line_start = true;
            },
            .space => {
                if (p.collapsible and at_line_start) continue;
                line += p.width;
                trailing_space = if (p.collapsible) p.width else 0;
                out.min = @max(out.min, run);
                run = 0;
            },
            .word, .open, .close => {
                line += p.width;
                run += p.width;
                if (p.kind == .word) {
                    at_line_start = false;
                    trailing_space = 0;
                }
                if (p.break_after) {
                    out.min = @max(out.min, run);
                    run = 0;
                }
            },
            .atomic => {
                out.min = @max(out.min, run);
                run = 0;
                line += p.width;
                out.min = @max(out.min, p.width);
                at_line_start = false;
                trailing_space = 0;
            },
            .out_of_flow => {},
        }
    }
    out.max = @max(out.max, line - trailing_space);
    out.min = @max(out.min, run);
    _ = tree;
    return out;
}

/// The pieces of `index`'s inline content, for intrinsic sizes: atomic
/// inlines by their max-content contribution.
fn flatten(ctx: *block.Context, scratch: Allocator, index: Index, out: *std.ArrayList(Piece)) Allocator.Error!void {
    var collector: Collector = .{ .ctx = ctx, .allocator = scratch, .available = .{ .width = 0, .height = null }, .container_width = 0 };
    try flattenInto(&collector, index);
    out.* = collector.pieces;
}

fn flattenInto(collector: *Collector, parent: Index) Allocator.Error!void {
    const tree = collector.ctx.tree;
    var it = tree.children(parent);
    while (it.next()) |child| {
        const c = tree.get(child);
        if (c.out_of_flow != .no) {
            if (c.out_of_flow == .float_left or c.out_of_flow == .float_right) {
                const outer = try block.intrinsicOuter(collector.ctx, child);
                try collector.emit(.{ .kind = .atomic, .box = child, .width = outer.max });
            }
            continue;
        }
        switch (c.kind) {
            .text => try collector.text(child),
            .line_break => {
                try collector.emit(.{ .kind = .forced_break, .box = child });
                collector.after_space = true;
            },
            .inline_box => {
                const pad = style_mod.paddings(c.style, 0);
                const margins = style_mod.margins(c.style, 0);
                try collector.emit(.{ .kind = .open, .box = child, .width = (margins[left] orelse 0) + c.style.border[left] + pad[left] });
                try flattenInto(collector, child);
                try collector.emit(.{ .kind = .close, .box = child, .width = (margins[right] orelse 0) + c.style.border[right] + pad[right] });
            },
            else => {
                const outer = try block.intrinsicOuter(collector.ctx, child);
                try collector.emit(.{ .kind = .atomic, .box = child, .width = outer.max, .break_after = true });
                collector.after_space = false;
            },
        }
    }
}
