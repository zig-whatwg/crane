//! SVG 2 4.5.1: a number, in one of the spec's modes:
//! - detached (createSVGNumber, an item taken out of its list): its value is
//!   its own;
//! - reflecting an element of a number list's base value: the value is the
//!   list's at the item's index (dom.svg_lists, Gecko's DOMSVGNumber model).
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGNumber

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const lists = dom.svg_lists;
const Item = lists.ItemState(.number);
const ListOf = lists.List(.number);

pub const State = interfaces.SVGNumber.State;

/// Facts supplied by a number list making one of its items; a detached
/// number (createSVGNumber) gets none.
pub const construction_args = .{ "list", "index" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// Its own value ("createSVGNumber ... whose value is 0"), or its place
    /// in a list.
    item: Item,
    /// Whether this item drew its edge to a list (to forget at its end).
    list_edge: bool = false,
};

const list_slot: engine.TracedSlot = .{ .name = "svg-number:list" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .item = .{ .instance = instance, .value = 0 } };
    errdefer allocator.destroy(internal);
    if (@hasField(@TypeOf(args), "list")) try attach(instance, internal, args.list, args.index);
    instance.getState(StateType).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.item.leave();
        if (internal.list_edge) engine.forgetTracedChild(instance, list_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

/// 4.5.4 "attach": the number goes into `list` at `index` and keeps the
/// list alive (Gecko's DOMSVGNumber::mList).
fn attach(instance: *runtime.Instance, internal: *InternalState, list: *ListOf, index: usize) !void {
    try engine.traceChildChecked(instance, list.owner, list_slot);
    internal.list_edge = true;
    internal.item.attachTo(list, index);
}

/// dom.svg_lists' steps for number items, installed once at process start.
pub fn installHooks() void {
    lists.installNumberItems(.{ .state_of = itemStateOf, .value_of = valueOf, .make = makeItem, .attach = attachItem });
}

fn itemStateOf(item: *runtime.Instance) ?*Item {
    const state = item.stateAs(State) orelse return null;
    const internal = state.own._internal orelse return null;
    return &internal.item;
}

fn valueOf(item: *runtime.Instance) anyerror!f32 {
    return (try internalOf(item)).item.get();
}

fn makeItem(list: *ListOf, index: usize) anyerror!*runtime.Instance {
    const ctx = list.owner.ctx;
    return interfaces.SVGNumber.initWith(ctx.allocator, ctx, .{ .list = list, .index = index });
}

fn attachItem(item: *runtime.Instance, list: *ListOf, index: usize) anyerror!void {
    const internal = try internalOf(item);
    try attach(item, internal, list, index);
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// value getter: the SVGNumber's value.
pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
    return (try internalOf(instance)).item.get();
}

/// value setter steps 1-3: read only in animVal's list; reserialized when
/// in a list.
pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
    const internal = try internalOf(instance);
    if (internal.item.readOnly()) return error.NoModificationAllowedError;
    try internal.item.set(value);
}
