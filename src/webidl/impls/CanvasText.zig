//! Implementation for CanvasText interface
//!
//! HTML 4.12.5.1.12: fillText, strokeText and measureText for whichever 2D
//! context includes this mixin (dom.canvas_2d holds its state). Text is
//! laid out and painted by a renderer, which Crane 0.1 does not have (the
//! user's ruling on GitHub #221).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const CanvasText = interfaces.CanvasText;

pub const State = CanvasText.State;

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

/// The 2D context's state; an InvalidStateError for one whose state is gone
/// (or an includer that keeps none).
fn stateOf(instance: *runtime.Instance) !*dom.canvas_2d.Context2D {
    return dom.canvas_2d.stateOf(instance) orelse error.InvalidStateError;
}

/// The fillText() and strokeText() method steps, up to painting:
/// 1. If any of the arguments are infinite or NaN, then return.
/// 2. Run the text preparation algorithm, passing it text, this, and maxWidth
///    if given: the glyphs, shaped from the font, the alignment and the
///    baseline - layout's.
/// 3. Move the glyphs by (x, y).
/// 4. Paint them, transformed by the current transformation matrix, with the
///    fill (stroke) style.
/// Steps 2-4 are a renderer's, and Crane 0.1 has none (the user's ruling on
/// GitHub #221: no layout, no pixels): nothing is painted.
fn textSteps(state: *dom.canvas_2d.Context2D, x: f64, y: f64, max_width: webidl.Opt(f64)) void {
    _ = state;
    // 1.
    if (!std.math.isFinite(x) or !std.math.isFinite(y)) return;
    if (max_width.wasPassed() and !std.math.isFinite(max_width.getValue())) return;
}

/// Operation: strokeText(text, x, y, maxWidth).
pub fn call_strokeText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
    _ = text;
    textSteps(try stateOf(instance), x, y, maxWidth);
}

/// Operation: fillText(text, x, y, maxWidth).
pub fn call_fillText(instance: *runtime.Instance, text: runtime.DOMString, x: f64, y: f64, maxWidth: webidl.Opt(f64)) anyerror!void {
    _ = text;
    textSteps(try stateOf(instance), x, y, maxWidth);
}

/// Operation: measureText(text): "run the text preparation algorithm,
/// passing it text and the object implementing the CanvasText interface,
/// and then using the returned inline box return a new TextMetrics object".
/// The inline box is layout's: with no layout in Crane 0.1 (GitHub #221's
/// ruling, until 0.2's approximate geometry), the TextMetrics is the
/// no-layout answer - every width, box and baseline 0 - as Crane's
/// getBoundingClientRect() is a zero rectangle. Made in this's relevant
/// realm.
pub fn call_measureText(instance: *runtime.Instance, text: runtime.DOMString) anyerror!*runtime.Instance {
    _ = text;
    _ = try stateOf(instance);
    return interfaces.TextMetrics.init(instance.ctx.allocator, instance.ctx);
}
