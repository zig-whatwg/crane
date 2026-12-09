//! Auto-generated mixin: CanvasImageSmoothing
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasImageSmoothingImpl = @import("impls").CanvasImageSmoothing;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ImageSmoothingQuality = @import("enums").ImageSmoothingQuality;

const impl = @import("impls").CanvasImageSmoothing;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasImageSmoothing")) {
        if (comptime @hasDecl(impls.CanvasImageSmoothing, "installHooks")) impls.CanvasImageSmoothing.installHooks();
    }
}

pub fn get_imageSmoothingEnabled(instance: *runtime.Instance) anyerror!bool {
    if (comptime !implemented.get_imageSmoothingEnabled) @compileError("CanvasImageSmoothingImpl declares no get_imageSmoothingEnabled: CanvasImageSmoothing.imageSmoothingEnabled is not implemented");
    return try CanvasImageSmoothingImpl.get_imageSmoothingEnabled(instance);
}

pub fn set_imageSmoothingEnabled(instance: *runtime.Instance, value: bool) anyerror!void {
    if (comptime !implemented.set_imageSmoothingEnabled) @compileError("CanvasImageSmoothingImpl declares no set_imageSmoothingEnabled: CanvasImageSmoothing.imageSmoothingEnabled is not implemented");
    try CanvasImageSmoothingImpl.set_imageSmoothingEnabled(instance, value);
}

pub fn get_imageSmoothingQuality(instance: *runtime.Instance) anyerror!ImageSmoothingQuality {
    if (comptime !implemented.get_imageSmoothingQuality) @compileError("CanvasImageSmoothingImpl declares no get_imageSmoothingQuality: CanvasImageSmoothing.imageSmoothingQuality is not implemented");
    return try CanvasImageSmoothingImpl.get_imageSmoothingQuality(instance);
}

pub fn set_imageSmoothingQuality(instance: *runtime.Instance, value: ImageSmoothingQuality) anyerror!void {
    if (comptime !implemented.set_imageSmoothingQuality) @compileError("CanvasImageSmoothingImpl declares no set_imageSmoothingQuality: CanvasImageSmoothing.imageSmoothingQuality is not implemented");
    try CanvasImageSmoothingImpl.set_imageSmoothingQuality(instance, value);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_imageSmoothingEnabled = @hasDecl(CanvasImageSmoothingImpl, "get_imageSmoothingEnabled"),
    .set_imageSmoothingEnabled = @hasDecl(CanvasImageSmoothingImpl, "set_imageSmoothingEnabled"),
    .get_imageSmoothingQuality = @hasDecl(CanvasImageSmoothingImpl, "get_imageSmoothingQuality"),
    .set_imageSmoothingQuality = @hasDecl(CanvasImageSmoothingImpl, "set_imageSmoothingQuality"),
};
