//! Implementation for SVGMaskElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGMaskElement = interfaces.SVGMaskElement;

pub const State = SVGMaskElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// CSS Masking 1 (SVGMaskElement): maskUnits reflects maskUnits;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.mask_units).
pub fn get_maskUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "maskUnits",
        .keywords = &dom.svg_enumerations.mask_units,
    });
}

/// CSS Masking 1 (SVGMaskElement): maskContentUnits reflects maskContentUnits;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.mask_content_units).
pub fn get_maskContentUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "maskContentUnits",
        .keywords = &dom.svg_enumerations.mask_content_units,
    });
}

/// CSS Masking 1 7.1: x reflects the x attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.region_x), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.region_x,
    });
}

/// CSS Masking 1 7.1: y reflects the y attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.region_y), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.region_y,
    });
}

/// CSS Masking 1 7.1: width reflects the width attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.region_width), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.region_width,
    });
}

/// CSS Masking 1 7.1: height reflects the height attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.region_height), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.region_height,
    });
}
