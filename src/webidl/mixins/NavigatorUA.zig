//! Auto-generated mixin: NavigatorUA
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorUAImpl = @import("impls").NavigatorUA;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const NavigatorUAData = @import("interfaces").NavigatorUAData;

const impl = @import("impls").NavigatorUA;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorUA")) {
        if (comptime @hasDecl(impls.NavigatorUA, "installHooks")) impls.NavigatorUA.installHooks();
    }
}

/// Extended attributes: [SecureContext]
pub fn get_userAgentData(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_userAgentData) @compileError("NavigatorUAImpl declares no get_userAgentData: NavigatorUA.userAgentData is not implemented");
    return try NavigatorUAImpl.get_userAgentData(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_userAgentData = @hasDecl(NavigatorUAImpl, "get_userAgentData"),
};
