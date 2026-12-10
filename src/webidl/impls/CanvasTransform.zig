//! Implementation for CanvasTransform interface
//!
//! HTML 4.12.5.1.8: the current transformation matrix of whichever 2D
//! context includes this mixin (CanvasRenderingContext2D,
//! OffscreenCanvasRenderingContext2D) - part of its drawing state
//! (dom.canvas_2d), composed with dom.canvas_path.Transform's operations.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const geometry = @import("css").geometry;
const CanvasTransform = interfaces.CanvasTransform;
const Transform = dom.canvas_path.Transform;

pub const State = CanvasTransform.State;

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
/// (or an includer that keeps none - PaintRenderingContext2D, which no paint
/// worklet makes yet).
fn stateOf(instance: *runtime.Instance) !*dom.canvas_2d.Context2D {
    return dom.canvas_2d.stateOf(instance) orelse error.InvalidStateError;
}

fn isFinite(values: anytype) bool {
    inline for (values) |value| {
        if (!std.math.isFinite(value)) return false;
    }
    return true;
}

/// Operation: resetTransform - "reset the current transformation matrix to
/// the identity matrix".
pub fn call_resetTransform(instance: *runtime.Instance) anyerror!void {
    (try stateOf(instance)).drawing.transform = .identity;
}

/// Operation: setTransform(a, b, c, d, e, f).
pub fn call_setTransform(instance: *runtime.Instance, a: f64, b: f64, c: f64, d: f64, e: f64, f: f64) anyerror!void {
    const state = try stateOf(instance);
    // 1. If any of the arguments are infinite or NaN, then return.
    if (!isFinite(.{ a, b, c, d, e, f })) return;
    // 2. Reset the current transformation matrix to the matrix described by
    //    [a c e; b d f; 0 0 1].
    state.drawing.transform = .{ .a = a, .b = b, .c = c, .d = d, .e = e, .f = f };
}

/// Operation: setTransform(transform).
pub fn call_setTransform__1(instance: *runtime.Instance, transform: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!void {
    const state = try stateOf(instance);
    const given: dictionaries.DOMMatrix2DInit = if (transform.wasPassed()) transform.getValue() else .{};
    // 1. Let matrix be the result of creating a DOMMatrix from the 2D
    //    dictionary transform: validate and fixup (2D) - a TypeError for a
    //    member and its alias that differ - then a 2d matrix of the
    //    elements.
    const matrix = try dom.canvas_path.fromMatrix2DInit(given);
    // 2. If one or more of matrix's m11, m12, m21, m22, m41, or m42 element
    //    are infinite or NaN, then return.
    if (!matrix.isFiniteMatrix()) return;
    // 3. Reset the current transformation matrix to matrix.
    state.drawing.transform = matrix;
}

/// Operation: getTransform - "a newly created DOMMatrix representing a copy
/// of the current transformation matrix", made in this's relevant realm:
/// not live.
pub fn call_getTransform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const t = (try stateOf(instance)).drawing.transform;
    const matrix = try interfaces.DOMMatrix.init(instance.ctx.allocator, instance.ctx);
    const generation = runtime.SlabAllocator.generationOf(matrix);
    errdefer runtime.Instance.releaseIfUnwrapped(matrix, generation);
    try dom.geometry_storage.setMatrix(matrix, geometry.Matrix.create2d(.{ t.a, t.b, t.c, t.d, t.e, t.f }));
    return matrix;
}

/// Operation: transform(a, b, c, d, e, f).
pub fn call_transform(instance: *runtime.Instance, a: f64, b: f64, c: f64, d: f64, e: f64, f: f64) anyerror!void {
    const state = try stateOf(instance);
    // 1. If any of the arguments are infinite or NaN, then return.
    if (!isFinite(.{ a, b, c, d, e, f })) return;
    // 2. Replace the current transformation matrix with the result of
    //    multiplying the current transformation matrix with the matrix
    //    described by [a c e; b d f; 0 0 1].
    state.drawing.transform = state.drawing.transform.multiply(.{ .a = a, .b = b, .c = c, .d = d, .e = e, .f = f });
}

/// Operation: rotate(angle).
pub fn call_rotate(instance: *runtime.Instance, angle: f64) anyerror!void {
    const state = try stateOf(instance);
    // 1. If angle is infinite or NaN, then return.
    if (!std.math.isFinite(angle)) return;
    // 2. Add the rotation transformation described by the argument to the
    //    current transformation matrix: "a clockwise rotation angle
    //    expressed in radians".
    state.drawing.transform = state.drawing.transform.rotate(angle);
}

/// Operation: scale(x, y).
pub fn call_scale(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    const state = try stateOf(instance);
    // 1. If either of the arguments are infinite or NaN, then return.
    if (!isFinite(.{ x, y })) return;
    // 2. Add the scaling transformation described by the arguments to the
    //    current transformation matrix.
    state.drawing.transform = state.drawing.transform.scale(x, y);
}

/// Operation: translate(x, y).
pub fn call_translate(instance: *runtime.Instance, x: f64, y: f64) anyerror!void {
    const state = try stateOf(instance);
    // 1. If either of the arguments are infinite or NaN, then return.
    if (!isFinite(.{ x, y })) return;
    // 2. Add the translation transformation described by the arguments to
    //    the current transformation matrix.
    state.drawing.transform = state.drawing.transform.translate(x, y);
}
