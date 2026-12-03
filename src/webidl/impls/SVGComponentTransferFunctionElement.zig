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
const SVGComponentTransferFunctionElement = interfaces.SVGComponentTransferFunctionElement;

pub const State = SVGComponentTransferFunctionElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1 (SVGComponentTransferFunctionElement): type reflects the transfer function's type;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_component_transfer_type).
pub fn get_type(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "type",
        .keywords = &dom.svg_enumerations.fe_component_transfer_type,
    });
}

/// Filter Effects 1 9.6.1: tableValues reflects the tableValues attribute, an SVGAnimatedNumberList (SVG 2 types.html
/// 4.6; dom.svg_lists.table_values), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_tableValues(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumberList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.table_values,
    });
}

/// Filter Effects 1 9.6.1: slope, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.transfer_function.slope): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_slope(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.transfer_function.slope,
    });
}

/// Filter Effects 1 9.6.1: intercept, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.transfer_function.intercept): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_intercept(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.transfer_function.intercept,
    });
}

/// Filter Effects 1 9.6.1: amplitude, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.transfer_function.amplitude): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_amplitude(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.transfer_function.amplitude,
    });
}

/// Filter Effects 1 9.6.1: exponent, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.transfer_function.exponent): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_exponent(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.transfer_function.exponent,
    });
}

/// Filter Effects 1 9.6.1: offset, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.transfer_function.offset): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_offset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.transfer_function.offset,
    });
}
