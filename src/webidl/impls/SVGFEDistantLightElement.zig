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
const SVGFEDistantLightElement = interfaces.SVGFEDistantLightElement;

pub const State = SVGFEDistantLightElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1: azimuth, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_distant_light.azimuth): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_azimuth(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_distant_light.azimuth,
    });
}

/// Filter Effects 1: elevation, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_distant_light.elevation): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_elevation(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_distant_light.elevation,
    });
}
