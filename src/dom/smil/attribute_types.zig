//! The value type an <animate> element animates its target in: for an SVG
//! attribute, the type of the attribute (its SVG DOM reflection's type in
//! SVG 2's IDL: specs/idl/SVG.idl, filter-effects.idl, css-masking.idl,
//! svg-animations.idl); for a CSS property, the type Chrome and Safari
//! animate it as.
//!
//! The type decides how the animation function treats the values (SMIL
//! Animation 3.2.3: a type with no interpolation is animated discretely;
//! 3.3.6: only a type with addition is additive - SVG Animations 2 2.17's
//! "Additive?" column), and an attribute that is neither in this table nor a
//! CSS property is not animated by <animate> at all: all three browsers
//! animate only the attributes their SVG DOM reflects (Blink
//! SVGElement::PropertyFromAttribute -> kAnimatedUnknown, WebKit
//! SVGAttributeAnimator lookup, Gecko SVGElement::GetAnimatedAttr).
const std = @import("std");
const enums = @import("../svg_enumerations.zig");

pub const Type = enum {
    string,
    enumeration,
    boolean,
    integer,
    integer_optional_integer,
    number,
    number_optional_number,
    number_list,
    length,
    length_list,
    /// <marker orient>: an angle or a keyword (SVG 2 painting.html, orient).
    orient,
    rect,
    points,
    preserve_aspect_ratio,
    /// transform, gradientTransform, patternTransform: animated by
    /// <animateTransform> only (SVG Animations 2 2.16); <animate> leaves them
    /// (Blink SVGAnimateElement::ResolveTargetProperty: a transform list is
    /// kAnimatedUnknown).
    transform_list,
    color,
    path,

    /// SVG Animations 2 2.17's "Additive?" column, as Blink and WebKit apply
    /// it (Blink SVGAnimateElement::AnimatedPropertyTypeSupportsAddition):
    /// strings, keywords, booleans and preserveAspectRatio are not.
    pub fn supportsAddition(self: Type) bool {
        return switch (self) {
            .string, .enumeration, .boolean, .preserve_aspect_ratio => false,
            else => true,
        };
    }
};

const all = &[_][]const u8{};

/// SVGFilterPrimitiveStandardAttributes (filter-effects.idl): every filter
/// primitive element.
const filter_primitives = &[_][]const u8{
    "feBlend",           "feColorMatrix",     "feComponentTransfer", "feComposite", "feConvolveMatrix",
    "feDiffuseLighting", "feDisplacementMap", "feDropShadow",        "feFlood",     "feGaussianBlur",
    "feImage",           "feMerge",           "feMorphology",        "feOffset",    "feSpecularLighting",
    "feTile",            "feTurbulence",
};
/// The filter primitives with an `in` (in1) attribute.
const in1_elements = &[_][]const u8{
    "feBlend",           "feColorMatrix",     "feComponentTransfer", "feComposite",    "feConvolveMatrix",
    "feDiffuseLighting", "feDisplacementMap", "feDropShadow",        "feGaussianBlur", "feMergeNode",
    "feMorphology",      "feOffset",          "feSpecularLighting",  "feTile",
};
const transfer_functions = &[_][]const u8{ "feFuncR", "feFuncG", "feFuncB", "feFuncA" };
const gradients = &[_][]const u8{ "linearGradient", "radialGradient" };
const geometry_elements = &[_][]const u8{ "path", "rect", "circle", "ellipse", "line", "polyline", "polygon" };
const text_content = &[_][]const u8{ "text", "tspan", "textPath" };
const text_positioning = &[_][]const u8{ "text", "tspan" };
const fit_to_view_box = &[_][]const u8{ "svg", "symbol", "marker", "pattern", "view" };
/// SVGURIReference's elements whose href is animatable. SVG 2's <script>
/// href is "Animatable: no" (interact.html), and Blink and WebKit refuse it.
const uri_references = &[_][]const u8{ "a", "use", "textPath", "image", "linearGradient", "radialGradient", "pattern", "feImage", "mpath" };

const Entry = struct {
    /// The elements (SVG namespace local names) that have the attribute;
    /// empty: every SVG element.
    elements: []const []const u8,
    type: Type,
    /// An enumeration's keyword table (the one its SVGAnimatedEnumeration
    /// reflects through).
    keywords: ?*const enums.Table = null,
};

fn e(elements: []const []const u8, t: Type) Entry {
    return .{ .elements = elements, .type = t };
}

/// An enumeration and its keyword table.
fn k(elements: []const []const u8, keywords: *const enums.Table) Entry {
    return .{ .elements = elements, .type = .enumeration, .keywords = keywords };
}

/// Attribute local name -> the elements that have it and its type. A name
/// two interfaces give different types lists both.
const table = std.StaticStringMap([]const Entry).initComptime(.{
    // SVGElement
    .{ "class", &[_]Entry{e(all, .string)} },
    // SVGURIReference
    .{ "href", &[_]Entry{e(uri_references, .string)} },
    // SVGAElement
    .{ "target", &[_]Entry{e(&.{"a"}, .string)} },
    // SVGGraphicsElement, SVGGradientElement, SVGPatternElement, SVGClipPathElement
    .{ "transform", &[_]Entry{e(all, .transform_list)} },
    .{ "gradientTransform", &[_]Entry{e(gradients, .transform_list)} },
    .{ "patternTransform", &[_]Entry{e(&.{"pattern"}, .transform_list)} },
    // SVGGeometryElement
    .{ "pathLength", &[_]Entry{e(geometry_elements, .number)} },
    // SVGFitToViewBox; SVGImageElement, SVGFEImageElement
    .{ "viewBox", &[_]Entry{e(fit_to_view_box, .rect)} },
    .{ "preserveAspectRatio", &[_]Entry{ e(fit_to_view_box, .preserve_aspect_ratio), e(&.{ "image", "feImage" }, .preserve_aspect_ratio) } },
    // Lengths of the elements whose x/y/width/height are not CSS properties
    // (SVG 2 geometry properties cover svg, symbol, use, rect, image,
    // foreignObject, circle and ellipse: css.svg_presentation).
    .{ "x", &[_]Entry{ e(&.{ "pattern", "filter", "mask" }, .length), e(filter_primitives, .length), e(text_positioning, .length_list), e(&.{ "fePointLight", "feSpotLight" }, .number) } },
    .{ "y", &[_]Entry{ e(&.{ "pattern", "filter", "mask" }, .length), e(filter_primitives, .length), e(text_positioning, .length_list), e(&.{ "fePointLight", "feSpotLight" }, .number) } },
    .{ "width", &[_]Entry{ e(&.{ "pattern", "filter", "mask" }, .length), e(filter_primitives, .length) } },
    .{ "height", &[_]Entry{ e(&.{ "pattern", "filter", "mask" }, .length), e(filter_primitives, .length) } },
    .{ "z", &[_]Entry{e(&.{ "fePointLight", "feSpotLight" }, .number)} },
    .{ "x1", &[_]Entry{e(&.{ "line", "linearGradient" }, .length)} },
    .{ "y1", &[_]Entry{e(&.{ "line", "linearGradient" }, .length)} },
    .{ "x2", &[_]Entry{e(&.{ "line", "linearGradient" }, .length)} },
    .{ "y2", &[_]Entry{e(&.{ "line", "linearGradient" }, .length)} },
    .{ "cx", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    .{ "cy", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    .{ "r", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    .{ "fx", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    .{ "fy", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    .{ "fr", &[_]Entry{e(&.{"radialGradient"}, .length)} },
    // SVGPolylineElement, SVGPolygonElement (SVGAnimatedPoints)
    .{ "points", &[_]Entry{e(&.{ "polyline", "polygon" }, .points)} },
    // SVGTextContentElement, SVGTextPositioningElement, SVGTextPathElement
    .{ "textLength", &[_]Entry{e(text_content, .length)} },
    .{ "lengthAdjust", &[_]Entry{k(text_content, &enums.length_adjust)} },
    .{ "dx", &[_]Entry{ e(text_positioning, .length_list), e(&.{ "feDropShadow", "feOffset" }, .number) } },
    .{ "dy", &[_]Entry{ e(text_positioning, .length_list), e(&.{ "feDropShadow", "feOffset" }, .number) } },
    .{ "rotate", &[_]Entry{e(text_positioning, .number_list)} },
    .{ "startOffset", &[_]Entry{e(&.{"textPath"}, .length)} },
    .{ "method", &[_]Entry{k(&.{"textPath"}, &enums.text_path_method)} },
    .{ "spacing", &[_]Entry{k(&.{"textPath"}, &enums.text_path_spacing)} },
    .{ "side", &[_]Entry{k(&.{"textPath"}, &enums.text_path_side)} },
    // SVGMarkerElement
    .{ "refX", &[_]Entry{e(&.{"marker"}, .length)} },
    .{ "refY", &[_]Entry{e(&.{"marker"}, .length)} },
    .{ "markerUnits", &[_]Entry{k(&.{"marker"}, &enums.marker_units)} },
    .{ "markerWidth", &[_]Entry{e(&.{"marker"}, .length)} },
    .{ "markerHeight", &[_]Entry{e(&.{"marker"}, .length)} },
    .{ "orient", &[_]Entry{e(&.{"marker"}, .orient)} },
    // SVGGradientElement
    .{ "gradientUnits", &[_]Entry{k(gradients, &enums.gradient_units)} },
    .{ "spreadMethod", &[_]Entry{k(gradients, &enums.spread_method)} },
    // SVGStopElement
    .{ "offset", &[_]Entry{ e(&.{"stop"}, .number), e(transfer_functions, .number) } },
    // SVGPatternElement
    .{ "patternUnits", &[_]Entry{k(&.{"pattern"}, &enums.pattern_units)} },
    .{ "patternContentUnits", &[_]Entry{k(&.{"pattern"}, &enums.pattern_content_units)} },
    // SVGClipPathElement, SVGMaskElement, SVGFilterElement
    .{ "clipPathUnits", &[_]Entry{k(&.{"clipPath"}, &enums.clip_path_units)} },
    .{ "maskUnits", &[_]Entry{k(&.{"mask"}, &enums.mask_units)} },
    .{ "maskContentUnits", &[_]Entry{k(&.{"mask"}, &enums.mask_content_units)} },
    .{ "filterUnits", &[_]Entry{k(&.{"filter"}, &enums.filter_units)} },
    .{ "primitiveUnits", &[_]Entry{k(&.{"filter"}, &enums.primitive_units)} },
    // SVGFilterPrimitiveStandardAttributes and the filter primitives
    .{ "result", &[_]Entry{e(filter_primitives, .string)} },
    .{ "in", &[_]Entry{e(in1_elements, .string)} },
    .{ "in2", &[_]Entry{e(&.{ "feBlend", "feComposite", "feDisplacementMap" }, .string)} },
    .{ "mode", &[_]Entry{k(&.{"feBlend"}, &enums.fe_blend_mode)} },
    .{ "type", &[_]Entry{ k(&.{"feColorMatrix"}, &enums.fe_color_matrix_type), k(&.{"feTurbulence"}, &enums.fe_turbulence_type), k(transfer_functions, &enums.fe_component_transfer_type) } },
    .{ "values", &[_]Entry{e(&.{"feColorMatrix"}, .number_list)} },
    .{ "tableValues", &[_]Entry{e(transfer_functions, .number_list)} },
    .{ "slope", &[_]Entry{e(transfer_functions, .number)} },
    .{ "intercept", &[_]Entry{e(transfer_functions, .number)} },
    .{ "amplitude", &[_]Entry{e(transfer_functions, .number)} },
    .{ "exponent", &[_]Entry{e(transfer_functions, .number)} },
    .{ "operator", &[_]Entry{ k(&.{"feComposite"}, &enums.fe_composite_operator), k(&.{"feMorphology"}, &enums.fe_morphology_operator) } },
    .{ "k1", &[_]Entry{e(&.{"feComposite"}, .number)} },
    .{ "k2", &[_]Entry{e(&.{"feComposite"}, .number)} },
    .{ "k3", &[_]Entry{e(&.{"feComposite"}, .number)} },
    .{ "k4", &[_]Entry{e(&.{"feComposite"}, .number)} },
    .{ "order", &[_]Entry{e(&.{"feConvolveMatrix"}, .integer_optional_integer)} },
    .{ "kernelMatrix", &[_]Entry{e(&.{"feConvolveMatrix"}, .number_list)} },
    .{ "divisor", &[_]Entry{e(&.{"feConvolveMatrix"}, .number)} },
    .{ "bias", &[_]Entry{e(&.{"feConvolveMatrix"}, .number)} },
    .{ "targetX", &[_]Entry{e(&.{"feConvolveMatrix"}, .integer)} },
    .{ "targetY", &[_]Entry{e(&.{"feConvolveMatrix"}, .integer)} },
    .{ "edgeMode", &[_]Entry{ k(&.{"feConvolveMatrix"}, &enums.fe_convolve_matrix_edge_mode), k(&.{"feGaussianBlur"}, &enums.fe_gaussian_blur_edge_mode) } },
    .{ "kernelUnitLength", &[_]Entry{e(&.{ "feConvolveMatrix", "feDiffuseLighting", "feSpecularLighting" }, .number_optional_number)} },
    .{ "preserveAlpha", &[_]Entry{e(&.{"feConvolveMatrix"}, .boolean)} },
    .{ "surfaceScale", &[_]Entry{e(&.{ "feDiffuseLighting", "feSpecularLighting" }, .number)} },
    .{ "diffuseConstant", &[_]Entry{e(&.{"feDiffuseLighting"}, .number)} },
    .{ "specularConstant", &[_]Entry{e(&.{"feSpecularLighting"}, .number)} },
    .{ "specularExponent", &[_]Entry{e(&.{ "feSpecularLighting", "feSpotLight" }, .number)} },
    .{ "azimuth", &[_]Entry{e(&.{"feDistantLight"}, .number)} },
    .{ "elevation", &[_]Entry{e(&.{"feDistantLight"}, .number)} },
    .{ "pointsAtX", &[_]Entry{e(&.{"feSpotLight"}, .number)} },
    .{ "pointsAtY", &[_]Entry{e(&.{"feSpotLight"}, .number)} },
    .{ "pointsAtZ", &[_]Entry{e(&.{"feSpotLight"}, .number)} },
    .{ "limitingConeAngle", &[_]Entry{e(&.{"feSpotLight"}, .number)} },
    .{ "scale", &[_]Entry{e(&.{"feDisplacementMap"}, .number)} },
    .{ "xChannelSelector", &[_]Entry{k(&.{"feDisplacementMap"}, &enums.fe_channel_selector)} },
    .{ "yChannelSelector", &[_]Entry{k(&.{"feDisplacementMap"}, &enums.fe_channel_selector)} },
    .{ "stdDeviation", &[_]Entry{e(&.{ "feGaussianBlur", "feDropShadow" }, .number_optional_number)} },
    .{ "radius", &[_]Entry{e(&.{"feMorphology"}, .number_optional_number)} },
    .{ "baseFrequency", &[_]Entry{e(&.{"feTurbulence"}, .number_optional_number)} },
    .{ "numOctaves", &[_]Entry{e(&.{"feTurbulence"}, .integer)} },
    .{ "seed", &[_]Entry{e(&.{"feTurbulence"}, .number)} },
    .{ "stitchTiles", &[_]Entry{k(&.{"feTurbulence"}, &enums.fe_turbulence_stitch_tiles)} },
});

const xlink_namespace = "http://www.w3.org/1999/xlink";

/// The type of attribute (`namespace`, `local_name`) of the SVG element
/// `element` (its local name), or null when <animate> does not animate it.
/// xlink:href is href (SVG 2 struct.html: "xlink:href ... as href").
pub fn ofAttribute(element: []const u8, namespace: ?[]const u8, local_name: []const u8) ?Type {
    if (namespace) |ns| {
        if (!std.mem.eql(u8, ns, xlink_namespace) or !std.mem.eql(u8, local_name, "href")) return null;
    }
    return (entryOf(element, local_name) orelse return null).type;
}

/// The keyword table of enumerated attribute `local_name` of a `element`
/// element (no namespace), or null when it is not one.
pub fn enumerationOf(element: []const u8, local_name: []const u8) ?*const enums.Table {
    return (entryOf(element, local_name) orelse return null).keywords;
}

fn entryOf(element: []const u8, local_name: []const u8) ?Entry {
    const entries = table.get(local_name) orelse return null;
    for (entries) |entry| {
        if (entry.elements.len == 0) return entry;
        for (entry.elements) |name| {
            if (std.mem.eql(u8, name, element)) return entry;
        }
    }
    return null;
}

/// The type <animate> animates CSS property `name` in (SVG Animations 2 2.6
/// "attributeName ... a CSS property"), or null when it does not animate it.
///
/// Golden rule 2 (ruling smil2-2, 2026-12-02): Chrome and Safari animate the
/// properties of one fixed table - colors, numbers, lengths, a length list,
/// every other presentation property listed as a discrete string - and no
/// property outside it (Blink svg_animate_element.cc
/// AnimatedPropertyTypeForCSSAttribute; WebKit Source/WebCore/svg/properties/
/// SVGPropertyAnimatorFactory.h, attributeAnimatorCreator; both read
/// 2026-12-02). SVG 2's geometry properties keep their SVG DOM types
/// (lengths; d a path: Blink SVGElement::PropertyFromAttribute). Firefox,
/// the minority, interpolates every property Servo can (SMILCSSValueType).
/// No newer specification is involved; the majority's table is Crane's.
pub fn ofCssProperty(name: []const u8) ?Type {
    return css_table.get(name);
}

const css_table = std.StaticStringMap(Type).initComptime(.{
    .{ "color", .color },
    .{ "fill", .color },
    .{ "flood-color", .color },
    .{ "lighting-color", .color },
    .{ "stop-color", .color },
    .{ "stroke", .color },
    .{ "fill-opacity", .number },
    .{ "flood-opacity", .number },
    .{ "opacity", .number },
    .{ "stop-opacity", .number },
    .{ "stroke-miterlimit", .number },
    .{ "stroke-opacity", .number },
    .{ "font-size", .length },
    .{ "letter-spacing", .length },
    .{ "stroke-dashoffset", .length },
    .{ "stroke-width", .length },
    .{ "word-spacing", .length },
    .{ "stroke-dasharray", .length_list },
    .{ "alignment-baseline", .string },
    .{ "baseline-shift", .string },
    .{ "buffered-rendering", .string },
    .{ "clip-path", .string },
    .{ "clip-rule", .string },
    .{ "color-interpolation", .string },
    .{ "color-interpolation-filters", .string },
    .{ "color-rendering", .string },
    .{ "cursor", .string },
    .{ "display", .string },
    .{ "dominant-baseline", .string },
    .{ "fill-rule", .string },
    .{ "filter", .string },
    .{ "font-family", .string },
    .{ "font-stretch", .string },
    .{ "font-style", .string },
    .{ "font-variant", .string },
    .{ "font-weight", .string },
    .{ "image-rendering", .string },
    .{ "marker-end", .string },
    .{ "marker-mid", .string },
    .{ "marker-start", .string },
    .{ "mask", .string },
    .{ "mask-type", .string },
    .{ "overflow", .string },
    .{ "paint-order", .string },
    .{ "pointer-events", .string },
    .{ "shape-rendering", .string },
    .{ "stroke-linecap", .string },
    .{ "stroke-linejoin", .string },
    .{ "text-anchor", .string },
    .{ "text-decoration", .string },
    .{ "text-rendering", .string },
    .{ "vector-effect", .string },
    .{ "visibility", .string },
    // SVG 2 geometry properties: their attributes' SVG DOM types.
    .{ "x", .length },
    .{ "y", .length },
    .{ "width", .length },
    .{ "height", .length },
    .{ "cx", .length },
    .{ "cy", .length },
    .{ "r", .length },
    .{ "rx", .length },
    .{ "ry", .length },
    .{ "d", .path },
    // The transform presentation attributes: <animateTransform> only.
    .{ "transform", .transform_list },
    .{ "gradientTransform", .transform_list },
    .{ "patternTransform", .transform_list },
});
