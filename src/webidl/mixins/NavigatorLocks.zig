//! Auto-generated mixin: NavigatorLocks
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorLocksImpl = @import("impls").NavigatorLocks;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const LockManager = @import("interfaces").LockManager;

const impl = @import("impls").NavigatorLocks;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorLocks")) {
        if (comptime @hasDecl(impls.NavigatorLocks, "installHooks")) impls.NavigatorLocks.installHooks();
    }
}

pub fn get_locks(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_locks) @compileError("NavigatorLocksImpl declares no get_locks: NavigatorLocks.locks is not implemented");
    return try NavigatorLocksImpl.get_locks(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_locks = @hasDecl(NavigatorLocksImpl, "get_locks"),
};
