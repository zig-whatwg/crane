//! Auto-generated mixin: CanvasImageData
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasImageDataImpl = @import("impls").CanvasImageData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ImageDataSettings = @import("dictionaries").ImageDataSettings;
const ImageData = @import("interfaces").ImageData;

const impl = @import("impls").CanvasImageData;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "CanvasImageData")) {
        if (comptime @hasDecl(impls.CanvasImageData, "installHooks")) impls.CanvasImageData.installHooks();
    }
}

pub fn call_putImageData(instance: *runtime.Instance, imageData: *runtime.Instance, dx: i32, dy: i32) anyerror!void {
    if (comptime !implemented.call_putImageData) @compileError("CanvasImageDataImpl declares no call_putImageData: CanvasImageData.putImageData is not implemented");

    return try CanvasImageDataImpl.call_putImageData(instance, imageData, dx, dy);
}

pub fn call_createImageData(instance: *runtime.Instance, sw: i32, sh: i32, settings: webidl.Opt(ImageDataSettings)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_createImageData) @compileError("CanvasImageDataImpl declares no call_createImageData: CanvasImageData.createImageData is not implemented");

    return try CanvasImageDataImpl.call_createImageData(instance, sw, sh, settings);
}

pub fn call_getImageData(instance: *runtime.Instance, sx: i32, sy: i32, sw: i32, sh: i32, settings: webidl.Opt(ImageDataSettings)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_getImageData) @compileError("CanvasImageDataImpl declares no call_getImageData: CanvasImageData.getImageData is not implemented");

    return try CanvasImageDataImpl.call_getImageData(instance, sx, sy, sw, sh, settings);
}

pub fn call_putImageData__1(instance: *runtime.Instance, imageData: *runtime.Instance, dx: i32, dy: i32, dirtyX: i32, dirtyY: i32, dirtyWidth: i32, dirtyHeight: i32) anyerror!void {
    if (comptime @hasDecl(CanvasImageDataImpl, "call_putImageData__1")) {
        return try CanvasImageDataImpl.call_putImageData__1(instance, imageData, dx, dy, dirtyX, dirtyY, dirtyWidth, dirtyHeight);
    } else {
        return error.NotImplemented;
    }
}

pub fn call_createImageData__1(instance: *runtime.Instance, imageData: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime @hasDecl(CanvasImageDataImpl, "call_createImageData__1")) {
        return try CanvasImageDataImpl.call_createImageData__1(instance, imageData);
    } else {
        return error.NotImplemented;
    }
}

/// WebIDL overload sets: every overload of each overloaded operation,
/// in IDL order, for the overload resolution algorithm
/// (webidl.overload_resolution). The binding is installed for the first
/// overload and forwards to the one the arguments select.
pub const overloads = .{
    .{ "putImageData", &[_]webidl.overload_resolution.Overload{
        .{ .function = "call_putImageData", .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        .{ .function = "call_putImageData__1", .implemented = @hasDecl(CanvasImageDataImpl, "call_putImageData__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
    } },
    .{ "createImageData", &[_]webidl.overload_resolution.Overload{
        .{ .function = "call_createImageData", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        .{ .function = "call_createImageData__1", .implemented = @hasDecl(CanvasImageDataImpl, "call_createImageData__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }} },
    } },
};

/// WebIDL interface types: the interface each interface-typed argument
/// and attribute value converts to - a TypeError unless the value implements
/// it (function, argument index - an attribute setter's value is 0 -,
/// interface; a nullable, sequence or record value by its elements').
pub const interface_arguments = .{
    .{ "call_putImageData", 0, "ImageData" },
    .{ "call_putImageData__1", 0, "ImageData" },
    .{ "call_createImageData__1", 0, "ImageData" },
};

/// WebIDL [EnforceRange]: the integer arguments and attribute values
/// whose conversion takes that branch of ConvertToInt (bit i = argument i;
/// an attribute setter's value is bit 0).
pub const enforce_range = .{
    .{ "call_putImageData", 0b110 },
    .{ "call_putImageData__1", 0b1111110 },
    .{ "call_createImageData", 0b11 },
    .{ "call_getImageData", 0b1111 },
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_putImageData = webidl.exposure.overloadSet("CanvasImageData", "putImageData", .{ @hasDecl(CanvasImageDataImpl, "call_putImageData"), @hasDecl(CanvasImageDataImpl, "call_putImageData__1") }),
    .call_createImageData = webidl.exposure.overloadSet("CanvasImageData", "createImageData", .{ @hasDecl(CanvasImageDataImpl, "call_createImageData"), @hasDecl(CanvasImageDataImpl, "call_createImageData__1") }),
    .call_getImageData = @hasDecl(CanvasImageDataImpl, "call_getImageData"),
};
