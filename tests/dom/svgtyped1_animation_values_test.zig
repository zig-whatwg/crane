//! Lane svgtyped1, batch D (#96): the values an <animate> or
//! <animateTransform> gives a typed SVG attribute (dom.svg_animation_values)
//! - each type interpolated with its own arithmetic, as attribute text the
//! SVG DOM's animVal reads:
//! - numbers linearly; integers rounded half away from zero (Blink
//!   SVGInteger::CalculateAnimatedValue, Gecko SVGIntegerSMILType, WebKit
//!   SVGAnimationIntegerFunction);
//! - lengths in user units, written in the "from" value's unit before the
//!   middle and the "to" value's from it on (Blink
//!   SVGLength::CalculateAnimatedValue);
//! - lists item by item when their lengths match, else discretely at the
//!   half (Blink AdjustFromToListValues);
//! - the pairs, rects and points component by component;
//! - preserveAspectRatio discretely (no addition, SVG Animations 2 2.17);
//! - to-, by-, additive and cumulative animation over the underlying value
//!   (SMIL Animation 3.2.2, 3.3.1, 3.3.6);
//! - an illegal value: no effect (3.2.2);
//! - <animateTransform>'s typed arguments (SVG Animations 2 2.16), replacing
//!   the list or, additive="sum", appended to it.
const std = @import("std");
const dom = @import("dom");
const testing = std.testing;
const sav = dom.svg_animation_values;
const af = dom.smil.animation_function;
const Type = dom.smil.attribute_types.Type;

const allocator = testing.allocator;

/// The value `spec` gives an attribute of `value_type` at `percent` in
/// iteration `repeat` over `underlying`, compared with `expected` (null: no
/// effect).
fn expectAnimate(value_type: Type, spec: af.Spec, percent: f64, repeat: u32, underlying: ?[]const u8, expected: ?[]const u8) !void {
    var function = (try af.Function.init(allocator, spec, .{ .supports_addition = value_type.supportsAddition() })).?;
    defer function.deinit();
    const got = try sav.animateValue(allocator, value_type, &function, percent, repeat, underlying, .{});
    defer if (got) |g| allocator.free(g);
    errdefer std.debug.print("{t} at {d}: got {?s}, want {?s}\n", .{ value_type, percent, got, expected });
    if (expected) |want| {
        try testing.expectEqualStrings(want, got orelse return error.TestExpectedValue);
    } else try testing.expect(got == null);
}

fn expectTransform(transform_type: ?[]const u8, spec: af.Spec, percent: f64, repeat: u32, underlying: ?[]const u8, expected: ?[]const u8) !void {
    var function = (try af.Function.init(allocator, spec, .{ .supports_addition = true })).?;
    defer function.deinit();
    const got = try sav.animateTransformValue(allocator, transform_type, &function, percent, repeat, underlying);
    defer if (got) |g| allocator.free(g);
    errdefer std.debug.print("animateTransform {?s} at {d}: got {?s}, want {?s}\n", .{ transform_type, percent, got, expected });
    if (expected) |want| {
        try testing.expectEqualStrings(want, got orelse return error.TestExpectedValue);
    } else try testing.expect(got == null);
}

test "numbers interpolate linearly; integers round half away from zero" {
    try expectAnimate(.number, .{ .from = "0", .to = "10" }, 0, 0, null, "0");
    try expectAnimate(.number, .{ .from = "0", .to = "10" }, 0.5, 0, null, "5");
    try expectAnimate(.number, .{ .from = "0", .to = "10" }, 1, 0, null, "10");
    try expectAnimate(.number, .{ .values = "0;10;20" }, 0.75, 0, null, "15");
    try expectAnimate(.integer, .{ .from = "0", .to = "5" }, 0.5, 0, null, "3");
    try expectAnimate(.integer, .{ .from = "0", .to = "2" }, 0.5, 0, null, "1");
}

test "to-, by-, additive and cumulative animation combine with the underlying value" {
    // SMIL Animation 3.2.2: a to-animation starts at the underlying value.
    try expectAnimate(.number, .{ .to = "10" }, 0.5, 0, "0", "5");
    // A by-animation is additive (3.3.6).
    try expectAnimate(.number, .{ .by = "10" }, 0.5, 0, "5", "10");
    try expectAnimate(.number, .{ .by = "10" }, 1, 0, "5", "15");
    try expectAnimate(.number, .{ .from = "0", .to = "10", .additive = "sum" }, 0.5, 0, "100", "105");
    // No base value (an absent attribute): the initial value, the type's zero.
    try expectAnimate(.orient, .{ .to = "180deg" }, 0.5, 0, null, "90");
    try expectAnimate(.number, .{ .to = "10" }, 0.5, 0, "not a number", "5");
    // 3.3.1: each iteration adds the last value of the previous one.
    try expectAnimate(.number, .{ .from = "0", .to = "10", .accumulate = "sum" }, 0.5, 1, null, "15");
}

test "an illegal value makes the animation have no effect" {
    try expectAnimate(.number, .{ .from = "0", .to = "abc" }, 0.5, 0, null, null);
    try expectAnimate(.length, .{ .from = "0", .to = "5 px" }, 0.5, 0, null, null);
    try expectAnimate(.integer, .{ .from = "0", .to = "1.5" }, 0.5, 0, null, null);
}

test "lengths interpolate in user units, written in the from unit before the middle and the to unit after" {
    try expectAnimate(.length, .{ .from = "0in", .to = "1in" }, 0.5, 0, null, "0.5in");
    try expectAnimate(.length, .{ .from = "0px", .to = "2cm" }, 0.5, 0, null, "1cm");
    // No target element: em is the initial font size, 16px.
    try expectAnimate(.length, .{ .from = "16px", .to = "2em" }, 0.5, 0, null, "1.5em");
    try expectAnimate(.length, .{ .from = "10", .to = "20" }, 0.5, 0, null, "15");
    try expectAnimate(.length, .{ .from = "0in", .to = "96px" }, 0.25, 0, null, "0.25in");
    try expectAnimate(.length, .{ .from = "0in", .to = "96px" }, 0.75, 0, null, "72px");
    // An additive length: the sum in user units, in the animation's unit.
    try expectAnimate(.length, .{ .from = "0px", .to = "10px", .additive = "sum" }, 0.5, 0, "1in", "101px");
}

test "lists animate item by item when their lengths match, else discretely at the half" {
    try expectAnimate(.number_list, .{ .from = "1 2", .to = "3 4" }, 0.5, 0, null, "2 3");
    try expectAnimate(.number_list, .{ .from = "1 2", .to = "3 4 5" }, 0.25, 0, null, "1 2");
    try expectAnimate(.number_list, .{ .from = "1 2", .to = "3 4 5" }, 0.75, 0, null, "3 4 5");
    try expectAnimate(.length_list, .{ .from = "10 20px", .to = "20 40px" }, 0.5, 0, null, "15 30px");
    try expectAnimate(.points, .{ .from = "0,0 10,10", .to = "10,10 20,20" }, 0.5, 0, null, "5 5 15 15");
}

test "pairs, rects and angles component by component; preserveAspectRatio discretely" {
    try expectAnimate(.number_optional_number, .{ .from = "1", .to = "3 5" }, 0.5, 0, null, "2 3");
    try expectAnimate(.integer_optional_integer, .{ .from = "1", .to = "3 5" }, 0.5, 0, null, "2 3");
    try expectAnimate(.rect, .{ .from = "0 0 100 100", .to = "10 10 200 200" }, 0.5, 0, null, "5 5 150 150");
    try expectAnimate(.orient, .{ .from = "0", .to = "90" }, 0.5, 0, null, "45");
    try expectAnimate(.rect, .{ .by = "0 0 -100 -100" }, 0.5, 0, "0 0 300 300", "0 0 250 250");
    // An angle and a keyword switch at the middle.
    try expectAnimate(.orient, .{ .from = "90deg", .to = "auto" }, 0.25, 0, null, "90deg");
    try expectAnimate(.orient, .{ .from = "90deg", .to = "auto" }, 0.75, 0, null, "auto");
    try expectAnimate(.preserve_aspect_ratio, .{ .from = "xMinYMin", .to = "xMaxYMax slice" }, 0.25, 0, null, "xMinYMin");
    try expectAnimate(.preserve_aspect_ratio, .{ .from = "xMinYMin", .to = "xMaxYMax slice" }, 0.75, 0, null, "xMaxYMax slice");
}

test "animateTransform: typed arguments per type, replacing the list or appended to it" {
    try expectTransform("translate", .{ .from = "0,0", .to = "10,20" }, 0.5, 0, "scale(2)", "translate(5 10)");
    try expectTransform(null, .{ .from = "0", .to = "10" }, 0.5, 0, null, "translate(5 0)");
    try expectTransform("translate", .{ .from = "0,0", .to = "10,20", .additive = "sum" }, 0.5, 0, "scale(2)", "scale(2 2) translate(5 10)");
    try expectTransform("scale", .{ .from = "1", .to = "3" }, 0.5, 0, null, "scale(2 2)");
    try expectTransform("rotate", .{ .values = "0;90" }, 0.5, 0, null, "rotate(45)");
    try expectTransform("rotate", .{ .from = "0 10 10", .to = "90 10 10" }, 0.5, 0, null, "rotate(45 10 10)");
    try expectTransform("skewX", .{ .from = "0", .to = "30" }, 0.5, 0, null, "skewX(15)");
    // A type that is none of the five, or arguments its type does not take:
    // no effect.
    try expectTransform("matrix", .{ .from = "1 0 0 1 0 0", .to = "2 0 0 2 0 0" }, 0.5, 0, null, null);
    try expectTransform("rotate", .{ .from = "0 1", .to = "90 1" }, 0.5, 0, null, null);
}

test "a length attribute's directionality, for the context its animated lengths resolve in" {
    const lengths = dom.svg_lengths;
    try testing.expectEqual(lengths.Direction.horizontal, lengths.directionOf("markerWidth"));
    try testing.expectEqual(lengths.Direction.horizontal, lengths.directionOf("dx"));
    try testing.expectEqual(lengths.Direction.vertical, lengths.directionOf("refY"));
    try testing.expectEqual(lengths.Direction.vertical, lengths.directionOf("height"));
    try testing.expectEqual(lengths.Direction.other, lengths.directionOf("r"));
    try testing.expectEqual(lengths.Direction.other, lengths.directionOf("stdDeviation"));
}
