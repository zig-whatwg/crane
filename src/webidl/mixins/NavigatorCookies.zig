//! Auto-generated mixin: NavigatorCookies
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorCookiesImpl = @import("impls").NavigatorCookies;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").NavigatorCookies;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorCookies")) {
        if (comptime @hasDecl(impls.NavigatorCookies, "installHooks")) impls.NavigatorCookies.installHooks();
    }
}

pub fn get_cookieEnabled(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_cookieEnabled) @compileError("NavigatorCookiesImpl declares no get_cookieEnabled: NavigatorCookies.cookieEnabled is not implemented");
    return try NavigatorCookiesImpl.get_cookieEnabled(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_cookieEnabled = @hasDecl(NavigatorCookiesImpl, "get_cookieEnabled"),
};
