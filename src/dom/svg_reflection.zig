//! How the SVG DOM reflects a typed content attribute (SVG 2 types.html
//! 4.3.4 "Reflecting content attributes in the DOM", 4.3.5 "Synchronizing
//! reflected values"): each reflected attribute's descriptor - its name,
//! its value's grammar, its initial value - and the steps every reflecting
//! object shares:
//!
//! - the BASE value: the attribute's value parsed by its grammar, "using
//!   the attribute's initial value if it is not present or invalid";
//! - the ANIMATED value: what a running SVG animation sets the attribute
//!   to (dom.smil.document_animations), parsed the same way, else the base
//!   value - animVal reports the animated value in all three browsers, not
//!   SVG 2 4.6's alias of baseVal (ruling svgtyped1-1, extending
//!   svgenum1-3: svg/animations/*.html read typed animVals that pass in
//!   Chrome, Firefox and Safari);
//! - setting: the new value serialized (dom.svg_values) and written with
//!   DOM's "set an attribute value" (4.3.5 "reserialize").
//!
//! Nothing is cached: a reflecting object (SVGAnimatedNumber, SVGAngle,
//! SVGRect, ...) keeps its element and descriptor and reads the attribute
//! on every access, so 4.3.5's synchronize steps hold by construction, as
//! Gecko's SVGAnimatedNumber and its kin read their element's attribute.
//!
//! The descriptor tables below are the one place each reflected
//! attribute's initial value is written, each from its spec's attribute
//! definition table (types.html 4.2) and checked by WPT's
//! svg/types/scripted/SVGAnimated*-initial-values.html. An element's impl
//! names its descriptor when it makes the reflecting object, as
//! SVGAnimatedEnumeration's owners name their keyword table
//! (dom.svg_enumerations). Lane svgtyped1, #96.
const std = @import("std");
const runtime = @import("runtime");
const element_data = @import("element_data.zig");
const element_attributes = @import("element_attributes.zig");
const document_animations = @import("smil/document_animations.zig");
const values = @import("svg_values.zig");
const lengths = @import("svg_lengths.zig");

pub const Angle = values.Angle;
pub const Rect = values.Rect;
pub const PreserveAspectRatio = values.PreserveAspectRatio;

/// Which value of the attribute a reflecting object reads.
pub const Which = enum { base, animated };

/// One half of a <number-optional-number> or <integer-optional-integer>
/// attribute, or the whole of a single-valued one.
pub const Part = enum { whole, first, second };

/// A reflected attribute that takes a number (SVGAnimatedNumber).
pub const Number = struct {
    attribute: []const u8,
    initial: f32,
    part: Part = .whole,
    /// <number> | <percentage>: the stop element's offset.
    percentage: bool = false,
};

/// A reflected attribute that takes an integer (SVGAnimatedInteger).
pub const Integer = struct {
    attribute: []const u8,
    initial: i32,
    part: Part = .whole,
};

/// A reflected attribute that takes a boolean (SVGAnimatedBoolean).
pub const Boolean = struct {
    attribute: []const u8,
    initial: bool,
};

// ============================================================================
// Reading an attribute
// ============================================================================

/// The attribute's text (null namespace), or null when it is absent.
/// BORROWED until the element's attributes next change.
pub fn baseText(element: *runtime.Instance, attribute: []const u8) ?[]const u8 {
    const data = element_data.of(element) orelse return null;
    const entry = element_data.getAttributeByNamespaceAndLocalName(data, null, attribute) orelse return null;
    return entry.value;
}

/// The attribute's animated text when an animation sets it, else its
/// text. BORROWED.
pub fn text(element: *runtime.Instance, attribute: []const u8, which: Which) ?[]const u8 {
    if (which == .animated) {
        if (document_animations.animatedAttributeValue(element, null, attribute)) |animated| return animated;
    }
    return baseText(element, attribute);
}

/// Write `value` as the attribute (4.3.5 reserialize; DOM "set an
/// attribute value").
pub fn write(element: *runtime.Instance, attribute: []const u8, value: []const u8) element_attributes.Error!void {
    try element_attributes.set(element, attribute, value, .{});
}

// ============================================================================
// Numbers and integers (types.html 4.6.3, 4.6.4)
// ============================================================================

fn numberPair(descriptor: *const Number, attribute_text: ?[]const u8) values.Pair(f32) {
    const initial: values.Pair(f32) = .{ .first = descriptor.initial, .second = null };
    const t = attribute_text orelse return initial;
    return values.parseNumberOptionalNumber(t) orelse initial;
}

fn singleNumber(descriptor: *const Number, attribute_text: ?[]const u8) f32 {
    const t = attribute_text orelse return descriptor.initial;
    const parsed = if (descriptor.percentage) values.parseNumberOrPercentage(t) else values.parseNumber(t);
    return parsed orelse descriptor.initial;
}

/// Getter steps 1-3 of SVGAnimatedNumber's baseVal and animVal (4.6.4).
pub fn number(element: *runtime.Instance, descriptor: *const Number, which: Which) f32 {
    const t = text(element, descriptor.attribute, which);
    return switch (descriptor.part) {
        .whole => singleNumber(descriptor, t),
        .first => numberPair(descriptor, t).first,
        // Step 2.2: "Return the second value in value if it has been
        // explicitly specified, and if not, return the implicit value".
        .second => numberPair(descriptor, t).secondOrFirst(),
    };
}

/// SVGAnimatedNumber's baseVal setter (4.6.4 steps 1-5).
pub fn setNumber(element: *runtime.Instance, descriptor: *const Number, value: f32) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    switch (descriptor.part) {
        .whole => try values.appendNumber(&out, allocator, value),
        .first, .second => {
            // Step 3: the other number keeps its current value.
            const current = numberPair(descriptor, baseText(element, descriptor.attribute));
            var first = current.first;
            var second = current.secondOrFirst();
            if (descriptor.part == .first) first = value else second = value;
            try values.appendPair(f32, &out, allocator, first, second);
        },
    }
    try write(element, descriptor.attribute, out.items);
}

/// Set both numbers of a <number-optional-number> attribute (Filter
/// Effects 1 setStdDeviation(x, y): "set the stdDeviation attribute").
pub fn setNumberPair(element: *runtime.Instance, attribute: []const u8, first: f32, second: f32) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendPair(f32, &out, allocator, first, second);
    try write(element, attribute, out.items);
}

fn integerPair(descriptor: *const Integer, attribute_text: ?[]const u8) values.Pair(i32) {
    const initial: values.Pair(i32) = .{ .first = descriptor.initial, .second = null };
    const t = attribute_text orelse return initial;
    return values.parseIntegerOptionalInteger(t) orelse initial;
}

/// Getter steps 1-3 of SVGAnimatedInteger's baseVal and animVal (4.6.3).
pub fn integer(element: *runtime.Instance, descriptor: *const Integer, which: Which) i32 {
    const t = text(element, descriptor.attribute, which);
    return switch (descriptor.part) {
        .whole => if (t) |v| values.parseInteger(v) orelse descriptor.initial else descriptor.initial,
        .first => integerPair(descriptor, t).first,
        .second => integerPair(descriptor, t).secondOrFirst(),
    };
}

/// SVGAnimatedInteger's baseVal setter (4.6.3 steps 1-5).
pub fn setInteger(element: *runtime.Instance, descriptor: *const Integer, value: i32) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    switch (descriptor.part) {
        .whole => try values.appendInteger(&out, allocator, value),
        .first, .second => {
            const current = integerPair(descriptor, baseText(element, descriptor.attribute));
            var first = current.first;
            var second = current.secondOrFirst();
            if (descriptor.part == .first) first = value else second = value;
            try values.appendPair(i32, &out, allocator, first, second);
        },
    }
    try write(element, descriptor.attribute, out.items);
}

// ============================================================================
// Booleans (types.html 4.6.1)
// ============================================================================

/// SVGAnimatedBoolean's baseVal and animVal: the attribute's value, its
/// initial value when absent or invalid.
pub fn boolean(element: *runtime.Instance, descriptor: *const Boolean, which: Which) bool {
    const t = text(element, descriptor.attribute, which) orelse return descriptor.initial;
    return values.parseBoolean(t) orelse descriptor.initial;
}

/// SVGAnimatedBoolean's baseVal setter: "true" or "false" (4.3.5
/// reserialize, boolean).
pub fn setBoolean(element: *runtime.Instance, descriptor: *const Boolean, value: bool) element_attributes.Error!void {
    try write(element, descriptor.attribute, if (value) "true" else "false");
}

// ============================================================================
// orient's angle (painting.html 13.12.1, types.html 4.6.6)
// ============================================================================

/// The marker's orient attribute: "auto | auto-start-reverse | <angle> |
/// <number>", initial value 0.
pub const orient_attribute = "orient";

/// orientAngle's SVGAngle value (4.6.6): the angle orient says, or 0 in
/// unspecified units when it is a keyword, absent or invalid (WPT
/// svg/types/scripted/SVGAnimatedEnumeration-SVGMarkerElement.html: after
/// setOrientToAuto, value 0 and SVG_ANGLETYPE_UNSPECIFIED).
pub fn orientAngle(element: *runtime.Instance, which: Which) Angle {
    const t = text(element, orient_attribute, which) orelse return .{ .value = 0 };
    return values.parseAngle(t) orelse .{ .value = 0 };
}

/// Reserialize orient with `angle` (4.3.5: an SVGAngle's valueAsString).
pub fn setOrientAngle(element: *runtime.Instance, angle: Angle) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendAngle(&out, allocator, angle);
    try write(element, orient_attribute, out.items);
}

// ============================================================================
// viewBox (types.html 4.6.8, coords.html 8.6)
// ============================================================================

pub const view_box_attribute = "viewBox";

/// The viewBox rectangle: initial value "as if not specified", reflected
/// as a zero rect (4.3.6).
pub fn viewBox(element: *runtime.Instance, which: Which) Rect {
    const t = text(element, view_box_attribute, which) orelse return .{};
    return values.parseViewBox(t) orelse .{};
}

/// Reserialize viewBox with `rect` (4.6.8: whenever a component of the
/// baseVal rect changes).
pub fn setViewBox(element: *runtime.Instance, rect: Rect) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendRect(&out, allocator, rect);
    try write(element, view_box_attribute, out.items);
}

// ============================================================================
// preserveAspectRatio (coords.html 8.15.4)
// ============================================================================

pub const preserve_aspect_ratio_attribute = "preserveAspectRatio";

/// The preserveAspectRatio value: initial "xMidYMid meet".
pub fn preserveAspectRatio(element: *runtime.Instance, which: Which) PreserveAspectRatio {
    const t = text(element, preserve_aspect_ratio_attribute, which) orelse return .{};
    return values.parsePreserveAspectRatio(t) orelse .{};
}

/// Set preserveAspectRatio to `value` (8.15.4 align setter steps 3-7).
pub fn setPreserveAspectRatio(element: *runtime.Instance, value: PreserveAspectRatio) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendPreserveAspectRatio(&out, allocator, value);
    try write(element, preserve_aspect_ratio_attribute, out.items);
}

// ============================================================================
// Lengths (types.html 4.6.5)
// ============================================================================

/// A reflected attribute that takes a length (SVGAnimatedLength): its
/// initial value and the directionality its percentages resolve with.
pub const LengthAttribute = struct {
    attribute: []const u8,
    initial: values.Length = .{},
    direction: lengths.Direction,
};

/// The attribute's length, the initial value when absent or invalid.
pub fn length(element: *runtime.Instance, descriptor: *const LengthAttribute, which: Which) values.Length {
    const t = text(element, descriptor.attribute, which) orelse return descriptor.initial;
    return values.parseLength(t) orelse descriptor.initial;
}

/// Reserialize the attribute with `value` (4.3.5: an SVGLength's
/// valueAsString).
pub fn setLength(element: *runtime.Instance, descriptor: *const LengthAttribute, value: values.Length) element_attributes.Error!void {
    const allocator = element.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendLength(&out, allocator, value);
    try write(element, descriptor.attribute, out.items);
}

// ============================================================================
// The descriptor tables: each attribute's grammar and initial value
// ============================================================================

/// SVG 2 paths.html / shapes.html: pathLength, "<number> | none", the DOM
/// reading an absent value as 0 (SVGAnimatedNumber-initial-values.html).
pub const path_length: Number = .{ .attribute = "pathLength", .initial = 0 };

/// SVG 2 pservers.html 14.4.3 stop offset: <number> | <percentage>, 0.
pub const stop_offset: Number = .{ .attribute = "offset", .initial = 0, .percentage = true };

/// Filter Effects 1 9.6.1 (feFuncR/G/B/A): slope 1, intercept 0, amplitude
/// 1, exponent 1, offset 0.
pub const transfer_function = struct {
    pub const slope: Number = .{ .attribute = "slope", .initial = 1 };
    pub const intercept: Number = .{ .attribute = "intercept", .initial = 0 };
    pub const amplitude: Number = .{ .attribute = "amplitude", .initial = 1 };
    pub const exponent: Number = .{ .attribute = "exponent", .initial = 1 };
    pub const offset: Number = .{ .attribute = "offset", .initial = 0 };
};

/// Filter Effects 1 9.8 feComposite: k1-k4, 0.
pub const fe_composite = struct {
    pub const k1: Number = .{ .attribute = "k1", .initial = 0 };
    pub const k2: Number = .{ .attribute = "k2", .initial = 0 };
    pub const k3: Number = .{ .attribute = "k3", .initial = 0 };
    pub const k4: Number = .{ .attribute = "k4", .initial = 0 };
};

/// kernelUnitLength (feConvolveMatrix, feDiffuseLighting,
/// feSpecularLighting): <number-optional-number>, the DOM reading 0 when
/// absent; the second number defaults to the first.
pub const kernel_unit_length = struct {
    pub const x: Number = .{ .attribute = "kernelUnitLength", .initial = 0, .part = .first };
    pub const y: Number = .{ .attribute = "kernelUnitLength", .initial = 0, .part = .second };
};

/// Filter Effects 1 9.9 feConvolveMatrix: order 3 (its second integer
/// defaulting to the first), divisor 1 in the DOM, bias 0, targetX and
/// targetY 0 in the DOM (SVGAnimatedInteger-initial-values.html,
/// SVGAnimatedNumber-initial-values.html), preserveAlpha false.
pub const fe_convolve_matrix = struct {
    pub const order_x: Integer = .{ .attribute = "order", .initial = 3, .part = .first };
    pub const order_y: Integer = .{ .attribute = "order", .initial = 3, .part = .second };
    pub const target_x: Integer = .{ .attribute = "targetX", .initial = 0 };
    pub const target_y: Integer = .{ .attribute = "targetY", .initial = 0 };
    pub const divisor: Number = .{ .attribute = "divisor", .initial = 1 };
    pub const bias: Number = .{ .attribute = "bias", .initial = 0 };
    pub const preserve_alpha: Boolean = .{ .attribute = "preserveAlpha", .initial = false };
};

/// Filter Effects 1 9.10 / 9.21 feDiffuseLighting and feSpecularLighting:
/// surfaceScale 1, diffuseConstant 1, specularConstant 1,
/// specularExponent 1.
pub const lighting = struct {
    pub const surface_scale: Number = .{ .attribute = "surfaceScale", .initial = 1 };
    pub const diffuse_constant: Number = .{ .attribute = "diffuseConstant", .initial = 1 };
    pub const specular_constant: Number = .{ .attribute = "specularConstant", .initial = 1 };
    pub const specular_exponent: Number = .{ .attribute = "specularExponent", .initial = 1 };
};

/// Filter Effects 1 9.11 feDisplacementMap: scale 0.
pub const fe_displacement_map_scale: Number = .{ .attribute = "scale", .initial = 0 };

/// Filter Effects 1 9.12 feDistantLight: azimuth 0, elevation 0.
pub const fe_distant_light = struct {
    pub const azimuth: Number = .{ .attribute = "azimuth", .initial = 0 };
    pub const elevation: Number = .{ .attribute = "elevation", .initial = 0 };
};

/// Filter Effects 1 9.18 / 9.22 fePointLight and feSpotLight: x, y, z,
/// pointsAtX/Y/Z 0, specularExponent 1, limitingConeAngle 0 in the DOM.
pub const light_source = struct {
    pub const x: Number = .{ .attribute = "x", .initial = 0 };
    pub const y: Number = .{ .attribute = "y", .initial = 0 };
    pub const z: Number = .{ .attribute = "z", .initial = 0 };
    pub const points_at_x: Number = .{ .attribute = "pointsAtX", .initial = 0 };
    pub const points_at_y: Number = .{ .attribute = "pointsAtY", .initial = 0 };
    pub const points_at_z: Number = .{ .attribute = "pointsAtZ", .initial = 0 };
    pub const specular_exponent: Number = .{ .attribute = "specularExponent", .initial = 1 };
    pub const limiting_cone_angle: Number = .{ .attribute = "limitingConeAngle", .initial = 0 };
};

/// Filter Effects 1 9.13 feDropShadow: dx 2, dy 2, stdDeviation 2.
pub const fe_drop_shadow = struct {
    pub const dx: Number = .{ .attribute = "dx", .initial = 2 };
    pub const dy: Number = .{ .attribute = "dy", .initial = 2 };
    pub const std_deviation_x: Number = .{ .attribute = "stdDeviation", .initial = 2, .part = .first };
    pub const std_deviation_y: Number = .{ .attribute = "stdDeviation", .initial = 2, .part = .second };
};

/// Filter Effects 1 9.15 feGaussianBlur: stdDeviation 0.
pub const fe_gaussian_blur = struct {
    pub const std_deviation_x: Number = .{ .attribute = "stdDeviation", .initial = 0, .part = .first };
    pub const std_deviation_y: Number = .{ .attribute = "stdDeviation", .initial = 0, .part = .second };
};

/// Filter Effects 1 9.19 feMorphology: radius 0.
pub const fe_morphology = struct {
    pub const radius_x: Number = .{ .attribute = "radius", .initial = 0, .part = .first };
    pub const radius_y: Number = .{ .attribute = "radius", .initial = 0, .part = .second };
};

/// Filter Effects 1 9.20 feOffset: dx 0, dy 0.
pub const fe_offset = struct {
    pub const dx: Number = .{ .attribute = "dx", .initial = 0 };
    pub const dy: Number = .{ .attribute = "dy", .initial = 0 };
};

/// Filter Effects 1 9.24 feTurbulence: baseFrequency 0, numOctaves 1,
/// seed 0.
pub const fe_turbulence = struct {
    pub const base_frequency_x: Number = .{ .attribute = "baseFrequency", .initial = 0, .part = .first };
    pub const base_frequency_y: Number = .{ .attribute = "baseFrequency", .initial = 0, .part = .second };
    pub const num_octaves: Integer = .{ .attribute = "numOctaves", .initial = 1 };
    pub const seed: Number = .{ .attribute = "seed", .initial = 0 };
};

fn len(attribute: []const u8, direction: lengths.Direction, initial: values.Length) LengthAttribute {
    return .{ .attribute = attribute, .direction = direction, .initial = initial };
}
const zero: values.Length = .{};
fn percent(value: f32) values.Length {
    return .{ .value = value, .unit = .percentage };
}

/// The length attributes' initial values, from their elements' attribute
/// tables (SVG 2 struct.html, shapes.html, embedded.html, pservers.html,
/// painting.html, text.html; Filter Effects 1; CSS Masking 1), as WPT's
/// svg/types/scripted/SVGAnimatedLength-initial-values.html checks them.
/// The geometry properties' initial values are their properties' (0; auto
/// reads as 0, and an svg element's width and height as 100%).
/// Directionality (types.html 4.5.2): x-like lengths horizontal, y-like
/// vertical, r and fr other; textLength and startOffset horizontal, as Blink
/// gives them SVGLengthMode::kWidth (svg_text_content_element.cc
/// SVGAnimatedTextLength, svg_text_path_element.cc start_offset_).
pub const lengths_of = struct {
    pub const x = len("x", .horizontal, zero);
    pub const y = len("y", .vertical, zero);
    pub const width = len("width", .horizontal, zero);
    pub const height = len("height", .vertical, zero);
    pub const svg_width = len("width", .horizontal, percent(100));
    pub const svg_height = len("height", .vertical, percent(100));
    pub const rx = len("rx", .horizontal, zero);
    pub const ry = len("ry", .vertical, zero);
    pub const cx = len("cx", .horizontal, zero);
    pub const cy = len("cy", .vertical, zero);
    pub const r = len("r", .other, zero);
    pub const x1 = len("x1", .horizontal, zero);
    pub const y1 = len("y1", .vertical, zero);
    pub const x2 = len("x2", .horizontal, zero);
    pub const y2 = len("y2", .vertical, zero);
    /// linearGradient: x1, y1, y2 0%, x2 100% (pservers.html 14.2.2).
    pub const gradient_x1 = len("x1", .horizontal, percent(0));
    pub const gradient_y1 = len("y1", .vertical, percent(0));
    pub const gradient_x2 = len("x2", .horizontal, percent(100));
    pub const gradient_y2 = len("y2", .vertical, percent(0));
    /// radialGradient: cx, cy, r, fx, fy 50%, fr 0% (pservers.html 14.2.3).
    pub const radial_cx = len("cx", .horizontal, percent(50));
    pub const radial_cy = len("cy", .vertical, percent(50));
    pub const radial_r = len("r", .other, percent(50));
    pub const radial_fx = len("fx", .horizontal, percent(50));
    pub const radial_fy = len("fy", .vertical, percent(50));
    pub const radial_fr = len("fr", .other, percent(0));
    /// marker: refX, refY 0, markerWidth, markerHeight 3 (painting.html 13.7.2).
    pub const ref_x = len("refX", .horizontal, zero);
    pub const ref_y = len("refY", .vertical, zero);
    pub const marker_width = len("markerWidth", .horizontal, .{ .value = 3 });
    pub const marker_height = len("markerHeight", .vertical, .{ .value = 3 });
    pub const text_length = len("textLength", .horizontal, zero);
    pub const start_offset = len("startOffset", .horizontal, zero);
    /// filter and mask: x, y -10%, width, height 120% (Filter Effects 1 6,
    /// CSS Masking 1 7.1).
    pub const region_x = len("x", .horizontal, percent(-10));
    pub const region_y = len("y", .vertical, percent(-10));
    pub const region_width = len("width", .horizontal, percent(120));
    pub const region_height = len("height", .vertical, percent(120));
    /// Filter primitives: x, y 0%, width, height 100% (Filter Effects 1 7.1).
    pub const primitive_x = len("x", .horizontal, percent(0));
    pub const primitive_y = len("y", .vertical, percent(0));
    pub const primitive_width = len("width", .horizontal, percent(100));
    pub const primitive_height = len("height", .vertical, percent(100));
};
