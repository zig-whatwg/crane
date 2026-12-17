//! Hit testing (CSSOM View 5 "elements from point"): the boxes at a point,
//! topmost first - reverse painting order (CSS 2 Appendix E, CSS Position 3
//! 2.2), approximated: each stacking context paints its negative z-index
//! layers, then its normal flow in tree order, then its positioned
//! descendants with z-index auto or 0 in tree order, then its positive
//! layers; a positioned box paints its whole subtree at its layer. A box
//! with visibility other than visible or pointer-events: none is not hit
//! (its descendants still may be); a point outside an ancestor scroll
//! container's padding box does not hit what that container clips. A hit
//! on text or a pseudo-element's box answers its element; the root element
//! answers any point in the viewport no box covers (Blink's hit test ends
//! at the LayoutView, which answers the document element).

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const style_mod = @import("style.zig");

const Box = box_tree.Box;
const Index = box_tree.Index;
const Tree = box_tree.Tree;
const Allocator = std.mem.Allocator;

const top = style_mod.top;
const right = style_mod.right;
const bottom = style_mod.bottom;
const left = style_mod.left;

/// The boxes of `tree` in painting order (back to front).
pub fn paintOrder(tree: *const Tree, arena: Allocator) Allocator.Error![]Index {
    var out: std.ArrayList(Index) = .empty;
    if (tree.root != box_tree.none) try stackingContext(tree, arena, tree.root, &out);
    return out.items;
}

const Layer = struct { z: i32, order: usize, box: Index };

fn stackingContext(tree: *const Tree, arena: Allocator, root: Index, out: *std.ArrayList(Index)) Allocator.Error!void {
    var layers: std.ArrayList(Layer) = .empty;
    var flow: std.ArrayList(Index) = .empty;
    try collect(tree, arena, root, true, &flow, &layers);
    std.mem.sort(Layer, layers.items, {}, struct {
        fn lessThan(_: void, a: Layer, b: Layer) bool {
            if (a.z != b.z) return a.z < b.z;
            return a.order < b.order;
        }
    }.lessThan);
    for (layers.items) |layer| if (layer.z < 0) try stackingContext(tree, arena, layer.box, out);
    try out.appendSlice(arena, flow.items);
    for (layers.items) |layer| if (layer.z >= 0) try stackingContext(tree, arena, layer.box, out);
}

fn collect(tree: *const Tree, arena: Allocator, index: Index, is_root: bool, flow: *std.ArrayList(Index), layers: *std.ArrayList(Layer)) Allocator.Error!void {
    const box = tree.get(index);
    if (!is_root and box.style.position != .static) {
        try layers.append(arena, .{ .z = if (box.style.z_index_auto) 0 else box.style.z_index, .order = layers.items.len, .box = index });
        return;
    }
    try flow.append(arena, index);
    var it = tree.children(index);
    while (it.next()) |child| try collect(tree, arena, child, false, flow, layers);
}

/// Whether `point` is in `box` (its border box, or one of its fragments).
fn contains(tree: *const Tree, box: *const Box, point: platform.Point) bool {
    if (box.kind == .inline_box or box.kind == .text) {
        for (tree.fragmentsOf(box)) |r| {
            if (point.x >= r.x and point.x < r.x + r.width and point.y >= r.y and point.y < r.y + r.height) return true;
        }
        return false;
    }
    return point.x >= box.x and point.x < box.x + box.width and point.y >= box.y and point.y < box.y + box.height;
}

/// Whether an ancestor scroll container (or overflow: clip) of `index`
/// clips `point` away.
fn clipped(tree: *const Tree, index: Index, point: platform.Point) bool {
    var at = tree.get(index).parent;
    while (at != box_tree.none) : (at = tree.get(at).parent) {
        const a = tree.get(at);
        if (a.parent == box_tree.none) break;
        const clips_x = a.style.overflow_x != .visible;
        const clips_y = a.style.overflow_y != .visible;
        if (!clips_x and !clips_y) continue;
        const x0 = a.x + a.border[left];
        const y0 = a.y + a.border[top];
        const x1 = a.x + a.width - a.border[right];
        const y1 = a.y + a.height - a.border[bottom];
        if (clips_x and (point.x < x0 or point.x >= x1)) return true;
        if (clips_y and (point.y < y0 or point.y >= y1)) return true;
    }
    return false;
}

/// The elements at `point` (in the initial containing block's coordinates),
/// topmost first, each once.
pub fn hit(tree: *const Tree, order: []const Index, point: platform.Point, arena: Allocator, out: *std.ArrayList(platform.LayoutNode)) Allocator.Error!void {
    var i = order.len;
    while (i > 0) {
        i -= 1;
        const box = tree.get(order[i]);
        if (box.element.id == 0) continue;
        if (box.style.visibility != .visible or box.style.pointer_events_none) continue;
        if (!contains(tree, box, point)) continue;
        if (clipped(tree, order[i], point)) continue;
        if (has(out.items, box.element)) continue;
        try out.append(arena, box.element);
    }
    if (tree.root != box_tree.none) {
        const root = tree.get(tree.root).element;
        if (!has(out.items, root)) try out.append(arena, root);
    }
}

fn has(list: []const platform.LayoutNode, node: platform.LayoutNode) bool {
    for (list) |n| if (n.id == node.id) return true;
    return false;
}
