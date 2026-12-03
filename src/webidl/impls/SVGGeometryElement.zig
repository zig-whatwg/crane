//! Implementation for SVGGeometryElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const SVGGeometryElement = interfaces.SVGGeometryElement;

pub const State = SVGGeometryElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 paths.html: pathLength, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.path_length): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_pathLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.path_length,
    });
}

/// Operation: isPointInStroke
pub fn call_isPointInStroke(instance: *runtime.Instance, point: webidl.Opt(dictionaries.DOMPointInit)) anyerror!bool {
    _ = instance;
    _ = point;
    return error.NotImplemented;
}

/// Operation: getTotalLength
pub fn call_getTotalLength(instance: *runtime.Instance) anyerror!f32 {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: getPointAtLength
pub fn call_getPointAtLength(instance: *runtime.Instance, distance: f32) anyerror!*runtime.Instance {
    _ = instance;
    _ = distance;
    return error.NotImplemented;
}

/// Operation: isPointInFill
pub fn call_isPointInFill(instance: *runtime.Instance, point: webidl.Opt(dictionaries.DOMPointInit)) anyerror!bool {
    _ = instance;
    _ = point;
    return error.NotImplemented;
}
