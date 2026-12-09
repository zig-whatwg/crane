//! Auto-generated mixin: CanvasCompositing
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasCompositingImpl = @import("impls").CanvasCompositing;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

const impl = @import("impls").CanvasCompositing;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasCompositing")) {
        if (comptime @hasDecl(impls.CanvasCompositing, "installHooks")) impls.CanvasCompositing.installHooks();
    }
}

pub fn get_globalAlpha(instance: *runtime.Instance) anyerror!f64 {
    if (comptime !implemented.get_globalAlpha) @compileError("CanvasCompositingImpl declares no get_globalAlpha: CanvasCompositing.globalAlpha is not implemented");
    return try CanvasCompositingImpl.get_globalAlpha(instance);
}

pub fn set_globalAlpha(instance: *runtime.Instance, value: f64) anyerror!void {
    if (comptime !implemented.set_globalAlpha) @compileError("CanvasCompositingImpl declares no set_globalAlpha: CanvasCompositing.globalAlpha is not implemented");
    try CanvasCompositingImpl.set_globalAlpha(instance, value);
}

pub fn get_globalCompositeOperation(instance: *runtime.Instance) anyerror!runtime.DOMString {
    if (comptime !implemented.get_globalCompositeOperation) @compileError("CanvasCompositingImpl declares no get_globalCompositeOperation: CanvasCompositing.globalCompositeOperation is not implemented");
    return try CanvasCompositingImpl.get_globalCompositeOperation(instance);
}

pub fn set_globalCompositeOperation(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    if (comptime !implemented.set_globalCompositeOperation) @compileError("CanvasCompositingImpl declares no set_globalCompositeOperation: CanvasCompositing.globalCompositeOperation is not implemented");
    try CanvasCompositingImpl.set_globalCompositeOperation(instance, value);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_globalAlpha = @hasDecl(CanvasCompositingImpl, "get_globalAlpha"),
    .set_globalAlpha = @hasDecl(CanvasCompositingImpl, "set_globalAlpha"),
    .get_globalCompositeOperation = @hasDecl(CanvasCompositingImpl, "get_globalCompositeOperation"),
    .set_globalCompositeOperation = @hasDecl(CanvasCompositingImpl, "set_globalCompositeOperation"),
};
