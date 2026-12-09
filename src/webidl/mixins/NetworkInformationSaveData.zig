//! Auto-generated mixin: NetworkInformationSaveData
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NetworkInformationSaveDataImpl = @import("impls").NetworkInformationSaveData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").NetworkInformationSaveData;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NetworkInformationSaveData")) {
        if (comptime @hasDecl(impls.NetworkInformationSaveData, "installHooks")) impls.NetworkInformationSaveData.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_saveData(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_saveData) @compileError("NetworkInformationSaveDataImpl declares no get_saveData: NetworkInformationSaveData.saveData is not implemented");
    return try NetworkInformationSaveDataImpl.get_saveData(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_saveData = false, // NetworkInformationSaveDataImpl.get_saveData is a NotImplemented stub
};
