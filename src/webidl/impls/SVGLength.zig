//! SVG 2 4.5.2: a <length>, <percentage> or <number> value, in one of the
//! spec's modes:
//! - detached (createSVGLength, an item taken out of its list): the value is
//!   the object's own;
//! - reflecting an attribute (SVGAnimatedLength's baseVal, or its read-only
//!   animVal; "reflects the base value" and "reflects a presentation
//!   attribute value" alike): no value is stored, every read parses the
//!   attribute (dom.svg_reflection.length) and every change writes it back;
//! - reflecting an element of a list's base value: the value is the list's
//!   at the item's index (dom.svg_lists, Gecko's DOMSVGLength model).
//!
//! The value resolves to user units without layout (dom.svg_lengths, ruling
//! svgtyped1-4). The value setter keeps the unit: SVG 2's step 3 makes the
//! value a unitless number, but the browsers express the new user units in
//! the length's unit, as SVG 1.1 defined value - Gecko's
//! DOMSVGLength::SetValue ("does not turn this length into a user unit
//! length": GetPixelsPerUnit, then SetValueAndUnit with its own unit; MPL,
//! read not copied), and svg/types/scripted/SVGLength-px.html expects it
//! (after convertToSpecifiedUnits(MM), value = the px of 12Q reads
//! valueInSpecifiedUnits 3), as SVGAngle's does
//! (SVGAnimatedEnumeration-SVGMarkerElement.html). Golden rule 2, no newer
//! spec involved.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGLength

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const reflection = dom.svg_reflection;
const values = dom.svg_values;
const lengths = dom.svg_lengths;
const lists = dom.svg_lists;
const Value = values.Length;
const Item = lists.ItemState(.length);
const ListOf = lists.List(.length);

pub const State = interfaces.SVGLength.State;

/// Facts supplied by the object's maker: SVGAnimatedLength's getters give
/// the element, the attribute's descriptor and whether this is the read-only
/// animVal; a length list gives itself and the index. A detached length
/// (createSVGLength) gets none.
pub const construction_args = .{ "reflected_element", "reflected", "read_only", "list", "index" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The reflected element; empty unless reflecting an attribute.
    element: dom.node_holds.MemberHold = .{},
    reflected: ?*const reflection.LengthAttribute = null,
    read_only: bool = false,
    /// A detached length's value, or its place in a list.
    item: Item,
    /// Whether this item drew its edge to a list (to forget at its end).
    list_edge: bool = false,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-length:element" };
const list_slot: engine.TracedSlot = .{ .name = "svg-length:list" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .item = .{ .instance = instance, .value = .{} } };
    errdefer allocator.destroy(internal);
    if (@hasField(@TypeOf(args), "list")) try attach(instance, internal, args.list, args.index);
    instance.getState(StateType).own._internal = internal;
    if (@hasField(@TypeOf(args), "reflected_element")) {
        internal.reflected = args.reflected;
        internal.read_only = args.read_only;
        internal.element.take(instance, args.reflected_element, element_slot);
    }
}

/// Release the association, including for an object never wrapped.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.reflected != null) internal.element.release(instance, element_slot);
        internal.item.leave();
        if (internal.list_edge) engine.forgetTracedChild(instance, list_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

/// 4.5.4 "attach": this length goes into `list` at `index`, associated with
/// its element and directionality; it keeps the list alive (Gecko's
/// DOMSVGLength::mList).
fn attach(instance: *runtime.Instance, internal: *InternalState, list: *ListOf, index: usize) !void {
    try engine.traceChildChecked(instance, list.owner, list_slot);
    internal.list_edge = true;
    internal.item.attachTo(list, index);
}

/// dom.svg_lists' steps for length items, installed once at process start.
pub fn installHooks() void {
    lists.installLengthItems(.{ .state_of = itemStateOf, .value_of = valueOf, .make = makeItem, .attach = attachItem });
}

fn itemStateOf(item: *runtime.Instance) ?*Item {
    const state = item.stateAs(State) orelse return null;
    const internal = state.own._internal orelse return null;
    // A reflecting length is no list item and not detached: a list copies it.
    if (internal.reflected != null) return null;
    return &internal.item;
}

fn valueOf(item: *runtime.Instance) anyerror!Value {
    return current(try internalOf(item));
}

fn makeItem(list: *ListOf, index: usize) anyerror!*runtime.Instance {
    const ctx = list.owner.ctx;
    return interfaces.SVGLength.initWith(ctx.allocator, ctx, .{ .list = list, .index = index });
}

fn attachItem(item: *runtime.Instance, list: *ListOf, index: usize) anyerror!void {
    const internal = try internalOf(item);
    try attach(item, internal, list, index);
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// The length's value in its mode (the animated one for animVal).
fn current(internal: *InternalState) !Value {
    if (internal.reflected) |descriptor| {
        const element = internal.element.get() orelse return error.InvalidStateError;
        return reflection.length(element, descriptor, if (internal.read_only) .animated else .base);
    }
    return internal.item.get();
}

/// What the length resolves against: its associated element and
/// directionality (4.5.2), none when detached.
fn context(internal: *InternalState) lengths.Context {
    if (internal.reflected) |descriptor| return .{ .element = internal.element.get(), .direction = descriptor.direction };
    return internal.item.context();
}

/// Each setter's first step: "If the SVGLength object is read only, then
/// throw a NoModificationAllowedError."
fn writable(instance: *runtime.Instance) !*InternalState {
    const internal = try internalOf(instance);
    if (internal.read_only or internal.item.readOnly()) return error.NoModificationAllowedError;
    return internal;
}

/// Set the value in its mode: the attribute reserialized, the list's
/// reserialized, or its own.
fn store(internal: *InternalState, value: Value) !void {
    if (internal.reflected) |descriptor| {
        const element = internal.element.get() orelse return error.InvalidStateError;
        return reflection.setLength(element, descriptor, value);
    }
    try internal.item.set(value);
}

/// unitType steps 1-2.
pub fn get_unitType(instance: *runtime.Instance) anyerror!u16 {
    return (try current(try internalOf(instance))).unit.constant();
}

/// value getter steps 1-5: in user units.
pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
    const internal = try internalOf(instance);
    return lengths.toUserUnits(try current(internal), context(internal));
}

/// value setter: the new user units in the length's unit (the browsers;
/// see the header).
pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
    const internal = try writable(instance);
    const length = try current(internal);
    try store(internal, .{ .value = lengths.fromUserUnits(value, length.unit, context(internal)), .unit = length.unit });
}

/// valueInSpecifiedUnits getter steps 1-4.
pub fn get_valueInSpecifiedUnits(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).value;
}

/// valueInSpecifiedUnits setter steps 1-6: the factor changes, the unit
/// stays.
pub fn set_valueInSpecifiedUnits(instance: *runtime.Instance, value: f32) anyerror!void {
    const internal = try writable(instance);
    var length = try current(internal);
    length.value = value;
    try store(internal, length);
}

/// valueAsString getter steps 1-4.
pub fn get_valueAsString(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const length = try current(try internalOf(instance));
    const allocator = instance.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try values.appendLength(&out, allocator, length);
    return runtime.DOMString.initDupe(allocator, out.items);
}

/// valueAsString setter steps 1-6: [<number> | <length> | <percentage>],
/// else SyntaxError.
pub fn set_valueAsString(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = try writable(instance);
    const parsed = values.parseLength(value.asSlice()) orelse return error.SyntaxError;
    try store(internal, parsed);
}

/// newValueSpecifiedUnits steps 1-4.
pub fn call_newValueSpecifiedUnits(instance: *runtime.Instance, unitType: u16, valueInSpecifiedUnits: f32) anyerror!void {
    const internal = try writable(instance);
    const unit = values.LengthUnit.fromConstant(unitType) orelse return error.NotSupportedError;
    try store(internal, .{ .value = valueInSpecifiedUnits, .unit = unit });
}

/// convertToSpecifiedUnits steps 1-6: the value in user units, expressed in
/// the new unit, in double precision.
pub fn call_convertToSpecifiedUnits(instance: *runtime.Instance, unitType: u16) anyerror!void {
    const internal = try writable(instance);
    const unit = values.LengthUnit.fromConstant(unitType) orelse return error.NotSupportedError;
    const ctx = context(internal);
    const user_units = lengths.toUserUnits64(try current(internal), ctx);
    try store(internal, .{ .value = lengths.fromUserUnits(user_units, unit, ctx), .unit = unit });
}
