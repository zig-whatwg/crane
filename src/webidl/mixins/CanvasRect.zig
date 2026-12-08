//! Auto-generated mixin: CanvasRect
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasRectImpl = @import("impls").CanvasRect;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

const impl = @import("impls").CanvasRect;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasRect")) {
        if (comptime @hasDecl(impls.CanvasRect, "installHooks")) impls.CanvasRect.installHooks();
    }
}

pub fn call_strokeRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
    if (comptime !implemented.call_strokeRect) @compileError("CanvasRectImpl declares no call_strokeRect: CanvasRect.strokeRect is not implemented");

    return try CanvasRectImpl.call_strokeRect(instance, x, y, w, h);
}

pub fn call_fillRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
    if (comptime !implemented.call_fillRect) @compileError("CanvasRectImpl declares no call_fillRect: CanvasRect.fillRect is not implemented");

    return try CanvasRectImpl.call_fillRect(instance, x, y, w, h);
}

pub fn call_clearRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
    if (comptime !implemented.call_clearRect) @compileError("CanvasRectImpl declares no call_clearRect: CanvasRect.clearRect is not implemented");

    return try CanvasRectImpl.call_clearRect(instance, x, y, w, h);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_strokeRect = @hasDecl(CanvasRectImpl, "call_strokeRect"),
    .call_fillRect = @hasDecl(CanvasRectImpl, "call_fillRect"),
    .call_clearRect = @hasDecl(CanvasRectImpl, "call_clearRect"),
};
