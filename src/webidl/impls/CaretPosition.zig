//! Implementation for CaretPosition interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const engine = @import("engine");
const node_holds = @import("dom").node_holds;
const CaretPosition = interfaces.CaretPosition;

pub const State = CaretPosition.State;

pub const ImplError = error{InvalidStateError};

/// CSSOM View 5.1: "A caret position ... always has an associated caret
/// node and caret offset." Given at construction by whatever makes the
/// position (caretPositionFromPoint, once a renderer answers its hit test:
/// with none it returns null, so nothing makes one yet).
pub const construction_args = .{ "caret_node", "caret_offset" };

pub const InternalState = struct {
    /// The caret node, held for as long as the position lives, as
    /// HTMLCollection holds its root (node_holds.MemberHold): script that
    /// keeps only the position keeps its node.
    node: node_holds.MemberHold = .{},
    /// The caret offset.
    offset: u32 = 0,

    /// runtime.VTable.trace_held_nodes: the caret node, in the collector's
    /// atomic pause.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = getInternal(instance) orelse return;
        self.node.trace(tracer);
    }
};

/// The edge from the position's wrapper to its caret node's opaque root.
const node_slot: engine.TracedSlot = .{ .name = "offsetNode" };

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = allocator;
    _ = StateType;
    const state = instance.stateAs(State) orelse return error.InvalidStateError;
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = .{};
    state.own._internal = internal;
    if (@hasField(@TypeOf(args), "caret_node")) internal.node.take(instance, args.caret_node, node_slot);
    if (@hasField(@TypeOf(args), "caret_offset")) internal.offset = args.caret_offset;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    internal.node.release(instance, node_slot);
    runtime.arenaOf(instance).destroy(InternalState, internal);
}

/// Getter for offsetNode: "must return the caret node."
pub fn get_offsetNode(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.node.get() orelse error.InvalidStateError;
}

/// Getter for offset: "must return the caret offset."
pub fn get_offset(instance: *runtime.Instance) anyerror!u32 {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.offset;
}

/// Operation: getClientRect
pub fn call_getClientRect(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}
