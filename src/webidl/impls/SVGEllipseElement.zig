//! Implementation for SVGEllipseElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGEllipseElement = interfaces.SVGEllipseElement;

pub const State = SVGEllipseElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 shapes.html 10.8.4: cx reflects the cx attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.cx), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_cx(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.cx,
    });
}

/// SVG 2 shapes.html 10.8.4: cy reflects the cy attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.cy), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_cy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.cy,
    });
}

/// SVG 2 shapes.html 10.8.4: rx reflects the rx attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.rx), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_rx(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.rx,
    });
}

/// SVG 2 shapes.html 10.8.4: ry reflects the ry attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.ry), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_ry(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.ry,
    });
}
