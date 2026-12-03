//! SVG 2 coords.html 8.15.3: the reflection of a transform,
//! gradientTransform or patternTransform attribute (CSS Transforms 1 6.1's
//! presentation attributes). baseVal and animVal are SVGTransformList
//! objects reflecting it (animVal read only, reading the animated
//! value: ruling svgtyped1-1), each made on its getter's first read and kept
//! by the generated [SameObject] cache (same_object_children.zig: made per
//! miss).
//!
//! The MemberHold keeps the element alive for this object's lifetime -
//! SVGAnimatedEnumeration's shape.
//! https://w3c.github.io/svgwg/svg2-draft/coords.html#InterfaceSVGAnimatedTransformList

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

pub const State = interfaces.SVGAnimatedTransformList.State;

/// Facts supplied by the reflecting getter: the element and the attribute's
/// descriptor (static: dom.svg_lists).
pub const construction_args = .{ "reflected_element", "reflected" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},
    descriptor: *const dom.svg_lists.Descriptor,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-transformlist:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .descriptor = args.reflected };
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

fn list(instance: *runtime.Instance, read_only: bool) !*runtime.Instance {
    const state = instance.stateAs(State) orelse return error.TypeError;
    const internal = state.own._internal orelse return error.InvalidStateError;
    const element = internal.element.get() orelse return error.InvalidStateError;
    return interfaces.SVGTransformList.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = element,
        .reflected = internal.descriptor,
        .read_only = read_only,
    });
}

/// The SVGTransformList that reflects the attribute's base value.
pub fn get_baseVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return list(instance, false);
}

/// The SVGTransformList that reflects the attribute's animated value, read only
/// (4.5.4: "list interface objects reflected through the animVal IDL
/// attribute are always read only").
pub fn get_animVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return list(instance, true);
}
