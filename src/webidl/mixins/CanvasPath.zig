//! Auto-generated mixin: CanvasPath
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasPathImpl = @import("impls").CanvasPath;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit = @import("typedefs").UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit;

const impl = @import("impls").CanvasPath;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasPath")) {
        if (comptime @hasDecl(impls.CanvasPath, "installHooks")) impls.CanvasPath.installHooks();
    }
}

pub fn call_arc(instance: *runtime.Instance, x: f64, y: f64, radius: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
    if (comptime !implemented.call_arc) @compileError("CanvasPathImpl declares no call_arc: CanvasPath.arc is not implemented");

    return try CanvasPathImpl.call_arc(instance, x, y, radius, startAngle, endAngle, counterclockwise);
}

pub fn call_rect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
    if (comptime !implemented.call_rect) @compileError("CanvasPathImpl declares no call_rect: CanvasPath.rect is not implemented");

    return try CanvasPathImpl.call_rect(instance, x, y, w, h);
}

pub fn call_closePath(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_closePath) @compileError("CanvasPathImpl declares no call_closePath: CanvasPath.closePath is not implemented");
    return try CanvasPathImpl.call_closePath(instance);
}

pub fn call_moveTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_moveTo) @compileError("CanvasPathImpl declares no call_moveTo: CanvasPath.moveTo is not implemented");

    return try CanvasPathImpl.call_moveTo(instance, x, y);
}

pub fn call_bezierCurveTo(instance: *runtime.Instance, cp1x: f64, cp1y: f64, cp2x: f64, cp2y: f64, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_bezierCurveTo) @compileError("CanvasPathImpl declares no call_bezierCurveTo: CanvasPath.bezierCurveTo is not implemented");

    return try CanvasPathImpl.call_bezierCurveTo(instance, cp1x, cp1y, cp2x, cp2y, x, y);
}

pub fn call_roundRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64, radii: webidl.Opt(UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit)) anyerror!void {
    if (comptime !implemented.call_roundRect) @compileError("CanvasPathImpl declares no call_roundRect: CanvasPath.roundRect is not implemented");

    return try CanvasPathImpl.call_roundRect(instance, x, y, w, h, radii);
}

pub fn call_quadraticCurveTo(instance: *runtime.Instance, cpx: f64, cpy: f64, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_quadraticCurveTo) @compileError("CanvasPathImpl declares no call_quadraticCurveTo: CanvasPath.quadraticCurveTo is not implemented");

    return try CanvasPathImpl.call_quadraticCurveTo(instance, cpx, cpy, x, y);
}

pub fn call_ellipse(instance: *runtime.Instance, x: f64, y: f64, radiusX: f64, radiusY: f64, rotation: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
    if (comptime !implemented.call_ellipse) @compileError("CanvasPathImpl declares no call_ellipse: CanvasPath.ellipse is not implemented");

    return try CanvasPathImpl.call_ellipse(instance, x, y, radiusX, radiusY, rotation, startAngle, endAngle, counterclockwise);
}

pub fn call_lineTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_lineTo) @compileError("CanvasPathImpl declares no call_lineTo: CanvasPath.lineTo is not implemented");

    return try CanvasPathImpl.call_lineTo(instance, x, y);
}

pub fn call_arcTo(instance: *runtime.Instance, x1: f64, y1: f64, x2: f64, y2: f64, radius: f64) anyerror!void {
    if (comptime !implemented.call_arcTo) @compileError("CanvasPathImpl declares no call_arcTo: CanvasPath.arcTo is not implemented");

    return try CanvasPathImpl.call_arcTo(instance, x1, y1, x2, y2, radius);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_arc = @hasDecl(CanvasPathImpl, "call_arc"),
    .call_rect = @hasDecl(CanvasPathImpl, "call_rect"),
    .call_closePath = @hasDecl(CanvasPathImpl, "call_closePath"),
    .call_moveTo = @hasDecl(CanvasPathImpl, "call_moveTo"),
    .call_bezierCurveTo = @hasDecl(CanvasPathImpl, "call_bezierCurveTo"),
    .call_roundRect = @hasDecl(CanvasPathImpl, "call_roundRect"),
    .call_quadraticCurveTo = @hasDecl(CanvasPathImpl, "call_quadraticCurveTo"),
    .call_ellipse = @hasDecl(CanvasPathImpl, "call_ellipse"),
    .call_lineTo = @hasDecl(CanvasPathImpl, "call_lineTo"),
    .call_arcTo = @hasDecl(CanvasPathImpl, "call_arcTo"),
};
