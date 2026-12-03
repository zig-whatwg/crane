//! SVG 2 coords.html 8.15.5: the reflection of a preserveAspectRatio
//! attribute (SVGFitToViewBox, SVGImageElement, SVGFEImageElement). baseVal
//! and animVal are SVGPreserveAspectRatio objects reflecting it (animVal
//! read only, reading the animated value: ruling svgtyped1-1), each made on
//! its getter's first read and kept by the generated [SameObject] cache
//! (same_object_children.zig: made per miss).
//!
//! The MemberHold keeps the element alive for this object's lifetime -
//! SVGAnimatedEnumeration's shape.
//! https://w3c.github.io/svgwg/svg2-draft/coords.html#InterfaceSVGAnimatedPreserveAspectRatio

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

pub const State = interfaces.SVGAnimatedPreserveAspectRatio.State;

/// Facts supplied by the reflecting getter: the element.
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

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-preserve-aspect-ratio:element" };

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

fn child(instance: *runtime.Instance, read_only: bool) !*runtime.Instance {
    const state = instance.stateAs(State) orelse return error.TypeError;
    const internal = state.own._internal orelse return error.InvalidStateError;
    const element = internal.element.get() orelse return error.InvalidStateError;
    return interfaces.SVGPreserveAspectRatio.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = element,
        .read_only = read_only,
    });
}

/// An SVGPreserveAspectRatio that reflects the base value.
pub fn get_baseVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return child(instance, false);
}

/// An SVGPreserveAspectRatio that reflects the animated value, read only
/// (8.15.4: "can be designated as read only").
pub fn get_animVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return child(instance, true);
}
