//! Implementation for SVGRadialGradientElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGRadialGradientElement = interfaces.SVGRadialGradientElement;

pub const State = SVGRadialGradientElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 pservers.html 14.4.3: cx reflects the cx attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_cx), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_cx(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_cx,
    });
}

/// SVG 2 pservers.html 14.4.3: cy reflects the cy attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_cy), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_cy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_cy,
    });
}

/// SVG 2 pservers.html 14.4.3: r reflects the r attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_r), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_r(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_r,
    });
}

/// SVG 2 pservers.html 14.4.3: fx reflects the fx attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_fx), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_fx(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_fx,
    });
}

/// SVG 2 pservers.html 14.4.3: fy reflects the fy attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_fy), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_fy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_fy,
    });
}

/// SVG 2 pservers.html 14.4.3: fr reflects the fr attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.radial_fr), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_fr(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.radial_fr,
    });
}
