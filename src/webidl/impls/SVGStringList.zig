//! SVG 2 types.html 4.5.7: a list of strings reflecting a requiredExtensions
//! or systemLanguage attribute (SVGTests, 4.7.2). What the members do is
//! dom.svg_lists.StringList: 4.5.4's list steps with DOMString items -
//! synchronized with the attribute, reserialized on every change.
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGStringList

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const StringList = dom.svg_lists.StringList;

pub const State = interfaces.SVGStringList.State;

/// Facts supplied by SVGTests' getters: the element and the attribute's
/// descriptor (dom.svg_lists).
pub const construction_args = .{ "reflected_element", "reflected" };

pub const InternalState = struct {
    list: StringList,

    /// runtime.VTable.trace_held_nodes: the reflected element.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.list.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-string-list:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .list = StringList.init(allocator, args.reflected) };
    instance.getState(StateType).own._internal = internal;
    internal.list.element.take(instance, args.reflected_element, element_slot);
}

/// The strings and the element hold go.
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

fn listOf(instance: *runtime.Instance) !*StringList {
    const state = instance.stateAs(State) orelse return error.TypeError;
    const internal = state.own._internal orelse return error.InvalidStateError;
    return &internal.list;
}

fn string(instance: *runtime.Instance, value: []const u8) !runtime.DOMString {
    return runtime.DOMString.initDupe(instance.ctx.allocator, value);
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

/// initialize(newItem) steps 1-7: newItem.
pub fn call_initialize(instance: *runtime.Instance, newItem: runtime.DOMString) anyerror!runtime.DOMString {
    try (try listOf(instance)).initialize(newItem.asSlice());
    return string(instance, newItem.asSlice());
}

/// getItem(index) steps 1-2; also the indexed getter.
pub fn call_getItem(instance: *runtime.Instance, index: u32) anyerror!runtime.DOMString {
    return string(instance, try (try listOf(instance)).getItem(index));
}

/// insertItemBefore(newItem, index) steps 1-7: newItem.
pub fn call_insertItemBefore(instance: *runtime.Instance, newItem: runtime.DOMString, index: u32) anyerror!runtime.DOMString {
    try (try listOf(instance)).insertItemBefore(newItem.asSlice(), index);
    return string(instance, newItem.asSlice());
}

/// replaceItem(newItem, index) steps 1-8: newItem.
pub fn call_replaceItem(instance: *runtime.Instance, newItem: runtime.DOMString, index: u32) anyerror!runtime.DOMString {
    try (try listOf(instance)).replaceItem(newItem.asSlice(), index);
    return string(instance, newItem.asSlice());
}

/// removeItem(index) steps 1-6: the removed string.
pub fn call_removeItem(instance: *runtime.Instance, index: u32) anyerror!runtime.DOMString {
    const list = try listOf(instance);
    const removed = try list.removeItem(index);
    defer list.allocator.free(removed);
    return string(instance, removed);
}

/// appendItem(newItem) steps 1-7: newItem.
pub fn call_appendItem(instance: *runtime.Instance, newItem: runtime.DOMString) anyerror!runtime.DOMString {
    try (try listOf(instance)).appendItem(newItem.asSlice());
    return string(instance, newItem.asSlice());
}

/// The indexed property setter: "the same as that for the replaceItem
/// method".
pub fn call_setter(instance: *runtime.Instance, index: u32, newItem: runtime.DOMString) anyerror!void {
    try (try listOf(instance)).replaceItem(newItem.asSlice(), index);
}
