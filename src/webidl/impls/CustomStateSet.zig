//! HTML 4.13.7.5 CustomStateSet: a custom element's states set.
//!
//! `interface CustomStateSet { setlike<DOMString>; };` - the set entries are
//! this impl's (a webidl.setlike.Strings); their setlike members, size, has,
//! add, delete, clear, forEach and the iterators, are the binding's (WebIDL
//! 3.7.12), which reaches them through the generated `setlikeEntries`. The
//! `:state()` pseudo-class reads them natively (the custom states hook).
const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const ce = @import("dom").custom_elements;

pub const State = interfaces.CustomStateSet.State;
pub const InternalState = struct {
    /// The states set's values (HTML: "a CustomStateSet, initially empty").
    values: webidl.setlike.Strings,
    /// The custom element whose states these are, for `:state()` style
    /// invalidation on add/delete/clear: a counted hold, never a bare
    /// pointer (src/AGENTS.md "DOM lifetime"; lane smalls3, ruling
    /// smalls3-1). Blink's CustomStateSet keeps its element strongly and
    /// traces it (Chromium 326d2dd5776a core/html/custom/custom_state_set.h:48
    /// `Member<Element> element_`); WebKit's names it weakly (WebKit
    /// c5a00e68aeab Source/WebCore/dom/CustomStateSet.h `WeakPtr<Element,
    /// WeakPtrImplWithEventTargetData> m_element`). Crane takes Blink's shape, as TreeWalker
    /// does: the traced edge below keeps the element for script, this hold
    /// keeps it natively, and `hold.get()` reads an element freed under it
    /// whatever the counts say (the Browser's final sweep) as gone - its slab
    /// generation AND its teardown-begun flag, where the generation alone,
    /// which this was, passed such a node.
    target: @import("dom").node_holds.RefHold = .{},
    target_traced: bool = false,
};

fn internalOf(instance: *runtime.Instance) !*InternalState {
    return instance.getState(State).own._internal orelse error.InvalidStateError;
}

pub fn installHooks() void {
    ce.installCustomStates(.{ .set_target = &setTarget, .has = &hasState });
}

fn statesChanged(context: *anyopaque) void {
    const internal: *InternalState = @ptrCast(@alignCast(context));
    const target = internal.target.hold.get() orelse return;
    @import("dom").style.dynamicStateChanged(target);
}

fn setTarget(instance: *runtime.Instance, target: *runtime.Instance) !void {
    const internal = try internalOf(instance);
    // Blink's CustomStateSet traces its element. This edge keeps the target
    // reachable only while script can reach the set, without a persistent
    // root. The edge first (lane traceerr1): a failed one changes nothing.
    if (instance.ctx.hasEngine()) {
        try engine.traceChildChecked(instance, target, .{ .name = "targetElement" });
        internal.target_traced = true;
    }
    internal.target.set(target);
    internal.values.on_change = .{ .context = internal, .callback = &statesChanged };
}

/// `:state(value)` matches when the states set contains `value`.
fn hasState(instance: *runtime.Instance, value: []const u8) bool {
    return (internalOf(instance) catch return false).values.contains(value);
}

pub fn init(allocator: std.mem.Allocator, comptime StateType: type, vtable: *const runtime.VTable, ctx: runtime.Context) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);
    const internal = try allocator.create(InternalState);
    internal.* = .{ .values = .init(allocator) };
    instance.getState(StateType).own._internal = internal;
    return instance;
}

pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    if (internal.target_traced) engine.forgetTracedChild(instance, .{ .name = "targetElement" });
    // Forgotten, not released, when the element went first.
    internal.target.release();
    const allocator = internal.values.allocator;
    internal.values.deinit();
    allocator.destroy(internal);
    state.own._internal = null;
}

/// The states set's set entries (WebIDL 2.5.12), for the binding's setlike
/// members; null once the instance's state is gone.
pub fn setlikeEntries(instance: *runtime.Instance) ?*webidl.setlike.Strings {
    const internal = internalOf(instance) catch return null;
    return &internal.values;
}
