//! Box generation: the flat tree, read through the LayoutSource, to boxes
//! (CSS Display 4 sections 2, 2.5 and 2.7; CSS 2 9.2.1.1 and 9.2.2.1) - and
//! the box tree kept across layouts, updated in place (GitHub #547).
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
//!
//! KEPT ACROSS LAYOUTS (GitHub #547, incremental relayout). A box's position
//! is relative to its FRAME - the content box of its nearest ancestor that
//! is not inline-level flow content (an inline box, a text run or a <br>):
//! its block container, or for a box in line boxes the block container of
//! the inline formatting context - and absolute positions are resolved on
//! read (`absolute`), so a box that moves moves its subtree with it and a
//! relayout touches only what changed. Blink's LayoutNG keeps fragments
//! offset from their parent the same way (PhysicalFragmentLink.offset);
//! WebKit's LayoutBox::location is relative to its containing block; Gecko's
//! nsIFrame::GetPosition to its parent frame. The boxes are slots in one
//! list whose freed slots are reused (`free`); a node's box is found by its
//! id (`by_node`, an array map: no tombstones as nodes come and go); each
//! distinct computed style is kept once, counted (`styles`); text is read
//! from the source when laid out, never copied.

const std = @import("std");
const platform = @import("platform");
const source_mod = @import("source.zig");
const style_mod = @import("style.zig");

const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

pub const Index = u32;
pub const none: Index = std.math.maxInt(Index);

const top = style_mod.top;
const right = style_mod.right;
const bottom = style_mod.bottom;
const left = style_mod.left;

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

/// Margins collapsing at a box's edge (CSS 2 8.3.1): the largest positive
/// and the most negative adjoining margins (block.zig).
pub const Strut = struct {
    positive: f64 = 0,
    negative: f64 = 0,

    pub fn of(margin: f64) Strut {
        return if (margin >= 0) .{ .positive = margin } else .{ .negative = margin };
    }

    pub fn join(self: Strut, other: Strut) Strut {
        return .{ .positive = @max(self.positive, other.positive), .negative = @min(self.negative, other.negative) };
    }

    /// The collapsed margin (8.3.1): the largest positive less the most
    /// negative's absolute value.
    pub fn sum(self: Strut) f64 {
        return self.positive + self.negative;
    }
};

/// What a block-level box's layout tells its parent besides its size.
pub const Result = struct {
    /// Margins collapsing at the box's top and bottom edges.
    top: Strut = .{},
    bottom: Strut = .{},
    /// Top and bottom adjoin: the box collapses through (8.3.1).
    collapses_through: bool = false,
};

pub const WidthMode = enum(u1) {
    /// In-flow block-level: auto fills the containing block (10.3.3).
    normal,
    /// Floats, atomic inlines and absolutely positioned boxes: auto is
    /// shrink-to-fit (10.3.5, 10.3.7, 10.3.9).
    shrink,
};

/// What a box was last laid out in, and what that gave its parent: a box
/// whose subtree did not change, laid out in the same again, keeps it (the
/// layout cache: Blink LayoutNG's cached LayoutResult, reused when the
/// constraint space is equal; WebKit's needsLayout bits; Gecko's
/// NS_FRAME_IS_DIRTY - each lays out again only what changed or what is
/// offered something else).
pub const Cache = struct {
    width: f64 = 0,
    /// NaN: none (an auto height's basis; Quirks Mode 3.5's walk stopped).
    height: f64 = std.math.nan(f64),
    quirk_height: f64 = std.math.nan(f64),
    /// Its Result's margins (`collapses_through` is a flag: a Box is 240
    /// bytes with it there, 248 here).
    top: Strut = .{},
    bottom: Strut = .{},
};

pub const Flags = packed struct(u16) {
    /// Laid out at least once: `cache` holds what it was laid out in.
    laid_out: bool = false,
    /// Its own input changed (its style, its children, its text): laid out
    /// again however it is offered the same as before.
    needs_layout: bool = false,
    /// `extent_right`/`extent_bottom` hold its subtree's extent.
    overflow_valid: bool = false,
    /// An inline box laid out as a block because it holds a block-level box
    /// (block-in-inline): an inline box again once it holds none.
    promoted: bool = false,
    /// Its last layout placed floats in its parent's formatting context.
    placed_floats: bool = false,
    /// It establishes a block formatting context that holds floats.
    bfc_floats: bool = false,
    /// Its width came from its content's (shrink-to-fit, a min-, max- or
    /// fit-content width, a table's): a change inside it may change it.
    shrink: bool = false,
    /// Its box is decided by attributes, not only its style (a replaced
    /// element or a form control, `Builder.readsAttributes`).
    reads_attributes: bool = false,
    /// The slot is free (`Tree.free`).
    free: bool = false,
    /// Laid out with `WidthMode.shrink`.
    mode_shrink: bool = false,
    /// Its last layout's Result.collapses_through.
    collapses_through: bool = false,
    /// Its last layout met floats in the formatting context it shares
    /// with its parent: where they were placed it (block.cacheHit).
    beside_floats: bool = false,
    /// Its level (its children) holds an in-flow block-level box: a block,
    /// or an anonymous block around an inline run. Exact: set where a level
    /// is fixed up (`Builder.fixupLevel`) and kept by every change made in
    /// place (incremental.zig's attach and detach) - a collapsible white
    /// space run inserted into such a level has no box (CSS 2 9.2.1.1).
    level_block: bool = false,
    /// Its level holds inline-level flow content: in-flow inline-level
    /// children, or anonymous blocks around them. May say yes when there is
    /// none any more (a removal leaves it set): what reads it then takes the
    /// slow path, never a wrong one.
    level_inline: bool = false,
    _: u2 = 0,
};

pub const Box = struct {
    /// The element, Text node or pseudo-element box this is; `.none` for an
    /// anonymous box and a pseudo-element's generated text. Its element for
    /// hit testing is `Tree.elementOf`'s.
    node: LayoutNode,
    node_kind: platform.LayoutNodeKind,
    kind: Kind,
    replaced: Replaced = .no,
    /// The element is the HTML root, body, table, td or th (offsetParent).
    html_role: HtmlRole = .other,
    out_of_flow: OutOfFlow = .no,
    flags: Flags = .{},
    /// Shared and counted (`StyleStore`): a text box holds its parent's.
    style: *const LayoutStyle,
    parent: Index = none,
    first_child: Index = none,
    last_child: Index = none,
    next_sibling: Index = none,

    // Layout results. Coordinates are the border box's, relative to the
    // content box of the box's frame (`frameOf`); `absolute` resolves them.
    x: f64 = 0,
    y: f64 = 0,
    width: f64 = 0,
    height: f64 = 0,
    margin: [4]f64 = @splat(0),
    padding: [4]f64 = @splat(0),
    /// Inline boxes and text: one rect per line fragment, relative to the
    /// frame's content box, in `Tree.fragments[fragment_start..][0..fragment_count]`.
    fragment_start: u32 = 0,
    fragment_count: u32 = 0,
    /// Where its subtree's boxes reach right and down, from its border
    /// box's origin (fragments.zig, scrollWidth and scrollHeight), while
    /// `flags.overflow_valid`.
    extent_right: f64 = 0,
    extent_bottom: f64 = 0,
    /// The first line's baseline, from the border box's top (atomic inline
    /// alignment); NaN when the box has no line box.
    baseline: f64 = std.math.nan(f64),
    /// A block-level or atomic box's layout cache. A pseudo-element's
    /// generated text box, which no block layout reaches, keeps in its
    /// `width` the hash of the text it was made from (`textHash`).
    cache: Cache = .{},

    /// What a pseudo-element's generated text box keeps of its text: its
    /// hash's bits (incremental.zig compares it when the pseudo-element's
    /// style is read again - `content` is no LayoutStyle value).
    pub fn textHash(text: []const u8) f64 {
        return @bitCast(std.hash.Wyhash.hash(0, text));
    }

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

    /// Whether its children are laid out in its own content box (a block
    /// container, an atomic inline, a replaced box): every box but inline
    /// flow content, which is laid out in its frame's.
    pub fn isFrame(self: *const Box) bool {
        return switch (self.kind) {
            .inline_box, .text, .line_break => false,
            else => true,
        };
    }

    /// The used border widths: its style's (Backgrounds 3 3.3, a none or
    /// hidden side 0, as the source gives them); none for text and <br>.
    pub fn border(self: *const Box) [4]f64 {
        return switch (self.kind) {
            .text, .line_break => @splat(0),
            else => self.style.border,
        };
    }

    pub fn baselineOrNull(self: *const Box) ?f64 {
        return if (std.math.isNan(self.baseline)) null else self.baseline;
    }

    /// What its last layout gave its parent (block.layoutBlockLevel).
    pub fn result(self: *const Box) Result {
        return .{ .top = self.cache.top, .bottom = self.cache.bottom, .collapses_through = self.flags.collapses_through };
    }
};

pub const HtmlRole = enum(u8) { other, root, body, table, cell };

/// An absolutely positioned or fixed box's static position (CSS 2 10.3.7):
/// where its top-left margin edge would have been in the flow, relative to
/// `origin_box`'s content box - recorded when `origin_box`'s flow was laid
/// out, kept while it was not laid out again.
pub const Static = struct {
    origin_box: Index,
    x: f64,
    y: f64,
};

/// A document's boxes. Its lists are the Browser's general allocator's, not
/// an arena's: an arena keeps every buffer a growing list outgrows, and the
/// tree is updated in place for as long as the document lives ([ruling
/// geo2-21] (b); GitHub #547).
pub const Tree = struct {
    boxes: std.ArrayList(Box) = .empty,
    /// Freed slots of `boxes`, reused before the list grows.
    free: std.ArrayList(Index) = .empty,
    fragments: std.ArrayList(platform.Rect) = .empty,
    /// Fragment slots no box uses any more: the list is compacted when they
    /// pass half of it and `compact_at` (`compactFragments`).
    fragment_garbage: usize = 0,
    /// The garbage below which the list is never compacted: a copy is not
    /// worth it for less. The incremental fuzz lowers it, so its short runs
    /// compact as a long-lived page does.
    compact_at: usize = 1024,
    /// The root element's box; `none` when the document has no box at all.
    root: Index = none,
    /// Each node's box.
    by_node: std.AutoArrayHashMapUnmanaged(u64, Index) = .empty,
    /// Each display: contents element generated, by id: the box whose level
    /// holds its children's boxes. A removal read lazily finds them through
    /// it - by the read, the element's own children may have moved
    /// (incremental.zig `removed`; GitHub #584). An entry goes with the
    /// element's removal or a whole layout; one left for an element no longer
    /// display: contents costs a level generated again, never a wrong box.
    contents: std.AutoArrayHashMapUnmanaged(u64, Index) = .empty,
    /// Each replaced box's natural size; an <input>'s or <textarea>'s
    /// size/cols/rows attribute in `width`/`height` when it has no natural
    /// size of its own (replaced.zig) - beside the boxes, which a replaced
    /// one is among few of ([ruling geo2-21]: 8 bytes a box).
    naturals: std.AutoArrayHashMapUnmanaged(Index, platform.NaturalSize) = .empty,
    /// Every absolutely positioned and fixed box, by box, with its static
    /// position: placed after the flow (block.layoutPositioned).
    positioned: std.AutoArrayHashMapUnmanaged(Index, Static) = .empty,
    styles: StyleStore = .{},
    /// Painting order (hit_test.zig), made on the first hit test after the
    /// tree's structure or a box's stacking changed; null until then.
    paint_order: ?[]Index = null,
    /// How many times a box was laid out (not answered from its cache), over
    /// the tree's life: what a test reads to see a change laid out only what
    /// it reached.
    layouts: u64 = 0,
    /// How many source nodes box generation read (`Builder.childOf`: a
    /// child's kind, its style, its box), over the tree's life: what a test
    /// reads to see an insertion generate the inserted node alone, not its
    /// parent's whole level (GitHub #584).
    visits: u64 = 0,

    /// Frees the lists (`allocator` made them).
    pub fn deinit(self: *Tree, allocator: Allocator) void {
        self.naturals.deinit(allocator);
        self.boxes.deinit(allocator);
        self.free.deinit(allocator);
        self.fragments.deinit(allocator);
        self.by_node.deinit(allocator);
        self.contents.deinit(allocator);
        self.positioned.deinit(allocator);
        self.styles.deinit(allocator);
        if (self.paint_order) |order| allocator.free(order);
        self.* = .{};
    }

    /// Empties the tree for a whole-document layout, keeping the lists'
    /// memory.
    pub fn clear(self: *Tree, allocator: Allocator) void {
        for (self.boxes.items) |*box| {
            if (box.flags.free) continue;
            self.styles.release(allocator, box.style);
        }
        self.naturals.clearRetainingCapacity();
        self.boxes.clearRetainingCapacity();
        self.free.clearRetainingCapacity();
        self.fragments.clearRetainingCapacity();
        self.fragment_garbage = 0;
        self.by_node.clearRetainingCapacity();
        self.contents.clearRetainingCapacity();
        self.positioned.clearRetainingCapacity();
        self.invalidatePaintOrder(allocator);
        self.root = none;
    }

    pub fn get(self: *const Tree, index: Index) *Box {
        return &self.boxes.items[index];
    }

    pub fn of(self: *const Tree, node: LayoutNode) ?Index {
        return self.by_node.get(node.id);
    }

    pub fn fragmentsOf(self: *const Tree, box: *const Box) []platform.Rect {
        // A box with none keeps no place in the list (compactFragments).
        if (box.fragment_count == 0) return &.{};
        return self.fragments.items[box.fragment_start..][0..box.fragment_count];
    }

    pub fn children(self: *const Tree, parent: Index) ChildIterator {
        return .{ .tree = self, .at = self.get(parent).first_child };
    }

    /// The boxes that are not free.
    pub fn liveCount(self: *const Tree) usize {
        return self.boxes.items.len - self.free.items.len;
    }

    /// A slot for `box`: a freed one, or a new one at the list's end.
    pub fn add(self: *Tree, allocator: Allocator, box: Box) Allocator.Error!Index {
        if (self.free.pop()) |index| {
            self.boxes.items[index] = box;
            return index;
        }
        const index: Index = @intCast(self.boxes.items.len);
        // Room on the free list for every slot there is: freeing a box then
        // never allocates.
        try self.free.ensureTotalCapacity(allocator, self.boxes.items.len + 1);
        try self.boxes.append(allocator, box);
        return index;
    }

    pub fn invalidatePaintOrder(self: *Tree, allocator: Allocator) void {
        if (self.paint_order) |order| allocator.free(order);
        self.paint_order = null;
    }

    /// Append `child` (unlinked) as `parent`'s last child.
    pub fn link(self: *Tree, parent: Index, child: Index) void {
        const p = self.get(parent);
        const c = self.get(child);
        c.parent = parent;
        c.next_sibling = none;
        if (p.last_child == none) {
            p.first_child = child;
        } else {
            self.get(p.last_child).next_sibling = child;
        }
        p.last_child = child;
    }

    /// Link `child` (unlinked) under `parent` right after `anchor`, one of
    /// `parent`'s children - or first when `anchor` is `none`.
    pub fn linkAfter(self: *Tree, parent: Index, anchor: Index, child: Index) void {
        const p = self.get(parent);
        const c = self.get(child);
        c.parent = parent;
        if (anchor == none) {
            c.next_sibling = p.first_child;
            p.first_child = child;
            if (p.last_child == none) p.last_child = child;
            return;
        }
        const a = self.get(anchor);
        c.next_sibling = a.next_sibling;
        a.next_sibling = child;
        if (p.last_child == anchor) p.last_child = child;
    }

    /// Take `child` out of its parent's children (a walk of them: the list
    /// is singly linked - a box is 224 bytes, and a back link would make it
    /// 232). Answers the child before it, `none` when it was first.
    pub fn unlink(self: *Tree, child: Index) Index {
        const parent = self.get(child).parent;
        const p = self.get(parent);
        var before: Index = none;
        var at = p.first_child;
        while (at != child) {
            before = at;
            at = self.get(at).next_sibling;
        }
        const next = self.get(child).next_sibling;
        if (before == none) p.first_child = next else self.get(before).next_sibling = next;
        if (p.last_child == child) p.last_child = before;
        self.get(child).next_sibling = none;
        self.get(child).parent = none;
        return before;
    }

    /// Free `index` and its subtree: their styles released, their natural
    /// sizes freed, their nodes' entries and positioned records removed,
    /// their fragments garbage. The caller unlinks `index` from its parent.
    pub fn freeSubtree(self: *Tree, allocator: Allocator, index: Index) void {
        var child = self.get(index).first_child;
        while (child != none) {
            const next = self.get(child).next_sibling;
            self.freeSubtree(allocator, child);
            child = next;
        }
        self.freeBox(allocator, index);
    }

    fn freeBox(self: *Tree, allocator: Allocator, index: Index) void {
        const box = self.get(index);
        if (box.flags.free) return;
        if (box.replaced != .no) _ = self.naturals.swapRemove(index);
        self.styles.release(allocator, box.style);
        if (box.node.id != 0) if (self.by_node.get(box.node.id)) |at| {
            if (at == index) _ = self.by_node.swapRemove(box.node.id);
        };
        if (box.out_of_flow == .absolute or box.out_of_flow == .fixed) _ = self.positioned.swapRemove(index);
        // A positioned box met in this box's flow keeps its record until its
        // own box goes or its next static position replaces it.
        self.fragment_garbage += box.fragment_count;
        if (self.root == index) self.root = none;
        box.* = .{ .node = .none, .node_kind = .none, .kind = .text, .style = undefined, .flags = .{ .free = true } };
        // `add` made room for every slot.
        self.free.appendAssumeCapacity(index);
    }

    /// Point `box`'s fragments at `count` slots: its own while they are
    /// enough, else new ones at the list's end (the old ones garbage).
    pub fn reserveFragments(self: *Tree, allocator: Allocator, index: Index, count: u32) Allocator.Error![]platform.Rect {
        const box = self.get(index);
        if (count == 0) {
            self.fragment_garbage += box.fragment_count;
            box.fragment_start = 0;
            box.fragment_count = 0;
            return &.{};
        }
        if (count <= box.fragment_count) {
            self.fragment_garbage += box.fragment_count - count;
            box.fragment_count = count;
            return self.fragments.items[box.fragment_start..][0..count];
        }
        const start: u32 = @intCast(self.fragments.items.len);
        try self.fragments.resize(allocator, self.fragments.items.len + count);
        const b = self.get(index);
        self.fragment_garbage += b.fragment_count;
        b.fragment_start = start;
        b.fragment_count = count;
        return self.fragments.items[start..][0..count];
    }

    /// Drop the fragment slots no box uses once they are more than half
    /// the list: each box's fragments copied, in box order, to a list of
    /// the live ones' size.
    pub fn compactFragments(self: *Tree, allocator: Allocator) Allocator.Error!void {
        if (self.fragment_garbage == 0 or self.fragment_garbage < self.compact_at or self.fragment_garbage * 2 < self.fragments.items.len) return;
        var fresh: std.ArrayList(platform.Rect) = .empty;
        errdefer fresh.deinit(allocator);
        try fresh.ensureTotalCapacity(allocator, self.fragments.items.len - self.fragment_garbage);
        for (self.boxes.items) |*box| {
            // One with none points nowhere: where it pointed is gone.
            if (box.flags.free or box.fragment_count == 0) {
                box.fragment_start = 0;
                continue;
            }
            const start: u32 = @intCast(fresh.items.len);
            fresh.appendSliceAssumeCapacity(self.fragments.items[box.fragment_start..][0..box.fragment_count]);
            box.fragment_start = start;
        }
        self.fragments.deinit(allocator);
        self.fragments = fresh;
        self.fragment_garbage = 0;
    }

    /// The element a box stands for in hit testing: itself for an element,
    /// the originating element for a pseudo-element's box, the parent
    /// element for text and an anonymous box - the nearest element box at or
    /// above it (8 bytes a box less than keeping it). `.none` for none.
    pub fn elementOf(self: *const Tree, index: Index) LayoutNode {
        var at = index;
        while (at != none) {
            const box = self.get(at);
            if (box.node_kind == .element) return box.node;
            at = box.parent;
        }
        return .none;
    }

    /// The box whose content box `index`'s position is relative to: its
    /// nearest ancestor that is not inline flow content; `none` for the root.
    pub fn frameOf(self: *const Tree, index: Index) Index {
        var at = self.get(index).parent;
        while (at != none) : (at = self.get(at).parent) {
            if (self.get(at).isFrame()) return at;
        }
        return none;
    }

    /// The absolute position (the initial containing block's origin) of
    /// `index`'s border box.
    pub fn absolute(self: *const Tree, index: Index) struct { f64, f64 } {
        const box = self.get(index);
        const origin_x, const origin_y = self.contentOrigin(self.frameOf(index));
        return .{ origin_x + box.x, origin_y + box.y };
    }

    /// The absolute position of frame `frame`'s content box: (0, 0) for
    /// none, the initial containing block's.
    pub fn contentOrigin(self: *const Tree, frame: Index) struct { f64, f64 } {
        var x: f64 = 0;
        var y: f64 = 0;
        var at = frame;
        while (at != none) {
            const f = self.get(at);
            const b = f.border();
            x += f.x + b[left] + f.padding[left];
            y += f.y + b[top] + f.padding[top];
            at = self.frameOf(at);
        }
        return .{ x, y };
    }

    /// Mark `index` and its ancestors' extents stale, up to the first one
    /// already stale (whose ancestors are too: a box is laid out only inside
    /// a layout of its ancestors, or as the root of one whose ancestors this
    /// marks).
    pub fn invalidateOverflow(self: *Tree, index: Index) void {
        var at = index;
        while (at != none) {
            const box = self.get(at);
            if (!box.flags.overflow_valid) return;
            box.flags.overflow_valid = false;
            at = box.parent;
        }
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

/// One LayoutStyle per distinct computed value, counted: every box that
/// holds it is one reference ([ruling geo2-21]: a 3,000-element page held
/// one 600-byte copy per element). A style no box holds is freed.
pub const StyleStore = struct {
    set: std.ArrayHashMapUnmanaged(*Shared, void, Context, true) = .empty,

    pub const Shared = struct {
        style: LayoutStyle,
        refs: u32,
    };

    const Context = struct {
        pub fn hash(_: Context, shared: *Shared) u32 {
            return @truncate(style_mod.hashStyle(&shared.style));
        }
        pub fn eql(_: Context, a: *Shared, b: *Shared, _: usize) bool {
            return style_mod.sameStyle(&a.style, &b.style);
        }
    };

    const Adapted = struct {
        pub fn hash(_: Adapted, style: *const LayoutStyle) u32 {
            return @truncate(style_mod.hashStyle(style));
        }
        pub fn eql(_: Adapted, a: *const LayoutStyle, b: *Shared, _: usize) bool {
            return style_mod.sameStyle(a, &b.style);
        }
    };

    pub fn deinit(self: *StyleStore, allocator: Allocator) void {
        for (self.set.keys()) |shared| allocator.destroy(shared);
        self.set.deinit(allocator);
    }

    /// The kept style equal to `value`, one reference more.
    pub fn intern(self: *StyleStore, allocator: Allocator, value: *const LayoutStyle) Allocator.Error!*const LayoutStyle {
        const entry = try self.set.getOrPutAdapted(allocator, value, Adapted{});
        if (entry.found_existing) {
            entry.key_ptr.*.refs += 1;
            return &entry.key_ptr.*.style;
        }
        const shared = allocator.create(Shared) catch |err| {
            self.set.swapRemoveAt(entry.index);
            return err;
        };
        shared.* = .{ .style = value.*, .refs = 1 };
        entry.key_ptr.* = shared;
        return &shared.style;
    }

    pub fn retain(_: *StyleStore, style: *const LayoutStyle) void {
        const shared: *Shared = @alignCast(@constCast(@fieldParentPtr("style", style)));
        shared.refs += 1;
    }

    pub fn release(self: *StyleStore, allocator: Allocator, style: *const LayoutStyle) void {
        const shared: *Shared = @alignCast(@constCast(@fieldParentPtr("style", style)));
        shared.refs -= 1;
        if (shared.refs != 0) return;
        _ = self.set.swapRemoveAdapted(style, Adapted{});
        allocator.destroy(shared);
    }

    pub fn count(self: *const StyleStore) usize {
        return self.set.count();
    }
};

/// Generates boxes for `tree` from `reader`: a whole document (`build`), or
/// the boxes of one level again (`regenerate`, incremental.zig).
pub const Builder = struct {
    /// The Browser's general allocator: the tree's lists and its styles.
    allocator: Allocator,
    reader: source_mod.Reader,
    tree: *Tree,
    quirks: platform.QuirksMode = .no_quirks,
    /// While a level is generated again: the element boxes of that level
    /// that may be linked into the new one instead of generated again, by
    /// node id (in the reader's scratch). A linked one leaves the map.
    // tombstones: short-lived - one regeneration's, in a scratch arena
    // reset after the pass.
    reusable: ?*std.AutoHashMapUnmanaged(u64, Index) = null,
    /// While an incremental pass runs: every box generated in it (in the
    /// reader's scratch), so a removal report can tell a box made from the
    /// source as it is now from the one its node had at the last layout.
    made: ?*std.AutoHashMapUnmanaged(Index, void) = null,
    /// While an incremental pass runs: the boxes a box made in it took a
    /// node from (the node had a box elsewhere, from the last layout): each
    /// stands where its node was, and the pass generates its level again.
    superseded: ?*std.ArrayList(Index) = null,

    /// `node`'s computed style, shared with every box whose values are the
    /// same, one reference the caller owns; null when it has none.
    pub fn styleOf(self: *Builder, node: LayoutNode) Allocator.Error!?*const LayoutStyle {
        var computed: LayoutStyle = undefined;
        if (!self.reader.style(node, &computed)) return null;
        return try self.tree.styles.intern(self.allocator, &computed);
    }

    /// The root element's style: its display blockified (Display 4 2.7),
    /// `contents` on it computing to block.
    pub fn rootStyle(computed: *const LayoutStyle) LayoutStyle {
        var style = computed.*;
        style.display = .{ .outer = .block, .inner = if (computed.display.box == .normal and computed.display.inner != .flow) computed.display.inner else .flow_root, .list_item = computed.display.list_item };
        return style;
    }

    pub fn build(self: *Builder, document: LayoutNode) Allocator.Error!void {
        const children = try self.reader.children(document);
        for (children) |child| {
            if (self.reader.kind(child) != .element) continue;
            const computed = (try self.styleOf(child)) orelse continue;
            if (computed.display.box == .none) {
                self.tree.styles.release(self.allocator, computed);
                continue;
            }
            // On a copy of its own: the computed style may be another
            // element's too.
            const blockified = rootStyle(computed);
            const style = try self.tree.styles.intern(self.allocator, &blockified);
            self.tree.styles.release(self.allocator, computed);
            self.tree.root = try self.element(none, child, .element, style);
            break;
        }
        if (self.tree.root != none) try self.fixup(self.tree.root);
    }

    /// `node`'s box is `index` now; a box it had before is superseded.
    fn mapNode(self: *Builder, node: LayoutNode, index: Index) Allocator.Error!void {
        const entry = try self.tree.by_node.getOrPut(self.allocator, node.id);
        if (entry.found_existing and entry.value_ptr.* != index) if (self.superseded) |list| try list.append(self.reader.scratch, entry.value_ptr.*);
        entry.value_ptr.* = index;
    }

    fn append(self: *Builder, parent: Index, box: Box) Allocator.Error!Index {
        const index = try self.tree.add(self.allocator, box);
        if (self.made) |made| try made.put(self.reader.scratch, index, {});
        if (parent != none) self.tree.link(parent, index);
        return index;
    }

    /// The box kind an element's (or pseudo-element box's) style makes, and
    /// what it is out of flow as - before block-in-inline (`fixup`).
    pub fn kindOf(style: *const LayoutStyle, replaced: Replaced, is_br: bool) struct { Kind, OutOfFlow } {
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
        return .{ kind, out_of_flow };
    }

    /// Whether `local` names an HTML element whose box its attributes
    /// decide (a replaced element or a form control): an attribute change
    /// generates it again (incremental.zig).
    fn readsAttributes(local: []const u8) bool {
        const names = [_][]const u8{ "img", "video", "canvas", "iframe", "embed", "object", "audio", "textarea", "select", "meter", "progress", "svg", "input" };
        for (names) |name| if (std.mem.eql(u8, local, name)) return true;
        return false;
    }

    /// The box of element (or pseudo-element box) `node` with `style` (a
    /// reference the box takes) under `parent`, and its children's.
    pub fn element(self: *Builder, parent: Index, node: LayoutNode, node_kind: platform.LayoutNodeKind, style: *const LayoutStyle) Allocator.Error!Index {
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
        const reads_attributes = (html and readsAttributes(local)) or foreign_svg;
        // A customizable select (appearance: base-select) is no replaced
        // box: it lays out its own children (HTML 15.5.16).
        const base_select = html and style.base_select and std.mem.eql(u8, local, "select");
        const replaced: Replaced = if (base_select) .no else if (html) try self.replacedKind(node, local) else if (foreign_svg) .svg else .no;
        const kind, const out_of_flow = kindOf(style, replaced, is_br);
        const index = try self.append(parent, .{
            .node = node,
            .node_kind = node_kind,
            .kind = kind,
            .style = style,
            .replaced = replaced,
            .html_role = role,
            .out_of_flow = out_of_flow,
            .flags = .{ .reads_attributes = reads_attributes or base_select },
        });
        try self.mapNode(node, index);
        if (replaced != .no) {
            try self.tree.naturals.put(self.allocator, index, try self.naturalOf(node, replaced));
            return index;
        }
        if (style.content_visibility_hidden) return index;
        if (node_kind != .element) {
            // A pseudo-element's generated text, read when laid out.
            const content = self.reader.text(node);
            if (content.len > 0) {
                self.tree.styles.retain(style);
                _ = try self.append(index, .{ .node = .none, .node_kind = .text, .kind = .text, .style = style, .cache = .{ .width = Box.textHash(content) } });
            }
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
    pub fn selectChildren(self: *Builder, parent: Index, node: LayoutNode, style: *const LayoutStyle) Allocator.Error!void {
        var kept_button = false;
        var picker: Index = none;
        for (try self.reader.children(node)) |child| {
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
                var picker_value = anonymousStyle(style);
                picker_value.position = .absolute;
                const picker_style = try self.tree.styles.intern(self.allocator, &picker_value);
                picker = try self.append(parent, .{ .node = .none, .node_kind = .none, .kind = .block, .style = picker_style, .out_of_flow = .absolute });
            }
            try self.childOf(picker, child, style);
        }
    }

    /// The boxes of `node`'s flat-tree children, under `parent`.
    pub fn childrenOf(self: *Builder, parent: Index, node: LayoutNode, parent_style: *const LayoutStyle) Allocator.Error!void {
        for (try self.reader.children(node)) |child| try self.childOf(parent, child, parent_style);
    }

    /// The boxes of flat-tree child `child`, appended under `parent`.
    pub fn childOf(self: *Builder, parent: Index, child: LayoutNode, parent_style: *const LayoutStyle) Allocator.Error!void {
        self.tree.visits += 1;
        switch (self.reader.kind(child)) {
            .text => {
                if (self.reader.text(child).len == 0) return;
                self.tree.styles.retain(parent_style);
                const index = try self.append(parent, .{ .node = child, .node_kind = .text, .kind = .text, .style = parent_style });
                try self.mapNode(child, index);
            },
            .element, .before, .after, .marker => |kind| {
                // An element box of the level being generated again, whose
                // own subtree is current: linked as it is (incremental.zig).
                if (kind == .element) if (self.reusable) |reusable| if (reusable.fetchRemove(child.id)) |kept| {
                    self.tree.link(parent, kept.value);
                    return;
                };
                const style = (try self.styleOf(child)) orelse return;
                switch (style.display.box) {
                    .none => {
                        self.tree.styles.release(self.allocator, style);
                        return;
                    },
                    .contents => {
                        defer self.tree.styles.release(self.allocator, style);
                        if (kind == .element) {
                            try self.tree.contents.put(self.allocator, child.id, parent);
                            try self.childrenOf(parent, child, style);
                        }
                        return;
                    },
                    else => {},
                }
                // An outside ::marker sits outside its list item's content
                // box and moves nothing in it.
                if (kind == .marker and style.list_style_position == .outside) {
                    self.tree.styles.release(self.allocator, style);
                    return;
                }
                _ = try self.element(parent, child, kind, style);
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
    /// the subtree of `index`: its children's first, then its own level.
    pub fn fixup(self: *Builder, index: Index) Allocator.Error!void {
        // Children first: an inline box that turns out to hold a block is a
        // block before its parent decides what it holds.
        var it = self.tree.children(index);
        while (it.next()) |child| try self.fixup(child);
        _ = try self.fixupLevel(index);
    }

    /// `fixup`'s work at `index`'s own level, its children's done: whether
    /// an inline box holding a block is laid out as one, and the anonymous
    /// blocks around its inline runs. Answers whether the box's kind moved
    /// (inline box <-> block): its parent's level is then to be fixed up
    /// again (incremental.zig).
    pub fn fixupLevel(self: *Builder, index: Index) Allocator.Error!bool {
        const tree = self.tree;
        const box = tree.get(index);
        if (box.kind == .text or box.kind == .line_break or box.replaced != .no) return false;
        var has_block = false;
        var has_inline = false;
        var it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (!c.inFlow()) continue;
            if (c.isBlockLevel()) has_block = true else has_inline = true;
        }
        var moved = false;
        if (box.kind == .inline_box or box.flags.promoted) {
            // Block-in-inline: laid out as a block around its contents.
            const promote = has_block;
            if (promote != box.flags.promoted) moved = true;
            box.flags.promoted = promote;
            box.kind = if (promote) .block else .inline_box;
            if (!promote) {
                setLevelShape(tree, index);
                return moved;
            }
        }
        if (box.kind == .atomic_inline or box.kind == .block or box.kind == .anonymous_block) {
            if (has_block and has_inline) try self.wrapInlineRuns(index);
        }
        setLevelShape(tree, index);
        return moved;
    }

    /// `index`'s level flags (`Flags.level_block`, `level_inline`) from its
    /// children as they are: after its inline runs were wrapped, so a run of
    /// white space that was dropped counts for nothing.
    fn setLevelShape(tree: *Tree, index: Index) void {
        var block_level = false;
        var inline_level = false;
        var it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (!c.inFlow()) continue;
            if (c.kind == .anonymous_block and c.node.id == 0) {
                block_level = true;
                inline_level = true;
            } else if (c.isBlockLevel()) {
                block_level = true;
            } else {
                inline_level = true;
            }
        }
        const box = tree.get(index);
        box.flags.level_block = block_level;
        box.flags.level_inline = inline_level;
    }

    /// Wrap each run of inline-level children of `index` (and the
    /// out-of-flow boxes inside the run) in an anonymous block box; a run of
    /// only collapsible white space is dropped.
    fn wrapInlineRuns(self: *Builder, index: Index) Allocator.Error!void {
        const tree = self.tree;
        var kids: std.ArrayList(Index) = .empty;
        var it = tree.children(index);
        while (it.next()) |child| try kids.append(self.reader.scratch, child);
        // No *Box is held across append: a new wrapper may move the boxes.
        const parent_style = tree.get(index).style;
        tree.get(index).first_child = none;
        tree.get(index).last_child = none;
        var i: usize = 0;
        while (i < kids.items.len) {
            const child = kids.items[i];
            if (tree.get(child).isBlockLevel() and tree.get(child).inFlow()) {
                tree.link(index, child);
                i += 1;
                continue;
            }
            // A run: up to the next in-flow block-level child.
            var end = i;
            var visible = false;
            while (end < kids.items.len) : (end += 1) {
                const c = tree.get(kids.items[end]);
                if (c.isBlockLevel() and c.inFlow()) break;
                if (c.inFlow() and !self.collapsibleWhiteSpace(kids.items[end])) visible = true;
            }
            if (!visible) {
                // Out-of-flow boxes of a dropped run stay the parent's; its
                // white space has no box.
                for (kids.items[i..end]) |c| {
                    if (!tree.get(c).inFlow()) {
                        tree.link(index, c);
                    } else {
                        tree.freeSubtree(self.allocator, c);
                    }
                }
                i = end;
                continue;
            }
            const value = anonymousStyle(parent_style);
            const style = try tree.styles.intern(self.allocator, &value);
            const wrapper = try self.append(index, .{ .node = .none, .node_kind = .none, .kind = .anonymous_block, .style = style });
            for (kids.items[i..end]) |c| tree.link(wrapper, c);
            i = end;
        }
    }

    /// A text box of nothing but white space that collapses away (CSS Text 3
    /// 4.1.1: spaces, tabs and segment breaks under `white-space-collapse:
    /// collapse`).
    fn collapsibleWhiteSpace(self: *Builder, index: Index) bool {
        const box = self.tree.get(index);
        if (box.kind != .text) return false;
        if (box.style.white_space_collapse != .collapse) return false;
        for (textOf(self.tree, self.reader, index)) |c| switch (c) {
            ' ', '\t', '\n', '\r', 0x0c => {},
            else => return false,
        };
        return true;
    }
};

/// A text box's text: its Text node's data, or its pseudo-element's
/// generated text (the parent box's node). Borrowed until the next read.
pub fn textOf(tree: *const Tree, reader: source_mod.Reader, index: Index) []const u8 {
    const box = tree.get(index);
    if (box.node.id != 0) return reader.text(box.node);
    if (box.parent == none) return "";
    return reader.text(tree.get(box.parent).node);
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
