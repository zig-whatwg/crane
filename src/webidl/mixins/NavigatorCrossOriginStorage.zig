//! Auto-generated mixin: NavigatorCrossOriginStorage
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorCrossOriginStorageImpl = @import("impls").NavigatorCrossOriginStorage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CrossOriginStorageManager = @import("interfaces").CrossOriginStorageManager;

const impl = @import("impls").NavigatorCrossOriginStorage;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorCrossOriginStorage")) {
        if (comptime @hasDecl(impls.NavigatorCrossOriginStorage, "installHooks")) impls.NavigatorCrossOriginStorage.installHooks();
    }
}

/// Extended attributes: [SameObject], [SecureContext]
pub fn get_crossOriginStorage(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_crossOriginStorage) @compileError("NavigatorCrossOriginStorageImpl declares no get_crossOriginStorage: NavigatorCrossOriginStorage.crossOriginStorage is not implemented");
    return try NavigatorCrossOriginStorageImpl.get_crossOriginStorage(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_crossOriginStorage = false, // NavigatorCrossOriginStorageImpl.get_crossOriginStorage is a NotImplemented stub
};
