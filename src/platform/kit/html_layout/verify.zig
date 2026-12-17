//! The incremental layout's check (GitHub #547; [ruling geo6-1] condition
//! 2): a box tree updated in place against a whole-document layout of the
//! same input, box by box - the boxes generated, their styles, their
//! absolute geometry, their fragments and their overflow, and what the tree
//! keeps beside them (each node's box, its live boxes and styles, so a box
//! or a style an update forgot to free shows as well as a stale one).
//! Debug builds run it after every incremental layout (root.zig `check`);
//! its bugs are stale geometry, which is worse than slow geometry.

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const style_mod = @import("style.zig");
const fragments = @import("fragments.zig");

const Tree = box_tree.Tree;
const Index = box_tree.Index;

/// What two layouts may differ by: arithmetic in another order.
const tolerance = 1e-6;

/// Where `differs` found its difference: the boxes of each tree.
pub const At = struct { incremental: Index = box_tree.none, whole: Index = box_tree.none };

/// The first difference between `incremental` and `whole`, described in
/// `buffer`; null when they are the same layout.
pub fn differs(incremental: *Tree, whole: *Tree, buffer: []u8) ?[]const u8 {
    var at: At = .{};
    return differsAt(incremental, whole, buffer, &at);
}

/// `differs`, and where (`at`).
pub fn differsAt(incremental: *Tree, whole: *Tree, buffer: []u8, at: *At) ?[]const u8 {
    var check: Check = .{ .a = incremental, .b = whole, .buffer = buffer, .at = at };
    if (incremental.root == box_tree.none or whole.root == box_tree.none) {
        if (incremental.root != whole.root) return check.say("one tree has a root box, the other none ({d} vs {d})", .{ incremental.root, whole.root });
        return null;
    }
    if (check.box(incremental.root, whole.root)) |difference| return difference;
    if (incremental.liveCount() != whole.liveCount()) return check.say("{d} live boxes, the whole layout {d} (a box left unlinked or unfreed)", .{ incremental.liveCount(), whole.liveCount() });
    if (incremental.by_node.count() != whole.by_node.count()) return check.say("{d} nodes with a box, the whole layout {d}", .{ incremental.by_node.count(), whole.by_node.count() });
    if (incremental.styles.count() != whole.styles.count()) return check.say("{d} distinct styles kept, the whole layout {d} (a style reference not released)", .{ incremental.styles.count(), whole.styles.count() });
    if (incremental.positioned.count() != whole.positioned.count()) return check.say("{d} positioned boxes, the whole layout {d}", .{ incremental.positioned.count(), whole.positioned.count() });
    return null;
}

const Check = struct {
    a: *Tree,
    b: *Tree,
    buffer: []u8,
    at: *At,

    fn say(self: *Check, comptime format: []const u8, args: anytype) []const u8 {
        return std.fmt.bufPrint(self.buffer, format, args) catch self.buffer;
    }

    fn near(x: f64, y: f64) bool {
        if (std.math.isNan(x) or std.math.isNan(y)) return std.math.isNan(x) and std.math.isNan(y);
        return @abs(x - y) <= tolerance;
    }

    fn box(self: *Check, ia: Index, ib: Index) ?[]const u8 {
        self.at.* = .{ .incremental = ia, .whole = ib };
        const a = self.a.get(ia);
        const b = self.b.get(ib);
        const node = b.node.id;
        if (a.node.id != b.node.id or a.node_kind != b.node_kind)
            return self.say("box of node {d} where the whole layout has node {d}", .{ a.node.id, b.node.id });
        if (a.kind != b.kind or a.replaced != b.replaced or a.out_of_flow != b.out_of_flow or a.html_role != b.html_role)
            return self.say("node {d}: kind {s}/{s}/{s}, the whole layout {s}/{s}/{s}", .{ node, @tagName(a.kind), @tagName(a.replaced), @tagName(a.out_of_flow), @tagName(b.kind), @tagName(b.replaced), @tagName(b.out_of_flow) });
        if (!style_mod.sameStyle(a.style, b.style)) return self.say("node {d}: a stale style", .{node});
        if (a.node.id != 0) {
            if (self.a.of(a.node) != ia) return self.say("node {d}: its box is not the one the node maps to", .{node});
        }
        const ax, const ay = self.a.absolute(ia);
        const bx, const by = self.b.absolute(ib);
        if (!near(ax, bx) or !near(ay, by) or !near(a.width, b.width) or !near(a.height, b.height))
            return self.say("node {d} ({s}): box {d},{d} {d}x{d}, the whole layout {d},{d} {d}x{d}", .{ node, @tagName(a.kind), ax, ay, a.width, a.height, bx, by, b.width, b.height });
        for (0..4) |side| {
            if (!near(a.margin[side], b.margin[side]) or !near(a.padding[side], b.padding[side]))
                return self.say("node {d}: margin or padding side {d}: {d}/{d}, the whole layout {d}/{d}", .{ node, side, a.margin[side], a.padding[side], b.margin[side], b.padding[side] });
        }
        if (!near(a.baseline, b.baseline)) return self.say("node {d}: baseline {d}, the whole layout {d}", .{ node, a.baseline, b.baseline });
        // What a box's layout gave its parent - kept for the next layout of
        // the parent (box_tree.Cache): stale, it moves the parent later.
        if (a.flags.laid_out and b.flags.laid_out) {
            const ra = a.result();
            const rb = b.result();
            if (!near(ra.top.positive, rb.top.positive) or !near(ra.top.negative, rb.top.negative) or !near(ra.bottom.positive, rb.bottom.positive) or !near(ra.bottom.negative, rb.bottom.negative) or ra.collapses_through != rb.collapses_through)
                return self.say("node {d} ({s}): kept margins {d}/{d} {d}/{d} through={}, the whole layout {d}/{d} {d}/{d} through={}", .{ node, @tagName(a.kind), ra.top.positive, ra.top.negative, ra.bottom.positive, ra.bottom.negative, ra.collapses_through, rb.top.positive, rb.top.negative, rb.bottom.positive, rb.bottom.negative, rb.collapses_through });
        }
        const frags_a = self.a.fragmentsOf(a);
        const frags_b = self.b.fragmentsOf(b);
        if (frags_a.len != frags_b.len) return self.say("node {d}: {d} fragments, the whole layout {d}", .{ node, frags_a.len, frags_b.len });
        if (frags_a.len > 0) {
            const oax, const oay = self.a.contentOrigin(self.a.frameOf(ia));
            const obx, const oby = self.b.contentOrigin(self.b.frameOf(ib));
            for (frags_a, frags_b, 0..) |ra, rb, i| {
                if (!near(oax + ra.x, obx + rb.x) or !near(oay + ra.y, oby + rb.y) or !near(ra.width, rb.width) or !near(ra.height, rb.height))
                    return self.say("node {d}: fragment {d} at {d},{d} {d}x{d}, the whole layout {d},{d} {d}x{d}", .{ node, i, oax + ra.x, oay + ra.y, ra.width, ra.height, obx + rb.x, oby + rb.y, rb.width, rb.height });
            }
        }
        const wa, const ha = fragments.overflow(self.a, ia);
        const wb, const hb = fragments.overflow(self.b, ib);
        if (!near(wa, wb) or !near(ha, hb)) return self.say("node {d}: overflow {d}x{d}, the whole layout {d}x{d}", .{ node, wa, ha, wb, hb });
        var ca = a.first_child;
        var cb = b.first_child;
        while (ca != box_tree.none and cb != box_tree.none) {
            if (self.box(ca, cb)) |difference| return difference;
            ca = self.a.get(ca).next_sibling;
            cb = self.b.get(cb).next_sibling;
        }
        if (ca != box_tree.none or cb != box_tree.none) {
            self.at.* = .{ .incremental = ia, .whole = ib };
            return self.say("node {d}: a different number of child boxes", .{node});
        }
        return null;
    }
};

/// Debug output for a difference (root.zig `check`), into `out`: the path
/// to the box that differs and its parent's children in both trees, each
/// box with its node's name as `name` answers it.
pub fn describe(incremental: *Tree, whole: *Tree, at: At, name: anytype, out: *std.Io.Writer) void {
    out.print("path (incremental):", .{}) catch return;
    var path: [64]Index = undefined;
    var depth: usize = 0;
    var i = at.incremental;
    while (i != box_tree.none and depth < path.len) : (i = incremental.get(i).parent) {
        path[depth] = i;
        depth += 1;
    }
    while (depth > 0) {
        depth -= 1;
        const box = incremental.get(path[depth]);
        out.print(" > {s}#{d}({s})", .{ name.of(box.node), box.node.id % 100000, @tagName(box.kind) }) catch return;
    }
    for ([_]*Tree{ incremental, whole }, [_]Index{ at.incremental, at.whole }, [_][]const u8{ "incremental", "whole" }) |tree, index, label| {
        if (index == box_tree.none) continue;
        const parent = tree.get(index).parent;
        const list = if (parent == box_tree.none) index else parent;
        out.print("\n{s} level:", .{label}) catch return;
        var child = tree.get(list).first_child;
        while (child != box_tree.none) : (child = tree.get(child).next_sibling) {
            const c = tree.get(child);
            out.print(" [{s}#{d} {s}", .{ name.of(c.node), c.node.id % 100000, @tagName(c.kind) }) catch return;
            var grandchild = c.first_child;
            while (grandchild != box_tree.none) : (grandchild = tree.get(grandchild).next_sibling) {
                const g = tree.get(grandchild);
                out.print(" {s}#{d}", .{ name.of(g.node), g.node.id % 100000 }) catch return;
            }
            out.print("]", .{}) catch return;
        }
    }
}
