//! Implementation for CanvasUserInterface interface
//!
//! HTML 4.12.5.1.14: drawFocusIfNeeded for the canvas element's 2D context.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const html = @import("html");
const CanvasUserInterface = interfaces.CanvasUserInterface;

pub const State = CanvasUserInterface.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    // TODO: Initialize your instance state here if needed
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // TODO: Clean up your instance resources here
    _ = instance; // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// "Draw focus if needed", given this, element and a path (the current
/// default path, or a Path2D).
fn drawFocusIfNeeded(instance: *runtime.Instance, element: *runtime.Instance, path: ?*runtime.Instance) !void {
    // The context's state, and the Path2D's (its path is the intended path
    // step 2 would draw along).
    _ = dom.canvas_2d.stateOf(instance) orelse return error.InvalidStateError;
    if (path) |given| _ = dom.image_sources.path2dPath(given) orelse return error.InvalidStateError;
    // 1. If element is not focused or is not a descendant of context's
    //    canvas element, then return. "Focused": the currently focused area
    //    of its top-level traversable (a read: no focus update runs).
    const canvas = interfaces.CanvasRenderingContext2D.get_canvas(instance) catch return;
    if (element == canvas or !(try interfaces.Node.call_contains(canvas, element))) return;
    const document = (try interfaces.Node.get_ownerDocument(element)) orelse return;
    if (html.focus.currentlyFocusedArea(document) != element) return;
    // 2. Draw a focus ring of the appropriate style along path, following
    //    platform conventions - a renderer's, and Crane 0.1 has none (the
    //    user's ruling on GitHub #221): nothing is painted.
    // 3. Inform the user that the focus is at the location given by the
    //    intended path - an accessibility API's: Crane's exposes no canvas
    //    geometry (TODO: an accessibility host that reads one).
}

/// Operation: drawFocusIfNeeded(element) - "draw focus if needed given this,
/// element, and this's current default path".
pub fn call_drawFocusIfNeeded(instance: *runtime.Instance, element: *runtime.Instance) anyerror!void {
    try drawFocusIfNeeded(instance, element, null);
}

/// Operation: drawFocusIfNeeded(path, element) - "draw focus if needed given
/// this, element, and path".
pub fn call_drawFocusIfNeeded__1(instance: *runtime.Instance, path: *runtime.Instance, element: *runtime.Instance) anyerror!void {
    try drawFocusIfNeeded(instance, element, path);
}
