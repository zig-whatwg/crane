//! Implementation for SVGTextPathElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGTextPathElement = interfaces.SVGTextPathElement;

pub const State = SVGTextPathElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 text.html 11.13.6: startOffset reflects the startOffset attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.start_offset), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_startOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.start_offset,
    });
}

/// SVG 2 text.html (SVGTextPathElement): method reflects method;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.text_path_method).
pub fn get_method(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "method",
        .keywords = &dom.svg_enumerations.text_path_method,
    });
}

/// SVG 2 text.html (SVGTextPathElement): spacing reflects spacing;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.text_path_spacing).
pub fn get_spacing(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "spacing",
        .keywords = &dom.svg_enumerations.text_path_spacing,
    });
}

/// SVG 2 text.html (SVGTextPathElement): side reflects side (exposed by webref1, ruling webref1-5);
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.text_path_side).
pub fn get_side(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "side",
        .keywords = &dom.svg_enumerations.text_path_side,
    });
}
