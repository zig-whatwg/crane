//! SVG's own SVGMatrix (SVG 1.1 coords.html#InterfaceSVGMatrix; SVG 2 after
//! w3c/svgwg#1143; ruling svgtyped1-2): the affine matrix [a b c d e f],
//! attributes floats, every operation returning a new matrix. In one of
//! SVG 2 coords.html 8.15.1's two modes:
//! - detached (createSVGMatrix, an operation's result, getCTM's): it holds
//!   its own values;
//! - reflecting an SVGTransform (that transform's [SameObject] matrix
//!   object): it reads the transform's value, and a write sets the
//!   transform's value to a matrix(...) of the new matrix, reserializing
//!   the attribute a list item reflects (8.15.1, "When assigning to any of
//!   a writable SVGMatrix's IDL attributes"). It is read only while its
//!   transform is (an item of animVal). It keeps its transform alive, as
//!   Gecko's SVGMatrix keeps mTransform (MPL, read not copied).
//!
//! The arithmetic is Geometry Interfaces 1's (css.geometry.Matrix) on the
//! 2D matrix [a b c d e f] = [m11 m12 m21 m22 m41 m42]; multiply's argument
//! is a DOMMatrix2DInit (#1143 resolution 3; Gecko
//! dom/webidl/SVGMatrix.webidl: multiply(optional DOMMatrix2DInit
//! secondMatrix = {})).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const dom = @import("dom");
const engine = @import("engine");
const geometry = @import("css").geometry;

const Matrix = geometry.Matrix;

pub const State = interfaces.SVGMatrix.State;

/// The matrix's values when made with them (an operation's result), or the
/// SVGTransform it reflects (that transform's matrix getter).
pub const construction_args = .{ "matrix", "transform" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// A detached matrix's values; createSVGMatrix's is the identity matrix.
    matrix: Matrix = Matrix.identity,
    /// The SVGTransform this matrix reflects; null when detached.
    transform: ?*runtime.Instance = null,
};

const transform_slot: engine.TracedSlot = .{ .name = "svg-matrix:transform" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    errdefer allocator.destroy(internal);
    if (@hasField(@TypeOf(args), "matrix")) internal.matrix = args.matrix;
    if (@hasField(@TypeOf(args), "transform")) {
        try engine.traceChildChecked(instance, args.transform, transform_slot);
        internal.transform = args.transform;
    }
    instance.getState(StateType).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.transform != null) engine.forgetTracedChild(instance, transform_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// The value state of the SVGTransform `internal` reflects.
fn reflected(internal: *InternalState) !?*dom.svg_lists.ItemState(.transform) {
    const transform = internal.transform orelse return null;
    return dom.svg_lists.transformItemOf(transform) orelse error.InvalidStateError;
}

fn matrixOf(instance: *runtime.Instance) !Matrix {
    const internal = try internalOf(instance);
    if (try reflected(internal)) |item| return (try item.get()).matrix;
    return internal.matrix;
}

/// A new, detached SVGMatrix with `matrix`'s values.
fn create(instance: *runtime.Instance, matrix: Matrix) !*runtime.Instance {
    return interfaces.SVGMatrix.initWith(instance.ctx.allocator, instance.ctx, .{ .matrix = matrix });
}

const a_index = geometry.index(1, 1);
const b_index = geometry.index(1, 2);
const c_index = geometry.index(2, 1);
const d_index = geometry.index(2, 2);
const e_index = geometry.index(4, 1);
const f_index = geometry.index(4, 2);

fn component(instance: *runtime.Instance, comptime i: usize) !f32 {
    return @floatCast((try matrixOf(instance)).m[i]);
}

/// Assigning to a, b, c, d, e or f: a read-only matrix throws a
/// NoModificationAllowedError; a writable one takes the value, and one that
/// reflects an SVGTransform then sets that transform's value to a
/// matrix(...) of it (8.15.1 steps 1.1-1.3: SVGMatrix only has 2D
/// components, so is2D stays true) - the transform's list reserializes its
/// attribute.
fn setComponent(instance: *runtime.Instance, comptime i: usize, value: f32) !void {
    const internal = try internalOf(instance);
    const item = try reflected(internal) orelse {
        internal.matrix.m[i] = value;
        return;
    };
    if (item.readOnly()) return error.NoModificationAllowedError;
    var matrix = (try item.get()).matrix;
    matrix.m[i] = value;
    try item.set(dom.svg_values.Transform.fromMatrix(matrix));
}

pub fn get_a(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, a_index);
}
pub fn get_b(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, b_index);
}
pub fn get_c(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, c_index);
}
pub fn get_d(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, d_index);
}
pub fn get_e(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, e_index);
}
pub fn get_f(instance: *runtime.Instance) anyerror!f32 {
    return component(instance, f_index);
}
pub fn set_a(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, a_index, value);
}
pub fn set_b(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, b_index, value);
}
pub fn set_c(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, c_index, value);
}
pub fn set_d(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, d_index, value);
}
pub fn set_e(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, e_index, value);
}
pub fn set_f(instance: *runtime.Instance, value: f32) anyerror!void {
    try setComponent(instance, f_index, value);
}

/// multiply(secondMatrix): "this matrix is post-multiplied by another
/// matrix", given as a DOMMatrix2DInit validated and fixed up as Geometry
/// 6.1 (2D) has it - a TypeError when an alias and its element disagree
/// (svg/types/scripted/SVGMatrix.html; no argument is the identity).
pub fn call_multiply(instance: *runtime.Instance, secondMatrix: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!*runtime.Instance {
    var init = geometry.matrixInitFrom(if (secondMatrix.was_passed) secondMatrix.value else dictionaries.DOMMatrix2DInit{});
    try geometry.validateAndFixup2d(&init);
    const other = Matrix.create2d(.{ init.m11.?, init.m12.?, init.m21.?, init.m22.?, init.m41.?, init.m42.? });
    return create(instance, (try matrixOf(instance)).multiplySelf(other));
}

/// inverse(): the inverse matrix; a matrix that has none is "not
/// invertible" - SVG 1.1's SVG_MATRIX_NOT_INVERTABLE, which Blink
/// (SVGMatrixTearOff::inverse) and Gecko (SVGMatrix::Inverse) throw as
/// InvalidStateError.
pub fn call_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const m = (try matrixOf(instance)).m;
    const determinant = m[a_index] * m[d_index] - m[b_index] * m[c_index];
    if (determinant == 0 or !std.math.isFinite(determinant)) return error.InvalidStateError;
    return create(instance, (try matrixOf(instance)).invertSelf());
}

/// translate(x, y): post-multiplied by a translation.
pub fn call_translate(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).translateSelf(x, y, 0));
}

/// scale(scaleFactor): post-multiplied by a uniform scale.
pub fn call_scale(instance: *runtime.Instance, scaleFactor: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).scaleSelf(scaleFactor, scaleFactor, 1, 0, 0, 0));
}

/// scaleNonUniform(scaleFactorX, scaleFactorY).
pub fn call_scaleNonUniform(instance: *runtime.Instance, scaleFactorX: f32, scaleFactorY: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).scaleSelf(scaleFactorX, scaleFactorY, 1, 0, 0, 0));
}

/// rotate(angle): post-multiplied by a rotation of `angle` degrees.
pub fn call_rotate(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).rotateSelf(angle, null, null));
}

/// rotateFromVector(x, y): the rotation of the vector's angle. "If one of
/// the parameters x or y is zero" SVG 1.1 raises SVG_INVALID_VALUE_ERR,
/// which Blink (SVGMatrixTearOff::rotateFromVector: "Arguments cannot be
/// zero.") and Gecko (SVGMatrix::RotateFromVector) throw as
/// InvalidAccessError.
pub fn call_rotateFromVector(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
    if (x == 0 or y == 0) return error.InvalidAccessError;
    return create(instance, (try matrixOf(instance)).rotateFromVectorSelf(x, y));
}

/// flipX(): post-multiplied by [-1 0 0 1 0 0].
pub fn call_flipX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).flipX());
}

/// flipY(): post-multiplied by [1 0 0 -1 0 0].
pub fn call_flipY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).flipY());
}

/// skewX(angle): post-multiplied by a skew along x of `angle` degrees.
pub fn call_skewX(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).skewXSelf(angle));
}

/// skewY(angle): post-multiplied by a skew along y of `angle` degrees.
pub fn call_skewY(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
    return create(instance, (try matrixOf(instance)).skewYSelf(angle));
}
