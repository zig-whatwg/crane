//! Auto-generated mixin: CanvasState
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasStateImpl = @import("impls").CanvasState;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").CanvasState;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasState")) {
        if (comptime @hasDecl(impls.CanvasState, "installHooks")) impls.CanvasState.installHooks();
    }
}

pub fn call_reset(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_reset) @compileError("CanvasStateImpl declares no call_reset: CanvasState.reset is not implemented");
    return try CanvasStateImpl.call_reset(instance);
}

pub fn call_save(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_save) @compileError("CanvasStateImpl declares no call_save: CanvasState.save is not implemented");
    return try CanvasStateImpl.call_save(instance);
}

pub fn call_restore(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_restore) @compileError("CanvasStateImpl declares no call_restore: CanvasState.restore is not implemented");
    return try CanvasStateImpl.call_restore(instance);
}

pub fn call_isContextLost(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.call_isContextLost) @compileError("CanvasStateImpl declares no call_isContextLost: CanvasState.isContextLost is not implemented");
    return try CanvasStateImpl.call_isContextLost(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_reset = @hasDecl(CanvasStateImpl, "call_reset"),
    .call_save = @hasDecl(CanvasStateImpl, "call_save"),
    .call_restore = @hasDecl(CanvasStateImpl, "call_restore"),
    .call_isContextLost = @hasDecl(CanvasStateImpl, "call_isContextLost"),
};
