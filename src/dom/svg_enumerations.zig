//! The keyword tables SVGAnimatedEnumeration reflects through (SVG 2 4.6.2,
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAnimatedEnumeration):
//! for each enumerated attribute, its keywords with their "numeric type
//! value" - the IDL constant its interface names for that keyword - and the
//! attribute's initial value (types.html#TermInitialValue), which an absent
//! or invalid attribute takes.
//!
//! A keyword matches only literally (types.html#InvalidValues: a value that
//! does not match the attribute's grammar is invalid), as Blink's
//! SVGEnumerationMap::ValueFromName and Gecko's SVGAnimatedEnumeration::
//! SetBaseValueAtom compare. WPT pins it:
//! svg/types/scripted/SVGAnimatedEnumeration-keywords.html (case-sensitive).
//!
//! The owner's impl names its table when it makes the reflecting object
//! (interfaces.SVGAnimatedEnumeration.initWith's `keywords`); the tables are
//! static, so the object only borrows one.

const std = @import("std");

pub const Keyword = struct {
    name: []const u8,
    value: u16,
};

pub const Table = struct {
    keywords: []const Keyword,
    /// The numeric type value of the attribute's initial value.
    initial: u16,
    /// `orient` alone reflects the TYPE of its value (SVG 2 4.6.2: "or to
    /// reflect the type of value that an animatable attribute has (done only
    /// by the orientType IDL attribute for the marker element's orient
    /// attribute)").
    kind: Kind = .keywords,
};

pub const Kind = enum { keywords, orient };

/// Getter steps 1-2: the numeric type value of `attribute_value` (null when
/// the attribute is absent), the initial value's when it is absent or
/// invalid.
pub fn valueOf(table: *const Table, attribute_value: ?[]const u8) u16 {
    const value = attribute_value orelse return table.initial;
    for (table.keywords) |keyword| {
        if (std.mem.eql(u8, keyword.name, value)) return keyword.value;
    }
    // orient = "auto | auto-start-reverse | <angle> | <number>" (SVG 2
    // painting.html#OrientAttribute): any other value is an angle, or invalid
    // and so the initial value "0", an angle too.
    return table.initial;
}

/// Setter steps 2-4: the string `value` sets the reflected attribute to,
/// or null when `value` is 0 or no keyword's numeric type value (step 2's
/// TypeError).
pub fn keywordOf(table: *const Table, value: u16) ?[]const u8 {
    if (value == 0) return null;
    // Step 3: orientType's SVG_MARKER_ORIENT_ANGLE sets orient to "0".
    if (table.kind == .orient and value == orient_angle) return "0";
    for (table.keywords) |keyword| {
        if (keyword.value == value) return keyword.name;
    }
    return null;
}

// SVGUnitTypes (SVG 2 types.html#InterfaceSVGUnitTypes).
const user_space_on_use: u16 = 1;
const object_bounding_box: u16 = 2;
const unit_keywords = [_]Keyword{
    .{ .name = "userSpaceOnUse", .value = user_space_on_use },
    .{ .name = "objectBoundingBox", .value = object_bounding_box },
};

/// CSS Masking 1 clipPathUnits: "If clipPathUnits is not specified, then the
/// effect is as if a value of userSpaceOnUse were specified."
pub const clip_path_units: Table = .{ .keywords = &unit_keywords, .initial = user_space_on_use };
/// CSS Masking 1 maskUnits: as if objectBoundingBox were specified.
pub const mask_units: Table = .{ .keywords = &unit_keywords, .initial = object_bounding_box };
/// CSS Masking 1 maskContentUnits: as if userSpaceOnUse were specified.
pub const mask_content_units: Table = .{ .keywords = &unit_keywords, .initial = user_space_on_use };
/// Filter Effects 1 7 (filter region): the initial value for filterUnits is objectBoundingBox.
pub const filter_units: Table = .{ .keywords = &unit_keywords, .initial = object_bounding_box };
/// Filter Effects 1 7: the initial value for primitiveUnits is userSpaceOnUse.
pub const primitive_units: Table = .{ .keywords = &unit_keywords, .initial = user_space_on_use };
/// SVG 2 pservers.html#LinearGradientElementGradientUnitsAttribute: initial objectBoundingBox.
pub const gradient_units: Table = .{ .keywords = &unit_keywords, .initial = object_bounding_box };
/// SVG 2 pservers.html#PatternElementPatternUnitsAttribute: initial objectBoundingBox.
pub const pattern_units: Table = .{ .keywords = &unit_keywords, .initial = object_bounding_box };
/// SVG 2 pservers.html#PatternElementPatternContentUnitsAttribute: initial userSpaceOnUse.
pub const pattern_content_units: Table = .{ .keywords = &unit_keywords, .initial = user_space_on_use };

/// SVG 2 pservers.html spreadMethod = "pad | reflect | repeat", initial pad
/// (SVGGradientElement SVG_SPREADMETHOD_*).
pub const spread_method: Table = .{ .keywords = &.{
    .{ .name = "pad", .value = 1 },
    .{ .name = "reflect", .value = 2 },
    .{ .name = "repeat", .value = 3 },
}, .initial = 1 };

/// SVG 2 painting.html markerUnits = "strokeWidth | userSpaceOnUse", initial
/// strokeWidth (SVGMarkerElement SVG_MARKERUNITS_*).
pub const marker_units: Table = .{ .keywords = &.{
    .{ .name = "userSpaceOnUse", .value = 1 },
    .{ .name = "strokeWidth", .value = 2 },
}, .initial = 2 };

/// SVGMarkerElement SVG_MARKER_ORIENT_ANGLE.
const orient_angle: u16 = 2;

/// SVG 2 painting.html orientType: the type of orient's value; orient's
/// initial value is "0", an angle (SVG_MARKER_ORIENT_*).
pub const orient_type: Table = .{ .keywords = &.{
    .{ .name = "auto", .value = 1 },
    .{ .name = "auto-start-reverse", .value = 3 },
}, .initial = orient_angle, .kind = .orient };

/// SVG 2 text.html lengthAdjust = "spacing | spacingAndGlyphs", initial
/// spacing (SVGTextContentElement LENGTHADJUST_*).
pub const length_adjust: Table = .{ .keywords = &.{
    .{ .name = "spacing", .value = 1 },
    .{ .name = "spacingAndGlyphs", .value = 2 },
}, .initial = 1 };

/// SVG 2 text.html textPath method = "align | stretch", initial align
/// (TEXTPATH_METHODTYPE_*).
pub const text_path_method: Table = .{ .keywords = &.{
    .{ .name = "align", .value = 1 },
    .{ .name = "stretch", .value = 2 },
}, .initial = 1 };

/// SVG 2 text.html textPath spacing = "auto | exact", initial exact
/// (TEXTPATH_SPACINGTYPE_*).
pub const text_path_spacing: Table = .{ .keywords = &.{
    .{ .name = "auto", .value = 1 },
    .{ .name = "exact", .value = 2 },
}, .initial = 2 };

/// SVG 2 text.html textPath side = "left | right", initial left
/// (TEXTPATH_SIDETYPE_*).
pub const text_path_side: Table = .{ .keywords = &.{
    .{ .name = "left", .value = 1 },
    .{ .name = "right", .value = 2 },
}, .initial = 1 };

/// Filter Effects 1 9.5 feBlend mode = <blend-mode>, initial normal
/// (SVG_FEBLEND_MODE_*). <blend-mode> is Compositing 1's sixteen keywords:
/// not plus-darker or plus-lighter (SVGAnimatedEnumeration-invalid-values.html).
pub const fe_blend_mode: Table = .{ .keywords = &.{
    .{ .name = "normal", .value = 1 },
    .{ .name = "multiply", .value = 2 },
    .{ .name = "screen", .value = 3 },
    .{ .name = "darken", .value = 4 },
    .{ .name = "lighten", .value = 5 },
    .{ .name = "overlay", .value = 6 },
    .{ .name = "color-dodge", .value = 7 },
    .{ .name = "color-burn", .value = 8 },
    .{ .name = "hard-light", .value = 9 },
    .{ .name = "soft-light", .value = 10 },
    .{ .name = "difference", .value = 11 },
    .{ .name = "exclusion", .value = 12 },
    .{ .name = "hue", .value = 13 },
    .{ .name = "saturation", .value = 14 },
    .{ .name = "color", .value = 15 },
    .{ .name = "luminosity", .value = 16 },
}, .initial = 1 };

/// Filter Effects 1 9.6 feColorMatrix type, initial matrix
/// (SVG_FECOLORMATRIX_TYPE_*).
pub const fe_color_matrix_type: Table = .{ .keywords = &.{
    .{ .name = "matrix", .value = 1 },
    .{ .name = "saturate", .value = 2 },
    .{ .name = "hueRotate", .value = 3 },
    .{ .name = "luminanceToAlpha", .value = 4 },
}, .initial = 1 };

/// Filter Effects 1 9.7 feFuncX type, initial identity
/// (SVG_FECOMPONENTTRANSFER_TYPE_*).
pub const fe_component_transfer_type: Table = .{ .keywords = &.{
    .{ .name = "identity", .value = 1 },
    .{ .name = "table", .value = 2 },
    .{ .name = "discrete", .value = 3 },
    .{ .name = "linear", .value = 4 },
    .{ .name = "gamma", .value = 5 },
}, .initial = 1 };

/// Filter Effects 1 9.8 feComposite operator = "over | in | out | atop | xor
/// | lighter | arithmetic", initial over (SVG_FECOMPOSITE_OPERATOR_*).
///
/// Golden rule 2, browsers' majority (ruling svgenum1-4): the grammar has
/// lighter but the spec's IDL names no constant for it, so the spec gives
/// it no numeric type value. Firefox and WebKit number it 7
/// (SVG_FECOMPOSITE_OPERATOR_LIGHTER in mozilla-firefox dom/webidl/
/// SVGFECompositeElement.webidl and WebKit Source/WebCore/svg/
/// SVGFECompositeElement.idl); Blink parses it but caps the exposed values
/// at ARITHMETIC (svg_fe_composite_element.cc GetEnumerationMap<
/// CompositeOperationType>, SVGEnumeration::Value() reads 0 above the cap,
/// svg_animated_enumeration_base.cc setBaseVal throws). wpt.fyi 2026-11-30
/// (fe0710b861): SVGAnimatedEnumeration-SVGFECompositeElement.html Chrome 0/1,
/// Firefox 1/1, Safari 1/1. No newer spec is involved.
pub const fe_composite_operator: Table = .{ .keywords = &.{
    .{ .name = "over", .value = 1 },
    .{ .name = "in", .value = 2 },
    .{ .name = "out", .value = 3 },
    .{ .name = "atop", .value = 4 },
    .{ .name = "xor", .value = 5 },
    .{ .name = "arithmetic", .value = 6 },
    .{ .name = "lighter", .value = 7 },
}, .initial = 1 };

/// SVG_EDGEMODE_* (Filter Effects 1 feConvolveMatrix and feGaussianBlur).
const edge_mode_keywords = [_]Keyword{
    .{ .name = "duplicate", .value = 1 },
    .{ .name = "wrap", .value = 2 },
    .{ .name = "none", .value = 3 },
};

/// Filter Effects 1 9.9 feConvolveMatrix edgeMode, initial duplicate.
pub const fe_convolve_matrix_edge_mode: Table = .{ .keywords = &edge_mode_keywords, .initial = 1 };
/// Filter Effects 1 9.14 feGaussianBlur edgeMode, initial none.
pub const fe_gaussian_blur_edge_mode: Table = .{ .keywords = &edge_mode_keywords, .initial = 3 };

/// Filter Effects 1 9.11 feDisplacementMap x/yChannelSelector = "R | G | B |
/// A", initial A (SVG_CHANNEL_*).
pub const fe_channel_selector: Table = .{ .keywords = &.{
    .{ .name = "R", .value = 1 },
    .{ .name = "G", .value = 2 },
    .{ .name = "B", .value = 3 },
    .{ .name = "A", .value = 4 },
}, .initial = 4 };

/// Filter Effects 1 9.17 feMorphology operator = "erode | dilate", initial
/// erode (SVG_MORPHOLOGY_OPERATOR_*).
pub const fe_morphology_operator: Table = .{ .keywords = &.{
    .{ .name = "erode", .value = 1 },
    .{ .name = "dilate", .value = 2 },
}, .initial = 1 };

/// Filter Effects 1 9.21 feTurbulence type = "fractalNoise | turbulence",
/// initial turbulence (SVG_TURBULENCE_TYPE_*).
pub const fe_turbulence_type: Table = .{ .keywords = &.{
    .{ .name = "fractalNoise", .value = 1 },
    .{ .name = "turbulence", .value = 2 },
}, .initial = 2 };

/// Filter Effects 1 9.21 feTurbulence stitchTiles = "stitch | noStitch",
/// initial noStitch (SVG_STITCHTYPE_*).
pub const fe_turbulence_stitch_tiles: Table = .{ .keywords = &.{
    .{ .name = "stitch", .value = 1 },
    .{ .name = "noStitch", .value = 2 },
}, .initial = 2 };
