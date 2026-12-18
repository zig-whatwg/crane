//! A layout pass is one extent of reads (GitHub #586): the renderer calls
//! its source's beginPass before a pass's first read and endPass after its
//! last, so Crane's source serves the pass from one prepared style reader
//! (dom.layout_source). A read the kept layout answers - nothing reported,
//! the revision unchanged - is no pass: it calls neither, and reads nothing.
//! A source without the hooks (they are optional) is read as before.

const std = @import("std");
const platform = @import("platform");
const root = @import("root.zig");
const test_tree = @import("test_tree.zig");

const testing = std.testing;
const TestTree = test_tree.TestTree;
const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;

/// The test tree's source with the pass hooks, counting the passes and the
/// style reads made outside one.
const Counting = struct {
    tree: TestTree,
    inner: platform.LayoutSource = undefined,
    depth: u32 = 0,
    begins: u32 = 0,
    ends: u32 = 0,
    reads: u32 = 0,
    outside: u32 = 0,

    fn source(self: *Counting) platform.LayoutSource {
        self.inner = self.tree.source();
        var s = self.inner;
        s.style = style;
        s.beginPass = begin;
        s.endPass = end;
        return s;
    }

    fn of(context: ?*anyopaque) *Counting {
        const tree: *TestTree = @ptrCast(@alignCast(context.?));
        return @fieldParentPtr("tree", tree);
    }

    fn style(context: ?*anyopaque, node: LayoutNode, out: *LayoutStyle) callconv(.c) bool {
        const self = of(context);
        self.reads += 1;
        if (self.depth == 0) self.outside += 1;
        return self.inner.style(context, node, out);
    }

    fn begin(context: ?*anyopaque, document: LayoutNode) callconv(.c) void {
        const self = of(context);
        std.testing.expectEqual(TestTree.document.id, document.id) catch @panic("beginPass for another document");
        self.depth += 1;
        self.begins += 1;
    }

    fn end(context: ?*anyopaque, document: LayoutNode) callconv(.c) void {
        const self = of(context);
        std.testing.expectEqual(TestTree.document.id, document.id) catch @panic("endPass for another document");
        if (self.depth == 0) @panic("endPass with no pass begun");
        self.depth -= 1;
        self.ends += 1;
    }
};

test "a renderer calls the source's beginPass and endPass around each layout pass, and neither for a read with nothing to lay out" {
    var c: Counting = .{ .tree = try TestTree.init(testing.allocator) };
    defer c.tree.deinit();
    var layout: root.Layout = .init(testing.allocator);
    defer layout.deinit();
    // Its whole-layout verification is a second layout inside the same pass.
    layout.verify_incremental = true;
    _, const body = try test_tree.page(&c.tree);
    var rows: [20]u64 = undefined;
    for (&rows) |*row| {
        row.* = try c.tree.element(body, "div", test_tree.block());
        _ = try c.tree.text(row.*, "XX");
    }
    layout.setSource(c.source());
    // The first read lays out the whole document: one pass.
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
    try testing.expectEqual(@as(u32, 1), c.begins);
    try testing.expectEqual(@as(u32, 1), c.ends);
    try testing.expect(c.reads > 20);
    // Nothing changed: the kept layout answers, with no pass and no read.
    const reads = c.reads;
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
    try testing.expectEqual(@as(u32, 1), c.begins);
    try testing.expectEqual(reads, c.reads);
    // A reported restyle: an incremental pass (and, in Debug, its
    // verification's whole layout), one pass.
    c.tree.touch();
    layout.invalidate(TestTree.document, .{ .id = rows[7] }, .style, .none);
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
    try testing.expectEqual(@as(u32, 2), c.begins);
    try testing.expectEqual(@as(u32, 2), c.ends);
    // A document-wide change: a whole layout, one pass.
    c.tree.touchDocument();
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
    try testing.expectEqual(@as(u32, 3), c.begins);
    try testing.expectEqual(@as(u32, 3), c.ends);
    // Every read was inside a pass.
    try testing.expectEqual(@as(u32, 0), c.depth);
    try testing.expectEqual(@as(u32, 0), c.outside);
}

test "a source without the pass hooks is read as before" {
    var tree = try TestTree.init(testing.allocator);
    defer tree.deinit();
    var layout: root.Layout = .init(testing.allocator);
    defer layout.deinit();
    _, const body = try test_tree.page(&tree);
    _ = try tree.text(try tree.element(body, "div", test_tree.block()), "XX");
    const s = tree.source();
    try testing.expect(s.beginPass == null and s.endPass == null);
    layout.setSource(s);
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
    tree.touchDocument();
    _ = layout.ensure(TestTree.document) orelse return error.NoLayout;
}
