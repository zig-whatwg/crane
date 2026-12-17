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

/// The boxes of `tree` in painting order (back to front), in `allocator`
/// (the caller owns it).
pub fn paintOrder(tree: *const Tree, allocator: Allocator) Allocator.Error![]Index {
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    var out: std.ArrayList(Index) = .empty;
    if (tree.root != box_tree.none) try stackingContext(tree, arena_state.allocator(), tree.root, &out);
    return allocator.dupe(Index, out.items);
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

/// Each box's frame's content box origin (box_tree.Tree.contentOrigin),
/// absolute, by box: what its position and fragments are from. One walk
/// for a whole hit test.
const Origins = []platform.Point;

fn origins(tree: *const Tree, allocator: Allocator) Allocator.Error!Origins {
    const out = try allocator.alloc(platform.Point, tree.boxes.items.len);
    if (tree.root != box_tree.none) visit(tree, out, tree.root, .{});
    return out;
}

fn visit(tree: *const Tree, out: Origins, index: Index, origin: platform.Point) void {
    out[index] = origin;
    const box = tree.get(index);
    const child_origin: platform.Point = if (box.isFrame()) blk: {
        const border = box.border();
        break :blk .{ .x = origin.x + box.x + border[left] + box.padding[left], .y = origin.y + box.y + border[top] + box.padding[top] };
    } else origin;
    var it = tree.children(index);
    while (it.next()) |child| visit(tree, out, child, child_origin);
}

/// Whether `point` is in `box` (its border box, or one of its fragments).
fn contains(tree: *const Tree, box: *const Box, origin: platform.Point, point: platform.Point) bool {
    if (box.kind == .inline_box or box.kind == .text) {
        for (tree.fragmentsOf(box)) |r| {
            const x = origin.x + r.x;
            const y = origin.y + r.y;
            if (point.x >= x and point.x < x + r.width and point.y >= y and point.y < y + r.height) return true;
        }
        return false;
    }
    const x = origin.x + box.x;
    const y = origin.y + box.y;
    return point.x >= x and point.x < x + box.width and point.y >= y and point.y < y + box.height;
}

/// Whether an ancestor scroll container (or overflow: clip) of `index`
/// clips `point` away.
fn clipped(tree: *const Tree, at_origins: Origins, index: Index, point: platform.Point) bool {
    var at = tree.get(index).parent;
    while (at != box_tree.none) : (at = tree.get(at).parent) {
        const a = tree.get(at);
        if (a.parent == box_tree.none) break;
        const clips_x = a.style.overflow_x != .visible;
        const clips_y = a.style.overflow_y != .visible;
        if (!clips_x and !clips_y) continue;
        const border = a.border();
        const ax = at_origins[at].x + a.x;
        const ay = at_origins[at].y + a.y;
        const x0 = ax + border[left];
        const y0 = ay + border[top];
        const x1 = ax + a.width - border[right];
        const y1 = ay + a.height - border[bottom];
        if (clips_x and (point.x < x0 or point.x >= x1)) return true;
        if (clips_y and (point.y < y0 or point.y >= y1)) return true;
    }
    return false;
}

/// The elements at `point` (in the initial containing block's coordinates),
/// topmost first, each once.
pub fn hit(tree: *const Tree, order: []const Index, point: platform.Point, allocator: Allocator, out: *std.ArrayList(platform.LayoutNode)) Allocator.Error!void {
    const at_origins = try origins(tree, allocator);
    defer allocator.free(at_origins);
    var i = order.len;
    while (i > 0) {
        i -= 1;
        const box = tree.get(order[i]);
        if (box.style.visibility != .visible or box.style.pointer_events_none) continue;
        if (!contains(tree, box, at_origins[order[i]], point)) continue;
        const element = tree.elementOf(order[i]);
        if (element.id == 0) continue;
        if (clipped(tree, at_origins, order[i], point)) continue;
        if (has(out.items, element)) continue;
        try out.append(allocator, element);
    }
    if (tree.root != box_tree.none) {
        const root = tree.elementOf(tree.root);
        if (!has(out.items, root)) try out.append(allocator, root);
    }
}

fn has(list: []const platform.LayoutNode, node: platform.LayoutNode) bool {
    for (list) |n| if (n.id == node.id) return true;
    return false;
}
