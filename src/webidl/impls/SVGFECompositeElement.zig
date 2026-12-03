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
const SVGFECompositeElement = interfaces.SVGFECompositeElement;

pub const State = SVGFECompositeElement.State;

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

/// Filter Effects 1 (SVGFECompositeElement): operator reflects feComposite's operator;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_composite_operator).
pub fn get_operator(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "operator",
        .keywords = &dom.svg_enumerations.fe_composite_operator,
    });
}

/// Filter Effects 1 9.8: k1, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_composite.k1): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_k1(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_composite.k1,
    });
}

/// Filter Effects 1 9.8: k2, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_composite.k2): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_k2(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_composite.k2,
    });
}

/// Filter Effects 1 9.8: k3, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_composite.k3): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_k3(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_composite.k3,
    });
}

/// Filter Effects 1 9.8: k4, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_composite.k4): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_k4(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_composite.k4,
    });
}
