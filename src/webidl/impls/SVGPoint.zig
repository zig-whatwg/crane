//! SVG's own SVGPoint (SVG 1.1 coords.html#InterfaceSVGPoint; SVG 2 after
//! w3c/svgwg#1143; ruling svgtyped1-2): x and y, floats, in one of SVG 2
//! shapes.html 10.8.6's modes:
//! - detached (createSVGPoint, matrixTransform's result, an item taken out
//!   of its list): the coordinates are the object's own;
//! - reflecting an element of a points attribute's base value (an item of
//!   SVGAnimatedPoints' points) or, read only, of its animated value (of
//!   animatedPoints): the coordinates are the list's at the item's index
//!   (dom.svg_lists, Gecko's DOMSVGPoint model, as SVGLength's);
//! - representing the current translation of an svg element (its
//!   currentTranslate, struct.html 5.13.2): the coordinates are this
//!   object's, the svg element's pan, which "only ha[s] an effect on the
//!   outermost svg element". The point is read only while its element is
//!   not the outermost svg element, and reads 0, 0 then - Gecko's
//!   DOMSVGPoint ("currentTranslate values return zero on inner svg
//!   elements"; MPL, read not copied), the one browser that makes it read
//!   only as the spec says (WPT svg/struct/scripted/
//!   SVGSVGElement-currentTranslate.html: Firefox 7/7, Chrome and Safari
//!   6/7); the spec's "set to 0" when an element stops being outermost is
//!   the same observable while it stays inner.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const dom = @import("dom");
const engine = @import("engine");
const geometry = @import("css").geometry;

const lists = dom.svg_lists;
const Value = dom.svg_values.Point;
const Item = lists.ItemState(.point);
const ListOf = lists.List(.point);

pub const State = interfaces.SVGPoint.State;

/// Facts supplied by the maker: a detached point's coordinates
/// (matrixTransform), a point list and the index of the item
/// (dom.svg_lists), or the svg element whose current translation this is.
pub const construction_args = .{ "point", "list", "index", "translate_of" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// A detached point's coordinates (and a current translation's), or its
    /// place in a list.
    item: Item,
    /// Whether this item drew its edge to a list (to forget at its end).
    list_edge: bool = false,
    /// The svg element whose current translation this point represents;
    /// empty otherwise.
    translate_of: dom.node_holds.MemberHold = .{},
    is_translate: bool = false,

    /// runtime.VTable.trace_held_nodes: the svg element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.translate_of.trace(tracer);
    }
};

const list_slot: engine.TracedSlot = .{ .name = "svg-point:list" };
const element_slot: engine.TracedSlot = .{ .name = "svg-point:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .item = .{ .instance = instance, .value = .{} } };
    errdefer allocator.destroy(internal);
    if (@hasField(@TypeOf(args), "point")) internal.item.value = args.point;
    if (@hasField(@TypeOf(args), "list")) try attach(instance, internal, args.list, args.index);
    instance.getState(StateType).own._internal = internal;
    if (@hasField(@TypeOf(args), "translate_of")) {
        internal.is_translate = true;
        internal.translate_of.take(instance, args.translate_of, element_slot);
    }
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.is_translate) internal.translate_of.release(instance, element_slot);
        internal.item.leave();
        if (internal.list_edge) engine.forgetTracedChild(instance, list_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

/// types.html 4.5.4 "attach": this point goes into `list` at `index`; it
/// keeps the list alive (Gecko's DOMSVGPoint::mOwner).
fn attach(instance: *runtime.Instance, internal: *InternalState, list: *ListOf, index: usize) !void {
    try engine.traceChildChecked(instance, list.owner, list_slot);
    internal.list_edge = true;
    internal.item.attachTo(list, index);
}

/// dom.svg_lists' steps for point items, installed once at process start.
pub fn installHooks() void {
    lists.installPointItems(.{ .state_of = itemStateOf, .value_of = valueOf, .make = makeItem, .attach = attachItem });
}

fn itemStateOf(item: *runtime.Instance) ?*Item {
    const state = item.stateAs(State) orelse return null;
    const internal = state.own._internal orelse return null;
    // A current translation is no list item and not detached: a list
    // copies it.
    if (internal.is_translate) return null;
    return &internal.item;
}

fn valueOf(item: *runtime.Instance) anyerror!Value {
    return current(try internalOf(item));
}

fn makeItem(list: *ListOf, index: usize) anyerror!*runtime.Instance {
    const ctx = list.owner.ctx;
    return interfaces.SVGPoint.initWith(ctx.allocator, ctx, .{ .list = list, .index = index });
}

fn attachItem(item: *runtime.Instance, list: *ListOf, index: usize) anyerror!void {
    try attach(item, try internalOf(item), list, index);
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// Whether this point is a current translation whose svg element is not
/// the outermost svg element.
fn innerTranslate(internal: *InternalState) bool {
    if (!internal.is_translate) return false;
    const svg = internal.translate_of.get() orelse return true;
    return !dom.svg_lengths.isOutermostSvg(svg);
}

/// The coordinates in the point's mode.
fn current(internal: *InternalState) !Value {
    if (innerTranslate(internal)) return .{};
    return internal.item.get();
}

/// Assigning to x or y: "If the SVGPoint is read only, throw a
/// NoModificationAllowedError" (an item of animatedPoints, an inner svg
/// element's current translation); then the coordinate, and a list item's
/// attribute reserialized (shapes.html 10.8.6 step 1). Setting a current
/// translation sets the svg element's pan (step 2), which nothing else in
/// Crane reads: no renderer applies it.
fn assign(instance: *runtime.Instance, comptime field: []const u8, value: f32) !void {
    const internal = try internalOf(instance);
    if (internal.item.readOnly() or innerTranslate(internal)) return error.NoModificationAllowedError;
    var point = try internal.item.get();
    @field(point, field) = value;
    try internal.item.set(point);
}

pub fn get_x(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).x;
}

pub fn get_y(instance: *runtime.Instance) anyerror!f32 {
    return (try current(try internalOf(instance))).y;
}

pub fn set_x(instance: *runtime.Instance, value: f32) anyerror!void {
    try assign(instance, "x", value);
}

pub fn set_y(instance: *runtime.Instance, value: f32) anyerror!void {
    try assign(instance, "y", value);
}

/// SVG 1.1 matrixTransform(matrix): "Applies a 2x3 matrix transformation on
/// this SVGPoint object and returns a new, transformed SVGPoint object:
/// newpoint = matrix * thispoint". The matrix is a DOMMatrix2DInit
/// (w3c/svgwg#1143 resolution 3; Gecko dom/webidl/SVGPoint.webidl), its
/// aliases checked and filled in as Geometry 6.1's "validate and fixup
/// (2D)" does - a TypeError when an alias and its element disagree.
pub fn call_matrixTransform(instance: *runtime.Instance, matrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!*runtime.Instance {
    const point = try current(try internalOf(instance));
    var init = geometry.matrixInitFrom(if (matrix.was_passed) matrix.value else dictionaries.DOMMatrix2DInit{});
    try geometry.validateAndFixup2d(&init);
    const x: f64 = point.x;
    const y: f64 = point.y;
    const nx = init.m11.? * x + init.m21.? * y + init.m41.?;
    const ny = init.m12.? * x + init.m22.? * y + init.m42.?;
    return interfaces.SVGPoint.initWith(instance.ctx.allocator, instance.ctx, .{
        .point = Value{ .x = @floatCast(nx), .y = @floatCast(ny) },
    });
}
