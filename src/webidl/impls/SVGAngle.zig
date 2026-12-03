//! SVG 2 4.5.3: an <angle> or <number> value, in one of two modes:
//! - detached (createSVGAngle): the value is the object's own;
//! - reflecting marker's orient attribute (SVGAnimatedAngle's baseVal, or
//!   its read-only animVal): no value is stored, every read parses the
//!   attribute (dom.svg_reflection.orientAngle) and every change writes it
//!   back (4.3.5 reserialize), so the object and the attribute never
//!   disagree.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAngle

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const reflection = dom.svg_reflection;
const values = dom.svg_values;
const Value = values.Angle;

pub const State = interfaces.SVGAngle.State;

/// Facts supplied by SVGAnimatedAngle's getters: the marker, and whether
/// this is the read-only animVal. A detached angle (createSVGAngle) gets
/// none.
pub const construction_args = .{ "reflected_element", "read_only" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The marker whose orient this angle reflects; empty when detached.
    element: dom.node_holds.MemberHold = .{},
    reflects: bool = false,
    read_only: bool = false,
    /// A detached angle's value.
    value: Value = .{ .value = 0 },

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-angle:element" };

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

/// The angle's value: its own, or orient's (the animated one for animVal).
fn current(internal: *InternalState) !Value {
    if (!internal.reflects) return internal.value;
    const element = internal.element.get() orelse return error.InvalidStateError;
    return reflection.orientAngle(element, if (internal.read_only) .animated else .base);
}

/// Each setter's first step: "If the SVGAngle object is read only, then
/// throw a NoModificationAllowedError."
fn writable(instance: *runtime.Instance) !*InternalState {
    const internal = try internalOf(instance);
    if (internal.read_only) return error.NoModificationAllowedError;
    return internal;
}

/// Set the angle's value: its own, or orient reserialized.
fn store(internal: *InternalState, value: Value) !void {
    if (!internal.reflects) {
        internal.value = value;
        return;
    }
    const element = internal.element.get() orelse return error.InvalidStateError;
    try reflection.setOrientAngle(element, value);
}

/// unitType steps 1-2: the unit's constant, UNKNOWN for turn.
pub fn get_unitType(instance: *runtime.Instance) anyerror!u16 {
    const value = try current(try internalOf(instance));
    return value.unit.constant();
}

/// value getter steps 1-3: the angle in degrees.
pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).inDegrees();
}

/// value setter. Golden rule 2: SVG 2 step 3 makes the value a unitless
/// number, but all three browsers keep the unit and set the factor that
/// gives `value` degrees in it, as SVG 1.1 defined value ("Setting this
/// attribute will cause valueInSpecifiedUnits and valueAsString to be
/// updated"): svg/types/scripted/SVGAnimatedEnumeration-SVGMarkerElement.html
/// reads "10deg" after orientAngle.baseVal.value = 10 on "20deg", and
/// "2turn" after value = 720 on "1turn" - Firefox 5/5 and Safari 5/5,
/// Chrome 4/5 (wpt.fyi fe0710b861, 2026-11-30).
pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
    const internal = try writable(instance);
    const angle = try current(internal);
    try store(internal, Value.fromDegrees(value, angle.unit));
}

/// valueInSpecifiedUnits getter: the number, or the angle's numeric factor.
pub fn get_valueInSpecifiedUnits(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).value;
}

/// valueInSpecifiedUnits setter steps 1-5: the factor changes, the unit
/// stays.
pub fn set_valueInSpecifiedUnits(instance: *runtime.Instance, value: f32) anyerror!void {
    const internal = try writable(instance);
    var angle = try current(internal);
    angle.value = value;
    try store(internal, angle);
}

/// valueAsString getter steps 1-6: the factor, then the unit's spelling.
pub fn get_valueAsString(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const value = try current(try internalOf(instance));
    const allocator = instance.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendAngle(&out, allocator, value);
    return runtime.DOMString.initDupe(allocator, out.items);
}

/// valueAsString setter steps 1-6: [<number> | <angle>], else SyntaxError.
pub fn set_valueAsString(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = try writable(instance);
    const parsed = values.parseAngle(value.asSlice()) orelse return error.SyntaxError;
    try store(internal, parsed);
}

/// newValueSpecifiedUnits steps 1-4.
pub fn call_newValueSpecifiedUnits(instance: *runtime.Instance, unitType: u16, valueInSpecifiedUnits: f32) anyerror!void {
    const internal = try writable(instance);
    const unit = values.AngleUnit.fromConstant(unitType) orelse return error.NotSupportedError;
    try store(internal, .{ .value = valueInSpecifiedUnits, .unit = unit });
}

/// convertToSpecifiedUnits steps 1-6: the value in degrees, expressed in
/// the new unit (clamped to float's range).
pub fn call_convertToSpecifiedUnits(instance: *runtime.Instance, unitType: u16) anyerror!void {
    const internal = try writable(instance);
    const unit = values.AngleUnit.fromConstant(unitType) orelse return error.NotSupportedError;
    const degrees = (try current(internal)).inDegrees();
    try store(internal, Value.fromDegrees(degrees, unit));
}
