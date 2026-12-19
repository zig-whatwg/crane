//! Incremental relayout (GitHub #547; tmp/plans/geo-design.md 6 item 5):
//! what Crane reported changed since the last layout (root.zig `Report`,
//! protocol 6.9 invalidateLayout), turned into the boxes to generate again
//! and the boxes to lay out again, and laid out from there up only as far as
//! a box's outcome changed.
//!
//! The three engines, read for the design (no code taken; Blink's and
//! WebKit's older layout files are LGPL, Gecko is MPL):
//! - Blink: LayoutObject::SetNeedsLayout marks the object and
//!   MarkContainerChainForLayout its containing blocks up to a relayout
//!   boundary (ObjectIsRelayoutBoundary: a box whose size cannot depend on
//!   its content); LayoutNG lays out from the root again and reuses each
//!   cached LayoutResult whose constraint space is unchanged.
//! - WebKit: RenderObject::setNeedsLayout and markContainingBlocksForLayout,
//!   the same chain, its layout descending only where a child needs it.
//! - Gecko: PresShell::FrameNeedsReflow sets NS_FRAME_IS_DIRTY on the frame
//!   and NS_FRAME_HAS_DIRTY_CHILDREN up its ancestors to a reflow root.
//! Crane's: each report marks the box it reaches (its own layout to run
//! again: `needs_layout`), and each marked box is laid out again in what it
//! was offered last (box_tree.Cache) - its unchanged children answering
//! from their caches (block.cacheHit) - and when its size, margins,
//! baseline or collapsing margins come out as before, nothing above it
//! moves and the walk stops there; when they changed, the box that placed
//! it is laid out again, and so on up. Positions are relative to the frame
//! (box_tree), so a box that moves moves its subtree with it. Blink's walk
//! marks the chain first and lays out from the top; walking up from the
//! change stops at the first box whose outcome is the same, so a change in
//! one of 3,000 cards costs the card, not its 249 siblings.
//!
//! What lays out the whole document instead (`error.Whole`): a change of the
//! document's own children (its root element), the root box generated
//! again.

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const block = @import("block.zig");
const source_mod = @import("source.zig");
const style_mod = @import("style.zig");
const root_mod = @import("root.zig");

const Tree = box_tree.Tree;
const Box = box_tree.Box;
const Index = box_tree.Index;
const none = box_tree.none;
const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

pub const Error = Allocator.Error || error{Whole};

/// Lay out again what `doc`'s reports reach; `rechecks` counts how the
/// reported styles were checked.
pub fn relayout(doc: *root_mod.DocumentLayout, allocator: Allocator, src: platform.LayoutSource, document: LayoutNode, rechecks: *root_mod.Rechecks) Error!void {
    const scratch = doc.scratch.allocator();
    const reader: source_mod.Reader = .{ .source = src, .scratch = scratch };
    // The viewport and the mode are the document part of the revision,
    // unchanged when this runs.
    var pass: Pass = .{
        .doc = doc,
        .tree = &doc.tree,
        .allocator = allocator,
        .scratch = scratch,
        .reader = reader,
        .builder = .{ .allocator = allocator, .reader = reader, .tree = &doc.tree, .quirks = doc.frame.quirks },
        .ctx = .{ .tree = &doc.tree, .reader = reader, .allocator = allocator, .scratch = &doc.contexts, .viewport = doc.frame.viewport, .quirks = doc.frame.quirks },
        .document = document,
        .rechecks = rechecks,
    };
    // The reports, in order; reading a style again may report more (a
    // resolution whose values its children inherit moved: `.inherited`),
    // read in the same pass.
    try pass.planChildChanges();
    var i: usize = 0;
    while (i < doc.reports.items.len) : (i += 1) {
        if (doc.reports_overflowed) return error.Whole;
        try pass.process(doc.reports.items[i], i);
    }
    try pass.layOutRoots();
    try block.layoutPositioned(&pass.ctx);
    try pass.tree.compactFragments(allocator);
    if (pass.paint_order_stale) pass.tree.invalidatePaintOrder(allocator);
}

const Pass = struct {
    doc: *root_mod.DocumentLayout,
    tree: *Tree,
    allocator: Allocator,
    scratch: Allocator,
    reader: source_mod.Reader,
    builder: box_tree.Builder,
    ctx: block.Context,
    document: LayoutNode,
    /// The boxes to lay out again (each `needs_layout`).
    roots: std.ArrayList(Index) = .empty,
    /// The elements and pseudo-element boxes whose style this pass read
    /// again: once each.
    checked: std.AutoHashMapUnmanaged(u64, void) = .empty,
    paint_order_stale: bool = false,
    /// For each report there was when the pass began: whether it is an
    /// insertion or removal read one child at a time (`planChildChanges`).
    alone: []const bool = &.{},
    /// The Browser's count of how reported styles were checked.
    rechecks: *root_mod.Rechecks,

    fn process(self: *Pass, report: root_mod.Report, index: usize) Error!void {
        switch (report.reason) {
            .text => try self.textChanged(report.node),
            .tree => try self.childrenChanged(report.node),
            // A child that makes no box (`.none`: neither an element nor a
            // Text node, which the source never lists) changes no box. One
            // that does is attached or detached alone when it is its level's
            // only change in the batch; otherwise its parent's children are
            // read as they are now, as a `.tree` report reads them.
            .inserted => if (report.child.id == 0) {} else if (self.isAlone(index))
                try self.inserted(report.node, report.child)
            else
                try self.childrenChanged(report.node),
            .removed => if (report.child.id == 0) {} else if (self.isAlone(index))
                try self.removed(report.node, report.child)
            else
                try self.childrenChanged(report.node),
            .style => try self.recheck(report.node),
            .attribute => try self.attributeChanged(report.node),
            .inherited => try self.inheritedChanged(report.node),
        }
    }

    fn isAlone(self: *const Pass, index: usize) bool {
        return index < self.alone.len and self.alone[index];
    }

    // ------------------------------------------------------------------
    // Marks
    // ------------------------------------------------------------------

    /// Lay out `index` again - or, for inline flow content, the block
    /// container whose lines it is in.
    fn markLayout(self: *Pass, index: Index) Error!void {
        const tree = self.tree;
        const at = if (tree.get(index).isFrame()) index else tree.frameOf(index);
        if (at == none) return error.Whole;
        const box = tree.get(at);
        if (box.flags.needs_layout) {
            // Already marked: a root of this pass, or a child its parent's
            // root lays out.
            for (self.roots.items) |r| if (r == at) return;
        }
        box.flags.needs_layout = true;
        try self.roots.append(self.scratch, at);
    }

    /// The box whose generated level `index` is part of: the one whose
    /// node's flat children made it - its parent, past an anonymous box.
    fn levelParent(self: *Pass, index: Index) Index {
        const tree = self.tree;
        var at = tree.get(index).parent;
        while (at != none and tree.get(at).node.id == 0) at = tree.get(at).parent;
        return at;
    }

    // ------------------------------------------------------------------
    // Reports
    // ------------------------------------------------------------------

    /// A Text node's data changed.
    fn textChanged(self: *Pass, node: LayoutNode) Error!void {
        const tree = self.tree;
        const index = tree.of(node) orelse return self.unboxedChanged(node, .text);
        // Empty: it has no box now. Inside an anonymous block: its run may
        // be white space alone now, which has none.
        if (self.reader.text(node).len == 0) return self.regenerateLevel(self.levelParent(index), none, true);
        const parent = tree.get(index).parent;
        if (parent != none and tree.get(parent).node.id == 0) return self.regenerateLevel(self.levelParent(index), none, true);
        try self.markLayout(index);
    }

    /// A node's flat-tree children changed.
    fn childrenChanged(self: *Pass, node: LayoutNode) Error!void {
        if (node.id == self.document.id) return error.Whole;
        const index = self.tree.of(node) orelse return self.unboxedChanged(node, .tree);
        // A Text node has no children (a report of one moved between
        // documents names it): nothing of its own changed.
        if (self.tree.get(index).node_kind == .text) return;
        try self.regenerateLevel(index, none, true);
    }

    /// One of an element's attributes changed, or what is read of it that
    /// is not its style (a natural size, what an object represents): a box
    /// its attributes decide is generated again; any other is decided by its
    /// style, whose changes are reported apart.
    fn attributeChanged(self: *Pass, node: LayoutNode) Error!void {
        const index = self.tree.of(node) orelse return;
        if (self.tree.get(index).flags.reads_attributes) try self.regenerate(index);
    }

    // ------------------------------------------------------------------
    // One child inserted or removed (GitHub #584)
    // ------------------------------------------------------------------
    //
    // The engines attach the one node: Blink builds the inserted node's
    // LayoutObject alone (Node::AttachLayoutTree through LayoutTreeBuilder-
    // ForElement / ForText, before the next layout object in the flat tree)
    // and marks the container chain for layout; Gecko's
    // nsCSSFrameConstructor::ContentRangeInserted constructs frames for the
    // new content at its insertion point; WebKit's RenderTreeUpdater creates
    // the renderer at RenderTreePosition's next sibling. Each falls back to
    // rebuilding the parent's boxes when the insertion changes the structure
    // around it (Gecko's WipeContainingBlock, Blink's reattach). Crane's: a
    // child that makes no box changes nothing (an empty Text node, a comment,
    // display: none, collapsible white space between blocks - Blink's
    // Text::TextLayoutObjectIsNeeded); one whose box goes into a level of
    // blocks alone, or of inline content alone, is generated and linked
    // after the box of the flat-tree sibling before it; anything that would
    // add, split or merge an anonymous block, or promote an inline box to a
    // block, generates the level again (`regenerateLevel`).
    //
    // Only for a level the batch changes once ([ruling geo7-5]). The engines
    // attach and detach inside the DOM change, so the node, its siblings and
    // the boxes agree when they do. Crane reads its reports at the next
    // read, against the source as it is then, while the boxes still stand
    // where the last layout left them for every node whose report is not
    // read yet: with two changes to one level, the one read first finds the
    // other's node where it no longer is (an anchor that moved since, a box
    // that left, a sibling's box not made yet). So an insertion or removal
    // is read alone only when no other child-list report of the batch
    // changes its level and no other report names its child (a child moved
    // is a removal and an insertion); every other one generates its parent's
    // level again from the source as it is now - the path every child-list
    // change took before #584 - which reads nothing the boxes say about the
    // nodes that moved.

    /// What a child-list report changes, as the pass begins: the box whose
    /// level its child's boxes go into or come out of, or - when there is
    /// none - the node it names (a box-less parent's report generates
    /// nothing in place: it is read as the level of its nearest boxed
    /// ancestor, from the source, `unboxedChanged`).
    const Level = struct { box: Index = none, node: u64 = 0 };

    /// Which of the batch's insertions and removals are read alone: one whose
    /// level no other child-list report changes, and whose child no other
    /// report names. Read once, before the first report - the boxes as the
    /// last layout left them and the source as it is now (no report read in
    /// the pass changes the source, and none it adds is a child-list one).
    fn planChildChanges(self: *Pass) Error!void {
        const reports = self.doc.reports.items;
        const any = for (reports) |report| switch (report.reason) {
            .inserted, .removed => if (report.child.id != 0) break true,
            else => {},
        } else false;
        if (!any) return;
        const levels = try self.scratch.alloc(Level, reports.len);
        var changes: std.AutoHashMapUnmanaged(Level, u32) = .empty;
        var named: std.AutoHashMapUnmanaged(u64, u32) = .empty;
        for (reports, levels) |report, *level| {
            level.* = switch (report.reason) {
                .inserted => if (report.child.id == 0) .{} else self.insertionLevel(report),
                .removed => if (report.child.id == 0) .{} else self.removalLevel(report),
                .tree => self.levelOf(report.node),
                else => .{},
            };
            if (level.box == none and level.node == 0) continue;
            const count = try changes.getOrPut(self.scratch, level.*);
            count.value_ptr.* = if (count.found_existing) count.value_ptr.* + 1 else 1;
            if (report.reason == .tree) continue;
            const times = try named.getOrPut(self.scratch, report.child.id);
            times.value_ptr.* = if (times.found_existing) times.value_ptr.* + 1 else 1;
        }
        const alone = try self.scratch.alloc(bool, reports.len);
        for (reports, levels, alone) |report, level, *one| one.* = switch (report.reason) {
            .inserted, .removed => report.child.id != 0 and (changes.get(level) orelse 0) == 1 and (named.get(report.child.id) orelse 0) == 1,
            else => false,
        };
        self.alone = alone;
    }

    /// The level an inserted child's boxes go into: its flat parent's (the
    /// parent the report names when it is in no flat tree now).
    fn insertionLevel(self: *Pass, report: root_mod.Report) Level {
        const flat = self.reader.parent(report.child);
        return self.levelOf(if (flat.id == 0) report.node else flat);
    }

    /// The level a removed child's boxes come out of: the one its box is in
    /// (past an anonymous box), a display: contents child's children's
    /// (`Tree.contents`), else its parent's.
    fn removalLevel(self: *Pass, report: root_mod.Report) Level {
        const tree = self.tree;
        if (tree.of(report.child)) |boxed| {
            const level = self.levelParent(boxed);
            if (level != none) return .{ .box = level };
        }
        if (tree.contents.get(report.child.id)) |node| if (tree.of(.{ .id = node })) |level| return .{ .box = level };
        return self.levelOf(report.node);
    }

    fn levelOf(self: *Pass, node: LayoutNode) Level {
        if (self.tree.of(node)) |boxed| return .{ .box = boxed };
        return .{ .node = node.id };
    }

    /// `child` was inserted into `parent`, the batch's only change to its
    /// level (`planChildChanges`).
    fn inserted(self: *Pass, parent: LayoutNode, child: LayoutNode) Error!void {
        const reader = self.reader;
        const kind = reader.kind(child);
        switch (kind) {
            .text, .element => {},
            // A node the source no longer names: gone since, which its
            // removal's report would say (that report names it too, so this
            // one is not read alone) - a guard.
            .none => return,
            else => return self.childrenChanged(parent),
        }
        const flat = reader.parent(child);
        // In no flat tree now: a shadow host's child no slot takes (a
        // slot's report says if one does), or in a subtree taken out since
        // (that removal's report frees what is there).
        if (flat.id == 0) return;
        if (flat.id == self.document.id) return error.Whole;
        const tree = self.tree;
        if (tree.of(child)) |existing| {
            // Generated already: by a report before this one, which read the
            // source as it is now.
            if (tree.of(flat)) |at| if (self.levelParent(existing) == at) return;
            return self.childrenChanged(flat);
        }
        const p = tree.of(flat) orelse {
            // Its flat parent has no box: a display: contents one passes its
            // children to its nearest boxed ancestor's level; any other
            // makes none, or makes them with its own (its report).
            if (try self.producesBoxes(flat)) return self.unboxedChanged(flat, .tree);
            return;
        };
        const parent_box = tree.get(p);
        if (parent_box.node_kind == .text) return;
        // A replaced element's children, a hidden content's, a customizable
        // select's, a block-in-inline's: the level as before.
        if (parent_box.node_kind != .element or parent_box.replaced != .no or parent_box.style.content_visibility_hidden or parent_box.style.base_select or parent_box.flags.promoted)
            return self.regenerateLevel(p, none, true);
        const level_block = parent_box.flags.level_block;
        const level_inline = parent_box.flags.level_inline;
        // What box it makes: none, a block-level one or an inline-level one,
        // in flow or not.
        var block_level = false;
        var in_flow = true;
        if (kind == .text) {
            const data = reader.text(child);
            if (data.len == 0) return;
            // White space alone between blocks: no box (CSS 2 9.2.1.1, CSS
            // Text 3 4.1.1; box_tree.wrapInlineRuns drops the run).
            if (level_block and !level_inline and collapsible(parent_box.style, data)) return;
        } else {
            var value: LayoutStyle = undefined;
            if (!reader.style(child, &value)) return;
            switch (value.display.box) {
                .none => return,
                // Its children are this level's.
                .contents => return self.regenerateLevel(p, none, true),
                else => {},
            }
            const box_kind, const out_of_flow = box_tree.Builder.kindOf(&value, .no, false);
            in_flow = out_of_flow == .no;
            block_level = box_kind == .block;
        }
        // A level of blocks and anonymous blocks: its runs move.
        if (level_block and level_inline) return self.regenerateLevel(p, none, true);
        if (in_flow) {
            if (block_level) {
                // Its inline content would be wrapped, or an inline box
                // would hold a block (block-in-inline).
                if (level_inline or parent_box.kind == .inline_box) return self.regenerateLevel(p, none, true);
            } else if (level_block) {
                // An anonymous block around it, and the white space beside it.
                return self.regenerateLevel(p, none, true);
            }
        }
        // Where: after the box of the nearest flat-tree sibling before it
        // that has one.
        const siblings = try reader.children(flat);
        const index = position(siblings, child) orelse return self.regenerateLevel(p, none, true);
        var anchor: Index = none;
        var k = index;
        while (k > 0) {
            k -= 1;
            const sibling = siblings[k];
            if (tree.of(sibling)) |boxed| {
                if (tree.get(boxed).parent != p) return self.regenerateLevel(p, none, true);
                anchor = boxed;
                break;
            }
            // A display: contents element's children have boxes in this
            // level: after the last of them.
            if (reader.kind(sibling) == .element) {
                var value: LayoutStyle = undefined;
                if (reader.style(sibling, &value) and value.display.box == .contents) return self.regenerateLevel(p, none, true);
            }
        }
        self.paint_order_stale = true;
        const last = tree.get(p).last_child;
        var builder = self.builder;
        builder.reusable = null;
        try builder.childOf(p, child, tree.get(p).style);
        const made = tree.get(p).last_child;
        if (made == last) return;
        // Appended: moved after its anchor.
        if (anchor != last) {
            tree.get(last).next_sibling = none;
            tree.get(p).last_child = last;
            tree.linkAfter(p, anchor, made);
        }
        try builder.fixup(made);
        // An inline box that holds a block is laid out as one: its level's
        // inline runs are wrapped.
        if (tree.get(made).isBlockLevel() != block_level) return self.regenerateLevel(p, none, true);
        if (in_flow) {
            if (block_level) tree.get(p).flags.level_block = true else tree.get(p).flags.level_inline = true;
        }
        try self.markLayout(p);
    }

    /// `child` was taken out of `parent`, the batch's only change to its
    /// level (`planChildChanges`). Read lazily: `child` may be freed by now,
    /// its id naming nothing - its boxes are found by the id they were kept
    /// under, never through the source.
    fn removed(self: *Pass, parent: LayoutNode, child: LayoutNode) Error!void {
        // The parent is what a renderer that keeps no boxes reads (`.tree`
        // on it); the boxes kept say where the child's were.
        _ = parent;
        const tree = self.tree;
        // The box it had at the last layout, in the level it left (its
        // parent's, or past a display: contents parent its nearest boxed
        // ancestor's): it goes. No report of the batch gave it another: it
        // is in no flat tree now (put back anywhere, another report would
        // name it), so none read it from the source.
        if (tree.of(child)) |boxed| return self.detach(boxed);
        // No box of its own: a display: contents element's children have
        // theirs in the level it was generated into (`Tree.contents`), which
        // is generated again; anything else made none (a Text node with no
        // box, display: none, a node freed since that was neither). The
        // level is found by its node: the box it had when the entry was made
        // may be freed, and its slot another box's since.
        const entry = tree.contents.fetchSwapRemove(child.id) orelse return;
        const level = tree.of(.{ .id = entry.value }) orelse return;
        if (tree.get(level).node_kind == .text) return;
        return self.regenerateLevel(level, none, true);
    }

    /// Take box `index` out of its level, its subtree freed - or generate
    /// the level again when its going changes the level's anonymous blocks.
    fn detach(self: *Pass, index: Index) Error!void {
        const tree = self.tree;
        if (index == tree.root) return error.Whole;
        const up = tree.get(index).parent;
        if (up == none) return error.Whole;
        const parent_box = tree.get(up);
        // Inside an anonymous block: the run it was in may go.
        if (parent_box.node.id == 0) {
            const level = self.levelParent(index);
            if (level == none) return error.Whole;
            return self.regenerateLevel(level, none, true);
        }
        if (parent_box.node_kind != .element or parent_box.replaced != .no or parent_box.style.base_select or parent_box.flags.promoted)
            return self.regenerateLevel(up, none, true);
        const box = tree.get(index);
        if (box.inFlow() and box.isBlockLevel()) {
            // Between anonymous blocks, which merge; or the last block,
            // whose going gives the white space beside it boxes.
            if (parent_box.flags.level_inline or !self.otherBlock(up, index)) return self.regenerateLevel(up, none, true);
        }
        self.paint_order_stale = true;
        _ = tree.unlink(index);
        tree.freeSubtree(self.allocator, index);
        try self.markLayout(up);
    }

    /// Whether box `index` stands for a node that has another box now: one
    /// made in this pass where the node is now, while this one stands where
    /// it was until the report of its leaving frees it (a node moved: its
    /// new level generated first, or its new subtree attached first).
    fn stale(self: *Pass, index: Index) bool {
        const node = self.tree.get(index).node;
        if (node.id == 0) return false;
        const current = self.tree.of(node) orelse return true;
        return current != index;
    }

    /// Whether `level` holds an in-flow block-level box besides `except`.
    fn otherBlock(self: *Pass, level: Index, except: Index) bool {
        const tree = self.tree;
        var it = tree.children(level);
        while (it.next()) |child| {
            if (child == except) continue;
            const c = tree.get(child);
            if (c.inFlow() and c.isBlockLevel()) return true;
        }
        return false;
    }

    /// Where `child` is in `siblings`, looked for from both ends (an append
    /// is last, a prepend first).
    fn position(siblings: []const LayoutNode, child: LayoutNode) ?usize {
        var front: usize = 0;
        var back: usize = siblings.len;
        while (front < back) {
            if (siblings[front].id == child.id) return front;
            back -= 1;
            if (siblings[back].id == child.id) return back;
            front += 1;
        }
        return null;
    }

    /// Whether text `data` under a box of `style` is white space that
    /// collapses away (CSS Text 3 4.1.1), as box_tree's
    /// collapsibleWhiteSpace reads a text box.
    fn collapsible(style: *const LayoutStyle, data: []const u8) bool {
        if (style.white_space_collapse != .collapse) return false;
        for (data) |c| switch (c) {
            ' ', '\t', '\n', '\r', 0x0c => {},
            else => return false,
        };
        return true;
    }

    /// An element's style changed in a value its children inherit or read:
    /// each child's style read again.
    fn inheritedChanged(self: *Pass, node: LayoutNode) Error!void {
        const index = self.tree.of(node) orelse {
            // No box: a display: contents element's children are its
            // nearest boxed ancestor's level; a display: none one's have no
            // box at all.
            if (!try self.producesBoxes(node)) return;
            return self.recheckChildren(node);
        };
        if (self.tree.get(index).node_kind != .element) return;
        try self.recheckChildren(node);
    }

    fn recheckChildren(self: *Pass, node: LayoutNode) Error!void {
        for (try self.reader.children(node)) |child| {
            switch (self.reader.kind(child)) {
                .element, .before, .after, .marker => try self.recheck(child),
                else => {},
            }
        }
    }

    /// An element's (or pseudo-element box's) computed style may have
    /// changed: read again, and compared with its box's - what reaches no
    /// box value (a colour) changes nothing; what decides the box
    /// generates it again; the rest lays it out again.
    fn recheck(self: *Pass, node: LayoutNode) Error!void {
        const seen = try self.checked.getOrPut(self.scratch, node.id);
        if (seen.found_existing) return;
        const tree = self.tree;
        const index = tree.of(node) orelse return self.unboxedChanged(node, .style);
        const box = tree.get(index);
        if (box.node_kind == .text) return;
        // Whether a value a box reads moved, asked first (GitHub #637): the
        // style engine decided it when it resolved the style, as Blink's
        // LayoutObject::SetStyle, Gecko's RestyleManager and WebKit's
        // RenderElement::setStyle do at their style recalc - a colour lays
        // nothing out and reads nothing. Debug builds read it in full anyway
        // and check that nothing moved.
        if (!self.reader.styleChanged(node)) {
            self.rechecks.skipped += 1;
            if (builtin.mode == .debug) try self.verifyUnchanged(index);
            return;
        }
        self.rechecks.full += 1;
        var value: LayoutStyle = undefined;
        // No style now: out of the flat tree, or under display: none.
        if (!self.reader.style(node, &value)) return self.regenerate(index);
        if (index == tree.root) value = box_tree.Builder.rootStyle(&value);
        const old = tree.get(index).style;
        if (style_mod.sameStyle(old, &value)) {
            if (box.node_kind == .element) return self.recheckPseudos(index);
            return self.recheckGeneratedText(index);
        }
        if (structural(tree.get(index), old, &value)) return self.regenerate(index);
        try self.restyle(index, &value);
        if (tree.get(index).node_kind == .element) return self.recheckPseudos(index);
        try self.recheckGeneratedText(index);
    }

    /// Debug builds: box `index`, whose node the source answered unchanged
    /// (LayoutSource.styleChanged false), read in full - its style, which
    /// pseudo-element boxes it has, theirs and their generated text - must
    /// be what its boxes hold: a wrong answer would leave a stale box, and
    /// no whole-document comparison sees one the whole layout reads stale
    /// too (GitHub #637).
    fn verifyUnchanged(self: *Pass, index: Index) Error!void {
        const tree = self.tree;
        const node = tree.get(index).node;
        const node_kind = tree.get(index).node_kind;
        var value: LayoutStyle = undefined;
        if (!self.reader.style(node, &value)) std.debug.panic("html_layout: styleChanged answered unchanged for a node with no style now ({t})", .{node_kind});
        if (index == tree.root) value = box_tree.Builder.rootStyle(&value);
        if (!style_mod.sameStyle(tree.get(index).style, &value)) std.debug.panic("html_layout: styleChanged answered unchanged for a {t} whose style changed", .{node_kind});
        switch (node_kind) {
            .element => {
                const children = try self.reader.children(node);
                var wanted: [3]LayoutNode = .{ .none, .none, .none };
                for (children[0..@min(children.len, 2)]) |child| switch (self.reader.kind(child)) {
                    .marker => wanted[0] = child,
                    .before => wanted[1] = child,
                    else => {},
                };
                if (children.len > 0) {
                    const last = children[children.len - 1];
                    if (self.reader.kind(last) == .after) wanted[2] = last;
                }
                for (wanted, 0..) |pseudo, slot| {
                    if (pseudo.id == 0) {
                        if (self.ownPseudoBox(index, slot)) std.debug.panic("html_layout: styleChanged answered unchanged for an element whose pseudo-element {d} went", .{slot});
                        continue;
                    }
                    const boxed = tree.of(pseudo) orelse {
                        if (slot == 0) {
                            var marker: LayoutStyle = undefined;
                            if (self.reader.style(pseudo, &marker) and marker.list_style_position == .outside and marker.display.box != .none) continue;
                        }
                        std.debug.panic("html_layout: styleChanged answered unchanged for an element whose pseudo-element {d} came", .{slot});
                    };
                    try self.verifyUnchanged(boxed);
                }
            },
            .before, .after, .marker => {
                const box = tree.get(index);
                const has_text = box.first_child != none;
                const content = self.reader.text(node);
                if ((content.len > 0) != has_text) std.debug.panic("html_layout: styleChanged answered unchanged for a pseudo-element whose text came or went", .{});
                if (has_text and @as(u64, @bitCast(tree.get(box.first_child).cache.width)) != @as(u64, @bitCast(Box.textHash(content))))
                    std.debug.panic("html_layout: styleChanged answered unchanged for a pseudo-element whose text changed", .{});
            },
            else => {},
        }
    }

    /// `hasPseudoBox` for the element's own pseudo-element (Debug's
    /// `verifyUnchanged`): a box of that kind in its level whose node the
    /// source still names as the element's. Its level may hold a display:
    /// contents child's pseudo-element boxes too, and a pseudo-element taken
    /// out with its report not read yet names another parent, or none.
    fn ownPseudoBox(self: *Pass, index: Index, slot: usize) bool {
        const kind: platform.LayoutNodeKind = switch (slot) {
            0 => .marker,
            1 => .before,
            else => .after,
        };
        const tree = self.tree;
        const element = tree.get(index).node;
        var it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (c.node_kind == kind and self.reader.parent(c.node).id == element.id) return true;
            if (c.node.id == 0) {
                var inner = tree.children(child);
                while (inner.next()) |grandchild| {
                    const g = tree.get(grandchild);
                    if (g.node_kind == kind and self.reader.parent(g.node).id == element.id) return true;
                }
            }
        }
        return false;
    }

    /// A pseudo-element box's generated text (its `content`, read when laid
    /// out): its box comes and goes with it, and its width may differ.
    fn recheckGeneratedText(self: *Pass, index: Index) Error!void {
        const tree = self.tree;
        const box = tree.get(index);
        const has_text = box.first_child != none;
        const content = self.reader.text(box.node);
        if ((content.len > 0) != has_text) return self.regenerate(index);
        if (!has_text) return;
        const text = tree.get(box.first_child);
        const hash = Box.textHash(content);
        // Its bits, not its value: a hash compared as a float could be NaN.
        if (@as(u64, @bitCast(text.cache.width)) == @as(u64, @bitCast(hash))) return;
        text.cache.width = hash;
        try self.markLayout(box.first_child);
    }

    /// An element's pseudo-elements, which its style report covers too
    /// (Crane invalidates them with it): which it has, and each one's style.
    fn recheckPseudos(self: *Pass, index: Index) Error!void {
        const tree = self.tree;
        const node = tree.get(index).node;
        const children = try self.reader.children(node);
        // The source lists ::marker and ::before first and ::after last.
        var wanted: [3]LayoutNode = .{ .none, .none, .none };
        for (children[0..@min(children.len, 2)]) |child| switch (self.reader.kind(child)) {
            .marker => wanted[0] = child,
            .before => wanted[1] = child,
            else => {},
        };
        if (children.len > 0) {
            const last = children[children.len - 1];
            if (self.reader.kind(last) == .after) wanted[2] = last;
        }
        for (wanted, 0..) |pseudo, slot| {
            const boxed = if (pseudo.id != 0) tree.of(pseudo) else null;
            if (pseudo.id == 0) {
                // None now: a box of that kind under the element goes.
                if (self.hasPseudoBox(index, slot)) return self.regenerateLevel(index, none, true);
                continue;
            }
            if (boxed == null) {
                // One now with no box: an outside ::marker has none; any
                // other makes one.
                if (slot == 0) {
                    var marker: LayoutStyle = undefined;
                    if (self.reader.style(pseudo, &marker) and marker.list_style_position == .outside and marker.display.box != .none) continue;
                }
                return self.regenerateLevel(index, none, true);
            }
            try self.recheck(pseudo);
        }
    }

    /// Whether the element box `index` has a box for its ::marker (slot 0),
    /// ::before (1) or ::after (2) among its level's boxes.
    fn hasPseudoBox(self: *Pass, index: Index, slot: usize) bool {
        const kind: platform.LayoutNodeKind = switch (slot) {
            0 => .marker,
            1 => .before,
            else => .after,
        };
        const tree = self.tree;
        var it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (c.node_kind == kind) return true;
            if (c.node.id == 0) {
                var inner = tree.children(child);
                while (inner.next()) |grandchild| if (tree.get(grandchild).node_kind == kind) return true;
            }
        }
        return false;
    }

    /// A node with no box changed (`reason`): whether it now makes boxes,
    /// read from its nearest boxed ancestor down - each display: contents
    /// element on the way passes the question on, a display: none one ends
    /// it (nothing under it is read: [ruling geo6-1] condition 3).
    fn unboxedChanged(self: *Pass, node: LayoutNode, reason: platform.InvalidationReason) Error!void {
        // The chain up to the nearest boxed ancestor.
        var chain: std.ArrayList(LayoutNode) = .empty;
        var at = node;
        var ancestor: Index = none;
        while (true) {
            try chain.append(self.scratch, at);
            const up = self.reader.parent(at);
            if (up.id == 0) return; // out of every flat tree
            if (up.id == self.document.id) {
                // A child of the document with no box: the root element
                // with none (the whole document then), or a comment.
                if (self.tree.root == none) return error.Whole;
                return;
            }
            if (self.tree.of(up)) |boxed| {
                ancestor = boxed;
                break;
            }
            at = up;
        }
        const boxed = self.tree.get(ancestor);
        // A replaced element's children, a hidden content's: no box.
        if (boxed.replaced != .no or boxed.style.content_visibility_hidden or boxed.node_kind != .element) return;
        // From the top: the chain's elements under the boxed ancestor.
        var k = chain.items.len;
        while (k > 0) {
            k -= 1;
            const link = chain.items[k];
            const last = k == 0;
            switch (self.reader.kind(link)) {
                .text => {
                    if (!last) return;
                    // Its data: a box when it has any.
                    if (reason != .text and reason != .tree) return;
                    return self.regenerateLevel(ancestor, none, true);
                },
                .element => {
                    var value: LayoutStyle = undefined;
                    if (!self.reader.style(link, &value)) return;
                    switch (value.display.box) {
                        .none => {
                            // None now, display: contents before: its
                            // children's boxes go. They are in the level it
                            // was generated into (`Tree.contents`), read from
                            // the entry kept for it - a child removed in this
                            // batch is no longer among its children, and
                            // still has its box there (GitHub #606) - or, with
                            // no entry, found through its children.
                            if (!last) return;
                            if (self.tree.contents.fetchSwapRemove(link.id)) |entry| {
                                if (self.tree.of(.{ .id = entry.value })) |level| return self.regenerateLevel(level, none, true);
                            }
                            if (try self.boxesUnder(link)) return self.regenerateLevel(ancestor, none, true);
                            return;
                        },
                        .contents => {
                            if (last) {
                                // Its children are the ancestor's level: a
                                // child list or a style its text inherits.
                                return self.regenerateLevel(ancestor, none, true);
                            }
                        },
                        // It makes a box now.
                        else => return self.regenerateLevel(ancestor, none, true),
                    }
                },
                else => return self.regenerateLevel(ancestor, none, true),
            }
        }
    }

    /// Whether a node of `node`'s subtree (`node` has no box) has one: it
    /// was display: contents. Its ids alone are read, no style (the
    /// subtree of a display: none element is not resolved: [ruling geo6-1]
    /// condition 3); past a bound it answers yes, which generates the
    /// level again.
    fn boxesUnder(self: *Pass, node: LayoutNode) Error!bool {
        var budget: usize = 256;
        return self.boxesUnderBounded(node, &budget, 0);
    }

    fn boxesUnderBounded(self: *Pass, node: LayoutNode, budget: *usize, depth: usize) Error!bool {
        if (depth > 8) return true;
        for (try self.reader.children(node)) |child| {
            if (budget.* == 0) return true;
            budget.* -= 1;
            if (self.tree.of(child) != null) return true;
            if (self.reader.kind(child) == .element and try self.boxesUnderBounded(child, budget, depth + 1)) return true;
        }
        return false;
    }

    /// Whether `node` (with no box) is display: contents with boxes up to
    /// its nearest boxed ancestor: its children then have boxes.
    fn producesBoxes(self: *Pass, node: LayoutNode) Error!bool {
        var at = node;
        while (true) {
            if (self.reader.kind(at) != .element) return false;
            var value: LayoutStyle = undefined;
            if (!self.reader.style(at, &value) or value.display.box != .contents) return false;
            const up = self.reader.parent(at);
            if (up.id == 0 or up.id == self.document.id) return false;
            if (self.tree.of(up)) |boxed| return self.tree.get(boxed).node_kind == .element and self.tree.get(boxed).replaced == .no;
            at = up;
        }
    }

    // ------------------------------------------------------------------
    // Style
    // ------------------------------------------------------------------

    /// Whether a style change changes what box the element makes, or its
    /// level's anonymous boxes: generated again, not laid out again.
    fn structural(box: *const Box, old: *const LayoutStyle, new: *const LayoutStyle) bool {
        _ = box;
        if (!std.meta.eql(old.display, new.display)) return true;
        if (old.position != new.position or old.float != new.float) return true;
        if (old.content_visibility_hidden != new.content_visibility_hidden) return true;
        if (old.base_select != new.base_select or old.picker_open != new.picker_open) return true;
        // Which runs of white space have boxes (box_tree's anonymous blocks).
        if (old.white_space_collapse != new.white_space_collapse) return true;
        if (old.list_style_position != new.list_style_position) return true;
        return false;
    }

    /// The element box `index` takes `value` as its style: its text and
    /// anonymous children with it (theirs is its, or made from its), and it
    /// lays out again - its block children too, which read their parent's
    /// direction and display.
    fn restyle(self: *Pass, index: Index, value: *const LayoutStyle) Error!void {
        const tree = self.tree;
        const old = tree.get(index).style;
        const new = try tree.styles.intern(self.allocator, value);
        tree.get(index).style = new;
        try self.restyleLevel(index, old, new);
        if (old.z_index != new.z_index or old.z_index_auto != new.z_index_auto) self.paint_order_stale = true;
        tree.styles.release(self.allocator, old);
        try self.markLayout(index);
        // An atomic inline's line reads its style besides its size - its
        // vertical-align, its font for sub and super, its overflow for its
        // baseline (inline.alignOf, atomicBaseline): the lines it sits on
        // are laid out again whatever its own layout gives.
        if (tree.get(index).kind == .atomic_inline) {
            const lines = tree.frameOf(index);
            if (lines == none) return error.Whole;
            try self.markLayout(lines);
        }
        if (tree.get(index).isFrame()) {
            var it = tree.children(index);
            while (it.next()) |child| {
                const c = tree.get(child);
                if (c.isFrame()) c.flags.needs_layout = true;
            }
        }
    }

    /// The boxes of `index`'s level that hold `old` (its text) or are made
    /// from it (its anonymous blocks): `new`, or made from it.
    fn restyleLevel(self: *Pass, index: Index, old: *const LayoutStyle, new: *const LayoutStyle) Error!void {
        const tree = self.tree;
        var it = tree.children(index);
        while (it.next()) |child| {
            const c = tree.get(child);
            if (c.kind == .text and c.style == old) {
                tree.styles.retain(new);
                c.style = new;
                tree.styles.release(self.allocator, old);
            } else if (c.kind == .anonymous_block and c.node.id == 0) {
                const value = box_tree.anonymousStyle(new);
                const anonymous = try tree.styles.intern(self.allocator, &value);
                const was = tree.get(child).style;
                tree.get(child).style = anonymous;
                tree.styles.release(self.allocator, was);
                tree.get(child).flags.needs_layout = true;
                try self.restyleLevel(child, old, new);
            }
        }
    }

    // ------------------------------------------------------------------
    // Generating boxes again
    // ------------------------------------------------------------------

    /// Generate `index`'s box again: its level, `index` not reused.
    fn regenerate(self: *Pass, index: Index) Error!void {
        if (index == self.tree.root) return error.Whole;
        const parent = self.levelParent(index);
        if (parent == none) return error.Whole;
        try self.regenerateLevel(parent, index, true);
    }

    /// Generate the children of element (or pseudo-element) box `index`
    /// again from the source: the element boxes it had linked again as they
    /// are when `reuse` (but `exclude`), every other box made again, the old
    /// ones freed; then its anonymous blocks, and `index` laid out again. A
    /// box whose kind this moves (an inline box that holds a block now, or
    /// no longer) has its own level generated again.
    fn regenerateLevel(self: *Pass, index: Index, exclude: Index, reuse: bool) Error!void {
        const tree = self.tree;
        const allocator = self.allocator;
        self.paint_order_stale = true;
        // A copy: boxes added below may move the list.
        const box = tree.get(index).*;
        const node = box.node;
        const style = box.style;
        // A box whose node has another now (`stale`): it stands where its
        // node was, and the report of the node's leaving frees it -
        // generating its level from the source would give the node's
        // children a second box each, and the box map would follow them
        // into a subtree about to go. A removal read alone reaches one: the
        // removed child's box is under a node an insertion read before it
        // gave a new box (the node moved into the inserted subtree).
        if (self.stale(index)) return;
        if (box.replaced != .no) return self.markLayout(index);
        // The level's old boxes, anonymous blocks taken apart.
        var old: std.ArrayList(Index) = .empty;
        var wrappers: std.ArrayList(Index) = .empty;
        {
            var it = tree.children(index);
            while (it.next()) |child| {
                if (tree.get(child).node.id == 0 and tree.get(child).node_kind == .none) {
                    try wrappers.append(self.scratch, child);
                    var inner = tree.children(child);
                    while (inner.next()) |grandchild| try old.append(self.scratch, grandchild);
                } else {
                    try old.append(self.scratch, child);
                }
            }
        }
        // Element boxes linked again where they are wanted, with their old
        // parents (a box whose parent changes lays out again).
        var reusable: std.AutoHashMapUnmanaged(u64, Index) = .empty;
        var parents: std.AutoHashMapUnmanaged(Index, Index) = .empty;
        const can_reuse = reuse and box.node_kind == .element and !style.base_select;
        if (can_reuse) for (old.items) |child| {
            const c = tree.get(child);
            if (c.node_kind != .element or child == exclude) continue;
            // A box whose node has a newer one (`stale`) is never linked
            // again: the newer box was generated from the source as it is
            // now, and linking the old one would leave the map on the newer
            // box, freed with the subtree it is in (GitHub #606). The source
            // can ask for it: a node moved out of a display: contents child
            // of this level into an element this level makes again keeps its
            // last box here, while a report read earlier gave it a new one in
            // that element - and the builder offers this level's boxes to
            // the new element's children too.
            if (self.stale(child)) continue;
            try reusable.put(self.scratch, c.node.id, child);
            try parents.put(self.scratch, child, c.parent);
        };
        for (wrappers.items) |wrapper| {
            tree.get(wrapper).first_child = none;
            tree.get(wrapper).last_child = none;
        }
        for (old.items) |child| tree.get(child).next_sibling = none;
        for (wrappers.items) |wrapper| tree.freeSubtree(allocator, wrapper);
        tree.get(index).first_child = none;
        tree.get(index).last_child = none;
        // The new level.
        var builder = self.builder;
        builder.reusable = if (can_reuse) &reusable else null;
        if (box.node_kind == .element) {
            if (style.content_visibility_hidden) {
                // No children.
            } else if (style.base_select) {
                try builder.selectChildren(index, node, style);
            } else {
                try builder.childrenOf(index, node, style);
            }
        } else if (box.node_kind == .before or box.node_kind == .after or box.node_kind == .marker) {
            // A pseudo-element box: its generated text.
            const content = self.reader.text(node);
            if (content.len > 0) {
                tree.styles.retain(style);
                const text = try tree.add(allocator, .{ .node = .none, .node_kind = .text, .kind = .text, .style = style, .cache = .{ .width = Box.textHash(content) } });
                tree.link(index, text);
            }
        }
        // The old boxes not linked again: freed with their subtrees.
        for (old.items) |child| {
            const kept = if (tree.get(child).node_kind == .element) blk: {
                // Never offered (`exclude`, a box whose node has a newer
                // one): freed.
                if (!can_reuse or !parents.contains(child)) break :blk false;
                break :blk !reusable.contains(tree.get(child).node.id);
            } else false;
            if (kept) continue;
            tree.freeSubtree(allocator, child);
        }
        // The new boxes' own levels first, then this one's.
        {
            var it = tree.children(index);
            while (it.next()) |child| {
                if (parents.contains(child)) continue;
                try builder.fixup(child);
            }
        }
        const moved = try builder.fixupLevel(index);
        // A linked box in another parent (a new anonymous block, or none
        // now) reads another parent: laid out again.
        var parent_it = parents.iterator();
        while (parent_it.next()) |entry| {
            if (reusable.contains(tree.get(entry.key_ptr.*).node.id)) continue;
            if (tree.get(entry.key_ptr.*).parent != entry.value_ptr.*) tree.get(entry.key_ptr.*).flags.needs_layout = true;
        }
        try self.markLayout(index);
        if (moved) {
            if (index == tree.root) return error.Whole;
            const up = self.levelParent(index);
            if (up == none) return error.Whole;
            try self.regenerateLevel(up, none, true);
        }
    }

    // ------------------------------------------------------------------
    // Laying out
    // ------------------------------------------------------------------

    /// Lay the marked boxes out, deepest first, each walking up while its
    /// outcome changed (`climb`). A box whose width comes from its content's
    /// (shrink-to-fit) above a marked one is laid out too: the change may
    /// change its width with no size below changing.
    fn layOutRoots(self: *Pass) Error!void {
        const tree = self.tree;
        var r: usize = 0;
        while (r < self.roots.items.len) : (r += 1) {
            var at = tree.get(self.roots.items[r]).parent;
            while (at != none) : (at = tree.get(at).parent) {
                if (tree.get(at).flags.shrink) try self.markLayout(at);
            }
        }
        const Root = struct { depth: u32, box: Index };
        var order: std.ArrayList(Root) = .empty;
        for (self.roots.items) |root| {
            var depth: u32 = 0;
            var at = tree.get(root).parent;
            while (at != none) : (at = tree.get(at).parent) depth += 1;
            try order.append(self.scratch, .{ .depth = depth, .box = root });
        }
        std.mem.sort(Root, order.items, {}, struct {
            fn deeperFirst(_: void, a: Root, b: Root) bool {
                if (a.depth != b.depth) return a.depth > b.depth;
                return a.box < b.box;
            }
        }.deeperFirst);
        for (order.items) |root| {
            if (!tree.get(root.box).flags.needs_layout) continue;
            try self.climb(root.box);
        }
    }

    /// The box `index` lays out again in what it was offered last; while
    /// what it gives the box that placed it changed, that box does too.
    fn climb(self: *Pass, start: Index) Error!void {
        const tree = self.tree;
        var x = start;
        while (true) {
            const box = tree.get(x);
            box.flags.needs_layout = true;
            // Positioned: laid out where it is placed (block.layoutPositioned,
            // every pass); its size moves nothing in the flow.
            if (box.out_of_flow == .absolute or box.out_of_flow == .fixed) return;
            if (x == tree.root) {
                try block.layoutRoot(&self.ctx);
                return;
            }
            // Never laid out (a box its parent's layout has not reached):
            // its parent's layout lays it out.
            if (!box.flags.laid_out) {
                x = try self.upTo(x, tree.frameOf(x));
                continue;
            }
            const bfc = block.establishesBfc(tree, box);
            // A float, or a box in a formatting context with floats - one
            // that establishes its own too, whose room is the band beside
            // them (CSS 2 9.5): where the floats are decides it - the
            // context's root lays out.
            if (box.out_of_flow != .no or self.contextHasFloats(x)) {
                x = try self.upTo(x, self.contextRoot(box.parent));
                continue;
            }
            const before = Outcome.of(box);
            var floats: block.FloatContext = .{};
            defer floats.deinit(self.allocator);
            const cache = box.cache;
            const available: block.Available = .{
                .width = cache.width,
                .height = if (std.math.isNan(cache.height)) null else cache.height,
                .quirk_height = if (std.math.isNan(cache.quirk_height)) null else cache.quirk_height,
                .floats = if (bfc) null else &floats,
            };
            box.flags.needs_layout = true;
            _ = try block.layoutBlockLevel(&self.ctx, x, available, if (box.flags.mode_shrink) .shrink else .normal);
            // It placed floats in its context, which had none: the context's
            // root lays them out.
            if (floats.items.items.len > 0) {
                x = try self.upTo(x, self.contextRoot(tree.get(x).parent));
                continue;
            }
            if (tree.get(x).parent != none) tree.invalidateOverflow(tree.get(x).parent);
            if (Outcome.of(tree.get(x)).eql(before)) return;
            x = try self.upTo(x, tree.frameOf(x));
        }
    }

    /// Walk up from `from` to its ancestor `to`, each box on the way marked
    /// to lay out again (Blink's MarkContainerChainForLayout): a box between
    /// them answering from its cache would not reach `from`.
    fn upTo(self: *Pass, from: Index, to: Index) Error!Index {
        if (to == none) return error.Whole;
        const tree = self.tree;
        var at = from;
        while (at != none) : (at = tree.get(at).parent) {
            tree.get(at).flags.needs_layout = true;
            if (at == to) return to;
        }
        return error.Whole;
    }

    /// The root of the block formatting context box `index` (or, from its
    /// parent, a float) is in: the nearest box at or above it that
    /// establishes one.
    fn contextRoot(self: *Pass, index: Index) Index {
        const tree = self.tree;
        var at = index;
        while (at != none) : (at = tree.get(at).parent) {
            if (block.establishesBfc(tree, tree.get(at))) return at;
        }
        return none;
    }

    fn contextHasFloats(self: *Pass, index: Index) bool {
        const tree = self.tree;
        var at = tree.get(index).parent;
        while (at != none) : (at = tree.get(at).parent) {
            const a = tree.get(at);
            if (block.establishesBfc(tree, a)) return a.flags.bfc_floats;
        }
        return false;
    }
};

/// What a box's layout gives the box that places it: its size, margins,
/// baseline and collapsing margins.
const Outcome = struct {
    width: f64,
    height: f64,
    margin: [4]f64,
    baseline: f64,
    result: box_tree.Result,
    placed_floats: bool,

    fn of(box: *const Box) Outcome {
        return .{ .width = box.width, .height = box.height, .margin = box.margin, .baseline = box.baseline, .result = box.result(), .placed_floats = box.flags.placed_floats };
    }

    fn eql(self: Outcome, other: Outcome) bool {
        if (self.width != other.width or self.height != other.height) return false;
        for (self.margin, other.margin) |a, b| if (a != b) return false;
        const a_nan = std.math.isNan(self.baseline);
        if (a_nan != std.math.isNan(other.baseline)) return false;
        if (!a_nan and self.baseline != other.baseline) return false;
        if (self.placed_floats != other.placed_floats) return false;
        return std.meta.eql(self.result, other.result);
    }
};
