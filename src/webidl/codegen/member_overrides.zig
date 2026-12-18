//! Which members a supplementary IDL file replaces.
//!
//! An interface's partial definitions merge their members into it (ir.zig,
//! "Merging"); an attribute or a named operation a supplementary file
//! declares again for one interface is an error - codegen stops and names
//! both - except where this table says a file replaces it (an operation is
//! then replaced, not given an overload). Each entry names the interface, the member, the file whose
//! declaration wins, and why. The replaced declaration keeps its position
//! among the members; the replacing one's type and extended attributes take
//! its place.
//!
//! Nothing here is a general override: add an entry only for a spec that
//! redefines a member another spec defines, where webref's IDL keeps the
//! older definition.

const std = @import("std");

pub const Override = struct {
    interface: []const u8,
    member: []const u8,
    /// The file (basename) whose declaration wins.
    file: []const u8,
    reason: []const u8,
};

const editing_exec_command = "The editing spec (https://w3c.github.io/editing/docs/execCommand/#execcommand()) declares " ++
    "execCommand's value as (TrustedHTML or DOMString), so a TrustedHTML reaches Trusted Types' check for the " ++
    "insertHTML command as itself; webref's html.idl keeps optional DOMString, so " ++
    "specs/supplementary/execcommand.idl restates the editing spec's declaration";

/// The SVGAnimatedEnumeration attributes of Filter Effects 1 and CSS Masking 1
/// (lane svgenum1, ruling svgenum1-2), where the specs' IDL is silent; SVG
/// 2's own enumerations are [SameObject] in its IDL.
const svg_animated_enumeration_same_object = "Chrome, Firefox and Safari keep one SVGAnimatedEnumeration per element per attribute " ++
    "(Blink: a member made in the element's constructor, e.g. svg_filter_element.cc filter_units_; Gecko: " ++
    "SVGAnimatedEnumeration::ToDOMAnimatedEnum's sSVGAnimatedEnumTearoffTable; WebKit: a const Ref<SVGAnimatedEnumeration> " ++
    "member, e.g. SVGFilterElement.h m_filterUnits); the Filter Effects 1 and CSS Masking 1 IDL omits [SameObject], " ++
    "so specs/supplementary/svg-animated-enumeration-same-object.idl restates the member with it (ruling svgenum1-2)";
const svg_enum_file = "svg-animated-enumeration-same-object.idl";

/// The SVGAnimatedNumber, SVGAnimatedInteger, SVGAnimatedBoolean,
/// SVGAnimatedString and SVGAnimatedPreserveAspectRatio attributes of Filter
/// Effects 1 and SVG Paths (lane svgtyped1, batch A; ruling svgenum1-2's
/// pattern), where the specs' IDL is silent.
const svg_typed_same_object = "Chrome, Firefox and Safari keep one reflecting object per element per attribute " ++
    "(Blink: a member made in the element's constructor, e.g. svg_fe_composite_element.h Member<SVGAnimatedNumber> k1_; " ++
    "Gecko: a tear-off table, e.g. SVGAnimatedNumber::ToDOMAnimatedNumber's sSVGAnimatedNumberTearoffTable; WebKit: a " ++
    "const Ref<> member, e.g. SVGFECompositeElement.h m_k1); the Filter Effects 1 and SVG Paths IDL omits [SameObject], " ++
    "so specs/supplementary/svg-typed-same-object.idl restates the member with it";
const svg_typed_file = "svg-typed-same-object.idl";

/// console.table's `properties` (lane seq1, ruling seq1-2): a departure from
/// the Console Standard, listed in docs/deviations.md.
const console_table_any = "The Console Standard declares table(optional any tabularData, optional sequence<DOMString> properties); " ++
    "Chrome (V8 src/builtins/builtins-console.cc), Firefox (dom/webidl/Console.webidl: any... data) and Safari " ++
    "(JavaScriptCore runtime/ConsoleObject.cpp) all take the arguments as they are. Converted as a sequence, " ++
    "console.table(rows, 5) would throw and console.table(rows, 'name') would read ['n','a','m','e'] in Crane alone, " ++
    "so specs/supplementary/console-webcompat.idl restates properties as optional any (ruling seq1-2)";

pub const table = [_]Override{
    .{ .interface = "console", .member = "table", .file = "console-webcompat.idl", .reason = console_table_any },
    .{ .interface = "Document", .member = "execCommand", .file = "execcommand.idl", .reason = editing_exec_command },
    .{ .interface = "SVGFilterElement", .member = "filterUnits", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFilterElement", .member = "primitiveUnits", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEBlendElement", .member = "mode", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEColorMatrixElement", .member = "type", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "type", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "operator", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "edgeMode", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEDisplacementMapElement", .member = "xChannelSelector", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEDisplacementMapElement", .member = "yChannelSelector", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEGaussianBlurElement", .member = "edgeMode", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFEMorphologyElement", .member = "operator", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "stitchTiles", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "type", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGClipPathElement", .member = "clipPathUnits", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGMaskElement", .member = "maskUnits", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    .{ .interface = "SVGMaskElement", .member = "maskContentUnits", .file = svg_enum_file, .reason = svg_animated_enumeration_same_object },
    // Lane svgtyped1, batch A.
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "slope", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "intercept", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "amplitude", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "exponent", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "offset", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEBlendElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEBlendElement", .member = "in2", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEColorMatrixElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEComponentTransferElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "in2", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "k1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "k2", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "k3", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFECompositeElement", .member = "k4", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "orderX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "orderY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "divisor", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "bias", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "targetX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "targetY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "kernelUnitLengthX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "kernelUnitLengthY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "preserveAlpha", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDiffuseLightingElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDiffuseLightingElement", .member = "surfaceScale", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDiffuseLightingElement", .member = "diffuseConstant", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDiffuseLightingElement", .member = "kernelUnitLengthX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDiffuseLightingElement", .member = "kernelUnitLengthY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDistantLightElement", .member = "azimuth", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDistantLightElement", .member = "elevation", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEPointLightElement", .member = "x", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEPointLightElement", .member = "y", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEPointLightElement", .member = "z", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "x", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "y", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "z", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "pointsAtX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "pointsAtY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "pointsAtZ", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "specularExponent", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpotLightElement", .member = "limitingConeAngle", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDisplacementMapElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDisplacementMapElement", .member = "in2", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDisplacementMapElement", .member = "scale", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDropShadowElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDropShadowElement", .member = "dx", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDropShadowElement", .member = "dy", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDropShadowElement", .member = "stdDeviationX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEDropShadowElement", .member = "stdDeviationY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEGaussianBlurElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEGaussianBlurElement", .member = "stdDeviationX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEGaussianBlurElement", .member = "stdDeviationY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEImageElement", .member = "preserveAspectRatio", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEMergeNodeElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEMorphologyElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEMorphologyElement", .member = "radiusX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEMorphologyElement", .member = "radiusY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEOffsetElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEOffsetElement", .member = "dx", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEOffsetElement", .member = "dy", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "surfaceScale", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "specularConstant", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "specularExponent", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "kernelUnitLengthX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFESpecularLightingElement", .member = "kernelUnitLengthY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFETileElement", .member = "in1", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "baseFrequencyX", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "baseFrequencyY", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "numOctaves", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFETurbulenceElement", .member = "seed", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterPrimitiveStandardAttributes", .member = "result", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGPathElement", .member = "pathLength", .file = svg_typed_file, .reason = svg_typed_same_object },
    // Lane svgtyped1, batch B.
    .{ .interface = "SVGFilterElement", .member = "x", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterElement", .member = "y", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterElement", .member = "width", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterElement", .member = "height", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterPrimitiveStandardAttributes", .member = "x", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterPrimitiveStandardAttributes", .member = "y", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterPrimitiveStandardAttributes", .member = "width", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFilterPrimitiveStandardAttributes", .member = "height", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGMaskElement", .member = "x", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGMaskElement", .member = "y", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGMaskElement", .member = "width", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGMaskElement", .member = "height", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEColorMatrixElement", .member = "values", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGComponentTransferFunctionElement", .member = "tableValues", .file = svg_typed_file, .reason = svg_typed_same_object },
    .{ .interface = "SVGFEConvolveMatrixElement", .member = "kernelMatrix", .file = svg_typed_file, .reason = svg_typed_same_object },
    // Lane svgtyped1, batch C.
    .{ .interface = "SVGClipPathElement", .member = "transform", .file = svg_typed_file, .reason = svg_typed_same_object },
};

/// The override for `interface`'s `member`, in `entries`.
pub fn find(entries: []const Override, interface: []const u8, member: []const u8) ?Override {
    for (entries) |entry| {
        if (std.mem.eql(u8, entry.interface, interface) and std.mem.eql(u8, entry.member, member)) return entry;
    }
    return null;
}

test "the table names each replaced member once, with its file and reason" {
    for (table, 0..) |entry, i| {
        try std.testing.expect(entry.reason.len > 0);
        try std.testing.expect(std.mem.endsWith(u8, entry.file, ".idl"));
        for (table[i + 1 ..]) |other| {
            try std.testing.expect(!(std.mem.eql(u8, entry.interface, other.interface) and std.mem.eql(u8, entry.member, other.member)));
        }
    }
    try std.testing.expectEqualStrings("execcommand.idl", find(&table, "Document", "execCommand").?.file);
    try std.testing.expect(find(&table, "HTMLScriptElement", "text") == null);
    try std.testing.expect(find(&table, "Element", "setHTMLUnsafe") == null);
    try std.testing.expect(find(&table, "Element", "setHTML") == null);
}
