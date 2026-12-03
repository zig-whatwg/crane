//! SVG 2 coords.html 8.15.4: the value of a preserveAspectRatio attribute.
//! Every SVGPreserveAspectRatio reflects one (an
//! SVGAnimatedPreserveAspectRatio's baseVal, or its read-only animVal):
//! no value is stored, each read parses the attribute
//! (dom.svg_reflection.preserveAspectRatio) and each change writes it.
//! https://w3c.github.io/svgwg/svg2-draft/coords.html#InterfaceSVGPreserveAspectRatio

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const reflection = dom.svg_reflection;
const values = dom.svg_values;

pub const State = interfaces.SVGPreserveAspectRatio.State;

/// Facts supplied by SVGAnimatedPreserveAspectRatio's getters.
pub const construction_args = .{ "reflected_element", "read_only" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},
    read_only: bool = false,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-preserve-aspect-ratio:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .read_only = args.read_only };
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

/// The attribute's value (the animated one for animVal).
fn current(internal: *InternalState) !values.PreserveAspectRatio {
    return reflection.preserveAspectRatio(try elementOf(internal), if (internal.read_only) .animated else .base);
}

/// align getter steps 1-2.
pub fn get_align(instance: *runtime.Instance) anyerror!u16 {
    return @backingInt((try current(try internalOf(instance))).@"align");
}

/// meetOrSlice getter steps 1-3 (an absent meet-or-slice reads MEET).
pub fn get_meetOrSlice(instance: *runtime.Instance) anyerror!u16 {
    return @backingInt((try current(try internalOf(instance))).meet_or_slice);
}

/// align setter steps 1-7.
pub fn set_align(instance: *runtime.Instance, value: u16) anyerror!void {
    const internal = try internalOf(instance);
    if (internal.read_only) return error.NoModificationAllowedError;
    const align_value = std.enums.fromInt(values.Align, value) orelse return error.TypeError;
    if (align_value == .unknown) return error.TypeError;
    var par = try current(internal);
    par.@"align" = align_value;
    try reflection.setPreserveAspectRatio(try elementOf(internal), par);
}

/// meetOrSlice setter steps 1-7.
pub fn set_meetOrSlice(instance: *runtime.Instance, value: u16) anyerror!void {
    const internal = try internalOf(instance);
    if (internal.read_only) return error.NoModificationAllowedError;
    const meet = std.enums.fromInt(values.MeetOrSlice, value) orelse return error.TypeError;
    if (meet == .unknown) return error.TypeError;
    var par = try current(internal);
    par.meet_or_slice = meet;
    try reflection.setPreserveAspectRatio(try elementOf(internal), par);
}
