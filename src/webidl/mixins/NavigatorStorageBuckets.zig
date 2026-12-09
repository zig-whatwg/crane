//! Auto-generated mixin: NavigatorStorageBuckets
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorStorageBucketsImpl = @import("impls").NavigatorStorageBuckets;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const StorageBucketManager = @import("interfaces").StorageBucketManager;

const impl = @import("impls").NavigatorStorageBuckets;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorStorageBuckets")) {
        if (comptime @hasDecl(impls.NavigatorStorageBuckets, "installHooks")) impls.NavigatorStorageBuckets.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_storageBuckets(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_storageBuckets) @compileError("NavigatorStorageBucketsImpl declares no get_storageBuckets: NavigatorStorageBuckets.storageBuckets is not implemented");
    return try NavigatorStorageBucketsImpl.get_storageBuckets(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_storageBuckets = false, // NavigatorStorageBucketsImpl.get_storageBuckets is a NotImplemented stub
};
