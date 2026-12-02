//! Implementation for EXT_polygon_offset_clamp interface
//!
//! TODO(WebGL, 0.2): the WebGL EXT_polygon_offset_clamp Extension Specification
//! (https://registry.khronos.org/webgl/extensions/EXT_polygon_offset_clamp/, "IDL"): the
//! extension object WebGLRenderingContextBase's getExtension("EXT_polygon_offset_clamp")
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
const EXT_polygon_offset_clamp = interfaces.EXT_polygon_offset_clamp;

pub const State = EXT_polygon_offset_clamp.State;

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

/// Operation: polygonOffsetClampEXT
pub fn call_polygonOffsetClampEXT(instance: *runtime.Instance, factor: typedefs.GLfloat, units: typedefs.GLfloat, clamp: typedefs.GLfloat) anyerror!void {
    _ = instance;
    _ = factor;
    _ = units;
    _ = clamp;
    return error.NotImplemented;
}
