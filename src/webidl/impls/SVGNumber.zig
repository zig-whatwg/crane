//! SVG 2 4.5.1: a number. A detached SVGNumber (createSVGNumber) holds its
//! own value; one reflecting an element of an SVGNumberList's base value
//! arrives with the list interfaces (lane svgtyped1 batch B).
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGNumber

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");

pub const State = interfaces.SVGNumber.State;

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The SVGNumber's value: "createSVGNumber ... whose value is 0".
    value: f32 = 0,
};

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = args;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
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

/// value getter: the SVGNumber's value.
pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
    return (try internalOf(instance)).value;
}

/// value setter steps 1-3 (a detached number is never read only and
/// reflects nothing).
pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
    (try internalOf(instance)).value = value;
}
