//! Implementation for SVGTextPositioningElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGTextPositioningElement = interfaces.SVGTextPositioningElement;

pub const State = SVGTextPositioningElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 text.html 11.13.2: x reflects the x attribute, an SVGAnimatedLengthList (SVG 2 types.html
/// 4.6; dom.svg_lists.text_x), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLengthList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.text_x,
    });
}

/// SVG 2 text.html 11.13.2: y reflects the y attribute, an SVGAnimatedLengthList (SVG 2 types.html
/// 4.6; dom.svg_lists.text_y), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLengthList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.text_y,
    });
}

/// SVG 2 text.html 11.13.2: dx reflects the dx attribute, an SVGAnimatedLengthList (SVG 2 types.html
/// 4.6; dom.svg_lists.text_dx), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_dx(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLengthList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.text_dx,
    });
}

/// SVG 2 text.html 11.13.2: dy reflects the dy attribute, an SVGAnimatedLengthList (SVG 2 types.html
/// 4.6; dom.svg_lists.text_dy), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_dy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLengthList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.text_dy,
    });
}

/// SVG 2 text.html 11.13.2: rotate reflects the rotate attribute, an SVGAnimatedNumberList (SVG 2 types.html
/// 4.6; dom.svg_lists.text_rotate), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_rotate(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumberList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.text_rotate,
    });
}
