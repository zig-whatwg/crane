//! Auto-generated mixin: SVGURIReference
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGURIReferenceImpl = @import("impls").SVGURIReference;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGAnimatedString = @import("interfaces").SVGAnimatedString;

const impl = @import("impls").SVGURIReference;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGURIReference")) {
        if (comptime @hasDecl(impls.SVGURIReference, "installHooks")) impls.SVGURIReference.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_href(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_href) @compileError("SVGURIReferenceImpl declares no get_href: SVGURIReference.href is not implemented");
    return try SVGURIReferenceImpl.get_href(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_href = @hasDecl(SVGURIReferenceImpl, "get_href"),
};
