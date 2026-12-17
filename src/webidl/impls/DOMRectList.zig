//! Implementation for DOMRectList interface
//!
//! CSSOM View Module - DOMRectList
//! Spec: https://drafts.csswg.org/cssom-view/#domrectlist
//!
//! ```idl
//! [Exposed=Window]
//! interface DOMRectList {
//!   readonly attribute unsigned long length;
//!   getter DOMRect? item(unsigned long index);
//! };
//! ```
//!
//! A list of DOMRect objects: what getClientRects() returns. Its rects are
//! set natively, by the member that makes the list (Element's
//! getClientRects, CSSOM View 6 steps 2-3), through the hook this impl
//! installs (dom.rect_lists): no other impl reaches into this one.
//!
//! Lifetime (GitHub #309's "traced entries"). A DOMRectList keeps its rects
//! alive the browsers' way: Blink's DOMRectList holds `HeapVector<Member<
//! DOMRect>> list_`, traced (DOMRectList::Trace). Here each DOMRect is held
//! by an edge from the list's wrapper (engine.traceChild, one slot per index:
//! "rect.<i>"), drawn when the rect is appended - FileList's pattern. The
//! list never frees a rect: a DOMRect's lifetime is its wrapper's. The
//! pointer kept beside each edge carries the rect's slab generation and
//! realm (KeptInstance): only the teardown net, so a rect a realm's teardown
//! freed reads as absent, never as a freed or reissued object.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const dom = @import("dom");
const KeptInstance = dom.custom_elements.KeptInstance;
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;
const DOMRectList = interfaces.DOMRectList;

pub const State = DOMRectList.State;

pub const ImplError = error{
    NotImplemented,
    InvalidState,
    OutOfMemory,
};

/// The list's rects, in order. Made on the first append: a list nothing was
/// appended to (an element with no box) has none, and reads as empty.
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// Each DOMRect, kept by the edge in slot "rect.<index>".
    rects: std.ArrayList(KeptInstance) = .empty,
};

/// The slot that keeps the rect at `index`: Blink's `list_[index]`.
fn rectSlot(buffer: []u8, index: usize) engine.TracedSlot {
    return .{ .name = std.fmt.bufPrint(buffer, "rect.{d}", .{index}) catch |err| invariant.unexpected(err, @src()) };
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

/// Deinitialize instance: the list's own storage, never its rects. A list
/// freed without ever being wrapped lets the holds waiting for its wrapper
/// go; a collected one's edges went with the wrapper.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    for (0..internal.rects.items.len) |index| {
        var buffer: [32]u8 = undefined;
        engine.forgetTracedChild(instance, rectSlot(&buffer, index));
    }
    internal.rects.deinit(internal.allocator);
    internal.allocator.destroy(internal);
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// The process-wide hook: DOMRectList's step with no IDL member.
pub fn installHooks() void {
    dom.rect_lists.install(.{ .append = &append });
}

const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

fn ensureInternal(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.InvalidState;
    if (state.own._internal) |internal| return internal;
    const allocator = instance.ctx.allocator;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    state.own._internal = internal;
    return internal;
}

/// dom.rect_lists.append: add `rect` (a DOMRect) at the end of `list`, and
/// keep it.
fn append(list: *runtime.Instance, rect: *runtime.Instance) error{ OutOfMemory, InvalidState }!void {
    const internal = try ensureInternal(list);
    const index = internal.rects.items.len;
    // Kept, then listed (lane traceerr1).
    var buffer: [32]u8 = undefined;
    engine.traceChildChecked(list, rect, rectSlot(&buffer, index)) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.InvalidState,
    };
    internal.rects.append(internal.allocator, KeptInstance.of(rect)) catch |err| {
        engine.forgetTracedChild(list, rectSlot(&buffer, index));
        return err;
    };
}

/// Getter for length
/// Spec: https://drafts.csswg.org/cssom-view/#dom-domrectlist-length
/// "The length attribute must return the total number of DOMRect objects
/// associated with the object."
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const internal = getInternal(instance) orelse return 0;
    return @intCast(internal.rects.items.len);
}

/// Operation: item
/// Spec: https://drafts.csswg.org/cssom-view/#dom-domrectlist-item
/// "The item(index) method, when invoked, must return null when index is
/// greater than or equal to the number of DOMRect objects associated with
/// the DOMRectList. Otherwise, the DOMRect object at index must be returned.
/// Indices are zero-based."
pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    if (index >= internal.rects.items.len) return null;
    return internal.rects.items[index].get();
}
