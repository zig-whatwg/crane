//! Implementation for CanvasGradient interface
//!
//! HTML 4.12.5.1.10: an opaque gradient object - linear, radial or conic,
//! with the geometry its factory (CanvasFillStrokeStyles'
//! createLinearGradient, createRadialGradient, createConicGradient) gave it
//! as a construction argument - and the color stops addColorStop() places.
//! Nothing reads the stops back while Crane has no rasterizer (GitHub
//! #221's ruling): they are the gradient's state.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const CanvasGradient = interfaces.CanvasGradient;

pub const State = CanvasGradient.State;

pub const ImplError = error{
    NotImplemented,
};

/// The factory's facts: the gradient's kind and geometry.
pub const construction_args = .{"gradient"};

/// A gradient's geometry and its color stops, sorted by offset (OWNED).
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    geometry: dom.canvas_2d.Gradient,
    stops: std.ArrayList(dom.canvas_2d.ColorStop) = .empty,
};

/// CanvasGradient's own construction steps: `args.gradient` is taken.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (comptime !@hasField(@TypeOf(args), "gradient")) return;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .geometry = args.gradient };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    internal.stops.deinit(internal.allocator);
    internal.allocator.destroy(internal);
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// Operation: addColorStop(offset, color).
pub fn call_addColorStop(instance: *runtime.Instance, offset: f64, color: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 1. If the offset is less than 0 or greater than 1, then throw an
    //    "IndexSizeError" DOMException.
    if (offset < 0 or offset > 1) return error.IndexSizeError;
    // 2. Let parsed color be the result of parsing color. "No element is
    //    passed to the parser because CanvasGradient objects are
    //    canvas-neutral."
    // 3. If parsed color is failure, throw a "SyntaxError" DOMException.
    const parsed = dom.canvas_2d.parseColor(color.asSlice()) orelse return error.SyntaxError;
    // 4. Place a new stop on the gradient, at offset offset relative to the
    //    whole gradient, and with the color parsed color.
    try dom.canvas_2d.placeStop(internal.allocator, &internal.stops, .{ .offset = offset, .color = parsed });
}
