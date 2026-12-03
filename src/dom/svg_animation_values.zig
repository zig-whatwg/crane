//! The values an <animate> or <animateTransform> gives an SVG attribute
//! whose SVG DOM type is not a string, an enumeration or a boolean (SVG
//! Animations 2 2.17's table; dom.smil.attribute_types): numbers, integers,
//! lengths, angles, the number, length and point lists, rects, the
//! number-optional-number and integer-optional-integer pairs,
//! preserveAspectRatio and transform lists - parsed with the attribute's own
//! grammar (dom.svg_values), combined by SMIL Animation 3.2.2-3.3.6's
//! animation function (dom.smil.animation_function), and written back as
//! attribute text that the SVG DOM's animVal reads (dom.svg_reflection,
//! dom.svg_lists).
//!
//! Lane svgtyped1, batch D, #96. TODO(svgtyped1 batch D): every entry point
//! answers "no effect" until the typed operations land; this file is the
//! red commit's stub.
const std = @import("std");
const runtime = @import("runtime");
const attribute_types = @import("smil/attribute_types.zig");
const animation_function = @import("smil/animation_function.zig");
const lengths = @import("svg_lengths.zig");

const Allocator = std.mem.Allocator;

/// What a length value resolves against: the target element (its
/// viewport and font size) and the attribute's directionality. No element:
/// a detached length's bases (100 and 16px, dom.svg_lengths).
pub const Context = struct {
    element: ?*runtime.Instance = null,
    direction: lengths.Direction = .other,
};

/// An <animate> of an attribute of `value_type`: its value at `percent`
/// (0 to 1) of the simple duration in iteration `repeat` (0-based), over
/// `underlying` - the text of the sandwich's layer below, the attribute's
/// base value at the bottom (SMIL Animation 3.5) - as attribute text,
/// OWNED; null when the animation has no effect (an illegal value, 3.2.2).
pub fn animateValue(allocator: Allocator, value_type: attribute_types.Type, function: *const animation_function.Function, percent: f64, repeat: u32, underlying: ?[]const u8, context: Context) Allocator.Error!?[]u8 {
    _ = allocator;
    _ = value_type;
    _ = function;
    _ = percent;
    _ = repeat;
    _ = underlying;
    _ = context;
    return null;
}

/// An <animateTransform> whose type attribute is `transform_type` (null:
/// absent, translate): the transform list it gives at `percent` in
/// iteration `repeat` over `underlying` (the list below), OWNED; null when
/// it has no effect.
pub fn animateTransformValue(allocator: Allocator, transform_type: ?[]const u8, function: *const animation_function.Function, percent: f64, repeat: u32, underlying: ?[]const u8) Allocator.Error!?[]u8 {
    _ = allocator;
    _ = transform_type;
    _ = function;
    _ = percent;
    _ = repeat;
    _ = underlying;
    return null;
}
