const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const SVGFEColorMatrixElement = interfaces.SVGFEColorMatrixElement;

pub const State = SVGFEColorMatrixElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1: in1 reflects the in attribute, an SVGAnimatedString
/// (SVG 2 types.html 4.6.7), one object per element.
pub fn get_in1(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedString.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "in",
    });
}

/// Filter Effects 1 (SVGFEColorMatrixElement): type reflects feColorMatrix's type;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_color_matrix_type).
pub fn get_type(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "type",
        .keywords = &dom.svg_enumerations.fe_color_matrix_type,
    });
}

/// Getter for values
pub fn get_values(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}
