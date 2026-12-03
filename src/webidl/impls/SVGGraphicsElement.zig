//! Implementation for SVGGraphicsElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const SVGGraphicsElement = interfaces.SVGGraphicsElement;

pub const State = SVGGraphicsElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 types.html 4.4.2: transform reflects the transform presentation
/// attribute (CSS Transforms 1 6.1), an SVGAnimatedTransformList
/// (coords.html 8.15.3) made per call and kept by the generated
/// [SameObject] cache (same_object_children.zig: made per miss).
pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedTransformList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.transform,
    });
}

/// Operation: getScreenCTM
pub fn call_getScreenCTM(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Operation: getCTM
pub fn call_getCTM(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Operation: getBBox
pub fn call_getBBox(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SVGBoundingBoxOptions)) anyerror!*runtime.Instance {
    _ = instance;
    _ = options;
    return error.NotImplemented;
}
