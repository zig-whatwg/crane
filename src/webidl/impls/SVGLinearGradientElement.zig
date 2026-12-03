//! Implementation for SVGLinearGradientElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGLinearGradientElement = interfaces.SVGLinearGradientElement;

pub const State = SVGLinearGradientElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 pservers.html 14.4.2: x1 reflects the x1 attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.gradient_x1), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_x1(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.gradient_x1,
    });
}

/// SVG 2 pservers.html 14.4.2: y1 reflects the y1 attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.gradient_y1), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_y1(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.gradient_y1,
    });
}

/// SVG 2 pservers.html 14.4.2: x2 reflects the x2 attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.gradient_x2), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_x2(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.gradient_x2,
    });
}

/// SVG 2 pservers.html 14.4.2: y2 reflects the y2 attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.gradient_y2), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_y2(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.gradient_y2,
    });
}
