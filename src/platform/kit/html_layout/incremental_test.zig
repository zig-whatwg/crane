//! Incremental relayout pinned (GitHub #547): each kind of change Crane
//! reports, laid out from the report alone, equals a whole-document layout
//! of the same tree (verify.zig) and lays out no more than the change
//! reached - the whole-document count (`Layout.full_passes`) stays where it
//! was. And a fuzz of random mutations, each reported, each followed by
//! reads ([ruling geo6-1] condition 2).

const std = @import("std");
const platform = @import("platform");
const root = @import("root.zig");
const test_tree = @import("test_tree.zig");
const verify = @import("verify.zig");

const testing = std.testing;
const TestTree = test_tree.TestTree;
const LayoutLength = platform.LayoutLength;
const LayoutStyle = platform.LayoutStyle;
const Rect = platform.Rect;

const Fixture = struct {
    tree: TestTree,
    layout: root.Layout,
    /// The fuzz's record of what it did, printed when a layout differs.
    log: std.ArrayList(u8) = .empty,

    fn init() !Fixture {
        var f: Fixture = .{ .tree = try TestTree.init(testing.allocator), .layout = .init(testing.allocator) };
        // The tests compare themselves (`expectWhole`), with a message.
        f.layout.verify_incremental = false;
        return f;
    }

    fn deinit(self: *Fixture) void {
        self.layout.deinit();
        self.tree.deinit();
        self.log.deinit(testing.allocator);
    }

    fn note(self: *Fixture, comptime format: []const u8, args: anytype) void {
        self.log.print(testing.allocator, format, args) catch {};
    }

    /// The test tree, one node a line.
    fn dump(self: *Fixture, node: u64, depth: usize) void {
        const n = self.tree.at(node);
        for (0..depth) |_| std.debug.print("  ", .{});
        const st = n.style;
        std.debug.print("{d} {s} {s}", .{ node, @tagName(n.kind), n.name });
        if (n.kind == .text) {
            std.debug.print(" \"{s}\"\n", .{n.text});
        } else if (n.has_style) {
            std.debug.print(" {s}/{s}/{s} pos={s} float={s} w={s}:{d} h={s}:{d} ws={s} fs={d}\n", .{ @tagName(st.display.box), @tagName(st.display.outer), @tagName(st.display.inner), @tagName(st.position), @tagName(st.float), @tagName(st.width.kind), st.width.px, @tagName(st.height.kind), st.height.px, @tagName(st.white_space_collapse), st.font_size });
        } else std.debug.print("\n", .{});
        for (n.children.items) |child| self.dump(child, depth + 1);
    }

    /// The first read: the whole document.
    fn start(self: *Fixture) !void {
        self.layout.setSource(self.tree.source());
        _ = self.layout.ensure(TestTree.document) orelse return error.NoLayout;
    }

    fn doc(self: *Fixture) *root.DocumentLayout {
        return self.layout.documents.get(TestTree.document.id).?;
    }

    /// A DOM change: its report, and the tree part of the revision moved.
    fn mutated(self: *Fixture, node: u64, reason: platform.InvalidationReason) void {
        self.note("{s} {d}; ", .{ @tagName(reason), node });
        self.tree.touch();
        self.layout.invalidate(TestTree.document, .{ .id = node }, reason, .none);
    }

    /// `child` inserted into `parent` (DOM insert): its report names both,
    /// `child` none for a node that makes no box (a comment).
    fn inserted(self: *Fixture, parent: u64, child: u64) void {
        self.note("inserted {d} {d}; ", .{ parent, child });
        self.tree.touch();
        const named: u64 = if (self.tree.at(child).kind == .none) 0 else child;
        self.layout.invalidate(TestTree.document, .{ .id = parent }, .inserted, .{ .id = named });
    }

    /// `child` removed from `parent` (DOM remove).
    fn removed(self: *Fixture, parent: u64, child: u64) void {
        self.note("removed {d} {d}; ", .{ parent, child });
        self.tree.touch();
        const named: u64 = if (self.tree.at(child).kind == .none) 0 else child;
        self.layout.invalidate(TestTree.document, .{ .id = parent }, .removed, .{ .id = named });
    }

    /// Source nodes box generation has read so far.
    fn visits(self: *Fixture) u64 {
        return self.doc().tree.visits;
    }

    /// A style change narrowed to an element: its report alone.
    fn restyled(self: *Fixture, node: u64) void {
        self.note("style {d}; ", .{node});
        self.layout.invalidate(TestTree.document, .{ .id = node }, .style, .none);
    }

    fn rect(self: *Fixture, node: u64) !Rect {
        const rects = try self.layout.clientRects(TestTree.document, .{ .id = node }, testing.allocator);
        defer testing.allocator.free(rects);
        if (rects.len == 0) return error.NoBox;
        var x0 = rects[0].x;
        var y0 = rects[0].y;
        var x1 = rects[0].x + rects[0].width;
        var y1 = rects[0].y + rects[0].height;
        for (rects[1..]) |r| {
            x0 = @min(x0, r.x);
            y0 = @min(y0, r.y);
            x1 = @max(x1, r.x + r.width);
            y1 = @max(y1, r.y + r.height);
        }
        return .{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
    }

    /// Lay out what was reported (a read), then compare with a whole-
    /// document layout of the same tree.
    fn expectWhole(self: *Fixture) !void {
        _ = self.layout.ensure(TestTree.document) orelse return error.NoLayout;
        var whole: root.Layout = .init(testing.allocator);
        defer whole.deinit();
        whole.setSource(self.tree.source());
        const fresh = whole.ensure(TestTree.document) orelse return error.NoLayout;
        var message: [512]u8 = undefined;
        if (verify.differs(&self.doc().tree, &fresh.tree, &message)) |difference| {
            self.dump(TestTree.document.id, 0);
            std.debug.print("INCREMENTAL BOXES\n", .{});
            dumpBoxes(&self.doc().tree, self.doc().tree.root, 0);
            std.debug.print("WHOLE BOXES\n", .{});
            dumpBoxes(&fresh.tree, fresh.tree.root, 0);
            std.debug.print("after: {s}\nincremental layout differs: {s}\n", .{ self.log.items, difference });
            return error.TestUnexpectedResult;
        }
    }
};

/// A box tree, one box a line: its node, kind, position (relative and
/// absolute), size and first fragment.
fn dumpBoxes(tree: *root.box_tree.Tree, index: root.box_tree.Index, depth: usize) void {
    if (index == root.box_tree.none) return;
    const box = tree.get(index);
    for (0..depth) |_| std.debug.print("  ", .{});
    const ax, const ay = tree.absolute(index);
    std.debug.print("[{d}] node {d} {s} rel {d},{d} abs {d},{d} {d}x{d} m={d},{d} laid={} frags={d}", .{ index, box.node.id, @tagName(box.kind), box.x, box.y, ax, ay, box.width, box.height, box.margin[0], box.margin[3], box.flags.laid_out, box.fragment_count });
    if (box.fragment_count > 0) {
        const r = tree.fragmentsOf(box)[0];
        std.debug.print(" f0={d},{d} {d}x{d}", .{ r.x, r.y, r.width, r.height });
    }
    std.debug.print("\n", .{});
    var child = box.first_child;
    while (child != root.box_tree.none) : (child = tree.get(child).next_sibling) dumpBoxes(tree, child, depth + 1);
}

fn sized(style: LayoutStyle, width: ?f64, height: ?f64) LayoutStyle {
    var s = style;
    if (width) |w| s.width = LayoutLength.fixed(w);
    if (height) |h| s.height = LayoutLength.fixed(h);
    return s;
}

test "a text change lays out its line boxes' block alone; a wider text that wraps grows it and moves what follows" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", sized(test_tree.block(), 100, null));
    const text = try f.tree.text(p, "XX");
    const after = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 10), (try f.rect(after)).y);
    // Same height: nothing above the paragraph lays out again.
    f.tree.at(text).text = "XXXX";
    f.mutated(text, .text);
    const layouts = f.doc().tree.layouts;
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(layouts + 1, f.doc().tree.layouts);
    try testing.expectEqual(@as(f64, 40), (try f.rect(text)).width);
    // Two lines: the paragraph grows, the div after it moves down.
    f.tree.at(text).text = "XXXXXXX XXXXXXX";
    f.mutated(text, .text);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(@as(f64, 20), (try f.rect(after)).y);
}

test "a class toggle that changes a width lays the element out again and its siblings move" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const row = try f.tree.element(body, "div", sized(test_tree.block(), 300, null));
    const label = try f.tree.element(row, "span", test_tree.inlineBlock());
    _ = try f.tree.text(label, "XXXXXXXXXX XXXXXXXXXX");
    const next = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 10), (try f.rect(next)).y);
    // Narrower: the inline-block wraps, the row is taller.
    f.tree.at(row).style.width = LayoutLength.fixed(150);
    f.restyled(row);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(@as(f64, 150), (try f.rect(row)).width);
    try testing.expectEqual(@as(f64, 20), (try f.rect(next)).y);
}

test "a change of a value no box reads (a colour) lays nothing out" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const card = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    _ = try f.tree.text(card, "XX");
    try f.start();
    const full = f.layout.full_passes;
    const layouts = f.doc().tree.layouts;
    // The source answers the same LayoutStyle: a colour is not in it.
    f.restyled(card);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(layouts, f.doc().tree.layouts);
}

test "an element inserted before 1,000 siblings lays out itself and its parent, not the siblings" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var first: u64 = 0;
    for (0..1000) |i| {
        const div = try f.tree.element(body, "div", sized(test_tree.block(), null, 2));
        if (i == 0) first = div;
    }
    const last = f.tree.nodes.items.len;
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 1998), (try f.rect(last)).y);
    const inserted = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 5) });
    try f.tree.insertBefore(body, inserted, first);
    f.mutated(body, .tree);
    const layouts = f.doc().tree.layouts;
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    // The new div, the body, the root - the 1,000 answer from their caches.
    try testing.expect(f.doc().tree.layouts - layouts <= 4);
    try testing.expectEqual(@as(f64, 2003), (try f.rect(last)).y);
}

test "a removed element's boxes are freed and what followed it moves up" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const a = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    const b = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    _ = try f.tree.text(b, "XX");
    const c = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    try f.start();
    const full = f.layout.full_passes;
    const boxes = f.doc().tree.liveCount();
    f.tree.remove(b);
    f.mutated(body, .tree);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(boxes - 2, f.doc().tree.liveCount());
    try testing.expectEqual(@as(f64, 10), (try f.rect(c)).y);
    try testing.expectError(error.NoBox, f.rect(b));
    _ = a;
}

// ---------------------------------------------------------------------------
// One child inserted or removed (GitHub #584): the report names the child,
// and the layout generates its boxes alone - its parent's level is read
// again only when the change adds, splits or merges an anonymous block.
// ---------------------------------------------------------------------------

/// A body of `count` blocks 2px high, and the node ids of the first and last.
fn blocks(f: *Fixture, count: usize) !struct { u64, u64, u64 } {
    _, const body = try test_tree.page(&f.tree);
    var first: u64 = 0;
    var last: u64 = 0;
    for (0..count) |i| {
        const div = try f.tree.element(body, "div", sized(test_tree.block(), null, 2));
        if (i == 0) first = div;
        last = div;
    }
    return .{ body, first, last };
}

test "an empty Text node appended to a parent of 1,000 blocks generates and lays out nothing" {
    var f = try Fixture.init();
    defer f.deinit();
    const body, _, _ = try blocks(&f, 1000);
    try f.start();
    const full = f.layout.full_passes;
    const visits = f.visits();
    const layouts = f.doc().tree.layouts;
    for (0..50) |_| {
        const text = try f.tree.create(.{ .kind = .text, .text = "", .has_style = false });
        try f.tree.insertBefore(body, text, 0);
        f.inserted(body, text);
        try f.expectWhole();
    }
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(visits, f.visits());
    try testing.expectEqual(layouts, f.doc().tree.layouts);
}

test "a comment, collapsible white space between blocks and a display: none element inserted generate and lay out nothing" {
    var f = try Fixture.init();
    defer f.deinit();
    const body, const first, _ = try blocks(&f, 1000);
    try f.start();
    const full = f.layout.full_passes;
    const visits = f.visits();
    const layouts = f.doc().tree.layouts;
    const comment = try f.tree.create(.{ .kind = .none, .has_style = false });
    try f.tree.insertBefore(body, comment, first);
    f.inserted(body, comment);
    try f.expectWhole();
    const space = try f.tree.create(.{ .kind = .text, .text = " \n\t ", .has_style = false });
    try f.tree.insertBefore(body, space, first);
    f.inserted(body, space);
    try f.expectWhole();
    const hidden = try f.tree.create(.{ .kind = .element, .name = "div", .style = test_tree.none() });
    _ = try f.tree.text(hidden, "XX");
    try f.tree.insertBefore(body, hidden, 0);
    f.inserted(body, hidden);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(visits, f.visits());
    try testing.expectEqual(layouts, f.doc().tree.layouts);
}

test "an element prepended or appended to 1,000 blocks generates itself alone; removing it generates nothing" {
    var f = try Fixture.init();
    defer f.deinit();
    const body, const first, const last = try blocks(&f, 1000);
    try f.start();
    const full = f.layout.full_passes;
    for ([_]u64{ first, 0 }) |before| {
        const div = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 5) });
        _ = try f.tree.text(div, "XX");
        const visits = f.visits();
        const layouts = f.doc().tree.layouts;
        try f.tree.insertBefore(body, div, before);
        f.inserted(body, div);
        try f.expectWhole();
        // The div and its text: no sibling read again.
        try testing.expectEqual(visits + 2, f.visits());
        // The div, its line, the body, the root.
        try testing.expect(f.doc().tree.layouts - layouts <= 4);
        try testing.expectEqual(@as(f64, if (before == 0) 1998 else 2003), (try f.rect(last)).y);
        f.tree.remove(div);
        f.removed(body, div);
        try f.expectWhole();
        try testing.expectEqual(visits + 2, f.visits());
        try testing.expectEqual(@as(f64, 1998), (try f.rect(last)).y);
        try testing.expectError(error.NoBox, f.rect(div));
    }
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a span inserted into a paragraph's inline content generates itself alone; one taken out frees its boxes" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", sized(test_tree.block(), 100, null));
    const a = try f.tree.text(p, "XX ");
    _ = try f.tree.text(p, "XX");
    for (0..200) |_| _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 2));
    try f.start();
    const full = f.layout.full_passes;
    const visits = f.visits();
    const span = try f.tree.create(.{ .kind = .element, .name = "span", .style = test_tree.inlineBox() });
    _ = try f.tree.text(span, "XXXXXXX");
    try f.tree.insertBefore(p, span, f.tree.at(p).children.items[1]);
    f.inserted(p, span);
    try f.expectWhole();
    try testing.expectEqual(visits + 2, f.visits());
    try testing.expectEqual(@as(f64, 20), (try f.rect(p)).height);
    f.tree.remove(span);
    f.removed(p, span);
    try f.expectWhole();
    try testing.expectEqual(visits + 2, f.visits());
    try testing.expectEqual(@as(f64, 10), (try f.rect(p)).height);
    try testing.expectEqual(full, f.layout.full_passes);
    _ = a;
}

test "an insertion or removal that changes a level's anonymous blocks generates the level again, correctly" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "div", sized(test_tree.block(), 100, null));
    _ = try f.tree.text(p, " ");
    const t = try f.tree.text(p, "XX");
    _ = try f.tree.text(p, " ");
    const q = try f.tree.element(body, "div", test_tree.block());
    const b1 = try f.tree.element(q, "div", sized(test_tree.block(), null, 3));
    _ = try f.tree.text(q, "\n  ");
    const b2 = try f.tree.element(q, "div", sized(test_tree.block(), null, 3));
    try f.start();
    const full = f.layout.full_passes;
    // A block into inline content: the inline runs are wrapped, the white
    // space beside the block dropped.
    const block = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 4) });
    try f.tree.insertBefore(p, block, t);
    f.inserted(p, block);
    try f.expectWhole();
    // Text into a level of blocks: an anonymous block around it, the white
    // space beside it in it.
    const text = try f.tree.create(.{ .kind = .text, .text = "YY", .has_style = false });
    try f.tree.insertBefore(q, text, b2);
    f.inserted(q, text);
    try f.expectWhole();
    // The block between two inline runs goes: they merge.
    f.tree.remove(block);
    f.removed(p, block);
    try f.expectWhole();
    // The last blocks go: the white space has boxes again.
    f.tree.remove(text);
    f.removed(q, text);
    try f.expectWhole();
    f.tree.remove(b1);
    f.removed(q, b1);
    try f.expectWhole();
    f.tree.remove(b2);
    f.removed(q, b2);
    try f.expectWhole();
    // An inline box that holds a block now (block-in-inline).
    const span = try f.tree.create(.{ .kind = .element, .name = "span", .style = test_tree.inlineBox() });
    const inner = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 4) });
    try f.tree.insertBefore(span, inner, 0);
    try f.tree.insertBefore(p, span, 0);
    f.inserted(p, span);
    try f.expectWhole();
    // A display: contents element's children are the level's.
    const contents = try f.tree.create(.{ .kind = .element, .name = "div", .style = test_tree.contents() });
    _ = try f.tree.text(contents, "ZZ");
    try f.tree.insertBefore(body, contents, q);
    f.inserted(body, contents);
    try f.expectWhole();
    f.tree.remove(contents);
    f.removed(body, contents);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a removed node freed by the read: its boxes still go - by the id kept, or its parent's level read again" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const a = try f.tree.element(body, "div", sized(test_tree.block(), null, 3));
    const contents = try f.tree.element(body, "div", test_tree.contents());
    _ = try f.tree.element(contents, "div", sized(test_tree.block(), null, 7));
    const c = try f.tree.element(body, "div", sized(test_tree.block(), null, 3));
    try f.start();
    const full = f.layout.full_passes;
    f.tree.remove(a);
    f.tree.free(a);
    f.removed(body, a);
    try f.expectWhole();
    f.tree.remove(contents);
    f.tree.free(contents);
    f.removed(body, contents);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 0), (try f.rect(c)).y);
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a display: contents element removed with no box regenerates the level it was generated into, found by that level's node - never by a box index another box has taken since" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const contents = try f.tree.element(body, "div", test_tree.contents());
    _ = try f.tree.text(contents, "A");
    _ = try f.tree.text(body, "XX");
    _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 4));
    try f.start();
    const full = f.layout.full_passes;
    // display: none now, and the body's box made again (a structural style
    // change) in the same batch: the new level never meets the element as
    // display: contents, and the slot the body's old box had is the new
    // level's anonymous block around "XX" (box_tree's free list hands out
    // the last slot freed first).
    f.tree.at(contents).style = test_tree.none();
    f.restyled(contents);
    f.tree.at(body).style.white_space_collapse = .preserve;
    f.restyled(body);
    try f.expectWhole();
    // Removed with no box of its own: the level its children were in is the
    // body's, whatever box holds it now.
    f.tree.remove(contents);
    f.removed(body, contents);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "children removed from a display: contents element made display: none in the same batch lose their boxes: its children's level is the one kept for it, not read from its children as they are now" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const contents = try f.tree.element(body, "div", test_tree.contents());
    const a = try f.tree.text(contents, "XX");
    const b = try f.tree.text(contents, "YY");
    _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 4));
    try f.start();
    const full = f.layout.full_passes;
    // Two changes to the body's level (its regeneration's path), then the
    // element hidden: no report's node has the texts among its children.
    f.tree.remove(a);
    f.removed(contents, a);
    f.tree.remove(b);
    f.removed(contents, b);
    f.tree.at(contents).style = test_tree.none();
    f.restyled(contents);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a node moved into an element generated again in the same batch keeps one box and its map entry: a box whose node has a newer one is never linked again" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const contents = try f.tree.element(body, "div", test_tree.contents());
    const moved = try f.tree.element(contents, "div", sized(test_tree.block(), null, 3));
    const host = try f.tree.element(body, "div", test_tree.block());
    try f.start();
    const full = f.layout.full_passes;
    // A new child of the host, read first: the host's level, generated again
    // from the source, gives the moved node (in the host by the read) a new
    // box while its last one still stands in the body's level.
    const fresh = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 5) });
    try f.tree.insertBefore(host, fresh, 0);
    f.inserted(host, fresh);
    // The host made again (a structural style change): the body's level,
    // whose reusable boxes include the moved node's last one.
    f.tree.at(host).style.position = .relative;
    f.restyled(host);
    // The move itself.
    f.tree.remove(moved);
    f.removed(contents, moved);
    try f.tree.insertBefore(host, moved, 0);
    f.inserted(host, moved);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "insertions and removals read together: a box whose node a later report moves is never an insertion's anchor" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const s = try f.tree.element(body, "div", sized(test_tree.block(), null, 3));
    const a = try f.tree.element(body, "div", sized(test_tree.block(), null, 5));
    try f.start();
    const full = f.layout.full_passes;
    // [s, a] -> append c: [s, a, c] -> move s before c: [a, s, c]; one read.
    const c = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 7) });
    try f.tree.insertBefore(body, c, 0);
    f.inserted(body, c);
    f.tree.remove(s);
    f.removed(body, s);
    try f.tree.insertBefore(body, s, c);
    f.inserted(body, s);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 8), (try f.rect(c)).y);
    try testing.expectEqual(full, f.layout.full_passes);
    _ = a;
}

test "a float's width change lays out its formatting context: the lines beside it move" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var container_style = sized(test_tree.block(), 200, null);
    container_style.overflow_x = .hidden;
    container_style.overflow_y = .hidden;
    const container = try f.tree.element(body, "div", container_style);
    var float_style = sized(test_tree.block(), 50, 30);
    float_style.float = .left;
    const float = try f.tree.element(container, "div", float_style);
    const p = try f.tree.element(container, "p", test_tree.block());
    const text = try f.tree.text(p, "XXXX XXXX XXXX");
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 50), (try f.rect(text)).x);
    f.tree.at(float).style.width = LayoutLength.fixed(80);
    f.restyled(float);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
    try testing.expectEqual(@as(f64, 80), (try f.rect(text)).x);
}

test "a block beside a float that starts a formatting context of its own narrows to the band beside the float (CSS 2 9.5)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var container_style = sized(test_tree.block(), 200, null);
    container_style.overflow_x = .hidden;
    container_style.overflow_y = .hidden;
    const container = try f.tree.element(body, "div", container_style);
    var float_style = sized(test_tree.block(), 50, 30);
    float_style.float = .left;
    _ = try f.tree.element(container, "div", float_style);
    const beside = try f.tree.element(container, "div", sized(test_tree.block(), null, 10));
    try f.start();
    try testing.expectEqual(@as(f64, 200), (try f.rect(beside)).width);
    f.tree.at(beside).style.overflow_x = .hidden;
    f.tree.at(beside).style.overflow_y = .hidden;
    f.restyled(beside);
    try f.expectWhole();
    const rect = try f.rect(beside);
    try testing.expectEqual(@as(f64, 50), rect.x);
    try testing.expectEqual(@as(f64, 150), rect.width);
}

test "display: none to block generates the element's boxes; back to none frees them" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const hidden = try f.tree.element(body, "div", sized(test_tree.none(), null, 10));
    const inner = try f.tree.element(hidden, "span", test_tree.inlineBox());
    _ = try f.tree.text(inner, "XX");
    const after = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 0), (try f.rect(after)).y);
    f.tree.at(hidden).style = sized(test_tree.block(), null, 10);
    f.restyled(hidden);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 10), (try f.rect(after)).y);
    f.tree.at(hidden).style = sized(test_tree.none(), null, 10);
    f.restyled(hidden);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 0), (try f.rect(after)).y);
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a block inserted into an inline box makes it a block-in-inline and wraps its parent's inline runs" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    _ = try f.tree.text(p, "XX ");
    const span = try f.tree.element(p, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "YY");
    _ = try f.tree.text(p, " ZZ");
    try f.start();
    const full = f.layout.full_passes;
    const block = try f.tree.create(.{ .kind = .element, .name = "div", .style = sized(test_tree.block(), null, 10) });
    try f.tree.insertBefore(span, block, 0);
    f.mutated(span, .tree);
    try f.expectWhole();
    // And out again.
    f.tree.remove(block);
    f.mutated(span, .tree);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a display: contents element's children are its parent's: a change to them regenerates that level" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const contents = try f.tree.element(body, "div", test_tree.contents());
    const a = try f.tree.element(contents, "div", sized(test_tree.block(), null, 10));
    const text = try f.tree.text(contents, "XX");
    try f.start();
    const full = f.layout.full_passes;
    f.tree.at(text).text = "";
    f.mutated(text, .text);
    try f.expectWhole();
    f.tree.at(text).text = "XXX";
    f.mutated(text, .text);
    try f.expectWhole();
    f.tree.remove(a);
    f.mutated(contents, .tree);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "an absolutely positioned box follows its containing block; a fixed one stays where the viewport puts it" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const top = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    var cb_style = sized(test_tree.block(), null, 50);
    cb_style.position = .relative;
    const cb = try f.tree.element(body, "div", cb_style);
    var abs_style = sized(test_tree.block(), 10, 10);
    abs_style.position = .absolute;
    abs_style.inset[2] = LayoutLength.fixed(0);
    abs_style.inset[3] = LayoutLength.fixed(5);
    const abs = try f.tree.element(cb, "div", abs_style);
    var fixed_style = sized(test_tree.block(), 10, 10);
    fixed_style.position = .fixed;
    fixed_style.inset[0] = LayoutLength.fixed(100);
    const fixed = try f.tree.element(cb, "div", fixed_style);
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 50), (try f.rect(abs)).y);
    f.tree.at(top).style.height = LayoutLength.fixed(30);
    f.restyled(top);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 70), (try f.rect(abs)).y);
    try testing.expectEqual(@as(f64, 100), (try f.rect(fixed)).y);
    f.tree.at(cb).style.height = LayoutLength.fixed(80);
    f.restyled(cb);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 100), (try f.rect(abs)).y);
    try testing.expectEqual(full, f.layout.full_passes);
}

test "an inline-block's text change reaches its shrink-to-fit width, and the line it sits on" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    const button = try f.tree.element(p, "a", test_tree.inlineBlock());
    const inner = try f.tree.element(button, "div", test_tree.block());
    const label = try f.tree.text(inner, "XX");
    const after = try f.tree.text(p, " YY");
    try f.start();
    const full = f.layout.full_passes;
    try testing.expectEqual(@as(f64, 20), (try f.rect(button)).width);
    f.tree.at(label).text = "XXXX";
    f.mutated(label, .text);
    try f.expectWhole();
    try testing.expectEqual(@as(f64, 40), (try f.rect(button)).width);
    try testing.expectEqual(@as(f64, 40), (try f.rect(after)).x);
    try testing.expectEqual(full, f.layout.full_passes);
}

test "a change nothing reported (the tree's version moved alone) lays out the whole document; a document-wide one too" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const div = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    try f.start();
    const full = f.layout.full_passes;
    f.tree.at(div).style.height = LayoutLength.fixed(20);
    f.tree.touch();
    try testing.expectEqual(@as(f64, 20), (try f.rect(div)).height);
    try testing.expectEqual(full + 1, f.layout.full_passes);
    f.tree.at(div).style.height = LayoutLength.fixed(30);
    f.tree.touchDocument();
    f.restyled(div);
    try testing.expectEqual(@as(f64, 30), (try f.rect(div)).height);
    try testing.expectEqual(full + 2, f.layout.full_passes);
}

test "a pseudo-element's content change lays out its line; one that appears generates its box" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    const before = try f.tree.pseudo(p, .before, "> ", test_tree.inlineBox());
    _ = try f.tree.text(p, "XX");
    try f.start();
    const full = f.layout.full_passes;
    f.tree.at(before).text = ">>> ";
    f.restyled(p);
    try f.expectWhole();
    f.tree.at(before).text = "";
    f.restyled(p);
    try f.expectWhole();
    f.tree.at(before).text = "> ";
    f.restyled(p);
    try f.expectWhole();
    try testing.expectEqual(full, f.layout.full_passes);
}

test "compacting the fragment list leaves no box pointing past its end: a box with no fragments keeps no place in it" {
    var tree: root.box_tree.Tree = .{};
    defer tree.deinit(testing.allocator);
    const text: root.box_tree.Box = .{ .node = .none, .node_kind = .text, .kind = .text, .style = undefined };
    const long = try tree.add(testing.allocator, text);
    const gone = try tree.add(testing.allocator, text);
    // A text on 1,100 lines, then one after it on 2 that has none now (its
    // text emptied), then the first on one line: 1,099 slots of garbage.
    _ = try tree.reserveFragments(testing.allocator, long, 1100);
    _ = try tree.reserveFragments(testing.allocator, gone, 2);
    _ = try tree.reserveFragments(testing.allocator, gone, 0);
    _ = try tree.reserveFragments(testing.allocator, long, 1);
    try tree.compactFragments(testing.allocator);
    try testing.expectEqual(@as(usize, 1), tree.fragments.items.len);
    try testing.expectEqual(@as(usize, 1), tree.fragmentsOf(tree.get(long)).len);
    try testing.expectEqual(@as(usize, 0), tree.fragmentsOf(tree.get(gone)).len);
    try testing.expectEqual(@as(usize, 0), (try tree.reserveFragments(testing.allocator, gone, 0)).len);
}

test "Debug builds check every incremental layout against the whole document's" {
    var f = try Fixture.init();
    defer f.deinit();
    f.layout.verify_incremental = true;
    _, const body = try test_tree.page(&f.tree);
    const text = try f.tree.text(body, "XX");
    try f.start();
    f.tree.at(text).text = "XXXX";
    f.mutated(text, .text);
    _ = try f.rect(text);
    try testing.expectEqual(@as(u64, 1), f.layout.verifications);
}

// ---------------------------------------------------------------------------
// The fuzz: random trees, random reported mutations, reads between them.
// ---------------------------------------------------------------------------

const Fuzz = struct {
    f: *Fixture,
    rand: std.Random,
    /// The live elements and texts (not the html and body), by id.
    elements: std.ArrayList(u64) = .empty,
    texts: std.ArrayList(u64) = .empty,
    pseudos: std.ArrayList(u64) = .empty,
    body: u64,
    /// The generator's version: a seed that once differed replays under the
    /// version it was found with (1: no pseudo-elements, no quirks, the
    /// first properties; 2: the rest of the properties, pseudo-elements,
    /// quirks; 3: insertions and removals reported with the child, comments,
    /// subtrees built before their insertion, removed nodes freed; 4: an
    /// element inserted under a connected parent is also reported `.style`,
    /// as Crane's style invalidation reports it - style/invalidation.zig
    /// markInserted: its new place may restyle it, which nothing else
    /// reports when it moved out of the element whose `.inherited` change
    /// reached it).
    version: u8 = 2,
    /// An element inserted or moved under a connected parent is also
    /// reported `.style` (`insertedStyle`), whatever the version: the random
    /// rounds of version 2 since GitHub #606 (version 4 always). Off for a
    /// replay of a seed found without it, which keeps its exact reports.
    inserted_style: bool = false,

    const words = [_][]const u8{ "X", "XX", "XXX XX", "X X X X", "XXXXXXXXXXXX", " ", "  X  ", "" };

    fn deinit(self: *Fuzz) void {
        self.elements.deinit(testing.allocator);
        self.texts.deinit(testing.allocator);
        self.pseudos.deinit(testing.allocator);
    }

    fn style(self: *Fuzz) LayoutStyle {
        const r = self.rand;
        var s = switch (r.uintLessThan(u8, 10)) {
            0, 1, 2, 3 => test_tree.block(),
            4, 5 => test_tree.inlineBox(),
            6 => test_tree.inlineBlock(),
            7 => test_tree.contents(),
            8 => test_tree.none(),
            else => test_tree.block(),
        };
        if (r.uintLessThan(u8, 3) == 0) s.width = LayoutLength.fixed(@floatFromInt(20 + r.uintLessThan(u32, 200)));
        if (r.uintLessThan(u8, 4) == 0) s.height = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 40)));
        if (r.uintLessThan(u8, 4) == 0) {
            for (0..4) |side| s.margin[side] = LayoutLength.fixed(@floatFromInt(@as(i32, @intCast(r.uintLessThan(u32, 12))) - 3));
        }
        if (r.uintLessThan(u8, 5) == 0) {
            for (0..4) |side| s.padding[side] = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 4)));
        }
        if (r.uintLessThan(u8, 6) == 0) s.border = .{ 1, 1, 1, 1 };
        if (r.uintLessThan(u8, 10) == 0) s.float = if (r.boolean()) .left else .right;
        if (r.uintLessThan(u8, 12) == 0) {
            s.position = if (r.uintLessThan(u8, 3) == 0) .fixed else .absolute;
            s.inset[0] = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 50)));
            s.inset[3] = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 50)));
        } else if (r.uintLessThan(u8, 10) == 0) {
            s.position = .relative;
        }
        if (r.uintLessThan(u8, 10) == 0) {
            s.overflow_x = .hidden;
            s.overflow_y = .hidden;
        }
        if (r.uintLessThan(u8, 8) == 0) s.font_size = @floatFromInt(8 + r.uintLessThan(u32, 10));
        if (r.uintLessThan(u8, 12) == 0) s.white_space_collapse = .preserve;
        if (r.uintLessThan(u8, 10) == 0) s.text_align = .center;
        if (self.version < 2) return s;
        if (r.uintLessThan(u8, 12) == 0) s.width = LayoutLength.percentage(@floatFromInt(10 + r.uintLessThan(u32, 90)));
        if (r.uintLessThan(u8, 14) == 0) s.height = LayoutLength.percentage(@floatFromInt(10 + r.uintLessThan(u32, 90)));
        if (r.uintLessThan(u8, 14) == 0) s.min_height = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 30)));
        if (r.uintLessThan(u8, 14) == 0) s.max_width = LayoutLength.fixed(@floatFromInt(20 + r.uintLessThan(u32, 100)));
        if (r.uintLessThan(u8, 10) == 0) s.box_sizing = .border_box;
        if (r.uintLessThan(u8, 14) == 0) s.line_height = .{ .kind = .number, .value = 1.5 };
        if (r.uintLessThan(u8, 14) == 0) s.text_indent = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 20)));
        if (r.uintLessThan(u8, 14) == 0) s.vertical_align = .{ .kind = if (r.boolean()) .middle else .sub };
        if (r.uintLessThan(u8, 16) == 0) s.aspect_ratio = 2;
        if (r.uintLessThan(u8, 16) == 0) s.margin_trim_block_start = true;
        if (r.uintLessThan(u8, 16) == 0) s.clear = .both;
        if (r.uintLessThan(u8, 16) == 0) s.direction = .rtl;
        if (r.uintLessThan(u8, 20) == 0) s.size_containment = .size;
        return s;
    }

    /// A pseudo-element box (::before first, ::after last, as Crane lists
    /// them) under a random element now and then.
    fn addPseudo(self: *Fuzz, parent: u64) !void {
        const r = self.rand;
        const kind: platform.LayoutNodeKind = if (r.boolean()) .before else .after;
        // One of each kind at most, as an element has.
        for (self.f.tree.at(parent).children.items) |child| if (self.f.tree.at(child).kind == kind) return;
        var pseudo_style = if (r.boolean()) test_tree.inlineBox() else test_tree.inlineBlock();
        if (r.uintLessThan(u8, 4) == 0) pseudo_style.width = LayoutLength.fixed(@floatFromInt(r.uintLessThan(u32, 30)));
        const id = try self.f.tree.create(.{ .kind = kind, .text = self.word(), .style = pseudo_style });
        const children = self.f.tree.at(parent).children.items;
        const before: u64 = if (kind == .before and children.len > 0) children[0] else 0;
        try self.f.tree.insertBefore(parent, id, before);
        try self.pseudos.append(testing.allocator, id);
    }

    /// Where a child inserted into `parent` before `before` (0: last)
    /// goes as Crane's source lists an element's children: after its
    /// ::before, before its ::after (a tree that lists them elsewhere is
    /// one Crane never reads).
    fn slot(self: *Fuzz, parent: u64, before: u64) u64 {
        const tree = &self.f.tree;
        const children = tree.at(parent).children.items;
        var at = before;
        if (at != 0) {
            var i = std.mem.indexOfScalar(u64, children, at).?;
            while (i < children.len and tree.at(children[i]).kind == .before) i += 1;
            at = if (i < children.len) children[i] else 0;
        }
        if (at == 0 and children.len > 0 and tree.at(children[children.len - 1]).kind == .after) at = children[children.len - 1];
        return at;
    }

    fn word(self: *Fuzz) []const u8 {
        return words[self.rand.uintLessThan(usize, words.len)];
    }

    /// A container element for a new child: the body or a live element.
    fn container(self: *Fuzz) u64 {
        if (self.elements.items.len == 0 or self.rand.uintLessThan(u8, 4) == 0) return self.body;
        return self.elements.items[self.rand.uintLessThan(usize, self.elements.items.len)];
    }

    fn addElement(self: *Fuzz, parent: u64) !u64 {
        const tree = &self.f.tree;
        const id = try tree.element(parent, "div", self.style());
        try self.elements.append(testing.allocator, id);
        return id;
    }

    fn addText(self: *Fuzz, parent: u64) !u64 {
        const id = try self.f.tree.text(parent, self.word());
        try self.texts.append(testing.allocator, id);
        return id;
    }

    fn build(self: *Fuzz, count: usize) !void {
        for (0..count) |_| {
            const parent = self.container();
            if (self.rand.uintLessThan(u8, 3) == 0) {
                _ = try self.addText(parent);
            } else {
                _ = try self.addElement(parent);
            }
        }
        if (self.version >= 2) for (0..count / 8) |_| {
            if (self.elements.items.len == 0) break;
            try self.addPseudo(self.elements.items[self.rand.uintLessThan(usize, self.elements.items.len)]);
        };
    }

    /// Whether `node` is `ancestor` or under it.
    fn inside(self: *Fuzz, node: u64, ancestor: u64) bool {
        var at = node;
        while (at != 0) : (at = self.f.tree.at(at).parent) {
            if (at == ancestor) return true;
        }
        return false;
    }

    fn connected(self: *Fuzz, node: u64) bool {
        return self.inside(node, TestTree.document.id);
    }

    fn mutate(self: *Fuzz) !void {
        const f = self.f;
        const r = self.rand;
        switch (r.uintLessThan(u8, if (self.version >= 2) 7 else 6)) {
            // A pseudo-element's content or style: its element's style
            // report (Crane invalidates an element's pseudo-elements with it).
            6 => {
                if (self.pseudos.items.len == 0) return;
                const pseudo = self.pseudos.items[r.uintLessThan(usize, self.pseudos.items.len)];
                const owner = f.tree.at(pseudo).parent;
                if (owner == 0) return;
                if (r.boolean()) {
                    f.tree.at(pseudo).text = self.word();
                } else {
                    f.tree.at(pseudo).style.font_size = @floatFromInt(8 + r.uintLessThan(u32, 10));
                }
                f.restyled(owner);
            },
            // A text's data.
            0 => {
                if (self.texts.items.len == 0) return;
                const text = self.texts.items[r.uintLessThan(usize, self.texts.items.len)];
                f.tree.at(text).text = self.word();
                f.mutated(text, .text);
            },
            // An element's style, its children's inherited ones with it now
            // and then (an `.inherited` report).
            1, 2 => {
                if (self.elements.items.len == 0) return;
                const element = self.elements.items[r.uintLessThan(usize, self.elements.items.len)];
                const was = f.tree.at(element).style;
                f.tree.at(element).style = self.style();
                const now = f.tree.at(element).style;
                f.note("({s}/{s}/{s} {s} {s} -> {s}/{s}/{s} {s} {s}) ", .{ @tagName(was.display.box), @tagName(was.display.outer), @tagName(was.display.inner), @tagName(was.position), @tagName(was.float), @tagName(now.display.box), @tagName(now.display.outer), @tagName(now.display.inner), @tagName(now.position), @tagName(now.float) });
                f.restyled(element);
                if (r.boolean()) {
                    for (f.tree.at(element).children.items) |child| {
                        if (f.tree.at(child).kind != .element) continue;
                        if (r.boolean()) f.tree.at(child).style.font_size = f.tree.at(element).style.font_size;
                    }
                    f.note("inherited {d}; ", .{element});
                    f.layout.invalidate(TestTree.document, .{ .id = element }, .inherited, .none);
                }
            },
            // An element or a text inserted.
            3 => {
                const parent = self.container();
                const children = f.tree.at(parent).children.items;
                const before: u64 = if (children.len == 0 or r.boolean()) 0 else children[r.uintLessThan(usize, children.len)];
                const node = if (self.version >= 3 and r.uintLessThan(u8, 10) == 0)
                    // A comment: a node that makes no box.
                    try f.tree.create(.{ .kind = .none, .has_style = false })
                else if (r.uintLessThan(u8, 3) == 0) blk: {
                    const id = try f.tree.create(.{ .kind = .text, .text = self.word(), .has_style = false });
                    try self.texts.append(testing.allocator, id);
                    break :blk id;
                } else blk: {
                    const id = try f.tree.create(.{ .kind = .element, .name = "div", .style = self.style() });
                    try self.elements.append(testing.allocator, id);
                    // Now and then with children of its own, made before it
                    // is inserted (their reports before its own).
                    if (self.version >= 3 and r.uintLessThan(u8, 3) == 0) {
                        for (0..1 + r.uintLessThan(usize, 3)) |_| {
                            const inner = if (r.boolean()) try self.addText(id) else try self.addElement(id);
                            f.inserted(id, inner);
                        }
                    }
                    break :blk id;
                };
                try f.tree.insertBefore(parent, node, self.slot(parent, before));
                if (self.version < 3) {
                    f.mutated(parent, .tree);
                    return self.insertedStyle(parent, node);
                }
                f.inserted(parent, node);
                self.insertedStyle(parent, node);
            },
            // A node removed.
            4 => {
                const pool = if (r.boolean()) self.elements.items else self.texts.items;
                if (pool.len == 0) return;
                const node = pool[r.uintLessThan(usize, pool.len)];
                const parent = f.tree.at(node).parent;
                if (parent == 0) return;
                f.tree.remove(node);
                if (self.version < 3) return f.mutated(parent, .tree);
                f.removed(parent, node);
                // Freed before the read now and then: its id names nothing
                // when the report is read.
                if (r.uintLessThan(u8, 4) == 0) {
                    f.note("free {d}; ", .{node});
                    self.forget(node);
                    f.tree.free(node);
                }
            },
            // A connected node moved elsewhere (never into itself).
            else => {
                if (self.elements.items.len == 0) return;
                const node = self.elements.items[r.uintLessThan(usize, self.elements.items.len)];
                const old_parent = f.tree.at(node).parent;
                if (old_parent == 0) return;
                const parent = self.container();
                if (self.inside(parent, node)) return;
                f.tree.remove(node);
                if (self.version >= 3) f.removed(old_parent, node);
                try f.tree.insertBefore(parent, node, self.slot(parent, 0));
                if (self.version >= 3) {
                    f.inserted(parent, node);
                    return self.insertedStyle(parent, node);
                }
                f.mutated(old_parent, .tree);
                f.mutated(parent, .tree);
                self.insertedStyle(parent, node);
            },
        }
    }

    /// Version 4: an element inserted under a connected parent, reported
    /// `.style` as well, as Crane's style invalidation does (markInserted).
    fn insertedStyle(self: *Fuzz, parent: u64, node: u64) void {
        if (self.version < 4 and !self.inserted_style) return;
        if (self.f.tree.at(node).kind != .element or !self.connected(parent)) return;
        self.f.restyled(node);
    }

    /// Drop `node`'s subtree from the pools: it is freed.
    fn forget(self: *Fuzz, node: u64) void {
        for ([_]*std.ArrayList(u64){ &self.elements, &self.texts, &self.pseudos }) |pool| {
            if (std.mem.indexOfScalar(u64, pool.items, node)) |i| _ = pool.swapRemove(i);
        }
        for (self.f.tree.at(node).children.items) |child| self.forget(child);
    }

    /// A read of a random node's box, whatever it answers.
    fn read(self: *Fuzz) !void {
        const pool = if (self.rand.boolean() or self.texts.items.len == 0) self.elements.items else self.texts.items;
        if (pool.len == 0) return;
        const node = pool[self.rand.uintLessThan(usize, pool.len)];
        _ = self.f.layout.layoutBox(TestTree.document, .{ .id = node });
    }
};

/// One fuzz round from `seed`: a random tree, then 30 times one to three
/// random reported mutations and a read, each compared with a whole layout.
fn fuzzRound(seed: u64, version: u8) !void {
    return fuzzRoundModel(seed, version, false);
}

/// `fuzzRound`, with an inserted or moved element reported `.style` too
/// (`Fuzz.inserted_style`) when `inserted_style`.
fn fuzzRoundModel(seed: u64, version: u8, inserted_style: bool) !void {
    var prng = std.Random.DefaultPrng.init(seed);
    const rand = prng.random();
    var f = try Fixture.init();
    defer f.deinit();
    if (version >= 2 and rand.uintLessThan(u8, 4) == 0) f.tree.quirks = .quirks;
    _, const body = try test_tree.page(&f.tree);
    var fuzz: Fuzz = .{ .f = &f, .rand = rand, .body = body, .version = version, .inserted_style = inserted_style };
    defer fuzz.deinit();
    try fuzz.build(10 + rand.uintLessThan(usize, 50));
    try f.start();
    // Compacted whenever half the fragment list is garbage: thirty steps
    // never reach the 1,024 slots a page's does.
    f.doc().tree.compact_at = 1;
    for (0..30) |_| {
        for (0..1 + rand.uintLessThan(usize, 3)) |_| try fuzz.mutate();
        try fuzz.read();
        f.note("read | ", .{});
        f.expectWhole() catch |err| {
            std.debug.print("fuzz round seed 0x{x}, version {d}{s}\n", .{ seed, version, if (inserted_style and version < 4) " (an inserted element restyled)" else "" });
            return err;
        };
    }
}

test "fuzz: random mutations, each reported, then reads: every incremental layout equals the whole document's" {
    var prng = std.Random.DefaultPrng.init(testing.random_seed);
    // An inserted or moved element restyled, as Crane's style invalidation
    // reports it (markInserted): without it, a child moved out of the element
    // whose .inherited change reached it was a stale style Crane never
    // produces (GitHub #606; seed 0x946b36fdf9752650).
    for (0..60) |_| try fuzzRoundModel(prng.random().int(u64), 2, true);
}

test "fuzz (version 4): insertions and removals reported with the child - every kind at every position, comments, subtrees built before their insertion, removed nodes freed before the read, an inserted element restyled" {
    var prng = std.Random.DefaultPrng.init(testing.random_seed ^ 0x584);
    for (0..60) |_| try fuzzRound(prng.random().int(u64), 4);
}

test "fuzz rounds that once differed: a float that is a block now, display: contents to none, a chain under a float's context root" {
    try fuzzRound(0x58f4c3f8bfa1a969, 1);
    try fuzzRound(0x9102210b53287098, 1);
    try fuzzRound(0xbf424132963fe08d, 1);
}

test "fuzz rounds that once differed (version 2): a positioned box kept from a pass before placed ahead of the positioned box it is in now; an atomic inline restyled in place and the line it sits on" {
    try fuzzRound(0x96cc261f68985856, 2);
    try fuzzRound(0xb47a78f2ec492cac, 2);
}

test "fuzz rounds that once differed (version 3): a display: contents element made a box by a report before its removal's, in the level it was moved to" {
    try fuzzRound(0x4ce800fa0c6ee957, 3);
}

test "fuzz rounds that once differed (version 3): a Text node taken out of a display: contents parent made display: none in the same batch" {
    try fuzzRound(0xf7202e154e42f366, 3);
}

test "fuzz rounds that once differed (version 3): a child taken out of an element whose box another report had made again elsewhere" {
    try fuzzRound(0x9e6286c18594cb0d, 3);
}

test "fuzz rounds that once differed (version 3): a display: contents child taken out of a display: contents parent that had moved out of the document" {
    try fuzzRound(0xcafb8a82d23443ed, 3);
    try fuzzRound(0xafcea5b8636dbead, 3);
    try fuzzRound(0x1912dc1126d3c5b2, 3);
    try fuzzRound(0x318d44cea7d7f222, 3);
}

test "fuzz rounds that once differed (version 3): a child with no box moved from one element to another, in a batch that restyles detached elements" {
    try fuzzRound(0x22ce696a284c6eb7, 3);
}

test "fuzz rounds that once differed (version 3): a child freed after its removal and another moved into the same parent, read in one batch" {
    try fuzzRound(0x816c7ddf730b2d9f, 3);
}

test "fuzz rounds that once differed (version 3): two children moved in one batch, one into an element that had been display: contents" {
    try fuzzRound(0x13b4a836756c519b, 3);
}

test "fuzz rounds that once differed (version 3), on the regeneration path too: a display: contents element made display: none in the batch a child of it moved out" {
    try fuzzRound(0xf49239654e15d506, 3);
    try fuzzRound(0x845d3186b8e1b069, 3);
}

test "fuzz rounds that once differed (version 3), on the regeneration path too: a node moved into an element made again, its last box still in a display: contents sibling's level" {
    try fuzzRound(0x1580fa72d30704e1, 3);
}

test "fuzz rounds that differed only without the inserted element's style report: a node moved out of the element whose .inherited change reached it" {
    try fuzzRoundModel(0x946b36fdf9752650, 2, true);
    try fuzzRound(0x946b36fdf9752650, 4);
    try fuzzRound(0x870029610bb44bb, 4);
    try fuzzRound(0x65ef452a382ebdb5, 4);
}
