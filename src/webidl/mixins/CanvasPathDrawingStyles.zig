//! Auto-generated mixin: CanvasPathDrawingStyles
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasPathDrawingStylesImpl = @import("impls").CanvasPathDrawingStyles;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CanvasLineJoin = @import("enums").CanvasLineJoin;
const CanvasLineCap = @import("enums").CanvasLineCap;

const impl = @import("impls").CanvasPathDrawingStyles;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasPathDrawingStyles")) {
        if (comptime @hasDecl(impls.CanvasPathDrawingStyles, "installHooks")) impls.CanvasPathDrawingStyles.installHooks();
    }
}

pub fn get_lineWidth(instance: *runtime.Instance) anyerror!f64 {
    if (comptime !implemented.get_lineWidth) @compileError("CanvasPathDrawingStylesImpl declares no get_lineWidth: CanvasPathDrawingStyles.lineWidth is not implemented");
    return try CanvasPathDrawingStylesImpl.get_lineWidth(instance);
}

pub fn set_lineWidth(instance: *runtime.Instance, value: f64) anyerror!void {
    if (comptime !implemented.set_lineWidth) @compileError("CanvasPathDrawingStylesImpl declares no set_lineWidth: CanvasPathDrawingStyles.lineWidth is not implemented");
    try CanvasPathDrawingStylesImpl.set_lineWidth(instance, value);
}

pub fn get_lineCap(instance: *runtime.Instance) anyerror!CanvasLineCap {
    if (comptime !implemented.get_lineCap) @compileError("CanvasPathDrawingStylesImpl declares no get_lineCap: CanvasPathDrawingStyles.lineCap is not implemented");
    return try CanvasPathDrawingStylesImpl.get_lineCap(instance);
}

pub fn set_lineCap(instance: *runtime.Instance, value: CanvasLineCap) anyerror!void {
    if (comptime !implemented.set_lineCap) @compileError("CanvasPathDrawingStylesImpl declares no set_lineCap: CanvasPathDrawingStyles.lineCap is not implemented");
    try CanvasPathDrawingStylesImpl.set_lineCap(instance, value);
}

pub fn get_lineJoin(instance: *runtime.Instance) anyerror!CanvasLineJoin {
    if (comptime !implemented.get_lineJoin) @compileError("CanvasPathDrawingStylesImpl declares no get_lineJoin: CanvasPathDrawingStyles.lineJoin is not implemented");
    return try CanvasPathDrawingStylesImpl.get_lineJoin(instance);
}

pub fn set_lineJoin(instance: *runtime.Instance, value: CanvasLineJoin) anyerror!void {
    if (comptime !implemented.set_lineJoin) @compileError("CanvasPathDrawingStylesImpl declares no set_lineJoin: CanvasPathDrawingStyles.lineJoin is not implemented");
    try CanvasPathDrawingStylesImpl.set_lineJoin(instance, value);
}

pub fn get_miterLimit(instance: *runtime.Instance) anyerror!f64 {
    if (comptime !implemented.get_miterLimit) @compileError("CanvasPathDrawingStylesImpl declares no get_miterLimit: CanvasPathDrawingStyles.miterLimit is not implemented");
    return try CanvasPathDrawingStylesImpl.get_miterLimit(instance);
}

pub fn set_miterLimit(instance: *runtime.Instance, value: f64) anyerror!void {
    if (comptime !implemented.set_miterLimit) @compileError("CanvasPathDrawingStylesImpl declares no set_miterLimit: CanvasPathDrawingStyles.miterLimit is not implemented");
    try CanvasPathDrawingStylesImpl.set_miterLimit(instance, value);
}

pub fn get_lineDashOffset(instance: *runtime.Instance) anyerror!f64 {
    if (comptime !implemented.get_lineDashOffset) @compileError("CanvasPathDrawingStylesImpl declares no get_lineDashOffset: CanvasPathDrawingStyles.lineDashOffset is not implemented");
    return try CanvasPathDrawingStylesImpl.get_lineDashOffset(instance);
}

pub fn set_lineDashOffset(instance: *runtime.Instance, value: f64) anyerror!void {
    if (comptime !implemented.set_lineDashOffset) @compileError("CanvasPathDrawingStylesImpl declares no set_lineDashOffset: CanvasPathDrawingStyles.lineDashOffset is not implemented");
    try CanvasPathDrawingStylesImpl.set_lineDashOffset(instance, value);
}

pub fn call_getLineDash(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (comptime !implemented.call_getLineDash) @compileError("CanvasPathDrawingStylesImpl declares no call_getLineDash: CanvasPathDrawingStyles.getLineDash is not implemented");
    return try CanvasPathDrawingStylesImpl.call_getLineDash(instance);
}

pub fn call_setLineDash(instance: *runtime.Instance, segments: []const f64) anyerror!void {
    if (comptime !implemented.call_setLineDash) @compileError("CanvasPathDrawingStylesImpl declares no call_setLineDash: CanvasPathDrawingStyles.setLineDash is not implemented");

    return try CanvasPathDrawingStylesImpl.call_setLineDash(instance, segments);
}

/// WebIDL sequence arguments: the slice parameters that are one sequence
/// argument, converted in their place, never a variadic (bit i = argument i).
pub const sequence_arguments = .{
    .{ "call_setLineDash", 0b1 },
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_lineWidth = @hasDecl(CanvasPathDrawingStylesImpl, "get_lineWidth"),
    .set_lineWidth = @hasDecl(CanvasPathDrawingStylesImpl, "set_lineWidth"),
    .get_lineCap = @hasDecl(CanvasPathDrawingStylesImpl, "get_lineCap"),
    .set_lineCap = @hasDecl(CanvasPathDrawingStylesImpl, "set_lineCap"),
    .get_lineJoin = @hasDecl(CanvasPathDrawingStylesImpl, "get_lineJoin"),
    .set_lineJoin = @hasDecl(CanvasPathDrawingStylesImpl, "set_lineJoin"),
    .get_miterLimit = @hasDecl(CanvasPathDrawingStylesImpl, "get_miterLimit"),
    .set_miterLimit = @hasDecl(CanvasPathDrawingStylesImpl, "set_miterLimit"),
    .get_lineDashOffset = @hasDecl(CanvasPathDrawingStylesImpl, "get_lineDashOffset"),
    .set_lineDashOffset = @hasDecl(CanvasPathDrawingStylesImpl, "set_lineDashOffset"),
    .call_getLineDash = @hasDecl(CanvasPathDrawingStylesImpl, "call_getLineDash"),
    .call_setLineDash = @hasDecl(CanvasPathDrawingStylesImpl, "call_setLineDash"),
};
