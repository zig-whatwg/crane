//! Auto-generated mixin: SVGTests
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGTestsImpl = @import("impls").SVGTests;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGStringList = @import("interfaces").SVGStringList;

const impl = @import("impls").SVGTests;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGTests")) {
        if (comptime @hasDecl(impls.SVGTests, "installHooks")) impls.SVGTests.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_requiredExtensions(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_requiredExtensions) @compileError("SVGTestsImpl declares no get_requiredExtensions: SVGTests.requiredExtensions is not implemented");
    return try SVGTestsImpl.get_requiredExtensions(instance);
}

/// Extended attributes: [SameObject]
pub fn get_systemLanguage(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_systemLanguage) @compileError("SVGTestsImpl declares no get_systemLanguage: SVGTests.systemLanguage is not implemented");
    return try SVGTestsImpl.get_systemLanguage(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_requiredExtensions = @hasDecl(SVGTestsImpl, "get_requiredExtensions"),
    .get_systemLanguage = @hasDecl(SVGTestsImpl, "get_systemLanguage"),
};
