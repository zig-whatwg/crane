//! Auto-generated mixin: NavigatorGPU
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorGPUImpl = @import("impls").NavigatorGPU;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPU = @import("interfaces").GPU;

const impl = @import("impls").NavigatorGPU;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "NavigatorGPU")) {
        if (comptime @hasDecl(impls.NavigatorGPU, "installHooks")) impls.NavigatorGPU.installHooks();
    }
}

/// Extended attributes: [SameObject], [SecureContext]
pub fn get_gpu(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_gpu) @compileError("NavigatorGPUImpl declares no get_gpu: NavigatorGPU.gpu is not implemented");
    return try NavigatorGPUImpl.get_gpu(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_gpu = false, // NavigatorGPUImpl.get_gpu is a NotImplemented stub
};
