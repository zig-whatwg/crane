//! SVG 2 4.6.8: the reflection of the viewBox attribute (SVGFitToViewBox).
//! baseVal and animVal are SVGRect objects reflecting it, each made on its
//! getter's first read and kept by the generated [SameObject] cache
//! (same_object_children.zig: made per miss).
//!
//! animVal reads the animated value (ruling svgtyped1-1) and is read only:
//! SVG 2 4.6.8 reserializes on a change to either rect, but Chrome and
//! Firefox refuse a write to animVal's, as SVG 1.1's read-only animVal
//! did: Blink's SVGRectTearOff::setX returns at IsImmutable() through
//! ThrowReadOnly (core/svg/svg_rect_tear_off.cc, BSD-3), Gecko's
//! SVGRect::SetX throws NoModificationAllowedError for an animated value
//! (dom/svg/SVGRect.cpp, MPL - read, not copied). Golden rule 2's majority
//! with no newer spec involved.
//!
//! The MemberHold keeps the element alive for this object's lifetime -
//! SVGAnimatedEnumeration's shape.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAnimatedRect

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

pub const State = interfaces.SVGAnimatedRect.State;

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

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-rect:element" };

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
    return interfaces.SVGRect.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = element,
        .read_only = read_only,
    });
}

/// An SVGRect that reflects viewBox's base value.
pub fn get_baseVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return child(instance, false);
}

/// An SVGRect that reflects viewBox's animated value, read only.
pub fn get_animVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return child(instance, true);
}
