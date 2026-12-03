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
const SVGFEPointLightElement = interfaces.SVGFEPointLightElement;

pub const State = SVGFEPointLightElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1: x, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.light_source.x): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.light_source.x,
    });
}

/// Filter Effects 1: y, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.light_source.y): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.light_source.y,
    });
}

/// Filter Effects 1: z, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.light_source.z): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_z(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.light_source.z,
    });
}
