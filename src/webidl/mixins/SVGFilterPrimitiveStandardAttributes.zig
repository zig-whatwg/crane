//! Auto-generated mixin: SVGFilterPrimitiveStandardAttributes
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGFilterPrimitiveStandardAttributesImpl = @import("impls").SVGFilterPrimitiveStandardAttributes;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGAnimatedLength = @import("interfaces").SVGAnimatedLength;
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;

const impl = @import("impls").SVGFilterPrimitiveStandardAttributes;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGFilterPrimitiveStandardAttributes")) {
        if (comptime @hasDecl(impls.SVGFilterPrimitiveStandardAttributes, "installHooks")) impls.SVGFilterPrimitiveStandardAttributes.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_x(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return try SVGFilterPrimitiveStandardAttributesImpl.get_x(instance);
}

/// Extended attributes: [SameObject]
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return try SVGFilterPrimitiveStandardAttributesImpl.get_y(instance);
}

/// Extended attributes: [SameObject]
pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return try SVGFilterPrimitiveStandardAttributesImpl.get_width(instance);
}

/// Extended attributes: [SameObject]
pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return try SVGFilterPrimitiveStandardAttributesImpl.get_height(instance);
}

/// Extended attributes: [SameObject]
pub fn get_result(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return try SVGFilterPrimitiveStandardAttributesImpl.get_result(instance);
}
