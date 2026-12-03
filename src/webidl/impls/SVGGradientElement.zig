//! Implementation for SVGGradientElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGGradientElement = interfaces.SVGGradientElement;

pub const State = SVGGradientElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 pservers.html (SVGGradientElement): gradientUnits reflects gradientUnits;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.gradient_units).
pub fn get_gradientUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "gradientUnits",
        .keywords = &dom.svg_enumerations.gradient_units,
    });
}

/// SVG 2 pservers.html 14.4.1: gradientTransform reflects the
/// gradientTransform attribute, an SVGAnimatedTransformList kept by the
/// generated [SameObject] cache.
pub fn get_gradientTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedTransformList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.gradient_transform,
    });
}

/// SVG 2 pservers.html (SVGGradientElement): spreadMethod reflects spreadMethod;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.spread_method).
pub fn get_spreadMethod(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "spreadMethod",
        .keywords = &dom.svg_enumerations.spread_method,
    });
}
