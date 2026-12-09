//! Auto-generated mixin: CanvasTransform
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasTransformImpl = @import("impls").CanvasTransform;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;
const DOMMatrix = @import("interfaces").DOMMatrix;

const impl = @import("impls").CanvasTransform;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasTransform")) {
        if (comptime @hasDecl(impls.CanvasTransform, "installHooks")) impls.CanvasTransform.installHooks();
    }
}

pub fn call_rotate(instance: *runtime.Instance, angle: f64) anyerror!void {
    if (comptime !implemented.call_rotate) @compileError("CanvasTransformImpl declares no call_rotate: CanvasTransform.rotate is not implemented");

    return try CanvasTransformImpl.call_rotate(instance, angle);
}

pub fn call_scale(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_scale) @compileError("CanvasTransformImpl declares no call_scale: CanvasTransform.scale is not implemented");

    return try CanvasTransformImpl.call_scale(instance, x, y);
}

pub fn call_translate(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    if (comptime !implemented.call_translate) @compileError("CanvasTransformImpl declares no call_translate: CanvasTransform.translate is not implemented");

    return try CanvasTransformImpl.call_translate(instance, x, y);
}

pub fn call_resetTransform(instance: *runtime.Instance) anyerror!void {
    if (comptime !implemented.call_resetTransform) @compileError("CanvasTransformImpl declares no call_resetTransform: CanvasTransform.resetTransform is not implemented");
    return try CanvasTransformImpl.call_resetTransform(instance);
}

pub fn call_transform(instance: *runtime.Instance, a: f64, b: f64, c: f64, d: f64, e: f64, f: f64) anyerror!void {
    if (comptime !implemented.call_transform) @compileError("CanvasTransformImpl declares no call_transform: CanvasTransform.transform is not implemented");

    return try CanvasTransformImpl.call_transform(instance, a, b, c, d, e, f);
}

/// Extended attributes: [NewObject]
pub fn call_getTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.call_getTransform) @compileError("CanvasTransformImpl declares no call_getTransform: CanvasTransform.getTransform is not implemented");
    // [NewObject] - Caller owns the returned object
    return try CanvasTransformImpl.call_getTransform(instance);
}

pub fn call_setTransform(instance: *runtime.Instance, a: f64, b: f64, c: f64, d: f64, e: f64, f: f64) anyerror!void {
    if (comptime !implemented.call_setTransform) @compileError("CanvasTransformImpl declares no call_setTransform: CanvasTransform.setTransform is not implemented");

    return try CanvasTransformImpl.call_setTransform(instance, a, b, c, d, e, f);
}

pub fn call_setTransform__1(instance: *runtime.Instance, transform: webidl.Opt(DOMMatrix2DInit)) anyerror!void {
    if (comptime @hasDecl(CanvasTransformImpl, "call_setTransform__1")) {
        return try CanvasTransformImpl.call_setTransform__1(instance, transform);
    } else {
        return error.NotImplemented;
    }
}

/// WebIDL overload sets: every overload of each overloaded operation,
/// in IDL order, for the overload resolution algorithm
/// (webidl.overload_resolution). The binding is installed for the first
/// overload and forwards to the one the arguments select.
pub const overloads = .{
    .{ "setTransform", &[_]webidl.overload_resolution.Overload{
        .{ .function = "call_setTransform", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        .{ .function = "call_setTransform__1", .implemented = @hasDecl(CanvasTransformImpl, "call_setTransform__1"), .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
    } },
};

/// WebIDL [NewObject] operations: a new platform object per call, which
/// the binding frees itself when it cannot wrap it.
pub const new_object_operations = .{
    "call_getTransform",
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_rotate = false, // CanvasTransformImpl.call_rotate is a NotImplemented stub
    .call_scale = false, // CanvasTransformImpl.call_scale is a NotImplemented stub
    .call_translate = false, // CanvasTransformImpl.call_translate is a NotImplemented stub
    .call_resetTransform = false, // CanvasTransformImpl.call_resetTransform is a NotImplemented stub
    .call_transform = false, // CanvasTransformImpl.call_transform is a NotImplemented stub
    .call_getTransform = false, // CanvasTransformImpl.call_getTransform is a NotImplemented stub
    .call_setTransform = webidl.exposure.overloadSet("CanvasTransform", "setTransform", .{ false, @hasDecl(CanvasTransformImpl, "call_setTransform__1") }),
};
