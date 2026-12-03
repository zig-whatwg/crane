//! SVG 2 4.6.6: the reflection of marker's orient attribute as an angle
//! (SVGMarkerElement.orientAngle). baseVal and animVal are SVGAngle objects
//! reflecting orient (animVal read only, reading the animated value: ruling
//! svgtyped1-1), each made on its getter's first read and kept by the
//! generated [SameObject] cache (same_object_children.zig: made per miss).
//!
//! The MemberHold keeps the marker alive for this object's lifetime -
//! SVGAnimatedEnumeration's shape.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAnimatedAngle

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

pub const State = interfaces.SVGAnimatedAngle.State;

/// Facts supplied by SVGMarkerElement.orientAngle: the marker.
pub const construction_args = .{"reflected_element"};

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-angle:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    instance.getState(StateType).own._internal = internal;
    internal.element.take(instance, args.reflected_element, element_slot);
}

/// Release the association, including for an object never wrapped.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.element.release(instance, element_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn angle(instance: *runtime.Instance, read_only: bool) !*runtime.Instance {
    const state = instance.stateAs(State) orelse return error.TypeError;
    const internal = state.own._internal orelse return error.InvalidStateError;
    const element = internal.element.get() orelse return error.InvalidStateError;
    return interfaces.SVGAngle.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = element,
        .read_only = read_only,
    });
}

/// An SVGAngle that reflects the base value of orient.
pub fn get_baseVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return angle(instance, false);
}

/// An SVGAngle that reflects orient's animated value, read only (4.5.3:
/// "An SVGAngle reflected through the animVal attribute is always read
/// only").
pub fn get_animVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return angle(instance, true);
}
