//! SVG's own SVGPoint (SVG 1.1 coords.html#InterfaceSVGPoint; SVG 2 after
//! w3c/svgwg#1143; ruling svgtyped1-2): x and y, floats. A detached point
//! (createSVGPoint, matrixTransform's result) holds its own coordinates;
//! currentTranslate and SVGPointList's items arrive with lane svgtyped1's
//! batch C.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const geometry = @import("css").geometry;

pub const State = interfaces.SVGPoint.State;

/// The point's coordinates when made with them (matrixTransform).
pub const construction_args = .{"point"};

pub const Point = struct { x: f32 = 0, y: f32 = 0 };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    point: Point = .{},
};

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    if (@hasField(@TypeOf(args), "point")) internal.point = args.point;
    instance.getState(StateType).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

pub fn get_x(instance: *runtime.Instance) anyerror!f32 {
    return (try internalOf(instance)).point.x;
}

pub fn get_y(instance: *runtime.Instance) anyerror!f32 {
    return (try internalOf(instance)).point.y;
}

pub fn set_x(instance: *runtime.Instance, value: f32) anyerror!void {
    (try internalOf(instance)).point.x = value;
}

pub fn set_y(instance: *runtime.Instance, value: f32) anyerror!void {
    (try internalOf(instance)).point.y = value;
}

/// SVG 1.1 matrixTransform(matrix): "Applies a 2x3 matrix transformation on
/// this SVGPoint object and returns a new, transformed SVGPoint object:
/// newpoint = matrix * thispoint". The matrix is a DOMMatrix2DInit
/// (w3c/svgwg#1143 resolution 3; Gecko dom/webidl/SVGPoint.webidl), its
/// aliases checked and filled in as Geometry 6.1's "validate and fixup
/// (2D)" does - a TypeError when an alias and its element disagree.
pub fn call_matrixTransform(instance: *runtime.Instance, matrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!*runtime.Instance {
    const point = (try internalOf(instance)).point;
    var init = geometry.matrixInitFrom(if (matrix.was_passed) matrix.value else dictionaries.DOMMatrix2DInit{});
    try geometry.validateAndFixup2d(&init);
    const x: f64 = point.x;
    const y: f64 = point.y;
    const nx = init.m11.? * x + init.m21.? * y + init.m41.?;
    const ny = init.m12.? * x + init.m22.? * y + init.m42.?;
    return interfaces.SVGPoint.initWith(instance.ctx.allocator, instance.ctx, .{
        .point = Point{ .x = @floatCast(nx), .y = @floatCast(ny) },
    });
}
