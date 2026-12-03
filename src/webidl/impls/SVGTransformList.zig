//! SVG 2 coords.html 8.15.2: a list of transforms reflecting a transform,
//! gradientTransform or patternTransform attribute's base value (an
//! SVGAnimatedTransformList's baseVal) or, read only, its animated value
//! (its animVal). What the list members do is dom.svg_lists' native list
//! (types.html 4.5.4: synchronized with the attribute, items made when
//! script asks and the same object while they live - w3c/svgwg#1183,
//! ruling svgtyped1-3), as SVGLengthList's; consolidate and
//! createSVGTransformFromMatrix are 8.15.2's own.
//! https://w3c.github.io/svgwg/svg2-draft/coords.html#InterfaceSVGTransformList

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");

const lists = dom.svg_lists;
const ListOf = lists.List(.transform);

pub const State = interfaces.SVGTransformList.State;

/// Facts supplied by SVGAnimatedTransformList's getters: the element, the
/// attribute's descriptor (dom.svg_lists) and whether this is animVal.
pub const construction_args = .{ "reflected_element", "reflected", "read_only" };

pub const InternalState = struct {
    list: ListOf,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.list.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-transform-list:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .list = ListOf.init(allocator, instance, args.reflected, args.read_only) };
    instance.getState(StateType).own._internal = internal;
    internal.list.element.take(instance, args.reflected_element, element_slot);
}

/// The list goes: its items still in it are detached, keeping their values
/// (4.5.4), then the element hold.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        const allocator = internal.list.allocator;
        internal.list.element.release(instance, element_slot);
        internal.list.deinit();
        allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn listOf(instance: *runtime.Instance) !*ListOf {
    const state = instance.stateAs(State) orelse return error.TypeError;
    const internal = state.own._internal orelse return error.InvalidStateError;
    return &internal.list;
}

/// length: the number of items.
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    return (try listOf(instance)).length();
}

/// numberOfItems: the same as length.
pub fn get_numberOfItems(instance: *runtime.Instance) anyerror!u32 {
    return (try listOf(instance)).length();
}

/// clear() steps 1-3.
pub fn call_clear(instance: *runtime.Instance) anyerror!void {
    try (try listOf(instance)).clear();
}

/// initialize(newItem) steps 1-7.
pub fn call_initialize(instance: *runtime.Instance, newItem: *runtime.Instance) anyerror!*runtime.Instance {
    return (try listOf(instance)).initialize(newItem);
}

/// getItem(index) steps 1-2; also the indexed getter.
pub fn call_getItem(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    return (try listOf(instance)).getItem(index);
}

/// insertItemBefore(newItem, index) steps 1-7.
pub fn call_insertItemBefore(instance: *runtime.Instance, newItem: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    return (try listOf(instance)).insertItemBefore(newItem, index);
}

/// replaceItem(newItem, index) steps 1-8.
pub fn call_replaceItem(instance: *runtime.Instance, newItem: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    return (try listOf(instance)).replaceItem(newItem, index);
}

/// removeItem(index) steps 1-6.
pub fn call_removeItem(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
    return (try listOf(instance)).removeItem(index);
}

/// appendItem(newItem) steps 1-7.
pub fn call_appendItem(instance: *runtime.Instance, newItem: *runtime.Instance) anyerror!*runtime.Instance {
    return (try listOf(instance)).appendItem(newItem);
}

/// The indexed property setter: "the same as that for the replaceItem
/// method".
pub fn call_setter(instance: *runtime.Instance, index: u32, newItem: *runtime.Instance) anyerror!void {
    _ = try (try listOf(instance)).replaceItem(newItem, index);
}

/// createSVGTransformFromMatrix(matrix) steps 1-3: a new, detached
/// SVGTransform whose value setMatrix(matrix) gives (its TypeError
/// rethrown).
pub fn call_createSVGTransformFromMatrix(instance: *runtime.Instance, matrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!*runtime.Instance {
    _ = try listOf(instance);
    const value = try dom.svg_values.transformFromMatrixInit(if (matrix.was_passed) matrix.value else dictionaries.DOMMatrix2DInit{});
    return interfaces.SVGTransform.initWith(instance.ctx.allocator, instance.ctx, .{ .transform = value });
}

/// consolidate() steps 1-12.
pub fn call_consolidate(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    return (try listOf(instance)).consolidate();
}
