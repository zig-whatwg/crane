//! Implementation for SVGStopElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGStopElement = interfaces.SVGStopElement;

pub const State = SVGStopElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 pservers.html 14.4.3: offset, <number> | <percentage>, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.stop_offset): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_offset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.stop_offset,
    });
}
