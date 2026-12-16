//! What CSSOM View reads of a laid-out box (CSSOM View 6 and 7): its client
//! rects, and its offset, client and scroll metrics with its offsetParent.

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const style_mod = @import("style.zig");

const Box = box_tree.Box;
const Index = box_tree.Index;
const Tree = box_tree.Tree;
const Rect = platform.Rect;
const Allocator = std.mem.Allocator;

const top = style_mod.top;
const right = style_mod.right;
const bottom = style_mod.bottom;
const left = style_mod.left;

pub const Frame = struct {
    viewport: platform.Size,
    quirks: platform.QuirksMode,
    /// The viewport's scroll position: client rects are in viewport
    /// coordinates (phase 4 scrolls; 0 until then).
    scroll: platform.Point = .{},
};

/// getClientRects (CSSOM View 6): the border box of each fragment of the
/// node's box, in viewport coordinates; an inline box's fragments, one per
/// line; empty with no box.
pub fn clientRects(tree: *const Tree, frame: Frame, index: Index, allocator: Allocator) Allocator.Error![]Rect {
    const box = tree.get(index);
    const scroll = frame.scroll;
    if (box.kind == .inline_box or box.kind == .text) {
        const frags = tree.fragmentsOf(box);
        if (frags.len == 0) {
            // An inline box on no line (empty, at a line's end): one empty
            // rect where it is (Blink gives an empty inline its position).
            const out = try allocator.alloc(Rect, 1);
            out[0] = .{ .x = box.x - scroll.x, .y = box.y - scroll.y, .width = 0, .height = 0 };
            return out;
        }
        const out = try allocator.alloc(Rect, frags.len);
        for (frags, out) |r, *o| o.* = .{ .x = r.x - scroll.x, .y = r.y - scroll.y, .width = r.width, .height = r.height };
        return out;
    }
    const out = try allocator.alloc(Rect, 1);
    out[0] = .{ .x = box.x - scroll.x, .y = box.y - scroll.y, .width = box.width, .height = box.height };
    return out;
}

/// The node's BoxMetrics: offset* relative to its offsetParent (CSSOM View
/// 7), client* (CSSOM View 6: the padding box less scroll bars - none are
/// rendered here; zero for an inline box; the viewport's for the root in
/// no-quirks mode and the body in quirks mode), scroll* (the scrollable
/// overflow, at least the client size).
pub fn metrics(tree: *const Tree, frame: Frame, index: Index) platform.BoxMetrics {
    const box = tree.get(index);
    const parent = offsetParent(tree, index);
    var offset: Rect = .{ .width = box.width, .height = box.height };
    if (box.html_role == .body) {
        // offsetTop and offsetLeft step 1: zero for the body.
    } else if (parent) |p| {
        const pb = tree.get(p);
        // DEPARTURE from CSSOM View 7 offsetTop/offsetLeft step 3, which
        // subtracts the offsetParent's padding edge ([ruling geo2-6];
        // docs/deviations.md): a static body offsetParent measures from the
        // root's origin, as Chrome (Blink's LayoutBoxModelObject::
        // AdjustedPositionRelativeTo adds a non-positioned body's location
        // back), Firefox and Safari all do - pages have relied on
        // document-relative offsetTop under a static body for decades
        // (w3c/csswg-drafts#10549, open). Any other offsetParent: from its
        // padding edge.
        if (pb.html_role == .body and pb.style.position == .static) {
            offset.x = box.x;
            offset.y = box.y;
        } else {
            offset.x = box.x - (pb.x + pb.border[left]);
            offset.y = box.y - (pb.y + pb.border[top]);
        }
    } else {
        offset.x = box.x;
        offset.y = box.y;
    }
    var client: Rect = .{};
    const viewport_client = (box.html_role == .root and frame.quirks != .quirks) or (box.html_role == .body and frame.quirks == .quirks);
    if (viewport_client) {
        client = .{ .width = frame.viewport.width, .height = frame.viewport.height };
    } else if (box.kind != .inline_box and box.kind != .text) {
        client = .{
            .x = box.border[left],
            .y = box.border[top],
            .width = @max(0, box.width - box.border[left] - box.border[right]),
            .height = @max(0, box.height - box.border[top] - box.border[bottom]),
        };
    }
    const scroll_width = @max(client.width, box.overflow_width);
    const scroll_height = @max(client.height, box.overflow_height);
    return .{
        .offset = offset,
        .offset_parent = if (parent) |p| tree.get(p).node else .none,
        .client = client,
        .scroll_width = scroll_width,
        .scroll_height = scroll_height,
        .flags = .{
            .scroll_container = style_mod.isScrollContainer(box.style),
            .fixed_position = box.style.position == .fixed,
            .inline_box = box.kind == .inline_box or box.kind == .text,
        },
        .scroll_left_max = if (style_mod.isScrollContainer(box.style)) @max(0, scroll_width - client.width) else 0,
        .scroll_top_max = if (style_mod.isScrollContainer(box.style)) @max(0, scroll_height - client.height) else 0,
    };
}

/// CSSOM View 7's offsetParent over the box tree: null for the root, the
/// body and a fixed box; else the nearest ancestor that is a containing
/// block of absolutely positioned descendants, the body, or - for a static
/// element - a td, th or table. (Closed shadow trees are Crane's to judge:
/// the box tree is the flat tree's.)
pub fn offsetParent(tree: *const Tree, index: Index) ?Index {
    const box = tree.get(index);
    if (box.html_role == .root or box.html_role == .body or box.style.position == .fixed) return null;
    if (box.node_kind != .element) return null;
    var at = box.parent;
    while (at != box_tree.none) : (at = tree.get(at).parent) {
        const a = tree.get(at);
        if (a.node_kind != .element) continue;
        if (a.style.position != .static) return at;
        if (a.html_role == .body) return at;
        if (box.style.position == .static and (a.html_role == .table or a.html_role == .cell)) return at;
    }
    return null;
}

/// Every box's scrollable overflow (CSS Overflow 3 2.2), approximated: the
/// union of its border box and its descendants', from its padding box's
/// origin; a scroll container's descendants count, its own overflow stops
/// at its padding box for its ancestors.
pub fn computeOverflow(tree: *Tree, index: Index) struct { f64, f64 } {
    const box = tree.get(index);
    var max_right = box.x + box.width;
    var max_bottom = box.y + box.height;
    var it = tree.children(index);
    while (it.next()) |child| {
        const r, const b = computeOverflow(tree, child);
        max_right = @max(max_right, r);
        max_bottom = @max(max_bottom, b);
    }
    for (tree.fragmentsOf(box)) |frag| {
        max_right = @max(max_right, frag.x + frag.width);
        max_bottom = @max(max_bottom, frag.y + frag.height);
    }
    const origin_x = box.x + box.border[left];
    const origin_y = box.y + box.border[top];
    box.overflow_width = @max(0, max_right - origin_x - box.border[right] * 0);
    box.overflow_height = @max(0, max_bottom - origin_y);
    // Beyond the box's own right and bottom borders the content is within.
    box.overflow_width = @max(0, box.overflow_width - (if (max_right == box.x + box.width) box.border[right] else 0));
    box.overflow_height = @max(0, box.overflow_height - (if (max_bottom == box.y + box.height) box.border[bottom] else 0));
    if (style_mod.isScrollContainer(box.style)) return .{ box.x + box.width, box.y + box.height };
    return .{ max_right, max_bottom };
}
