//! Lane smil2 (#89): the types <animate> animates its target in
//! (dom.smil.attribute_types) - SVG attributes by their SVG 2 IDL
//! reflection, per element; CSS properties by Chrome's and Safari's table
//! (ruling smil2-2); and SVG Animations 2 2.17's "Additive?" column.
const std = @import("std");
const dom = @import("dom");
const testing = std.testing;
const types = dom.smil.attribute_types;

const xlink = "http://www.w3.org/1999/xlink";

test "attributes: the type of an element's attribute, null where the element has none" {
    // svg/animations/svgenum-animation-*.html's attributes.
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("pattern", null, "patternContentUnits").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feConvolveMatrix", null, "edgeMode").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feGaussianBlur", null, "edgeMode").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("textPath", null, "lengthAdjust").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feComposite", null, "operator").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feMorphology", null, "operator").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feFuncG", null, "type").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feTurbulence", null, "stitchTiles").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("marker", null, "markerUnits").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feBlend", null, "mode").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("radialGradient", null, "spreadMethod").?);
    try testing.expectEqual(types.Type.enumeration, types.ofAttribute("feDisplacementMap", null, "xChannelSelector").?);
    // Strings: class on any SVG element, target on <a>, in/in2/result.
    try testing.expectEqual(types.Type.string, types.ofAttribute("rect", null, "class").?);
    try testing.expectEqual(types.Type.string, types.ofAttribute("a", null, "target").?);
    try testing.expectEqual(types.Type.string, types.ofAttribute("feMergeNode", null, "in").?);
    try testing.expectEqual(types.Type.string, types.ofAttribute("feFlood", null, "result").?);
    // href and xlink:href alike; never on <script> (SVG 2: animatable no).
    try testing.expectEqual(types.Type.string, types.ofAttribute("use", null, "href").?);
    try testing.expectEqual(types.Type.string, types.ofAttribute("use", xlink, "href").?);
    try testing.expect(types.ofAttribute("script", null, "href") == null);
    try testing.expect(types.ofAttribute("use", xlink, "title") == null);
    // Per element: x is a length on <pattern>, a length list on <text>, a
    // number on a light source; <circle> has no patternUnits.
    try testing.expectEqual(types.Type.length, types.ofAttribute("pattern", null, "x").?);
    try testing.expectEqual(types.Type.length_list, types.ofAttribute("text", null, "x").?);
    try testing.expectEqual(types.Type.number, types.ofAttribute("fePointLight", null, "x").?);
    try testing.expectEqual(types.Type.boolean, types.ofAttribute("feConvolveMatrix", null, "preserveAlpha").?);
    try testing.expect(types.ofAttribute("circle", null, "patternUnits") == null);
    // Not reflected: not animated by <animate>.
    try testing.expect(types.ofAttribute("rect", null, "foo") == null);
    try testing.expect(types.ofAttribute("rect", null, "style") == null);
}

test "CSS properties: Chrome's and Safari's table" {
    try testing.expectEqual(types.Type.color, types.ofCssProperty("fill").?);
    try testing.expectEqual(types.Type.color, types.ofCssProperty("color").?);
    try testing.expectEqual(types.Type.number, types.ofCssProperty("opacity").?);
    try testing.expectEqual(types.Type.length, types.ofCssProperty("stroke-width").?);
    try testing.expectEqual(types.Type.length_list, types.ofCssProperty("stroke-dasharray").?);
    try testing.expectEqual(types.Type.string, types.ofCssProperty("visibility").?);
    try testing.expectEqual(types.Type.string, types.ofCssProperty("stroke-linecap").?);
    try testing.expectEqual(types.Type.length, types.ofCssProperty("width").?);
    try testing.expectEqual(types.Type.path, types.ofCssProperty("d").?);
    try testing.expectEqual(types.Type.transform_list, types.ofCssProperty("transform").?);
    // Outside the table: not animated by <animate> in Chrome and Safari.
    try testing.expect(types.ofCssProperty("mix-blend-mode") == null);
}

test "additive types: SVG Animations 2 2.17" {
    for ([_]types.Type{ .string, .enumeration, .boolean, .preserve_aspect_ratio }) |t| try testing.expect(!t.supportsAddition());
    for ([_]types.Type{ .number, .integer, .length, .length_list, .color, .number_list, .rect, .points, .path, .orient }) |t| try testing.expect(t.supportsAddition());
}

test "enumerations name their keyword table, element by element" {
    const enums = dom.svg_enumerations;
    try testing.expectEqual(&enums.fe_composite_operator, types.enumerationOf("feComposite", "operator").?);
    try testing.expectEqual(&enums.fe_morphology_operator, types.enumerationOf("feMorphology", "operator").?);
    try testing.expectEqual(&enums.fe_component_transfer_type, types.enumerationOf("feFuncA", "type").?);
    try testing.expectEqual(&enums.fe_turbulence_type, types.enumerationOf("feTurbulence", "type").?);
    try testing.expectEqual(&enums.pattern_content_units, types.enumerationOf("pattern", "patternContentUnits").?);
    try testing.expectEqual(&enums.fe_channel_selector, types.enumerationOf("feDisplacementMap", "yChannelSelector").?);
    try testing.expectEqual(&enums.length_adjust, types.enumerationOf("tspan", "lengthAdjust").?);
    try testing.expect(types.enumerationOf("rect", "class") == null);
    try testing.expect(types.enumerationOf("circle", "patternUnits") == null);
}
