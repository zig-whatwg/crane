//! Auto-generated mixin: SVGFitToViewBox
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGFitToViewBoxImpl = @import("impls").SVGFitToViewBox;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGAnimatedRect = @import("interfaces").SVGAnimatedRect;
const SVGAnimatedPreserveAspectRatio = @import("interfaces").SVGAnimatedPreserveAspectRatio;

const impl = @import("impls").SVGFitToViewBox;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGFitToViewBox")) {
        if (comptime @hasDecl(impls.SVGFitToViewBox, "installHooks")) impls.SVGFitToViewBox.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_viewBox(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_viewBox) @compileError("SVGFitToViewBoxImpl declares no get_viewBox: SVGFitToViewBox.viewBox is not implemented");
    return try SVGFitToViewBoxImpl.get_viewBox(instance);
}

/// Extended attributes: [SameObject]
pub fn get_preserveAspectRatio(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_preserveAspectRatio) @compileError("SVGFitToViewBoxImpl declares no get_preserveAspectRatio: SVGFitToViewBox.preserveAspectRatio is not implemented");
    return try SVGFitToViewBoxImpl.get_preserveAspectRatio(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_viewBox = @hasDecl(SVGFitToViewBoxImpl, "get_viewBox"),
    .get_preserveAspectRatio = @hasDecl(SVGFitToViewBoxImpl, "get_preserveAspectRatio"),
};
