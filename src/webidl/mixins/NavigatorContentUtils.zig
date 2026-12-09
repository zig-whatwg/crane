//! Auto-generated mixin: NavigatorContentUtils
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorContentUtilsImpl = @import("impls").NavigatorContentUtils;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").NavigatorContentUtils;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorContentUtils")) {
        if (comptime @hasDecl(impls.NavigatorContentUtils, "installHooks")) impls.NavigatorContentUtils.installHooks();
    }
}

/// Extended attributes: [SecureContext]
pub fn call_registerProtocolHandler(instance: *runtime.Instance, scheme: runtime.DOMString, url: runtime.USVString) anyerror!void {
    if (comptime !implemented.call_registerProtocolHandler) @compileError("NavigatorContentUtilsImpl declares no call_registerProtocolHandler: NavigatorContentUtils.registerProtocolHandler is not implemented");

    return try NavigatorContentUtilsImpl.call_registerProtocolHandler(instance, scheme, url);
}

/// Extended attributes: [SecureContext]
pub fn call_unregisterProtocolHandler(instance: *runtime.Instance, scheme: runtime.DOMString, url: runtime.USVString) anyerror!void {
    if (comptime !implemented.call_unregisterProtocolHandler) @compileError("NavigatorContentUtilsImpl declares no call_unregisterProtocolHandler: NavigatorContentUtils.unregisterProtocolHandler is not implemented");

    return try NavigatorContentUtilsImpl.call_unregisterProtocolHandler(instance, scheme, url);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_registerProtocolHandler = @hasDecl(NavigatorContentUtilsImpl, "call_registerProtocolHandler"),
    .call_unregisterProtocolHandler = @hasDecl(NavigatorContentUtilsImpl, "call_unregisterProtocolHandler"),
};
