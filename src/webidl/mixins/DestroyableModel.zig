//! Auto-generated mixin: DestroyableModel
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DestroyableModelImpl = @import("impls").DestroyableModel;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").DestroyableModel;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "DestroyableModel")) {
        if (comptime @hasDecl(impls.DestroyableModel, "installHooks")) impls.DestroyableModel.installHooks();
    }
}

pub fn call_destroy(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_destroy) @compileError("DestroyableModelImpl declares no call_destroy: DestroyableModel.destroy is not implemented");
    return try DestroyableModelImpl.call_destroy(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_destroy = false, // DestroyableModelImpl.call_destroy is a NotImplemented stub
};
