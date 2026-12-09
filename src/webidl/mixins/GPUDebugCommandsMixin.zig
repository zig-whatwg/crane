//! Auto-generated mixin: GPUDebugCommandsMixin
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GPUDebugCommandsMixinImpl = @import("impls").GPUDebugCommandsMixin;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USVString = @import("typedefs").USVString;

const impl = @import("impls").GPUDebugCommandsMixin;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "GPUDebugCommandsMixin")) {
        if (comptime @hasDecl(impls.GPUDebugCommandsMixin, "installHooks")) impls.GPUDebugCommandsMixin.installHooks();
    }
}

pub fn call_insertDebugMarker(instance: *runtime.Instance, markerLabel: runtime.USVString) anyerror!void {
    if (comptime !implemented.call_insertDebugMarker) @compileError("GPUDebugCommandsMixinImpl declares no call_insertDebugMarker: GPUDebugCommandsMixin.insertDebugMarker is not implemented");

    return try GPUDebugCommandsMixinImpl.call_insertDebugMarker(instance, markerLabel);
}

pub fn call_pushDebugGroup(instance: *runtime.Instance, groupLabel: runtime.USVString) anyerror!void {
    if (comptime !implemented.call_pushDebugGroup) @compileError("GPUDebugCommandsMixinImpl declares no call_pushDebugGroup: GPUDebugCommandsMixin.pushDebugGroup is not implemented");

    return try GPUDebugCommandsMixinImpl.call_pushDebugGroup(instance, groupLabel);
}

pub fn call_popDebugGroup(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_popDebugGroup) @compileError("GPUDebugCommandsMixinImpl declares no call_popDebugGroup: GPUDebugCommandsMixin.popDebugGroup is not implemented");
    return try GPUDebugCommandsMixinImpl.call_popDebugGroup(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_insertDebugMarker = false, // GPUDebugCommandsMixinImpl.call_insertDebugMarker is a NotImplemented stub
    .call_pushDebugGroup = false, // GPUDebugCommandsMixinImpl.call_pushDebugGroup is a NotImplemented stub
    .call_popDebugGroup = false, // GPUDebugCommandsMixinImpl.call_popDebugGroup is a NotImplemented stub
};
