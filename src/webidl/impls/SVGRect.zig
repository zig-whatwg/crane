//! SVG's own SVGRect (SVG 1.1 types.html#InterfaceSVGRect; SVG 2 after
//! w3c/svgwg#1143; ruling svgtyped1-2): x, y, width and height, floats. In
//! one of two modes:
//! - detached (createSVGRect): the rectangle is the object's own;
//! - reflecting viewBox (SVGAnimatedRect's baseVal, or its read-only
//!   animVal): no rectangle is stored, every read parses the attribute
//!   (dom.svg_reflection.viewBox) and every change writes the whole
//!   rectangle back (SVG 2 4.6.8: "the reflected content attribute must be
//!   reserialized").

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const reflection = dom.svg_reflection;
const Rect = dom.svg_values.Rect;

pub const State = interfaces.SVGRect.State;

/// Facts supplied by SVGAnimatedRect's getters: the element, and whether
/// this is the read-only animVal. A detached rect gets none.
pub const construction_args = .{ "reflected_element", "read_only" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},
    reflects: bool = false,
    read_only: bool = false,
    /// A detached rect's rectangle: createSVGRect's is all zeros.
    rect: Rect = .{},

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-rect:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    if (@hasField(@TypeOf(args), "read_only")) internal.read_only = args.read_only;
    instance.getState(StateType).own._internal = internal;
    if (@hasField(@TypeOf(args), "reflected_element")) {
        internal.reflects = true;
        internal.element.take(instance, args.reflected_element, element_slot);
    }
}

/// Release the association, including for an object never wrapped.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.reflects) internal.element.release(instance, element_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

fn current(internal: *InternalState) !Rect {
    if (!internal.reflects) return internal.rect;
    const element = internal.element.get() orelse return error.InvalidStateError;
    return reflection.viewBox(element, if (internal.read_only) .animated else .base);
}

/// Change one component: a read-only rect throws NoModificationAllowedError
/// (Blink SVGRectTearOff::setX, Gecko SVGRect::SetX; SVG 1.1), a detached
/// one keeps it, a reflecting one reserializes viewBox.
fn update(instance: *runtime.Instance, comptime field: []const u8, value: f32) !void {
    const internal = try internalOf(instance);
    if (internal.read_only) return error.NoModificationAllowedError;
    var rect = try current(internal);
    @field(rect, field) = value;
    if (!internal.reflects) {
        internal.rect = rect;
        return;
    }
    const element = internal.element.get() orelse return error.InvalidStateError;
    try reflection.setViewBox(element, rect);
}

pub fn get_x(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).x;
}

pub fn get_y(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).y;
}

pub fn get_width(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).width;
}

pub fn get_height(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).height;
}

pub fn set_x(instance: *runtime.Instance, value: f32) anyerror!void {
    try update(instance, "x", value);
}

pub fn set_y(instance: *runtime.Instance, value: f32) anyerror!void {
    try update(instance, "y", value);
}

pub fn set_width(instance: *runtime.Instance, value: f32) anyerror!void {
    try update(instance, "width", value);
}

pub fn set_height(instance: *runtime.Instance, value: f32) anyerror!void {
    try update(instance, "height", value);
}
