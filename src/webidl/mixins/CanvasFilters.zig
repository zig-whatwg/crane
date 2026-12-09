//! Auto-generated mixin: CanvasFilters
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasFiltersImpl = @import("impls").CanvasFilters;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").CanvasFilters;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasFilters")) {
        if (comptime @hasDecl(impls.CanvasFilters, "installHooks")) impls.CanvasFilters.installHooks();
    }
}

pub fn get_filter(instance: *runtime.Instance) anyerror!runtime.DOMString {
    if (comptime !implemented.get_filter) @compileError("CanvasFiltersImpl declares no get_filter: CanvasFilters.filter is not implemented");
    return try CanvasFiltersImpl.get_filter(instance);
}

pub fn set_filter(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    if (comptime !implemented.set_filter) @compileError("CanvasFiltersImpl declares no set_filter: CanvasFilters.filter is not implemented");
    try CanvasFiltersImpl.set_filter(instance, value);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_filter = @hasDecl(CanvasFiltersImpl, "get_filter"),
    .set_filter = @hasDecl(CanvasFiltersImpl, "set_filter"),
};
