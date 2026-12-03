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
const SVGFEDisplacementMapElement = interfaces.SVGFEDisplacementMapElement;

pub const State = SVGFEDisplacementMapElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1: in1 reflects the in attribute, an SVGAnimatedString
/// (SVG 2 types.html 4.6.7), one object per element.
pub fn get_in1(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedString.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "in",
    });
}

/// Filter Effects 1: in2 reflects the in2 attribute, an SVGAnimatedString
/// (SVG 2 types.html 4.6.7), one object per element.
pub fn get_in2(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedString.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "in2",
    });
}

/// Filter Effects 1: scale, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_displacement_map_scale): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_scale(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_displacement_map_scale,
    });
}

/// Filter Effects 1 (SVGFEDisplacementMapElement): xChannelSelector reflects xChannelSelector;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_channel_selector).
pub fn get_xChannelSelector(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "xChannelSelector",
        .keywords = &dom.svg_enumerations.fe_channel_selector,
    });
}

/// Filter Effects 1 (SVGFEDisplacementMapElement): yChannelSelector reflects yChannelSelector;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_channel_selector).
pub fn get_yChannelSelector(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "yChannelSelector",
        .keywords = &dom.svg_enumerations.fe_channel_selector,
    });
}
