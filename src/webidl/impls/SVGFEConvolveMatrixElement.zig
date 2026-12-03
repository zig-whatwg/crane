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
const SVGFEConvolveMatrixElement = interfaces.SVGFEConvolveMatrixElement;

pub const State = SVGFEConvolveMatrixElement.State;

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

/// Filter Effects 1 9.9: order's first integer, reflected as an SVGAnimatedInteger (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.order_x): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_orderX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedInteger.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.order_x,
    });
}

/// Filter Effects 1 9.9: order's second integer, reflected as an SVGAnimatedInteger (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.order_y): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_orderY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedInteger.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.order_y,
    });
}

/// Filter Effects 1 9.9: kernelMatrix reflects the kernelMatrix attribute, an SVGAnimatedNumberList (SVG 2 types.html
/// 4.6; dom.svg_lists.kernel_matrix), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_kernelMatrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumberList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_lists.kernel_matrix,
    });
}

/// Filter Effects 1 9.9: divisor, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.divisor): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_divisor(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.divisor,
    });
}

/// Filter Effects 1 9.9: bias, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.bias): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_bias(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.bias,
    });
}

/// Filter Effects 1 9.9: targetX, reflected as an SVGAnimatedInteger (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.target_x): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_targetX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedInteger.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.target_x,
    });
}

/// Filter Effects 1 9.9: targetY, reflected as an SVGAnimatedInteger (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.target_y): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_targetY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedInteger.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.target_y,
    });
}

/// Filter Effects 1 (SVGFEConvolveMatrixElement): edgeMode reflects feConvolveMatrix's edgeMode;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.fe_convolve_matrix_edge_mode).
pub fn get_edgeMode(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "edgeMode",
        .keywords = &dom.svg_enumerations.fe_convolve_matrix_edge_mode,
    });
}

/// Filter Effects 1 9.9: kernelUnitLength's first number, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.kernel_unit_length.x): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_kernelUnitLengthX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.kernel_unit_length.x,
    });
}

/// Filter Effects 1 9.9: kernelUnitLength's second number, reflected as an SVGAnimatedNumber (SVG 2 types.html
/// 4.6; dom.svg_reflection.kernel_unit_length.y): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_kernelUnitLengthY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedNumber.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.kernel_unit_length.y,
    });
}

/// Filter Effects 1 9.9: preserveAlpha, reflected as an SVGAnimatedBoolean (SVG 2 types.html
/// 4.6; dom.svg_reflection.fe_convolve_matrix.preserve_alpha): one object per element, kept by the
/// generated [SameObject] cache.
pub fn get_preserveAlpha(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedBoolean.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.fe_convolve_matrix.preserve_alpha,
    });
}
