//! Auto-generated mixin: GPUObjectBase
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUObjectBaseImpl = @import("impls").GPUObjectBase;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;

const impl = @import("impls").GPUObjectBase;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "GPUObjectBase")) {
        if (comptime @hasDecl(impls.GPUObjectBase, "installHooks")) impls.GPUObjectBase.installHooks();
    }
}

pub fn get_label(instance: *runtime.Instance) anyerror!runtime.USVString {
    if (comptime !implemented.get_label) @compileError("GPUObjectBaseImpl declares no get_label: GPUObjectBase.label is not implemented");
    return try GPUObjectBaseImpl.get_label(instance);
}

pub fn set_label(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
    if (comptime !implemented.set_label) @compileError("GPUObjectBaseImpl declares no set_label: GPUObjectBase.label is not implemented");
    try GPUObjectBaseImpl.set_label(instance, value);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_label = false, // GPUObjectBaseImpl.get_label is a NotImplemented stub
    .set_label = false, // GPUObjectBaseImpl.set_label is a NotImplemented stub
};
