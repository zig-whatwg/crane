//! Implementation for CanvasDrawPath interface
//!
//! HTML 4.12.5.1.13: the current default path's beginPath, and the fill,
//! stroke and clip steps over the intended path - the current default path,
//! or a Path2D transformed by the current transformation matrix - of
//! whichever 2D context includes this mixin (dom.canvas_2d holds its
//! state). Crane 0.1 has no rasterizer (the user's ruling on GitHub #221):
//! fill and stroke run every step up to painting and paint nothing; clip
//! changes the clipping region, which is drawing state; isPointInPath and
//! isPointInStroke are the path's geometry (dom.canvas_path).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const CanvasDrawPath = interfaces.CanvasDrawPath;

pub const State = CanvasDrawPath.State;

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

/// A Path2D argument's path; an InvalidStateError for one whose state is
/// gone.
fn pathOf(path: *runtime.Instance) !*dom.canvas_path.Owned {
    return dom.image_sources.path2dPath(path) orelse error.InvalidStateError;
}

/// The fill rule argument, "nonzero" when absent (its IDL default).
fn ruleOf(fill_rule: webidl.Opt(enums.CanvasFillRule)) enums.CanvasFillRule {
    return if (fill_rule.wasPassed()) fill_rule.getValue() else ._nonzero_;
}

/// Operation: beginPath - "empty the list of subpaths in this's current
/// default path so that it once again has zero subpaths".
pub fn call_beginPath(instance: *runtime.Instance) anyerror!void {
    (try stateOf(instance)).path.clear();
}

/// The fill steps given context, a Path2D-or-null path and a fill rule:
/// "fill all the subpaths of the intended path for path, using context's
/// fill style, and using the fill rule indicated by fillRule. Open subpaths
/// must be implicitly closed when being filled (without affecting the
/// actual subpaths)" - painting, subject to shadows, global alpha, the
/// clipping region and the compositing operator. That is the renderer's,
/// and Crane 0.1 has none: nothing is painted, and neither the current
/// default path nor the Path2D is changed.
fn fillSteps(state: *dom.canvas_2d.Context2D, path: ?*dom.canvas_path.Owned, fill_rule: enums.CanvasFillRule) void {
    _ = state;
    _ = path;
    _ = fill_rule;
}

/// The stroke steps given context and a Path2D-or-null path: "trace the
/// intended path for path, using context's line styles ..., and then fill
/// the resulting path using context's stroke style, using the nonzero
/// winding rule" - painting, which is the renderer's (`fillSteps`): nothing
/// is painted.
fn strokeSteps(state: *dom.canvas_2d.Context2D, path: ?*dom.canvas_path.Owned) void {
    _ = state;
    _ = path;
}

/// The clip steps given context, a Path2D-or-null path and a fill rule:
/// "create a new clipping region by calculating the intersection of
/// context's current clipping region and the area described by the
/// intended path for path, using the fill rule indicated by fillRule. Open
/// subpaths must be implicitly closed ... The new clipping region replaces
/// the current clipping region." The intended path: the current default
/// path as it is (its points were transformed as they were added), or the
/// Path2D's subpaths "transformed according to the current transformation
/// matrix ... (without affecting the Path2D object itself)".
fn clipSteps(state: *dom.canvas_2d.Context2D, path: ?*dom.canvas_path.Owned, fill_rule: enums.CanvasFillRule) !void {
    const given = path orelse return state.clip(state.path.commands.items, fill_rule);
    var intended: dom.canvas_path.Path = .{};
    defer intended.deinit(state.allocator);
    try intended.appendTransformed(state.allocator, given.path.commands.items, state.drawing.transform);
    try state.clip(intended.commands.items, fill_rule);
}

/// Operation: fill(fillRule) - "the fill steps given this, null, and
/// fillRule".
pub fn call_fill(instance: *runtime.Instance, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!void {
    fillSteps(try stateOf(instance), null, ruleOf(fillRule));
}

/// Operation: fill(path, fillRule) - "the fill steps given this, path, and
/// fillRule".
pub fn call_fill__1(instance: *runtime.Instance, path: *runtime.Instance, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!void {
    fillSteps(try stateOf(instance), try pathOf(path), ruleOf(fillRule));
}

/// Operation: stroke() - "the stroke steps given this and null".
pub fn call_stroke(instance: *runtime.Instance) anyerror!void {
    strokeSteps(try stateOf(instance), null);
}

/// Operation: stroke(path) - "the stroke steps given this and path".
pub fn call_stroke__1(instance: *runtime.Instance, path: *runtime.Instance) anyerror!void {
    strokeSteps(try stateOf(instance), try pathOf(path));
}

/// Operation: clip(fillRule) - "the clip steps given this, null, and
/// fillRule".
pub fn call_clip(instance: *runtime.Instance, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!void {
    try clipSteps(try stateOf(instance), null, ruleOf(fillRule));
}

/// Operation: clip(path, fillRule) - "the clip steps given this, path, and
/// fillRule".
pub fn call_clip__1(instance: *runtime.Instance, path: *runtime.Instance, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!void {
    try clipSteps(try stateOf(instance), try pathOf(path), ruleOf(fillRule));
}

/// The fill rule as dom.canvas_path names it.
fn fillRuleOf(rule: enums.CanvasFillRule) dom.canvas_path.FillRule {
    return switch (rule) {
        ._nonzero_ => .nonzero,
        ._evenodd_ => .evenodd,
    };
}

/// The is point in path steps given context, a Path2D-or-null path, x, y and
/// a fill rule.
///
/// A context whose current transformation matrix has no inverse answers
/// false. WPT html/canvas/element/path-objects/2d.path.isPointInPath.basic
/// asserts it (scale(0, 0), then a rectangle around (0, 0): false), and
/// Chrome 159, Firefox 162 and Safari 27.2 all pass it (wpt.fyi aligned
/// stable runs of 2026-12-09, WPT 4b24294e92); Blink's
/// Canvas2DRecorderContext::IsPointInPathInternal returns false for a
/// non-invertible matrix (canvas_2d_recorder_context.cc). The spec's model
/// - every point of the path collapsed onto (0, 0), which "on the path
/// itself" would make inside - does not say so: golden rule 2, the
/// browsers.
fn isPointInPathSteps(state: *dom.canvas_2d.Context2D, path: ?*dom.canvas_path.Owned, x: f64, y: f64, fill_rule: enums.CanvasFillRule) !bool {
    // 1. If x or y are infinite or NaN, then return false.
    if (!std.math.isFinite(x) or !std.math.isFinite(y)) return false;
    const inverse = state.drawing.transform.invert() orelse return false;
    // 2. If the point given by the x and y coordinates, when treated as
    //    coordinates in the canvas coordinate space unaffected by the current
    //    transformation, is inside the intended path for path as determined by
    //    the fill rule, then return true. Open subpaths are implicitly closed;
    //    points on the path itself are inside. The current default path is
    //    in that space already; a Path2D's subpaths are "transformed
    //    according to the current transformation matrix" - the same answer as
    //    the point mapped back by its inverse, which is what is computed (no
    //    copy of the path).
    // 3. Return false.
    if (path) |given| return dom.canvas_path.contains(state.allocator, given.path.commands.items, inverse.apply(.{ .x = x, .y = y }), fillRuleOf(fill_rule));
    return dom.canvas_path.contains(state.allocator, state.path.commands.items, .{ .x = x, .y = y }, fillRuleOf(fill_rule));
}

/// The is point in stroke steps given context, a Path2D-or-null path, x and
/// y. The trace uses context's line styles in the space the path's points
/// were given in - its lineWidth, caps, joins, miter limit and dashes are in
/// those units, as stroke() paints them ("the stroke style is affected by the
/// transformation") - and the point is mapped into it by the inverse of the
/// current transformation matrix; Blink's IsPointInStrokeInternal does the
/// same (canvas_2d_recorder_context.cc), and WPT
/// html/canvas/element/path-objects/2d.path.isPointInStroke.scaleddashes,
/// which all three browsers pass (wpt.fyi, 2026-12-09, WPT 4b24294e92),
/// measures the dashes in those units. A non-invertible matrix answers
/// false (see isPointInPathSteps).
fn isPointInStrokeSteps(state: *dom.canvas_2d.Context2D, path: ?*dom.canvas_path.Owned, x: f64, y: f64) !bool {
    // 1. If x or y are infinite or NaN, then return false.
    if (!std.math.isFinite(x) or !std.math.isFinite(y)) return false;
    const transform = state.drawing.transform;
    const inverse = transform.invert() orelse return false;
    // The intended path in the space its points were given in.
    var mapped: dom.canvas_path.Path = .{};
    defer mapped.deinit(state.allocator);
    const commands = if (path) |given| given.path.commands.items else blk: {
        try mapped.appendTransformed(state.allocator, state.path.commands.items, inverse);
        break :blk mapped.commands.items;
    };
    const drawing = &state.drawing;
    const style: dom.canvas_path.LineStyle = .{
        .width = drawing.line_width,
        .cap = switch (drawing.line_cap) {
            ._butt_ => .butt,
            ._round_ => .round,
            ._square_ => .square,
        },
        .join = switch (drawing.line_join) {
            ._round_ => .round,
            ._bevel_ => .bevel,
            ._miter_ => .miter,
        },
        .miter_limit = drawing.miter_limit,
        .dash = drawing.line_dash,
        .dash_offset = drawing.line_dash_offset,
    };
    // 2. If the point, in the canvas coordinate space unaffected by the
    //    current transformation, is inside the path that results from tracing
    //    the intended path, using the nonzero winding rule and context's line
    //    styles, then return true. Points on the resulting path are inside.
    // 3. Return false.
    return dom.canvas_path.strokeContains(state.allocator, commands, inverse.apply(.{ .x = x, .y = y }), style, dom.canvas_path.flatteningUnder(transform));
}

/// Operation: isPointInPath(x, y, fillRule) - "the is point in path steps
/// given this, null, x, y, and fillRule".
pub fn call_isPointInPath(instance: *runtime.Instance, x: f64, y: f64, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!bool {
    return isPointInPathSteps(try stateOf(instance), null, x, y, ruleOf(fillRule));
}

/// Operation: isPointInPath(path, x, y, fillRule) - "the is point in path
/// steps given this, path, x, y, and fillRule".
pub fn call_isPointInPath__1(instance: *runtime.Instance, path: *runtime.Instance, x: f64, y: f64, fillRule: webidl.Opt(enums.CanvasFillRule)) anyerror!bool {
    return isPointInPathSteps(try stateOf(instance), try pathOf(path), x, y, ruleOf(fillRule));
}

/// Operation: isPointInStroke(x, y) - "the is point in stroke steps given
/// this, null, x, and y".
pub fn call_isPointInStroke(instance: *runtime.Instance, x: f64, y: f64) anyerror!bool {
    return isPointInStrokeSteps(try stateOf(instance), null, x, y);
}

/// Operation: isPointInStroke(path, x, y) - "the is point in stroke steps
/// given this, path, x, and y".
pub fn call_isPointInStroke__1(instance: *runtime.Instance, path: *runtime.Instance, x: f64, y: f64) anyerror!bool {
    return isPointInStrokeSteps(try stateOf(instance), try pathOf(path), x, y);
}
