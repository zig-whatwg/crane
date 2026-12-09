//! Auto-generated mixin: NavigatorBadge
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorBadgeImpl = @import("impls").NavigatorBadge;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").NavigatorBadge;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorBadge")) {
        if (comptime @hasDecl(impls.NavigatorBadge, "installHooks")) impls.NavigatorBadge.installHooks();
    }
}

pub fn call_clearAppBadge(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (comptime !implemented.call_clearAppBadge) @compileError("NavigatorBadgeImpl declares no call_clearAppBadge: NavigatorBadge.clearAppBadge is not implemented");
    return try NavigatorBadgeImpl.call_clearAppBadge(instance);
}

pub fn call_setAppBadge(instance: *runtime.Instance, contents: webidl.Opt(u64)) anyerror!runtime.JSValue {
    if (comptime !implemented.call_setAppBadge) @compileError("NavigatorBadgeImpl declares no call_setAppBadge: NavigatorBadge.setAppBadge is not implemented");

    return try NavigatorBadgeImpl.call_setAppBadge(instance, contents);
}

/// WebIDL [EnforceRange]: the integer arguments and attribute values
/// whose conversion takes that branch of ConvertToInt (bit i = argument i;
/// an attribute setter's value is bit 0).
pub const enforce_range = .{
    .{ "call_setAppBadge", 0b1 },
};

/// WebIDL: operations whose return type is a promise - an exception in
/// their steps becomes a rejected promise.
pub const promise_returning = .{
    "call_clearAppBadge",
    "call_setAppBadge",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_clearAppBadge = false, // NavigatorBadgeImpl.call_clearAppBadge is a NotImplemented stub
    .call_setAppBadge = false, // NavigatorBadgeImpl.call_setAppBadge is a NotImplemented stub
};
