//! Auto-generated mixin: WindowLocalStorage
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WindowLocalStorageImpl = @import("impls").WindowLocalStorage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Storage = @import("interfaces").Storage;

const impl = @import("impls").WindowLocalStorage;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "WindowLocalStorage")) {
        if (comptime @hasDecl(impls.WindowLocalStorage, "installHooks")) impls.WindowLocalStorage.installHooks();
    }
}

pub fn get_localStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_localStorage) @compileError("WindowLocalStorageImpl declares no get_localStorage: WindowLocalStorage.localStorage is not implemented");
    return try WindowLocalStorageImpl.get_localStorage(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_localStorage = @hasDecl(WindowLocalStorageImpl, "get_localStorage"),
};
