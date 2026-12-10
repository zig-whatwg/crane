//! Implementation for CanvasFillStrokeStyles interface
//!
//! HTML 4.12.5.1.10: a 2D context's fill and stroke styles - the drawing
//! state of whichever context includes this mixin (CanvasRenderingContext2D,
//! OffscreenCanvasRenderingContext2D), reached through dom.canvas_2d.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const CanvasFillStrokeStyles = interfaces.CanvasFillStrokeStyles;
const dom = @import("dom");

pub const State = CanvasFillStrokeStyles.State;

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

/// `(DOMString or CanvasGradient or CanvasPattern)`: the type of both
/// attributes, converted by the binding (WebIDL 3.2.25).
const StyleValue = typedefs.DOMStringOrCanvasGradientOrCanvasPattern;

/// The getter steps of fillStyle and strokeStyle: "If this's fill (stroke)
/// style is a CSS color, then return the serialization of that color with
/// HTML-compatible serialization requested. Return this's fill (stroke)
/// style" - the very CanvasGradient or CanvasPattern it was set to.
fn styleValue(instance: *runtime.Instance, style: dom.canvas_2d.Style) !StyleValue {
    switch (style) {
        .color => |color| {
            const text = try dom.canvas_2d.serializeColor(instance.ctx.allocator, color);
            // The binding takes the string (an owned DOMString a union
            // returns is freed once its value is made).
            return .{ .domstring = runtime.DOMString.initOwned(text) };
        },
        .gradient => |gradient| return .{ .canvas_gradient = gradient },
        .pattern => |pattern| return .{ .canvas_pattern = pattern },
    }
}

/// The setter steps of fillStyle and strokeStyle, given the value the
/// binding converted to (DOMString or CanvasGradient or CanvasPattern):
/// anything that is no CanvasGradient or CanvasPattern is its string
/// (ToString, which may throw - a Symbol's TypeError - before this runs; an
/// object's toString is called, and null, a number or an Element are strings
/// that parse as no colour: Chrome 157, Firefox 159 and Safari 27 alike,
/// probe tmp/probes/bind1-nullmember/report-g3.txt, 2026-11-24).
fn setStyle(state: *dom.canvas_2d.Context2D, kind: dom.canvas_2d.StyleKind, value: StyleValue) !void {
    switch (value) {
        // 1. If the given value is a string:
        .domstring => |text| {
            // 1.1-1.2. Parse the value (with the canvas element as context;
            //          see dom.canvas_2d.parseColor for currentcolor).
            // 1.3. If parsedValue is failure, then return.
            const parsed = dom.canvas_2d.parseColor(text.asSlice()) orelse return;
            // 1.4. Set this's fill (stroke) style to parsedValue. 1.5. Return.
            try state.setStyle(kind, .{ .color = parsed });
        },
        // 3. Set this's fill (stroke) style to the given value.
        .canvas_gradient => |gradient| try state.setStyle(kind, .{ .gradient = gradient }),
        .canvas_pattern => |pattern| {
            try state.setStyle(kind, .{ .pattern = pattern });
            // 2. If the given value is a CanvasPattern object that is marked
            //    as not origin-clean, then set this's origin-clean flag to
            //    false. (After step 3 here: the flag is set only once the
            //    style was, as the steps' order has it when step 3 cannot
            //    fail - keeping the pattern can, and then nothing changed.)
            if (dom.image_sources.patternIsNotOriginClean(pattern)) state.bitmap.origin_clean = false;
        },
    }
}

/// Getter for strokeStyle (HTML 4.12.5.1.10).
pub fn get_strokeStyle(instance: *runtime.Instance) anyerror!StyleValue {
    const state = try stateOf(instance);
    return styleValue(instance, state.drawing.stroke_style);
}

/// Getter for fillStyle (HTML 4.12.5.1.10).
pub fn get_fillStyle(instance: *runtime.Instance) anyerror!StyleValue {
    const state = try stateOf(instance);
    return styleValue(instance, state.drawing.fill_style);
}

/// Setter for strokeStyle (HTML 4.12.5.1.10).
pub fn set_strokeStyle(instance: *runtime.Instance, value: StyleValue) anyerror!void {
    try setStyle(try stateOf(instance), .stroke, value);
}

/// Setter for fillStyle (HTML 4.12.5.1.10).
pub fn set_fillStyle(instance: *runtime.Instance, value: StyleValue) anyerror!void {
    try setStyle(try stateOf(instance), .fill, value);
}

/// A new CanvasGradient of `gradient`'s kind and geometry, in this's
/// relevant realm.
fn newGradient(instance: *runtime.Instance, gradient: dom.canvas_2d.Gradient) !*runtime.Instance {
    return interfaces.CanvasGradient.initWith(instance.ctx.allocator, instance.ctx, .{ .gradient = gradient });
}

/// Operation: createLinearGradient(x0, y0, x1, y1): "return a linear
/// CanvasGradient initialized with the specified line" (the arguments are
/// restricted doubles: the binding threw a TypeError for a non-finite one).
pub fn call_createLinearGradient(instance: *runtime.Instance, x0: f64, y0: f64, x1: f64, y1: f64) anyerror!*runtime.Instance {
    _ = try stateOf(instance);
    return newGradient(instance, .{ .linear = .{ .x0 = x0, .y0 = y0, .x1 = x1, .y1 = y1 } });
}

/// Operation: createRadialGradient(x0, y0, r0, x1, y1, r1): "If either of r0
/// or r1 are negative, then an IndexSizeError DOMException must be thrown.
/// Otherwise, the method ... must return a radial CanvasGradient
/// initialized with the two specified circles."
pub fn call_createRadialGradient(instance: *runtime.Instance, x0: f64, y0: f64, r0: f64, x1: f64, y1: f64, r1: f64) anyerror!*runtime.Instance {
    _ = try stateOf(instance);
    if (r0 < 0 or r1 < 0) return error.IndexSizeError;
    return newGradient(instance, .{ .radial = .{ .x0 = x0, .y0 = y0, .r0 = r0, .x1 = x1, .y1 = y1, .r1 = r1 } });
}

/// Operation: createConicGradient(startAngle, x, y): "return a conic
/// CanvasGradient initialized with the specified center and angle".
pub fn call_createConicGradient(instance: *runtime.Instance, startAngle: f64, x: f64, y: f64) anyerror!*runtime.Instance {
    _ = try stateOf(instance);
    return newGradient(instance, .{ .conic = .{ .start_angle = startAngle, .x = x, .y = y } });
}

/// Operation: createPattern(image, repetition).
pub fn call_createPattern(instance: *runtime.Instance, image: typedefs.CanvasImageSource, repetition: runtime.DOMString) anyerror!?*runtime.Instance {
    _ = try stateOf(instance);
    // 1. Let usability be the result of checking the usability of image.
    //    (An InvalidStateError is the check's own.) An SVG image element and
    //    a VideoFrame have no usability step yet (dom.image_sources).
    const usability = dom.image_sources.canvasImageUsability(image) orelse return error.NotSupportedError;
    const source = switch (usability) {
        .good => |good| good,
        // 2. If usability is bad, then return null.
        .bad => return null,
        .invalid_state => return error.InvalidStateError,
    };
    // 3. Assert: usability is good.
    // 4. If repetition is the empty string, then set it to "repeat".
    // 5. If repetition is not identical to one of "repeat", "repeat-x",
    //    "repeat-y", or "no-repeat", then throw a "SyntaxError"
    //    DOMException.
    const behavior = dom.canvas_2d.parseRepetition(repetition.asSlice()) orelse return error.SyntaxError;
    // 6. Let pattern be a new CanvasPattern object with the image image and
    //    the repetition behavior given by repetition.
    // 7. If image is not origin-clean, then mark pattern as not origin-clean.
    // 8. Return pattern.
    return try interfaces.CanvasPattern.initWith(instance.ctx.allocator, instance.ctx, .{
        .repetition = behavior,
        .not_origin_clean = !source.origin_clean,
    });
}
