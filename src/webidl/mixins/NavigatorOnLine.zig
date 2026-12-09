//! Auto-generated mixin: NavigatorOnLine
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorOnLineImpl = @import("impls").NavigatorOnLine;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").NavigatorOnLine;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorOnLine")) {
        if (comptime @hasDecl(impls.NavigatorOnLine, "installHooks")) impls.NavigatorOnLine.installHooks();
    }
}

pub fn get_onLine(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_onLine) @compileError("NavigatorOnLineImpl declares no get_onLine: NavigatorOnLine.onLine is not implemented");
    return try NavigatorOnLineImpl.get_onLine(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_onLine = @hasDecl(NavigatorOnLineImpl, "get_onLine"),
};
