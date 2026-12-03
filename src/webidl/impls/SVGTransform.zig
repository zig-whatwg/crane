//! SVG 2 coords.html 8.15.1: one transform function of a transform list, in
//! one of the spec's two modes:
//! - detached (createSVGTransform, createSVGTransformFromMatrix, an item
//!   taken out of its list): the value is the object's own;
//! - reflecting an element of a presentation attribute's value (an item of
//!   an SVGAnimatedTransformList's baseVal, or of its read-only animVal):
//!   the value is the list's at the item's index (dom.svg_lists, Gecko's
//!   DOMSVGTransform model, as SVGLength's).
//!
//! The value is dom.svg_values.Transform: the function, its angle and its
//! 2D matrix. The matrix object (the [SameObject] matrix attribute) is an
//! SVGMatrix that reflects this transform: it reads the value, and a write
//! through it makes the value a matrix(...) (SVGMatrix's own impl).
//! https://w3c.github.io/svgwg/svg2-draft/coords.html#InterfaceSVGTransform

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const dom = @import("dom");
const engine = @import("engine");

const values = dom.svg_values;
const lists = dom.svg_lists;
const Value = values.Transform;
const Item = lists.ItemState(.transform);
const ListOf = lists.List(.transform);

pub const State = interfaces.SVGTransform.State;

/// Facts supplied by the maker: a detached transform's value
/// (createSVGTransform, createSVGTransformFromMatrix), or a transform list
/// and the index of the item (dom.svg_lists).
pub const construction_args = .{ "transform", "list", "index" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// A detached transform's value, or its place in a list.
    item: Item,
    /// Whether this item drew its edge to a list (to forget at its end).
    list_edge: bool = false,
};

const list_slot: engine.TracedSlot = .{ .name = "svg-transform:list" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .item = .{ .instance = instance, .value = .{} } };
    errdefer allocator.destroy(internal);
    if (@hasField(@TypeOf(args), "transform")) internal.item.value = args.transform;
    if (@hasField(@TypeOf(args), "list")) try attach(instance, internal, args.list, args.index);
    instance.getState(StateType).own._internal = internal;
}

/// Leave the list (if in one) and forget its edge.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.item.leave();
        if (internal.list_edge) engine.forgetTracedChild(instance, list_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

/// types.html 4.5.4 "attach": this transform goes into `list` at `index`;
/// it keeps the list alive (Gecko's DOMSVGTransform::mList).
fn attach(instance: *runtime.Instance, internal: *InternalState, list: *ListOf, index: usize) !void {
    try engine.traceChildChecked(instance, list.owner, list_slot);
    internal.list_edge = true;
    internal.item.attachTo(list, index);
}

/// dom.svg_lists' steps for transform items, installed once at process
/// start.
pub fn installHooks() void {
    lists.installTransformItems(.{ .state_of = itemStateOf, .value_of = valueOf, .make = makeItem, .attach = attachItem });
}

fn itemStateOf(item: *runtime.Instance) ?*Item {
    const state = item.stateAs(State) orelse return null;
    const internal = state.own._internal orelse return null;
    return &internal.item;
}

fn valueOf(item: *runtime.Instance) anyerror!Value {
    return (try internalOf(item)).item.get();
}

fn makeItem(list: *ListOf, index: usize) anyerror!*runtime.Instance {
    const ctx = list.owner.ctx;
    return interfaces.SVGTransform.initWith(ctx.allocator, ctx, .{ .list = list, .index = index });
}

fn attachItem(item: *runtime.Instance, list: *ListOf, index: usize) anyerror!void {
    try attach(item, try internalOf(item), list, index);
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// The setters' first step: "If the SVGTransform object is read only, then
/// throw a NoModificationAllowedError." An item of animVal's list is.
fn writable(instance: *runtime.Instance) !*InternalState {
    const internal = try internalOf(instance);
    if (internal.item.readOnly()) return error.NoModificationAllowedError;
    return internal;
}

/// type steps 1-2: the value's function. Every value an SVGTransform can
/// hold is one of the six (the attribute grammar has no other).
pub fn get_type(instance: *runtime.Instance) anyerror!u16 {
    return @backingInt((try (try internalOf(instance)).item.get()).type);
}

/// The matrix object: an SVGMatrix that reflects this transform (8.15.1:
/// "set to reflects the SVGTransform"), made on the getter's first read
/// and kept by the generated [SameObject] cache (same_object_children.zig:
/// made per miss).
pub fn get_matrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = try internalOf(instance);
    return interfaces.SVGMatrix.initWith(instance.ctx.allocator, instance.ctx, .{ .transform = instance });
}

/// angle steps 1-2: a rotate's, skewX's or skewY's angle in degrees, else 0.
pub fn get_angle(instance: *runtime.Instance) anyerror!f32 {
    const value = try (try internalOf(instance)).item.get();
    return switch (value.type) {
        .rotate, .skew_x, .skew_y => value.angle,
        else => 0,
    };
}

/// setMatrix(matrix) steps 1-6: DOMMatrixReadOnly.fromMatrix(matrix) - its
/// validate and fixup's TypeError rethrown - as a matrix(...) value; the
/// matrix object reads it; a list item reserializes its attribute.
pub fn call_setMatrix(instance: *runtime.Instance, matrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!void {
    const internal = try writable(instance);
    const value = try values.transformFromMatrixInit(if (matrix.was_passed) matrix.value else dictionaries.DOMMatrix2DInit{});
    try internal.item.set(value);
}

/// setTranslate, setScale, setRotate, setSkewX and setSkewY steps 1-4: the
/// new function value, the matrix object synchronized (it reads the value),
/// a list item's attribute reserialized.
pub fn call_setTranslate(instance: *runtime.Instance, tx: f32, ty: f32) anyerror!void {
    try (try writable(instance)).item.set(Value.translate(tx, ty));
}

pub fn call_setScale(instance: *runtime.Instance, sx: f32, sy: f32) anyerror!void {
    try (try writable(instance)).item.set(Value.scale(sx, sy));
}

pub fn call_setRotate(instance: *runtime.Instance, angle: f32, cx: f32, cy: f32) anyerror!void {
    try (try writable(instance)).item.set(Value.rotate(angle, cx, cy));
}

pub fn call_setSkewX(instance: *runtime.Instance, angle: f32) anyerror!void {
    try (try writable(instance)).item.set(Value.skewX(angle));
}

pub fn call_setSkewY(instance: *runtime.Instance, angle: f32) anyerror!void {
    try (try writable(instance)).item.set(Value.skewY(angle));
}
