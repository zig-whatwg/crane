//! Implementation for EXT_texture_mirror_clamp_to_edge interface
//!
//! TODO(WebGL, 0.2): the WebGL EXT_texture_mirror_clamp_to_edge Extension Specification
//! (https://registry.khronos.org/webgl/extensions/EXT_texture_mirror_clamp_to_edge/, "IDL"): the
//! extension object WebGLRenderingContextBase's getExtension("EXT_texture_mirror_clamp_to_edge")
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
const EXT_texture_mirror_clamp_to_edge = interfaces.EXT_texture_mirror_clamp_to_edge;

pub const State = EXT_texture_mirror_clamp_to_edge.State;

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
