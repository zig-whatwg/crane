//! Auto-generated mixin: GPUPipelineBase
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUPipelineBaseImpl = @import("impls").GPUPipelineBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GPUBindGroupLayout = @import("interfaces").GPUBindGroupLayout;

const impl = @import("impls").GPUPipelineBase;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "GPUPipelineBase")) {
        if (comptime @hasDecl(impls.GPUPipelineBase, "installHooks")) impls.GPUPipelineBase.installHooks();
    }
}

/// Extended attributes: [NewObject]
pub fn call_getBindGroupLayout(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    if (comptime !implemented.call_getBindGroupLayout) @compileError("GPUPipelineBaseImpl declares no call_getBindGroupLayout: GPUPipelineBase.getBindGroupLayout is not implemented");
    // [NewObject] - Caller owns the returned object

    return try GPUPipelineBaseImpl.call_getBindGroupLayout(instance, index);
}

/// WebIDL [NewObject] operations: a new platform object per call, which
/// the binding frees itself when it cannot wrap it.
pub const new_object_operations = .{
    "call_getBindGroupLayout",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_getBindGroupLayout = false, // GPUPipelineBaseImpl.call_getBindGroupLayout is a NotImplemented stub
};
