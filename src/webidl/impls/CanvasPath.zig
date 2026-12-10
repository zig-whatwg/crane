//! Implementation for CanvasPath interface
//!
//! HTML 4.12.5.1.6: the path API every includer shares - the two 2D
//! contexts, whose path is the current default path and whose points pass
//! through the current transformation matrix, and Path2D, untransformed.
//! The steps are dom.canvas_path's; each includer's path is reached through
//! dom.canvas_2d (a context's state) or dom.image_sources (a Path2D's).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const CanvasPath = interfaces.CanvasPath;
const canvas_path = dom.canvas_path;

pub const State = CanvasPath.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    // TODO: Initialize your instance state here if needed
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // TODO: Clean up your instance resources here
    _ = instance; // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// The includer's path and how points reach it: a 2D context's current
/// default path through its current transformation matrix ("for objects
/// implementing the CanvasDrawPath and CanvasTransform interfaces, the
/// points passed to the methods ... must be transformed according to the
/// current transformation matrix before being added to the path"), or a
/// Path2D's path as given. An InvalidStateError for an object whose state is
/// gone.
fn builderOf(instance: *runtime.Instance) !canvas_path.Builder {
    if (dom.canvas_2d.stateOf(instance)) |state| return .{
        .allocator = state.allocator,
        .path = &state.path,
        .transform = state.drawing.transform,
    };
    if (dom.image_sources.path2dPath(instance)) |owned| return owned.builder();
    return error.InvalidStateError;
}

/// Operation: lineTo
pub fn call_lineTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    try (try builderOf(instance)).lineTo(x, y);
}

/// Operation: arcTo
pub fn call_arcTo(instance: *runtime.Instance, x1: f64, y1: f64, x2: f64, y2: f64, radius: f64) anyerror!void {
    try (try builderOf(instance)).arcTo(x1, y1, x2, y2, radius);
}

/// Operation: arc
pub fn call_arc(instance: *runtime.Instance, x: f64, y: f64, radius: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
    const ccw = if (counterclockwise.wasPassed()) counterclockwise.getValue() else false;
    try (try builderOf(instance)).arc(x, y, radius, startAngle, endAngle, ccw);
}

/// Operation: moveTo
pub fn call_moveTo(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    try (try builderOf(instance)).moveTo(x, y);
}

/// Operation: quadraticCurveTo
pub fn call_quadraticCurveTo(instance: *runtime.Instance, cpx: f64, cpy: f64, x: f64, y: f64) anyerror!void {
    try (try builderOf(instance)).quadraticCurveTo(cpx, cpy, x, y);
}

/// Operation: bezierCurveTo
pub fn call_bezierCurveTo(instance: *runtime.Instance, cp1x: f64, cp1y: f64, cp2x: f64, cp2y: f64, x: f64, y: f64) anyerror!void {
    try (try builderOf(instance)).bezierCurveTo(cp1x, cp1y, cp2x, cp2y, x, y);
}

/// Operation: ellipse
pub fn call_ellipse(instance: *runtime.Instance, x: f64, y: f64, radiusX: f64, radiusY: f64, rotation: f64, startAngle: f64, endAngle: f64, counterclockwise: webidl.Opt(bool)) anyerror!void {
    const ccw = if (counterclockwise.wasPassed()) counterclockwise.getValue() else false;
    try (try builderOf(instance)).ellipse(x, y, radiusX, radiusY, rotation, startAngle, endAngle, ccw);
}

/// Operation: closePath
pub fn call_closePath(instance: *runtime.Instance) anyerror!void {
    try (try builderOf(instance)).closePath();
}

/// Operation: roundRect
pub fn call_roundRect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64, radii: webidl.Opt(typedefs.UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit)) anyerror!void {
    const builder = try builderOf(instance);
    // 1. If any of x, y, w, or h are infinite or NaN, then return.
    inline for (.{ x, y, w, h }) |value| if (!std.math.isFinite(value)) return;
    // 2. If radii is an unrestricted double or DOMPointInit, then set radii
    //    to << radii >>. (Absent, it is its IDL default, 0.)
    var single: [1]canvas_path.Radius = undefined;
    var list: [4]canvas_path.Radius = undefined;
    const given: []const canvas_path.Radius = if (!radii.wasPassed()) blk: {
        single[0] = .{ .number = 0 };
        break :blk &single;
    } else switch (radii.getValue()) {
        .double => |n| blk: {
            single[0] = .{ .number = n };
            break :blk &single;
        },
        .dompoint_init => |p| blk: {
            single[0] = .{ .point = pointOf(p) };
            break :blk &single;
        },
        .unrestricted_double_or_dompoint_init_sequence => |sequence| blk: {
            // 3. A list of any other size is a RangeError (checked by
            //    roundRectRadii); only its size matters then.
            if (sequence.len < 1 or sequence.len > 4) return error.RangeError;
            for (sequence, 0..) |radius, i| list[i] = switch (radius) {
                .double => |n| .{ .number = n },
                .dompoint_init => |p| .{ .point = pointOf(p) },
            };
            break :blk list[0..sequence.len];
        },
    };
    // 3-5. normalizedRadii.
    var normalized: [4]canvas_path.Point = undefined;
    const count = (try canvas_path.roundRectRadii(given, &normalized)) orelse return;
    // 6-14.
    try builder.roundRect(x, y, w, h, normalized[0..count]);
}

/// A DOMPointInit radius's x and y (their IDL defaults when absent).
fn pointOf(init_value: dictionaries.DOMPointInit) canvas_path.Point {
    return .{ .x = init_value.x orelse 0, .y = init_value.y orelse 0 };
}

/// Operation: rect
pub fn call_rect(instance: *runtime.Instance, x: f64, y: f64, w: f64, h: f64) anyerror!void {
    try (try builderOf(instance)).rect(x, y, w, h);
}
