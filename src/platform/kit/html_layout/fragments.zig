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
        // Fragments and the box's own position are its frame's.
        const origin_x, const origin_y = tree.contentOrigin(tree.frameOf(index));
        const frags = tree.fragmentsOf(box);
        if (frags.len == 0) {
            // An inline box on no line (empty, at a line's end): one empty
            // rect where it is (Blink gives an empty inline its position).
            const out = try allocator.alloc(Rect, 1);
            out[0] = .{ .x = origin_x + box.x - scroll.x, .y = origin_y + box.y - scroll.y, .width = 0, .height = 0 };
            return out;
        }
        const out = try allocator.alloc(Rect, frags.len);
        for (frags, out) |r, *o| o.* = .{ .x = origin_x + r.x - scroll.x, .y = origin_y + r.y - scroll.y, .width = r.width, .height = r.height };
        return out;
    }
    const x, const y = tree.absolute(index);
    const out = try allocator.alloc(Rect, 1);
    out[0] = .{ .x = x - scroll.x, .y = y - scroll.y, .width = box.width, .height = box.height };
    return out;
}

/// The node's BoxMetrics: offset* relative to its offsetParent (CSSOM View
/// 7), client* (CSSOM View 6: the padding box less scroll bars - none are
/// rendered here; zero for an inline box; the viewport's for the root in
/// no-quirks mode and the body in quirks mode), scroll* (the scrollable
/// overflow, at least the client size).
pub fn metrics(tree: *Tree, frame: Frame, index: Index) platform.BoxMetrics {
    const box = tree.get(index);
    const parent = offsetParent(tree, index);
    const border = box.border();
    var offset: Rect = .{ .width = box.width, .height = box.height };
    const x, const y = tree.absolute(index);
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
            offset.x = x;
            offset.y = y;
        } else {
            const px, const py = tree.absolute(p);
            const p_border = pb.border();
            offset.x = x - (px + p_border[left]);
            offset.y = y - (py + p_border[top]);
        }
    } else {
        offset.x = x;
        offset.y = y;
    }
    var client: Rect = .{};
    const viewport_client = (box.html_role == .root and frame.quirks != .quirks) or (box.html_role == .body and frame.quirks == .quirks);
    if (viewport_client) {
        client = .{ .width = frame.viewport.width, .height = frame.viewport.height };
    } else if (box.kind != .inline_box and box.kind != .text) {
        client = .{
            .x = border[left],
            .y = border[top],
            .width = @max(0, box.width - border[left] - border[right]),
            .height = @max(0, box.height - border[top] - border[bottom]),
        };
    }
    const overflow_width, const overflow_height = overflow(tree, index);
    const scroll_width = @max(client.width, overflow_width);
    const scroll_height = @max(client.height, overflow_height);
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

/// A box's scrollable overflow (CSS Overflow 3 2.2), approximated: the
/// union of its border box and its descendants', from its padding box's
/// origin; a scroll container's descendants count, its own overflow stops
/// at its padding box for its ancestors. Its width and height.
pub fn overflow(tree: *Tree, index: Index) struct { f64, f64 } {
    const max_right, const max_bottom = extent(tree, index);
    const box = tree.get(index);
    const border = box.border();
    var width = @max(0, max_right - border[left]);
    var height = @max(0, max_bottom - border[top]);
    // Beyond the box's own right and bottom borders the content is within.
    width = @max(0, width - (if (max_right == box.width) border[right] else 0));
    height = @max(0, height - (if (max_bottom == box.height) border[bottom] else 0));
    return .{ width, height };
}

/// How far right and down `index`'s border box, its fragments and its
/// descendants' reach, from its border box's origin: kept in the box
/// (`extent_right`/`extent_bottom`) until a layout moves something in its
/// subtree (Tree.invalidateOverflow), so a read after a change computes the
/// boxes on the changed path only.
pub fn extent(tree: *Tree, index: Index) struct { f64, f64 } {
    const box = tree.get(index);
    if (box.flags.overflow_valid) return .{ box.extent_right, box.extent_bottom };
    var max_right = box.width;
    var max_bottom = box.height;
    // Where the children's positions are from: this box's content box, or -
    // for inline flow content - the frame this box's position is from too.
    const border = box.border();
    const child_x, const child_y = if (box.isFrame()) .{ border[left] + box.padding[left], border[top] + box.padding[top] } else .{ -box.x, -box.y };
    var child = box.first_child;
    while (child != box_tree.none) {
        const c = tree.get(child);
        // A scroll container's overflow stops at its own box for its
        // ancestors.
        const r, const b = if (style_mod.isScrollContainer(c.style)) .{ c.width, c.height } else extent(tree, child);
        max_right = @max(max_right, child_x + c.x + r);
        max_bottom = @max(max_bottom, child_y + c.y + b);
        child = c.next_sibling;
    }
    for (tree.fragmentsOf(box)) |frag| {
        max_right = @max(max_right, frag.x - box.x + frag.width);
        max_bottom = @max(max_bottom, frag.y - box.y + frag.height);
    }
    const kept = tree.get(index);
    kept.extent_right = max_right;
    kept.extent_bottom = max_bottom;
    kept.flags.overflow_valid = true;
    return .{ max_right, max_bottom };
}
