//! Auto-generated mixin: NavigatorStorage
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorStorageImpl = @import("impls").NavigatorStorage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const StorageManager = @import("interfaces").StorageManager;

const impl = @import("impls").NavigatorStorage;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorStorage")) {
        if (comptime @hasDecl(impls.NavigatorStorage, "installHooks")) impls.NavigatorStorage.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_storage(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_storage) @compileError("NavigatorStorageImpl declares no get_storage: NavigatorStorage.storage is not implemented");
    return try NavigatorStorageImpl.get_storage(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_storage = @hasDecl(NavigatorStorageImpl, "get_storage"),
};
