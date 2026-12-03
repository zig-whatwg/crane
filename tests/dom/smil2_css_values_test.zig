//! Lane smil2 batch B (#89): the arithmetic <animate> combines CSS property
//! values with (dom.smil.css_values) - colors as straight sRGB channels
//! (Blink SVGColorProperty, WebKit SVGAnimationColorFunction), numbers and
//! lengths through CSS Values 4's combinations, clamped at the end - driven
//! through the animation function (dom.smil.animation_function).
const std = @import("std");
const dom = @import("dom");
const css = @import("css");
const testing = std.testing;
const cv = dom.smil.css_values;
const af = dom.smil.animation_function;

const allocator = testing.allocator;
const CssValue = css.style_values.Value;

fn rgb(r: u8, g: u8, b: u8, a: f32) CssValue {
    return .{ .color = .{ .rgba = .{ .r = r, .g = g, .b = b, .a = a } } };
}

const no_current: CssValue = .{ .color = .current };

fn colorValue(v: CssValue) cv.Value {
    return cv.colorOf(v, no_current).?;
}

fn expectColor(longhand: css.properties.Longhand, v: cv.Value, r: u8, g: u8, b: u8, a: f32) !void {
    const out = cv.finish(longhand, v);
    defer out.release();
    try testing.expect(out == .color and out.color == .rgba);
    const c = out.color.rgba;
    errdefer std.debug.print("got rgba({d}, {d}, {d}, {d})\n", .{ c.r, c.g, c.b, c.a });
    try testing.expectEqual(r, c.r);
    try testing.expectEqual(g, c.g);
    try testing.expectEqual(b, c.b);
    try testing.expectApproxEqAbs(a, c.a, 0.01);
}

fn run(spec: af.Spec, longhand: css.properties.Longhand, values: []const cv.Value, percent: f64, repeat: u32, underlying: cv.Value) !cv.Value {
    var f = (try af.Function.init(allocator, spec, .{ .supports_addition = true })).?;
    defer f.deinit();
    const ops: cv.Ops = .{ .allocator = allocator, .longhand = longhand };
    return (try af.effectValue(cv.Value, ops, &f, values, f.sample(percent, null), repeat, underlying)).?;
}

test "colors: straight channels, so transparent to green halfway is half a green at half alpha" {
    // svg/animations/animate-color-transparent.html (Chrome and Safari).
    const from = colorValue(rgb(0, 0, 0, 0));
    const to = colorValue(rgb(0, 128, 0, 1));
    const v = try run(.{ .from = "transparent", .to = "green" }, .fill, &.{ from, to }, 0.5, 0, from);
    try expectColor(.fill, v, 0, 64, 0, 0.5);
}

test "colors: from-by adds the delta channel by channel" {
    // svg/animations/animate-color-fill-from-by.html: #d00000 by #0000d0.
    const from = colorValue(rgb(0xd0, 0, 0, 1));
    const by = colorValue(rgb(0, 0, 0xd0, 1));
    const half = try run(.{ .from = "#d00000", .by = "#0000d0" }, .color, &.{ from, by }, 0.5, 0, from);
    try expectColor(.color, half, 208, 0, 104, 1);
    const end = try run(.{ .from = "#d00000", .by = "#0000d0" }, .color, &.{ from, by }, 1, 0, from);
    try expectColor(.color, end, 208, 0, 208, 1);
}

test "colors: additive sums clamp only at the end" {
    const base = colorValue(rgb(200, 0, 0, 1));
    const delta = colorValue(rgb(100, 0, 0, 1));
    const v = try run(.{ .from = "rgb(100,0,0)", .to = "rgb(100,0,0)", .additive = "sum" }, .fill, &.{ delta, delta }, 0.5, 0, base);
    try expectColor(.fill, v, 255, 0, 0, 1);
}

test "currentcolor resolves against the target's color; a paint server is no color" {
    const current = rgb(1, 2, 3, 1);
    const v = cv.colorOf(.{ .color = .current }, current).?;
    try expectColor(.fill, v, 1, 2, 3, 1);
    try testing.expect(cv.colorOf(.{ .keyword = .none }, current) == null);
}

test "numbers: from-to, accumulate and the final clamp (opacity)" {
    const zero: cv.Value = .{ .css = .{ .number = 0 } };
    const one: cv.Value = .{ .css = .{ .number = 1 } };
    const half = try run(.{ .from = "0", .to = "1" }, .opacity, &.{ zero, one }, 0.5, 0, zero);
    const out = cv.finish(.opacity, half);
    try testing.expectApproxEqAbs(@as(f64, 0.5), out.number, 1e-9);
    // Accumulated past 1, clamped to opacity's range at the end.
    const accumulated = try run(.{ .from = "0", .to = "1", .accumulate = "sum" }, .opacity, &.{ zero, one }, 0.5, 2, zero);
    try testing.expectApproxEqAbs(@as(f64, 2.5), accumulated.css.number, 1e-9);
    const clamped = cv.finish(.opacity, accumulated);
    try testing.expectApproxEqAbs(@as(f64, 1), clamped.number, 1e-9);
    // by: from a delta of 0, added to the underlying value.
    const by = try run(.{ .by = "0.5" }, .opacity, &.{.{ .css = .{ .number = 0.5 } }}, 0.5, 0, .{ .css = .{ .number = 0.25 } });
    try testing.expectApproxEqAbs(@as(f64, 0.5), by.css.number, 1e-9);
}

test "lengths: interpolate and accumulate in px" {
    const ten: cv.Value = .{ .css = .{ .length = .{ .value = 10, .unit = .px } } };
    const twenty: cv.Value = .{ .css = .{ .length = .{ .value = 20, .unit = .px } } };
    const v = try run(.{ .from = "10px", .to = "20px", .accumulate = "sum" }, .stroke_width, &.{ ten, twenty }, 0.5, 1, ten);
    defer v.css.release();
    try testing.expect(v.css == .length);
    try testing.expectApproxEqAbs(@as(f64, 35), v.css.length.value, 1e-9);
}

test "paced distances: numbers, one-unit lengths and colors" {
    try testing.expectEqual(@as(?f64, 9), cv.distance(.{ .css = .{ .number = 1 } }, .{ .css = .{ .number = 10 } }));
    try testing.expectEqual(@as(?f64, 5), cv.distance(colorValue(rgb(0, 0, 0, 1)), colorValue(rgb(3, 4, 0, 1))));
    try testing.expect(cv.distance(.{ .css = .{ .number = 1 } }, colorValue(rgb(0, 0, 0, 1))) == null);
}
