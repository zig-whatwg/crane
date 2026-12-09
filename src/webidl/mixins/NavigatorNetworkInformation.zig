//! Auto-generated mixin: NavigatorNetworkInformation
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorNetworkInformationImpl = @import("impls").NavigatorNetworkInformation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const NetworkInformation = @import("interfaces").NetworkInformation;

const impl = @import("impls").NavigatorNetworkInformation;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorNetworkInformation")) {
        if (comptime @hasDecl(impls.NavigatorNetworkInformation, "installHooks")) impls.NavigatorNetworkInformation.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_connection(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_connection) @compileError("NavigatorNetworkInformationImpl declares no get_connection: NavigatorNetworkInformation.connection is not implemented");
    return try NavigatorNetworkInformationImpl.get_connection(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_connection = false, // NavigatorNetworkInformationImpl.get_connection is a NotImplemented stub
};
