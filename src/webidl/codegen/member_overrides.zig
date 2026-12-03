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

pub const table = [_]Override{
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
