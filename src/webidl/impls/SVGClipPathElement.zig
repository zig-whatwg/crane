//! Implementation for SVGClipPathElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGClipPathElement = interfaces.SVGClipPathElement;

pub const State = SVGClipPathElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// CSS Masking 1 (SVGClipPathElement): clipPathUnits reflects clipPathUnits;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.clip_path_units).
pub fn get_clipPathUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "clipPathUnits",
        .keywords = &dom.svg_enumerations.clip_path_units,
    });
}

/// CSS Masking 1 SVGClipPathElement: transform reflects the clipPath
/// element's transform presentation attribute, an SVGAnimatedTransformList
/// kept by the generated [SameObject] cache (restated [SameObject] in
/// specs/supplementary/svg-typed-same-object.idl, as the browsers keep one).
pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedTransformList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.transform,
    });
}
