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
const SVGFEGaussianBlurElement = interfaces.SVGFEGaussianBlurElement;

pub const State = SVGFEGaussianBlurElement.State;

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

/// Filter Effects 1: stdDeviationX, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_gaussian_blur.std_deviation_x): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_stdDeviationX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_gaussian_blur.std_deviation_x,
    });
}

/// Filter Effects 1: stdDeviationY, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_gaussian_blur.std_deviation_y): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_stdDeviationY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_gaussian_blur.std_deviation_y,
    });
}

/// Filter Effects 1 (SVGFEGaussianBlurElement): edgeMode reflects feGaussianBlur's edgeMode (only Safari ships it; Crane exposes the spec's IDL);
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_gaussian_blur_edge_mode).
pub fn get_edgeMode(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "edgeMode",
        .keywords = &dom.svg_enumerations.fe_gaussian_blur_edge_mode,
    });
}

/// Operation: setStdDeviation
pub fn call_setStdDeviation(instance: *runtime.Instance, stdDeviationX: f32, stdDeviationY: f32) anyerror!void {
    // Filter Effects 1: "Sets the values for the stdDeviation attribute":
    // both numbers, written as the attribute (types.html 4.3.5).
    try dom.svg_reflection.setNumberPair(instance, "stdDeviation", stdDeviationX, stdDeviationY);
}
