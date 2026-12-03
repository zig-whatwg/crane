//! SVG 2 4.6.3: a live reflection of an attribute that takes an integer, or
//! one integer of an <integer-optional-integer> attribute (feConvolveMatrix
//! order). The owner's getter names the element and the attribute's
//! descriptor (dom.svg_reflection) at construction; the owner's
//! [SameObject] cache keeps the one object.
//!
//! No value is stored: each read parses the attribute again
//! (dom.svg_reflection.integer), so 4.3.5's synchronize steps hold by
//! construction. The MemberHold keeps the element alive for this object's
//! lifetime - SVGAnimatedEnumeration's shape.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAnimatedInteger

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const reflection = dom.svg_reflection;

pub const State = interfaces.SVGAnimatedInteger.State;

/// Facts supplied by the reflecting getter through the construction chain:
/// the element and the attribute's descriptor (static: dom.svg_reflection).
pub const construction_args = .{ "reflected_element", "reflected" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},
    /// Borrowed: one of dom.svg_reflection's static descriptors.
    descriptor: *const reflection.Integer,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-integer:element" };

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

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

fn elementOf(internal: *InternalState) !*runtime.Instance {
    return internal.element.get() orelse error.InvalidStateError;
}

/// Getter steps 1-3: the attribute's integer (or its first or second
/// integer), the initial value when it is absent or invalid.
pub fn get_baseVal(instance: *runtime.Instance) anyerror!i32 {
    const internal = try internalOf(instance);
    return reflection.integer(try elementOf(internal), internal.descriptor, .base);
}

/// The animated value (ruling svgtyped1-1: all three browsers report it),
/// else baseVal's.
pub fn get_animVal(instance: *runtime.Instance) anyerror!i32 {
    const internal = try internalOf(instance);
    return reflection.integer(try elementOf(internal), internal.descriptor, .animated);
}

/// Setter steps 1-5.
pub fn set_baseVal(instance: *runtime.Instance, value: i32) anyerror!void {
    const internal = try internalOf(instance);
    try reflection.setInteger(try elementOf(internal), internal.descriptor, value);
}
