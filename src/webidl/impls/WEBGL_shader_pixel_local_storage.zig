//! Implementation for WEBGL_shader_pixel_local_storage interface
//!
//! TODO(WebGL, 0.2): the WebGL WEBGL_shader_pixel_local_storage Extension Specification
//! (https://registry.khronos.org/webgl/extensions/WEBGL_shader_pixel_local_storage/, "IDL"): the
//! extension object WebGLRenderingContextBase's getExtension("WEBGL_shader_pixel_local_storage")
//! returns. Crane has no WebGL context until 0.2 (canvas pixels;
//! HTMLCanvasElement.getContext answers null for "webgl" and "webgl2"), so
//! no object of this interface is ever made: it is [LegacyNoInterfaceObject],
//! its constants are the generated interface's, and every operation below
//! waits for the context.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const WEBGL_shader_pixel_local_storage = interfaces.WEBGL_shader_pixel_local_storage;

pub const State = WEBGL_shader_pixel_local_storage.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

// Construction and destruction: the generated interface's chain runs the
// parent interface's steps. For state of this interface's own, define
//
//   pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void
//   pub fn deinitOwn(instance: *runtime.Instance) void
//
// (run after and before the parent's), and list what it is given at
// construction in `pub const construction_args = .{"name"};`.

/// Operation: framebufferTexturePixelLocalStorageWEBGL
pub fn call_framebufferTexturePixelLocalStorageWEBGL(instance: *runtime.Instance, plane: typedefs.GLint, texture: ?*runtime.Instance, level: typedefs.GLint, layer: typedefs.GLint, usage: typedefs.GLbitfield) anyerror!void {
    _ = instance;
    _ = plane;
    _ = texture;
    _ = level;
    _ = layer;
    _ = usage;
    return error.NotImplemented;
}

/// Operation: endPixelLocalStorageWEBGL
pub fn call_endPixelLocalStorageWEBGL(instance: *runtime.Instance, storeops: []const typedefs.GLenum) anyerror!void {
    _ = instance;
    _ = storeops;
    return error.NotImplemented;
}

/// Operation: isCoherent
pub fn call_isCoherent(instance: *runtime.Instance) anyerror!typedefs.GLboolean {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: framebufferPixelLocalClearValueivWEBGL
pub fn call_framebufferPixelLocalClearValueivWEBGL(instance: *runtime.Instance, plane: typedefs.GLint, value: typedefs.Int32List, srcOffset: webidl.Opt(u64)) anyerror!void {
    _ = instance;
    _ = plane;
    _ = value;
    _ = srcOffset;
    return error.NotImplemented;
}

/// Operation: getFramebufferPixelLocalStorageParameterWEBGL
pub fn call_getFramebufferPixelLocalStorageParameterWEBGL(instance: *runtime.Instance, plane: typedefs.GLint, pname: typedefs.GLenum) anyerror!runtime.JSValue {
    _ = instance;
    _ = plane;
    _ = pname;
    return error.NotImplemented;
}

/// Operation: framebufferPixelLocalClearValuefvWEBGL
pub fn call_framebufferPixelLocalClearValuefvWEBGL(instance: *runtime.Instance, plane: typedefs.GLint, value: typedefs.Float32List, srcOffset: webidl.Opt(u64)) anyerror!void {
    _ = instance;
    _ = plane;
    _ = value;
    _ = srcOffset;
    return error.NotImplemented;
}

/// Operation: beginPixelLocalStorageWEBGL
pub fn call_beginPixelLocalStorageWEBGL(instance: *runtime.Instance, loadops: []const typedefs.GLenum) anyerror!void {
    _ = instance;
    _ = loadops;
    return error.NotImplemented;
}

/// Operation: framebufferPixelLocalClearValueuivWEBGL
pub fn call_framebufferPixelLocalClearValueuivWEBGL(instance: *runtime.Instance, plane: typedefs.GLint, value: typedefs.Uint32List, srcOffset: webidl.Opt(u64)) anyerror!void {
    _ = instance;
    _ = plane;
    _ = value;
    _ = srcOffset;
    return error.NotImplemented;
}

/// Operation: pixelLocalStorageBarrierWEBGL
pub fn call_pixelLocalStorageBarrierWEBGL(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    return error.NotImplemented;
}
