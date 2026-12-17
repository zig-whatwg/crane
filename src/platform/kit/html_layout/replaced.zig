//! Replaced elements and form controls (HTML 15.4 and 15.5; CSS 2 10.3.2
//! and 10.6.2; CSS Sizing 4 aspect-ratio): the content box's size from the
//! computed width and height, the natural size and ratio, and HTML's
//! defaults where there is neither.
//!
//! The form controls' default sizes are Chrome's on Linux (the harness's
//! reference), measured from its own boxes in the geo_compare baseline
//! (wpt-results/lanes/geo1/baseline/chrome-1.jsonl): a text field of
//! size=20 is 177 px of content at 13.33 px (Blink's
//! LayoutTextControlSingleLine::PreferredContentLogicalWidth: size times
//! the average character width, plus the maximum character width less the
//! average - read for the rule, no code taken), a textarea of cols=20
//! rows=2 182 x 36 with its border and padding (cols times the average
//! character width of its monospace face, plus a 15 px scrollbar; rows
//! times its line height), a checkbox and a radio 13 x 13.

const std = @import("std");
const platform = @import("platform");
const box_tree = @import("box_tree.zig");
const style_mod = @import("style.zig");
const text_metrics = @import("text_metrics.zig");

const Box = box_tree.Box;

/// The used content size of replaced `box`, given its containing block and
/// its own natural size (Tree.naturals; null: none). `border_extra_h`/`_v`:
/// what box-sizing: border-box takes off a size.
pub fn contentSize(box: *const Box, own: ?platform.NaturalSize, cb_width: f64, cb_height: ?f64, extra_h: f64, extra_v: f64, block_level: bool) struct { f64, f64 } {
    const style = box.style;
    const natural = naturalOf(box, own);
    var ratio: ?f64 = if (natural.ratio > 0) natural.ratio else if (natural.has_width and natural.has_height and natural.height > 0) natural.width / natural.height else null;
    if (style.aspect_ratio > 0 and !(style.aspect_ratio_auto and ratio != null)) ratio = style.aspect_ratio;
    const specified_w = style_mod.contentSize(style, style.width, cb_width, extra_h);
    const specified_h = style_mod.contentSize(style, style.height, cb_height, extra_v);
    var w: f64 = undefined;
    var h: f64 = undefined;
    if (specified_w) |sw| {
        w = sw;
        h = specified_h orelse if (ratio) |r| sw / r else if (natural.has_height) natural.height else 150;
    } else if (specified_h) |sh| {
        h = sh;
        w = if (ratio) |r| sh * r else if (natural.has_width) natural.width else 300;
    } else if (natural.has_width and natural.has_height) {
        w = natural.width;
        h = natural.height;
    } else if (natural.has_width) {
        w = natural.width;
        h = if (ratio) |r| natural.width / r else 150;
    } else if (natural.has_height) {
        h = natural.height;
        w = if (ratio) |r| natural.height * r else 300;
    } else if (ratio) |r| {
        // CSS 2 10.3.2's suggestion: the containing block's width.
        w = if (block_level) cb_width - extra_h else 300;
        h = w / r;
    } else {
        w = 300;
        h = 150;
    }
    w = style_mod.clamp(w, style.min_width, style.max_width, cb_width, extra_h);
    h = style_mod.clamp(h, style.min_height, style.max_height, cb_height, extra_v);
    return .{ @max(0, w), @max(0, h) };
}

/// The natural size a replaced element is sized from: its own (an image's
/// decoded size, a canvas's bitmap) or HTML's and Chrome's defaults for the
/// kind.
pub fn naturalOf(box: *const Box, own: ?platform.NaturalSize) platform.NaturalSize {
    const font = text_metrics.Font.of(box.style);
    const line = style_mod.lineHeight(box.style, font);
    const natural: platform.NaturalSize = own orelse .{};
    return switch (box.replaced) {
        .no => .{},
        .image, .image_input => if (natural.has_width or natural.has_height or natural.ratio > 0) natural else .{ .has_width = true, .has_height = true },
        .svg => if (natural.has_width or natural.has_height or natural.ratio > 0) natural else .{},
        .video => if (natural.has_width and natural.has_height) natural else sized(300, 150),
        .canvas => natural,
        .iframe, .embed, .object => sized(300, 150),
        .audio => sized(300, 54),
        .text_input => sized(natural.width * 0.507 * box.style.font_size + 3.135 * box.style.font_size, line),
        .file => sized(253, line),
        .textarea => blk: {
            const mono = text_metrics.Font{ .face = &text_metrics.dejavu_sans_mono, .size = box.style.font_size };
            break :blk sized(natural.width * mono.advance('0') + 15, natural.height * line);
        },
        .select => blk: {
            // The selected option's label is not measured (APPROXIMATION):
            // the button's room alone.
            const label: f64 = 0;
            const rows = natural.height;
            break :blk sized(label + 24, if (rows > 1) rows * line else line);
        },
        .checkbox, .radio => sized(13, 13),
        .range => sized(129, 16),
        .color => sized(44, 23),
        .meter => sized(80, 16),
        .progress => sized(160, 16),
    };
}

fn sized(width: f64, height: f64) platform.NaturalSize {
    return .{ .has_width = true, .has_height = true, .width = width, .height = height };
}

const testing = std.testing;

test "an image with only a natural size is that size; with a width, the ratio sets the height" {
    var style: platform.LayoutStyle = .{};
    const natural: platform.NaturalSize = .{ .has_width = true, .has_height = true, .width = 200, .height = 100 };
    var box: Box = .{ .node = .none, .node_kind = .element, .kind = .atomic_inline, .style = &style, .replaced = .image };
    try testing.expectEqual(@as(f64, 200), contentSize(&box, natural, 800, null, 0, 0, false)[0]);
    try testing.expectEqual(@as(f64, 100), contentSize(&box, natural, 800, null, 0, 0, false)[1]);
    style.width = platform.LayoutLength.fixed(50);
    try testing.expectEqual(@as(f64, 25), contentSize(&box, natural, 800, null, 0, 0, false)[1]);
    style.width = platform.LayoutLength.percentage(50);
    try testing.expectEqual(@as(f64, 400), contentSize(&box, natural, 800, null, 0, 0, false)[0]);
    box.replaced = .iframe;
    style.width = .{};
    try testing.expectEqual(@as(f64, 300), contentSize(&box, natural, 800, null, 0, 0, false)[0]);
    try testing.expectEqual(@as(f64, 150), contentSize(&box, natural, 800, null, 0, 0, false)[1]);
}

test "a text field of size 20 at 13.33px is Chrome's 177px of content" {
    var style: platform.LayoutStyle = .{};
    style.font_size = 13.333333;
    const natural: platform.NaturalSize = .{ .width = 20 };
    const box: Box = .{ .node = .none, .node_kind = .element, .kind = .atomic_inline, .style = &style, .replaced = .text_input };
    try testing.expectApproxEqAbs(@as(f64, 177), contentSize(&box, natural, 800, null, 0, 0, false)[0], 0.5);
}
