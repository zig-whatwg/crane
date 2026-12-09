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
    if (comptime !implemented.get_x) @compileError("SVGFilterPrimitiveStandardAttributesImpl declares no get_x: SVGFilterPrimitiveStandardAttributes.x is not implemented");
    return try SVGFilterPrimitiveStandardAttributesImpl.get_x(instance);
}

/// Extended attributes: [SameObject]
pub fn get_y(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_y) @compileError("SVGFilterPrimitiveStandardAttributesImpl declares no get_y: SVGFilterPrimitiveStandardAttributes.y is not implemented");
    return try SVGFilterPrimitiveStandardAttributesImpl.get_y(instance);
}

/// Extended attributes: [SameObject]
pub fn get_width(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_width) @compileError("SVGFilterPrimitiveStandardAttributesImpl declares no get_width: SVGFilterPrimitiveStandardAttributes.width is not implemented");
    return try SVGFilterPrimitiveStandardAttributesImpl.get_width(instance);
}

/// Extended attributes: [SameObject]
pub fn get_height(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_height) @compileError("SVGFilterPrimitiveStandardAttributesImpl declares no get_height: SVGFilterPrimitiveStandardAttributes.height is not implemented");
    return try SVGFilterPrimitiveStandardAttributesImpl.get_height(instance);
}

/// Extended attributes: [SameObject]
pub fn get_result(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_result) @compileError("SVGFilterPrimitiveStandardAttributesImpl declares no get_result: SVGFilterPrimitiveStandardAttributes.result is not implemented");
    return try SVGFilterPrimitiveStandardAttributesImpl.get_result(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_x = @hasDecl(SVGFilterPrimitiveStandardAttributesImpl, "get_x"),
    .get_y = @hasDecl(SVGFilterPrimitiveStandardAttributesImpl, "get_y"),
    .get_width = @hasDecl(SVGFilterPrimitiveStandardAttributesImpl, "get_width"),
    .get_height = @hasDecl(SVGFilterPrimitiveStandardAttributesImpl, "get_height"),
    .get_result = @hasDecl(SVGFilterPrimitiveStandardAttributesImpl, "get_result"),
};
