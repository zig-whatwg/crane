//! Geometry Interfaces Module Level 1: the abstract point and matrix
//! algorithms DOMPointReadOnly, DOMMatrixReadOnly and DOMMatrix share - "create
//! a 2d/3d matrix" (6.3), "validate and fixup" a DOMMatrixInit (6.1), the
//! is-2D rules of the element setters and isIdentity (6.4), "transform a
//! point with a matrix" (2.1), and "parse a string into an abstract matrix"
//! (6.2), through CSS's own transform grammar and composition.
//!
//! Pure: numbers in, numbers out. The interfaces convert their arguments (a
//! DOMMatrixInit dictionary, a sequence, a Float32Array) to these plain types
//! and keep the results in their own state.
//!
//! Spec: https://drafts.fxtf.org/geometry/

const std = @import("std");

/// A point's x coordinate, y coordinate, z coordinate and w perspective.
pub const Point = struct {
    x: f64 = 0,
    y: f64 = 0,
    z: f64 = 0,
    w: f64 = 1,
};

/// A rectangle's x coordinate, y coordinate, width dimension and height
/// dimension.
pub const Rect = struct {
    x: f64 = 0,
    y: f64 = 0,
    width: f64 = 0,
    height: f64 = 0,

    /// "min(y coordinate, y coordinate + height dimension)" - the top
    /// attribute (Geometry 3); right, bottom and left are the same shape.
    /// NaN in either operand gives NaN, as ECMAScript's Math.min does.
    pub fn top(self: Rect) f64 {
        return jsMin(self.y, self.y + self.height);
    }
    pub fn right(self: Rect) f64 {
        return jsMax(self.x, self.x + self.width);
    }
    pub fn bottom(self: Rect) f64 {
        return jsMax(self.y, self.y + self.height);
    }
    pub fn left(self: Rect) f64 {
        return jsMin(self.x, self.x + self.width);
    }
};

/// ECMAScript Math.min of two numbers: NaN wins, and -0 is less than +0
/// (Geometry's "NaN-safe minimum").
pub fn jsMin(a: f64, b: f64) f64 {
    if (std.math.isNan(a) or std.math.isNan(b)) return std.math.nan(f64);
    if (a == 0 and b == 0) return if (std.math.signbit(a)) a else b;
    return @min(a, b);
}

/// ECMAScript Math.max of two numbers: NaN wins, and +0 is greater than -0
/// (Geometry's "NaN-safe maximum").
pub fn jsMax(a: f64, b: f64) f64 {
    if (std.math.isNan(a) or std.math.isNan(b)) return std.math.nan(f64);
    if (a == 0 and b == 0) return if (std.math.signbit(a)) b else a;
    return @max(a, b);
}

/// The element names in column-major order, the order of `Matrix.m`.
pub const element_names = [16][]const u8{
    "m11", "m12", "m13", "m14",
    "m21", "m22", "m23", "m24",
    "m31", "m32", "m33", "m34",
    "m41", "m42", "m43", "m44",
};

/// Index of an element in `Matrix.m`: m(1, 1) is 0, m(1, 2) 1, m(2, 1) 4.
pub fn index(comptime column: usize, comptime row: usize) usize {
    return (column - 1) * 4 + (row - 1);
}

/// A 4x4 abstract matrix and its "is 2D" flag.
pub const Matrix = struct {
    /// m11 element to m44 element, column-major (m11, m12, m13, m14, m21, ...).
    m: [16]f64,
    is_2d: bool,

    pub const identity: Matrix = create2d(.{ 1, 0, 0, 1, 0, 0 });

    /// 6.3 "create a 2d matrix" with a sequence `init` of 6 elements:
    /// 2. Set m11, m12, m21, m22, m41 and m42 to init's values in order.
    /// 3. Set m13, m14, m23, m24, m31, m32, m34 and m43 to 0.
    /// 4. Set m33 and m44 to 1.
    /// 5. Set is 2D to true.
    pub fn create2d(init: [6]f64) Matrix {
        var m = @as([16]f64, @splat(0));
        m[index(1, 1)] = init[0];
        m[index(1, 2)] = init[1];
        m[index(2, 1)] = init[2];
        m[index(2, 2)] = init[3];
        m[index(4, 1)] = init[4];
        m[index(4, 2)] = init[5];
        m[index(3, 3)] = 1;
        m[index(4, 4)] = 1;
        return .{ .m = m, .is_2d = true };
    }

    /// 6.3 "create a 3d matrix" with a sequence `init` of 16 elements:
    /// 2. Set m11 element to m44 element to init's values in column-major
    ///    order.
    /// 3. Set is 2D to false.
    pub fn create3d(init: [16]f64) Matrix {
        return .{ .m = init, .is_2d = false };
    }

    /// The constructors' and fromFloat32Array/fromFloat64Array's choice: a
    /// sequence of 6 elements makes a 2d matrix, of 16 a 3d matrix;
    /// anything else is a TypeError.
    pub fn fromSequence(values: []const f64) error{TypeError}!Matrix {
        return switch (values.len) {
            6 => create2d(values[0..6].*),
            16 => create3d(values[0..16].*),
            else => error.TypeError,
        };
    }

    /// 6.4 isIdentity: m12, m13, m14, m21, m23, m24, m31, m32, m34, m41, m42
    /// and m43 are 0 or -0, and m11, m22, m33 and m44 are 1.
    pub fn isIdentity(self: Matrix) bool {
        for (self.m, 0..) |value, i| {
            const diagonal = i % 5 == 0;
            if (value != @as(f64, if (diagonal) 1 else 0)) return false;
        }
        return true;
    }

    /// 6.4, DOMMatrix's element setters: "set the mNN element to the new
    /// value and, if the new value is not 0 or -0 [m33, m44: not 1], set is
    /// 2D to false". m11, m12, m21, m22, m41 and m42 leave is 2D as it is.
    pub fn setElement(self: *Matrix, i: usize, value: f64) void {
        self.m[i] = value;
        switch (i) {
            index(1, 1), index(1, 2), index(2, 1), index(2, 2), index(4, 1), index(4, 2) => {},
            index(3, 3), index(4, 4) => if (value != 1) {
                self.is_2d = false;
            },
            else => if (value != 0) {
                self.is_2d = false;
            },
        }
    }

    /// CSS Transforms 1 "post-multiply": the product `self . other` of two
    /// column-major 4x4 matrices (a vector is a column, so `other` applies
    /// first). Elements only; the callers decide is 2D.
    fn product(self: [16]f64, other: [16]f64) [16]f64 {
        var out: [16]f64 = undefined;
        for (0..4) |column| {
            for (0..4) |row| {
                var sum: f64 = 0;
                for (0..4) |k| sum += self[k * 4 + row] * other[column * 4 + k];
                out[column * 4 + row] = sum;
            }
        }
        return out;
    }

    /// Geometry 6.6 multiplySelf(other), `other` being the abstract matrix
    /// "create a DOMMatrix from the dictionary" made (the caller's step 1):
    /// 2. The otherObject matrix gets post-multiplied to the current matrix.
    /// 3. If is 2D of otherObject is false, set is 2D of the current matrix
    ///    to false.
    pub fn multiplySelf(self: Matrix, other: Matrix) Matrix {
        return .{ .m = product(self.m, other.m), .is_2d = self.is_2d and other.is_2d };
    }

    /// Geometry 6.6 preMultiplySelf(other): as multiplySelf, with the
    /// otherObject matrix pre-multiplied to the current matrix.
    pub fn preMultiplySelf(self: Matrix, other: Matrix) Matrix {
        return .{ .m = product(other.m, self.m), .is_2d = self.is_2d and other.is_2d };
    }

    /// Geometry 6.6 translateSelf(tx, ty, tz):
    /// 1. Post-multiply a translation transformation on the current matrix
    ///    (CSS Transforms 1 TranslateDefined, a 3D translation matrix).
    /// 2. If tz is specified and not 0 or -0, set is 2D to false. (tz's IDL
    ///    default is 0, so an absent tz is the same case.)
    /// 3. Return the current matrix.
    pub fn translateSelf(self: Matrix, tx: f64, ty: f64, tz: f64) Matrix {
        var translation = identity.m;
        translation[index(4, 1)] = tx;
        translation[index(4, 2)] = ty;
        translation[index(4, 3)] = tz;
        return .{ .m = product(self.m, translation), .is_2d = self.is_2d and tz == 0 };
    }

    /// Geometry 6.6 scaleSelf(scaleX, scaleY, scaleZ, originX, originY,
    /// originZ); `scale_y` null is "scaleY is missing".
    pub fn scaleSelf(self: Matrix, scale_x: f64, scale_y: ?f64, scale_z: f64, origin_x: f64, origin_y: f64, origin_z: f64) Matrix {
        // 1. Perform a translateSelf() transformation on the current matrix
        //    with the arguments originX, originY, originZ.
        var result = self.translateSelf(origin_x, origin_y, origin_z);
        // 2. If scaleY is missing, set scaleY to the value of scaleX.
        // 3. Post-multiply a non-uniform scale transformation on the current
        //    matrix (CSS Transforms 1 ScaleDefined with sx = scaleX, sy =
        //    scaleY and sz = scaleZ).
        var scaling = identity.m;
        scaling[index(1, 1)] = scale_x;
        scaling[index(2, 2)] = scale_y orelse scale_x;
        scaling[index(3, 3)] = scale_z;
        result.m = product(result.m, scaling);
        // 4. Negate originX, originY and originZ.
        // 5. Perform a translateSelf() transformation on the current matrix
        //    with the arguments originX, originY, originZ.
        result = result.translateSelf(-origin_x, -origin_y, -origin_z);
        // 6. If scaleZ is not 1, set is 2D of the current matrix to false.
        if (scale_z != 1) result.is_2d = false;
        // 7. Return the current matrix.
        return result;
    }

    /// Geometry 6.6 scale3dSelf(scale, originX, originY, originZ).
    pub fn scale3dSelf(self: Matrix, scale: f64, origin_x: f64, origin_y: f64, origin_z: f64) Matrix {
        // 1. Apply a translateSelf() transformation to the current matrix
        //    with the arguments originX, originY, originZ.
        var result = self.translateSelf(origin_x, origin_y, origin_z);
        // 2. Post-multiply a uniform 3D scale transformation (m11 = m22 =
        //    m33 = scale) on the current matrix.
        var scaling = identity.m;
        scaling[index(1, 1)] = scale;
        scaling[index(2, 2)] = scale;
        scaling[index(3, 3)] = scale;
        result.m = product(result.m, scaling);
        // 3. Apply a translateSelf() transformation to the current matrix
        //    with the arguments -originX, -originY, -originZ.
        result = result.translateSelf(-origin_x, -origin_y, -origin_z);
        // 4. If scale is not 1, set is 2D of the current matrix to false.
        if (scale != 1) result.is_2d = false;
        // 5. Return the current matrix.
        return result;
    }

    /// CSS Transforms 1 RotateDefined: the 3D rotation matrix about the
    /// vector (x, y, z) by `radians`. The vector is normalized first; a
    /// zero-length vector (CSS Transforms 2's rotate3d(): "no rotation")
    /// rotates nothing. A vector along a single axis is built from
    /// cos(angle) and sin(angle) directly - the closed form of the same
    /// matrix, without the half-angle products' rounding (rotate(90deg)'s
    /// m11 is cos(pi/2), 6.1e-17, not 2.2e-16); the spec fixes no arithmetic.
    fn rotation(x: f64, y: f64, z: f64, radians: f64) [16]f64 {
        const length = @sqrt(x * x + y * y + z * z);
        if (length == 0) return identity.m;
        const nx = x / length;
        const ny = y / length;
        const nz = z / length;
        var out = identity.m;
        if (nx == 0 and ny == 0) {
            const c = @cos(radians);
            const s = @sin(radians) * nz;
            out[index(1, 1)] = c;
            out[index(1, 2)] = s;
            out[index(2, 1)] = -s;
            out[index(2, 2)] = c;
        } else if (nx == 0 and nz == 0) {
            const c = @cos(radians);
            const s = @sin(radians) * ny;
            out[index(1, 1)] = c;
            out[index(1, 3)] = -s;
            out[index(3, 1)] = s;
            out[index(3, 3)] = c;
        } else if (ny == 0 and nz == 0) {
            const c = @cos(radians);
            const s = @sin(radians) * nx;
            out[index(2, 2)] = c;
            out[index(2, 3)] = s;
            out[index(3, 2)] = -s;
            out[index(3, 3)] = c;
        } else {
            const half = radians / 2;
            const sc = @sin(half) * @cos(half);
            const sq = @sin(half) * @sin(half);
            out[index(1, 1)] = 1 - 2 * (ny * ny + nz * nz) * sq;
            out[index(1, 2)] = 2 * (nx * ny * sq + nz * sc);
            out[index(1, 3)] = 2 * (nx * nz * sq - ny * sc);
            out[index(2, 1)] = 2 * (nx * ny * sq - nz * sc);
            out[index(2, 2)] = 1 - 2 * (nx * nx + nz * nz) * sq;
            out[index(2, 3)] = 2 * (ny * nz * sq + nx * sc);
            out[index(3, 1)] = 2 * (nx * nz * sq + ny * sc);
            out[index(3, 2)] = 2 * (ny * nz * sq - nx * sc);
            out[index(3, 3)] = 1 - 2 * (nx * nx + ny * ny) * sq;
        }
        return out;
    }

    fn radiansOf(degrees: f64) f64 {
        return degrees * std.math.pi / 180.0;
    }

    /// A post-multiplied rotation, keeping is 2D as it is.
    fn rotated(self: Matrix, x: f64, y: f64, z: f64, degrees: f64) Matrix {
        return .{ .m = product(self.m, rotation(x, y, z, radiansOf(degrees))), .is_2d = self.is_2d };
    }

    /// Geometry 6.6 rotateSelf(rotX, rotY, rotZ); `rot_y` and `rot_z` null
    /// are "missing" (rotX's IDL default is 0).
    pub fn rotateSelf(self: Matrix, rot_x_in: f64, rot_y_in: ?f64, rot_z_in: ?f64) Matrix {
        var rot_x = rot_x_in;
        var rot_y = rot_y_in;
        var rot_z = rot_z_in;
        // 1. If rotY and rotZ are both missing, set rotZ to the value of rotX
        //    and set rotX and rotY to 0.
        if (rot_y == null and rot_z == null) {
            rot_z = rot_x;
            rot_x = 0;
            rot_y = 0;
        }
        // 2. If rotY is still missing, set rotY to 0.
        // 3. If rotZ is still missing, set rotZ to 0.
        const y = rot_y orelse 0;
        const z = rot_z orelse 0;
        var result = self;
        // 4. If rotX or rotY are not 0 or -0, set is 2D of the current
        //    matrix to false.
        if (rot_x != 0 or y != 0) result.is_2d = false;
        // 5. Post-multiply a rotation about the vector 0, 0, 1 by rotZ in
        //    degrees.
        result = result.rotated(0, 0, 1, z);
        // 6. Post-multiply a rotation about the vector 0, 1, 0 by rotY in
        //    degrees.
        result = result.rotated(0, 1, 0, y);
        // 7. Post-multiply a rotation about the vector 1, 0, 0 by rotX in
        //    degrees.
        result = result.rotated(1, 0, 0, rot_x);
        // 8. Return the current matrix.
        return result;
    }

    /// Geometry 6.6 rotateFromVectorSelf(x, y).
    pub fn rotateFromVectorSelf(self: Matrix, x: f64, y: f64) Matrix {
        // 1. Post-multiply a rotation transformation on the current matrix:
        //    the angle between the vector (1,0) and (x,y), clockwise; if x
        //    and y are both 0 or -0, the angle is 0.
        const radians = if (x == 0 and y == 0) 0 else std.math.atan2(y, x);
        return .{ .m = product(self.m, rotation(0, 0, 1, radians)), .is_2d = self.is_2d };
    }

    /// Geometry 6.6 rotateAxisAngleSelf(x, y, z, angle).
    pub fn rotateAxisAngleSelf(self: Matrix, x: f64, y: f64, z: f64, angle: f64) Matrix {
        // 1. Post-multiply a rotation transformation on the current matrix
        //    around the vector x, y, z by angle in degrees.
        var result = self.rotated(x, y, z, angle);
        // 2. If x or y are not 0 or -0, set is 2D of the current matrix to
        //    false.
        if (x != 0 or y != 0) result.is_2d = false;
        // 3. Return the current matrix.
        return result;
    }

    /// Geometry 6.6 skewXSelf(sx): post-multiply a skewX transformation by
    /// the angle sx in degrees (CSS Transforms 1 SkewXDefined: m21 = tan).
    pub fn skewXSelf(self: Matrix, sx: f64) Matrix {
        var skew = identity.m;
        skew[index(2, 1)] = @tan(radiansOf(sx));
        return .{ .m = product(self.m, skew), .is_2d = self.is_2d };
    }

    /// Geometry 6.6 skewYSelf(sy): post-multiply a skewY transformation by
    /// the angle sy in degrees (SkewYDefined: m12 = tan). (The spec's step
    /// text says "skewX" there; its own link and matrix are skewY's.)
    pub fn skewYSelf(self: Matrix, sy: f64) Matrix {
        var skew = identity.m;
        skew[index(1, 2)] = @tan(radiansOf(sy));
        return .{ .m = product(self.m, skew), .is_2d = self.is_2d };
    }

    /// Geometry 6.5 flipX(): post-multiply `new DOMMatrix([-1, 0, 0, 1, 0, 0])`.
    pub fn flipX(self: Matrix) Matrix {
        return self.multiplySelf(create2d(.{ -1, 0, 0, 1, 0, 0 }));
    }

    /// Geometry 6.5 flipY(): post-multiply `new DOMMatrix([1, 0, 0, -1, 0, 0])`.
    pub fn flipY(self: Matrix) Matrix {
        return self.multiplySelf(create2d(.{ 1, 0, 0, -1, 0, 0 }));
    }

    /// Geometry 6.6 invertSelf().
    pub fn invertSelf(self: Matrix) Matrix {
        // 1. Invert the current matrix.
        if (inverted(self)) |inverse| return inverse;
        // 2. If the current matrix is not invertible set all attributes to
        //    NaN and set is 2D to false.
        return .{ .m = @splat(std.math.nan(f64)), .is_2d = false };
    }

    /// The inverse of `self`, or null when it has none: a determinant that is
    /// 0, -0 or not finite. A 2D matrix is inverted as the 3x2 it is, which
    /// keeps its 3D elements exact and the result 2D.
    fn inverted(self: Matrix) ?Matrix {
        const m = self.m;
        if (self.is_2d) {
            const a = m[index(1, 1)];
            const b = m[index(1, 2)];
            const c = m[index(2, 1)];
            const d = m[index(2, 2)];
            const e = m[index(4, 1)];
            const f = m[index(4, 2)];
            const det = a * d - b * c;
            if (det == 0 or !std.math.isFinite(det)) return null;
            const result = create2d(.{ d / det, -b / det, -c / det, a / det, (c * f - d * e) / det, (b * e - a * f) / det });
            for (result.m) |value| if (!std.math.isFinite(value)) return null;
            return result;
        }
        // The adjugate over the determinant, by cofactors of the 4x4.
        var inv: [16]f64 = undefined;
        inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10];
        inv[4] = -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10];
        inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9];
        inv[12] = -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9];
        inv[1] = -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10];
        inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10];
        inv[9] = -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9];
        inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9];
        inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6];
        inv[6] = -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6];
        inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5];
        inv[14] = -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5];
        inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6];
        inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6];
        inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5];
        inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5];
        const det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12];
        if (det == 0 or !std.math.isFinite(det)) return null;
        for (&inv) |*value| value.* /= det;
        for (inv) |value| if (!std.math.isFinite(value)) return null;
        return .{ .m = inv, .is_2d = false };
    }

    /// 2.1 "transform a point with a matrix": the point's column vector
    /// (x, y, z, w), pre-multiplied by the matrix (matrix . vector).
    pub fn transformPoint(self: Matrix, point: Point) Point {
        const v = [4]f64{ point.x, point.y, point.z, point.w };
        var out: [4]f64 = undefined;
        for (0..4) |row| {
            var sum: f64 = 0;
            for (0..4) |column| sum += self.m[column * 4 + row] * v[column];
            out[row] = sum;
        }
        return .{ .x = out[0], .y = out[1], .z = out[2], .w = out[3] };
    }
};

/// A DOMMatrixInit (6.1), as plain optionals: the 2D members a-f, m11, m12,
/// m21, m22, m41 and m42 and is2D may be absent; the others have defaults.
/// A DOMMatrix2DInit is one whose 3D members keep their defaults.
pub const MatrixInit = struct {
    a: ?f64 = null,
    b: ?f64 = null,
    c: ?f64 = null,
    d: ?f64 = null,
    e: ?f64 = null,
    f: ?f64 = null,
    m11: ?f64 = null,
    m12: ?f64 = null,
    m21: ?f64 = null,
    m22: ?f64 = null,
    m41: ?f64 = null,
    m42: ?f64 = null,
    m13: f64 = 0,
    m14: f64 = 0,
    m23: f64 = 0,
    m24: f64 = 0,
    m31: f64 = 0,
    m32: f64 = 0,
    m33: f64 = 1,
    m34: f64 = 0,
    m43: f64 = 0,
    m44: f64 = 1,
    is2D: ?bool = null,
};

/// A DOMMatrixInit or DOMMatrix2DInit as a binding converts it (its 2D
/// members, in `base` for a DOMMatrixInit, and its 3D members as optionals)
/// as a MatrixInit: a 3D member left out takes its IDL default.
pub fn matrixInitFrom(dict: anytype) MatrixInit {
    const T = @TypeOf(dict);
    const two_d = if (@hasField(T, "base")) dict.base else dict;
    var out: MatrixInit = .{};
    inline for (.{ "a", "b", "c", "d", "e", "f", "m11", "m12", "m21", "m22", "m41", "m42" }) |name| {
        @field(out, name) = @field(two_d, name);
    }
    if (@hasField(T, "base")) {
        inline for (.{ "m13", "m14", "m23", "m24", "m31", "m32", "m33", "m34", "m43", "m44" }) |name| {
            if (@field(dict, name)) |value| @field(out, name) = value;
        }
        out.is2D = dict.is2D;
    }
    return out;
}

/// A DOMPointInit as a binding converts it (members as optionals) as a
/// Point: a member left out takes its IDL default (x, y, z 0; w 1).
pub fn pointFrom(dict: anytype) Point {
    return .{ .x = dict.x orelse 0, .y = dict.y orelse 0, .z = dict.z orelse 0, .w = dict.w orelse 1 };
}

/// ECMAScript SameValueZero for numbers: NaN equals NaN, 0 equals -0.
fn sameValueZero(a: f64, b: f64) bool {
    if (std.math.isNan(a) and std.math.isNan(b)) return true;
    return a == b;
}

/// 6.1 "validate and fixup (2D)" `dict`.
pub fn validateAndFixup2d(dict: *MatrixInit) error{TypeError}!void {
    // 1. A member and its alias both present but not SameValueZero is a
    //    TypeError.
    const pairs = [_]struct { ?f64, ?f64 }{
        .{ dict.a, dict.m11 }, .{ dict.b, dict.m12 }, .{ dict.c, dict.m21 },
        .{ dict.d, dict.m22 }, .{ dict.e, dict.m41 }, .{ dict.f, dict.m42 },
    };
    for (pairs) |pair| {
        if (pair[0]) |alias| if (pair[1]) |element| {
            if (!sameValueZero(alias, element)) return error.TypeError;
        };
    }
    // 2-7. An element not present takes its alias, or its identity value.
    if (dict.m11 == null) dict.m11 = dict.a orelse 1;
    if (dict.m12 == null) dict.m12 = dict.b orelse 0;
    if (dict.m21 == null) dict.m21 = dict.c orelse 0;
    if (dict.m22 == null) dict.m22 = dict.d orelse 1;
    if (dict.m41 == null) dict.m41 = dict.e orelse 0;
    if (dict.m42 == null) dict.m42 = dict.f orelse 0;
}

/// Whether one of m13, m14, m23, m24, m31, m32, m34, m43 is other than 0 or
/// -0, or one of m33, m44 other than 1 (6.1 steps 2-3).
fn has3dComponent(dict: MatrixInit) bool {
    for ([_]f64{ dict.m13, dict.m14, dict.m23, dict.m24, dict.m31, dict.m32, dict.m34, dict.m43 }) |value| {
        if (value != 0) return true;
    }
    return dict.m33 != 1 or dict.m44 != 1;
}

/// 6.1 "validate and fixup" `dict`.
pub fn validateAndFixup(dict: *MatrixInit) error{TypeError}!void {
    // 1.
    try validateAndFixup2d(dict);
    // 2. is2D true with a 3D component is a TypeError.
    if (dict.is2D == true and has3dComponent(dict.*)) return error.TypeError;
    // 3. is2D absent with a 3D component: false.
    if (dict.is2D == null and has3dComponent(dict.*)) dict.is2D = false;
    // 4. Still absent: true.
    if (dict.is2D == null) dict.is2D = true;
}

/// 6.3 "create a DOMMatrix(ReadOnly) from a dictionary": the matrix it
/// makes (steps 1-2).
pub fn fromDictionary(other: MatrixInit) error{TypeError}!Matrix {
    var dict = other;
    // 1.
    try validateAndFixup(&dict);
    // 2.
    if (dict.is2D.?) return Matrix.create2d(.{ dict.m11.?, dict.m12.?, dict.m21.?, dict.m22.?, dict.m41.?, dict.m42.? });
    return Matrix.create3d(.{
        dict.m11.?, dict.m12.?, dict.m13, dict.m14,
        dict.m21.?, dict.m22.?, dict.m23, dict.m24,
        dict.m31,   dict.m32,   dict.m33, dict.m34,
        dict.m41.?, dict.m42.?, dict.m43, dict.m44,
    });
}

/// 6.2 "parse a string into an abstract matrix": `transform_list` parsed as
/// the CSS transform property's value and composed into one matrix, with its
/// 2dTransform flag in `is_2d`; null is failure. OUT OF MEMORY propagates.
pub fn parseTransformList(allocator: std.mem.Allocator, transform_list: []const u8) std.mem.Allocator.Error!?Matrix {
    const properties = @import("properties.zig");
    const box_transform_values = @import("box_transform_values.zig");
    const math = @import("math_values.zig");
    // 1. The empty string is "matrix(1, 0, 0, 1, 0, 0)".
    const text = if (transform_list.len == 0) "matrix(1, 0, 0, 1, 0, 0)" else transform_list;
    // 2. Parse it with the transform property's grammar. A CSS-wide keyword
    //    and an arbitrary substitution function (var() and the like, whose
    //    value is pending) are neither a <transform-list> nor none: failure.
    var assignments: std.ArrayList(properties.Assignment) = .empty;
    defer {
        for (assignments.items) |a| a.value.release();
        assignments.deinit(allocator);
    }
    if (!try properties.parseDeclaration(.{ .allocator = allocator }, .{ .longhand = .transform }, text, &assignments)) return null;
    if (assignments.items.len != 1 or assignments.items[0].value != .value) return null;
    const parsed = assignments.items[0].value.value;
    // 3. none: a single identity matrix (2D).
    if (parsed.isKeyword(.none)) return Matrix.identity;
    if (parsed != .transform_list) return null;
    // Step 2's "any <length> values without absolute length units" (and a
    // percentage, which needs a reference box): a literal must have an
    // absolute unit (a number, an absolute length, an angle); a calc() is
    // computed under two sets of font and viewport metrics, and one whose
    // value moves with them - or stays a percentage - is relative.
    const list = parsed.transform_list;
    for (list.items) |function| for (function.arguments) |argument| {
        if (argument == .literal) {
            const unit = argument.literal.unit;
            if (unit == .percent or unit.absoluteScale() == null) return null;
        }
    };
    // sibling-index() and sibling-count() count a tree this parse has none of:
    // failure (the spec's "keyword other than none ... relative" rule reaches
    // every value the string cannot settle by itself).
    if (list.needsTreeCounts()) return null;
    const computed = try list.compute(allocator, .{});
    defer computed.unref();
    // A value that moves with the font and viewport metrics is relative, one
    // that does not is absolute. A calculation that mentions a relative unit
    // can still be flat at two metric sets (sign(1em) is 1 at 16px and at
    // 32px), so the computed value is read under four sets: the defaults,
    // doubled, all zero (sign(1em - 10px) is -1 there) and very large.
    const metrics = [_]math.Context{
        .{
            .font_size = 32,
            .root_font_size = 32,
            .line_height = 38.4,
            .root_line_height = 38.4,
            .viewport_width = 2048,
            .viewport_height = 1536,
        },
        .{
            .font_size = 0,
            .root_font_size = 0,
            .line_height = 0,
            .root_line_height = 0,
            .viewport_width = 0,
            .viewport_height = 0,
        },
        .{
            .font_size = 1e6,
            .root_font_size = 1e6,
            .line_height = 1.2e6,
            .root_line_height = 1.2e6,
            .viewport_width = 1e7,
            .viewport_height = 1e7,
        },
    };
    // 4. 2dTransform: false when any function is a three-dimensional one
    //    (CSS Transforms 2 §13: matrix3d, translate3d, translateZ, scale3d,
    //    scaleZ, rotate3d, rotateX, rotateY, rotateZ, perspective).
    var two_dimensional = true;
    for (computed.items) |function| {
        for (function.arguments) |argument| {
            if (argument != .literal) return null;
            if (argument.literal.unit == .percent) return null;
        }
        switch (function.kind) {
            .matrix3d, .translate3d, .translateZ, .scale3d, .scaleZ, .rotate3d, .rotateX, .rotateY, .rotateZ, .perspective => two_dimensional = false,
            else => {},
        }
    }
    for (metrics) |context| {
        const other = try list.compute(allocator, context);
        defer other.unref();
        for (computed.items, other.items) |function, again_function| {
            for (function.arguments, again_function.arguments) |argument, again| {
                if (again != .literal) return null;
                const a = argument.literal.value;
                const b = again.literal.value;
                if (a != b and !(std.math.isNan(a) and std.math.isNan(b))) return null;
            }
        }
    }
    // 5-6. Each function's matrix (Transforms 1 §15), post-multiplied left
    //      to right - CSS's own composition (box_transform_values.matrixOf,
    //      the one getComputedStyle uses).
    const m = box_transform_values.matrixOf(computed.items) orelse return null;
    // 7. The matrix and 2dTransform, as the matrix the constructor (6.3 step
    //    3) and setMatrixValue make of them: with 2dTransform, a 2d matrix of
    //    m11, m12, m21, m22, m41 and m42; else a 3d matrix of all sixteen.
    if (two_dimensional) return Matrix.create2d(.{
        m[index(1, 1)], m[index(1, 2)],
        m[index(2, 1)], m[index(2, 2)],
        m[index(4, 1)], m[index(4, 2)],
    });
    return Matrix.create3d(m);
}

const testing = std.testing;

test "6.2 parse a string into an abstract matrix" {
    const allocator = testing.allocator;
    // Empty and none: the 2D identity.
    try testing.expect((try parseTransformList(allocator, "")).?.isIdentity());
    try testing.expect((try parseTransformList(allocator, "none")).?.is_2d);
    // 2D functions, post-multiplied in order.
    const t = (try parseTransformList(allocator, "translate(10px, 20px) scale(2)")).?;
    try testing.expect(t.is_2d);
    try testing.expectEqual(@as(f64, 2), t.m[index(1, 1)]);
    try testing.expectEqual(@as(f64, 10), t.m[index(4, 1)]);
    try testing.expectEqual(@as(f64, 20), t.m[index(4, 2)]);
    // Absolute units compute (1in = 96px); a 3D function clears 2dTransform.
    const inch = (try parseTransformList(allocator, "translateX(1in) translateZ(0)")).?;
    try testing.expectEqual(@as(f64, 96), inch.m[index(4, 1)]);
    try testing.expect(!inch.is_2d);
    const m = (try parseTransformList(allocator, "matrix3d(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 25, 50, 0, 1)")).?;
    try testing.expectEqual(@as(f64, 25), m.m[index(4, 1)]);
    try testing.expectEqual(@as(f64, 50), m.m[index(4, 2)]);
    try testing.expect(!m.is_2d);
    // Failure: relative lengths, percentages, keywords other than none,
    // invalid syntax.
    try testing.expect((try parseTransformList(allocator, "translateX(1em)")) == null);
    try testing.expect((try parseTransformList(allocator, "translateX(10%)")) == null);
    try testing.expect((try parseTransformList(allocator, "translate(1vw)")) == null);
    try testing.expect((try parseTransformList(allocator, "translateX(calc(1px + 1em))")) == null);
    // A math function over a relative unit, or over the element tree, is as
    // relative as the unit: sign(1em) is 1 at every font size but is not a
    // value the string settles on its own.
    try testing.expect((try parseTransformList(allocator, "scale(sign(1em))")) == null);
    try testing.expect((try parseTransformList(allocator, "scale(sibling-index())")) == null);
    try testing.expect((try parseTransformList(allocator, "translateX(calc(10px * sign(1em - 10px)))")) == null);
    try testing.expect((try parseTransformList(allocator, "translateX(calc(10px * sibling-index()))")) == null);
    try testing.expect((try parseTransformList(allocator, "rotate(calc(5deg * sign(1em - 10px)))")) == null);
    try testing.expect((try parseTransformList(allocator, "rotate(calc(5deg * sibling-count()))")) == null);
    try testing.expect((try parseTransformList(allocator, "translateX(calc(1vw * sign(1vh - 10px)))")) == null);
    // Absolute math stays: calc(), sign() of absolute lengths, min().
    const flat = (try parseTransformList(allocator, "translateX(calc(2 * 2.5px)) scale(sign(2px - 1px))")).?;
    try testing.expectEqual(@as(f64, 5), flat.m[index(4, 1)]);
    try testing.expectEqual(@as(f64, 1), flat.m[index(1, 1)]);
    try testing.expect((try parseTransformList(allocator, "translateX(min(10px, 20px))")) != null);
    try testing.expect((try parseTransformList(allocator, "inherit")) == null);
    try testing.expect((try parseTransformList(allocator, "nonsense(1px)")) == null);
}

test "a 2d matrix keeps its six values and the identity elsewhere" {
    const matrix = Matrix.create2d(.{ 1, 2, 3, 4, 5, 6 });
    try testing.expect(matrix.is_2d);
    try testing.expectEqualSlices(f64, &.{ 1, 2, 0, 0, 3, 4, 0, 0, 0, 0, 1, 0, 5, 6, 0, 1 }, &matrix.m);
    try testing.expect(Matrix.identity.isIdentity());
    try testing.expect(!matrix.isIdentity());
}

test "a sequence makes a 2d or 3d matrix, or a TypeError" {
    const values = [_]f64{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 };
    const three_d = try Matrix.fromSequence(&values);
    try testing.expect(!three_d.is_2d);
    try testing.expectEqualSlices(f64, &values, &three_d.m);
    try testing.expect((try Matrix.fromSequence(values[0..6])).is_2d);
    try testing.expectError(error.TypeError, Matrix.fromSequence(values[0..5]));
    try testing.expectError(error.TypeError, Matrix.fromSequence(&.{}));
}

test "isIdentity treats -0 as 0" {
    var matrix = Matrix.identity;
    matrix.m[index(4, 1)] = -0.0;
    try testing.expect(matrix.isIdentity());
}

test "an element setter clears is 2D only for a 3D component off its identity value" {
    var matrix = Matrix.identity;
    matrix.setElement(index(1, 1), 7);
    matrix.setElement(index(4, 2), 9);
    try testing.expect(matrix.is_2d);
    matrix.setElement(index(1, 3), -0.0);
    matrix.setElement(index(3, 3), 1);
    try testing.expect(matrix.is_2d);
    matrix.setElement(index(4, 4), 2);
    try testing.expect(!matrix.is_2d);
    var other = Matrix.identity;
    other.setElement(index(2, 3), 0.5);
    try testing.expect(!other.is_2d);
}

test "transform a point: scale by 2, then translate by 10 (Geometry 2's example)" {
    const matrix = Matrix.create2d(.{ 2, 0, 0, 2, 10, 10 });
    const point = matrix.transformPoint(.{ .x = 5, .y = 4 });
    try testing.expectEqual(@as(f64, 20), point.x);
    try testing.expectEqual(@as(f64, 18), point.y);
    try testing.expectEqual(@as(f64, 0), point.z);
    try testing.expectEqual(@as(f64, 1), point.w);
}

test "validate and fixup: aliases fill in, disagreeing aliases throw, NaN and -0 agree" {
    var dict: MatrixInit = .{ .a = 2, .f = 3 };
    try validateAndFixup(&dict);
    try testing.expectEqual(@as(f64, 2), dict.m11.?);
    try testing.expectEqual(@as(f64, 3), dict.m42.?);
    try testing.expectEqual(@as(f64, 1), dict.m22.?);
    try testing.expect(dict.is2D.?);

    var conflict: MatrixInit = .{ .b = 1, .m12 = 2 };
    try testing.expectError(error.TypeError, validateAndFixup(&conflict));
    var nan: MatrixInit = .{ .c = std.math.nan(f64), .m21 = std.math.nan(f64) };
    try validateAndFixup(&nan);
    var zeros: MatrixInit = .{ .e = -0.0, .m41 = 0 };
    try validateAndFixup(&zeros);
}

test "validate and fixup: is2D follows the 3D members" {
    var three_d: MatrixInit = .{ .m33 = 2 };
    try validateAndFixup(&three_d);
    try testing.expect(!three_d.is2D.?);
    var contradicts: MatrixInit = .{ .m13 = 1, .is2D = true };
    try testing.expectError(error.TypeError, validateAndFixup(&contradicts));
    var negative_zero: MatrixInit = .{ .m13 = -0.0, .is2D = true };
    try validateAndFixup(&negative_zero);
    try testing.expect(negative_zero.is2D.?);
}

test "a dictionary makes a 2d matrix from its six members, or a 3d one from all sixteen" {
    const two_d = try fromDictionary(.{ .a = 1, .b = 2, .c = 3, .d = 4, .e = 5, .f = 6 });
    try testing.expectEqualDeep(Matrix.create2d(.{ 1, 2, 3, 4, 5, 6 }), two_d);
    const three_d = try fromDictionary(.{ .m43 = 7 });
    try testing.expect(!three_d.is_2d);
    try testing.expectEqual(@as(f64, 7), three_d.m[index(4, 3)]);
}

test "a binding's dictionaries convert with their IDL defaults" {
    const TwoD = struct { a: ?f64 = null, b: ?f64 = null, c: ?f64 = null, d: ?f64 = null, e: ?f64 = null, f: ?f64 = null, m11: ?f64 = null, m12: ?f64 = null, m21: ?f64 = null, m22: ?f64 = null, m41: ?f64 = null, m42: ?f64 = null };
    const Full = struct { base: TwoD, m13: ?f64 = null, m14: ?f64 = null, m23: ?f64 = null, m24: ?f64 = null, m31: ?f64 = null, m32: ?f64 = null, m33: ?f64 = null, m34: ?f64 = null, m43: ?f64 = null, m44: ?f64 = null, is2D: ?bool = null };
    const full = matrixInitFrom(Full{ .base = .{ .a = 3 }, .m33 = 2 });
    try testing.expectEqual(@as(?f64, 3), full.a);
    try testing.expectEqual(@as(f64, 2), full.m33);
    try testing.expectEqual(@as(f64, 1), full.m44);
    try testing.expectEqual(@as(?bool, null), full.is2D);
    const two_d = matrixInitFrom(TwoD{ .m42 = 5 });
    try testing.expectEqual(@as(?f64, 5), two_d.m42);
    const PointInit = struct { x: ?f64 = null, y: ?f64 = null, z: ?f64 = null, w: ?f64 = null };
    try testing.expectEqualDeep(Point{ .x = 4 }, pointFrom(PointInit{ .x = 4 }));
}

test "a rectangle's edges follow negative dimensions and NaN" {
    const rect: Rect = .{ .x = 1, .y = 2, .width = -3, .height = 4 };
    try testing.expectEqual(@as(f64, -2), rect.left());
    try testing.expectEqual(@as(f64, 1), rect.right());
    try testing.expectEqual(@as(f64, 2), rect.top());
    try testing.expectEqual(@as(f64, 6), rect.bottom());
    const nan: Rect = .{ .x = std.math.nan(f64) };
    try testing.expect(std.math.isNan(nan.left()));
}

fn expectMatrixApprox(expected: [16]f64, actual: Matrix) !void {
    for (expected, actual.m) |e, a| try testing.expectApproxEqAbs(e, a, 1e-12);
}

test "6.6 multiplySelf post-multiplies and preMultiplySelf pre-multiplies, is 2D follows the other" {
    const a = Matrix.create2d(.{ 1, 2, 3, 4, 5, 6 });
    const b = Matrix.create2d(.{ 7, 8, 9, 10, 11, 12 });
    // a . b: column 1 = a . (7, 8) ...
    const post = a.multiplySelf(b);
    try testing.expect(post.is_2d);
    try testing.expectEqualSlices(f64, &.{ 1 * 7 + 3 * 8, 2 * 7 + 4 * 8, 0, 0, 1 * 9 + 3 * 10, 2 * 9 + 4 * 10, 0, 0, 0, 0, 1, 0, 1 * 11 + 3 * 12 + 5, 2 * 11 + 4 * 12 + 6, 0, 1 }, &post.m);
    const pre = a.preMultiplySelf(b);
    try testing.expectEqualSlices(f64, &b.multiplySelf(a).m, &pre.m);
    // A 3D other makes the result 3D, a 3D self stays 3D.
    var three_d = Matrix.identity;
    three_d.m[index(3, 3)] = 2;
    three_d.is_2d = false;
    try testing.expect(!a.multiplySelf(three_d).is_2d);
    try testing.expect(!three_d.multiplySelf(a).is_2d);
    try testing.expect(!a.preMultiplySelf(three_d).is_2d);
}

test "6.6 translateSelf: 3D only when tz is not 0 or -0" {
    const t = Matrix.identity.translateSelf(20, 30, 0);
    try testing.expect(t.is_2d);
    try testing.expectEqual(@as(f64, 20), t.m[index(4, 1)]);
    try testing.expectEqual(@as(f64, 30), t.m[index(4, 2)]);
    try testing.expect(Matrix.identity.translateSelf(1, 2, -0.0).is_2d);
    const z = Matrix.identity.translateSelf(1, 2, 3);
    try testing.expect(!z.is_2d);
    try testing.expectEqual(@as(f64, 3), z.m[index(4, 3)]);
    // Post-multiplied: scale then translate moves by the scaled amount.
    const s = Matrix.create2d(.{ 2, 0, 0, 2, 0, 0 }).translateSelf(10, 10, 0);
    try testing.expectEqual(@as(f64, 20), s.m[index(4, 1)]);
}

test "6.6 scaleSelf: scaleY defaults to scaleX, an origin moves the fixed point, scaleZ not 1 is 3D" {
    const uniform = Matrix.identity.scaleSelf(2, null, 1, 0, 0, 0);
    try testing.expect(uniform.is_2d);
    try testing.expectEqual(@as(f64, 2), uniform.m[index(1, 1)]);
    try testing.expectEqual(@as(f64, 2), uniform.m[index(2, 2)]);
    const about = Matrix.identity.scaleSelf(2, 3, 1, 10, 10, 0);
    // translate(10,10) scale(2,3) translate(-10,-10): e = 10 - 2*10, f = 10 - 3*10.
    try testing.expectEqual(@as(f64, -10), about.m[index(4, 1)]);
    try testing.expectEqual(@as(f64, -20), about.m[index(4, 2)]);
    try testing.expect(about.is_2d);
    try testing.expect(!Matrix.identity.scaleSelf(1, null, 2, 0, 0, 0).is_2d);
    try testing.expect(!Matrix.identity.scaleSelf(1, null, 1, 0, 0, 5).is_2d);
}

test "6.6 scale3dSelf: a uniform scale about an origin; scale not 1 is 3D" {
    const m = Matrix.identity.scale3dSelf(2, 1, 1, 1);
    try testing.expect(!m.is_2d);
    try testing.expectEqualSlices(f64, &.{ 2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 2, 0, -1, -1, -1, 1 }, &m.m);
    try testing.expect(Matrix.identity.scale3dSelf(1, 0, 0, 0).is_2d);
}

test "6.6 rotateSelf: one argument is rotZ, order Z then Y then X, 3D when rotX or rotY is not 0" {
    // rotX alone is the rotation about the z axis.
    const z = Matrix.identity.rotateSelf(90, null, null);
    try testing.expect(z.is_2d);
    try expectMatrixApprox(.{ 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }, z);
    const y = Matrix.identity.rotateSelf(0, 90, 0);
    try testing.expect(!y.is_2d);
    // rotateY(90deg): m11 = cos, m13 = -sin.
    try expectMatrixApprox(.{ 0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1 }, y);
    // rotZ given: rotX is rotX.
    const x = Matrix.identity.rotateSelf(90, 0, 0);
    try testing.expect(!x.is_2d);
    try expectMatrixApprox(.{ 1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1 }, x);
    // rotY present with rotZ missing: rotZ is 0.
    try testing.expect(Matrix.identity.rotateSelf(0, 0, null).is_2d);
    try expectMatrixApprox(Matrix.identity.m, Matrix.identity.rotateSelf(0, 0, null));
    // Order: rotateSelf(a, b, c) is rotZ(c) . rotY(b) . rotX(a), post-multiplied.
    const all = Matrix.identity.rotateSelf(30, 40, 50);
    const seq = Matrix.identity.rotateAxisAngleSelf(0, 0, 1, 50).rotateAxisAngleSelf(0, 1, 0, 40).rotateAxisAngleSelf(1, 0, 0, 30);
    try expectMatrixApprox(seq.m, all);
}

test "6.6 rotateFromVectorSelf: the angle of (x, y) from (1, 0); (0, 0) is 0" {
    try expectMatrixApprox(Matrix.identity.rotateSelf(45, null, null).m, Matrix.identity.rotateFromVectorSelf(1, 1));
    try expectMatrixApprox(Matrix.identity.rotateSelf(90, null, null).m, Matrix.identity.rotateFromVectorSelf(0, 1));
    try expectMatrixApprox(Matrix.identity.m, Matrix.identity.rotateFromVectorSelf(1, 0));
    try expectMatrixApprox(Matrix.identity.m, Matrix.identity.rotateFromVectorSelf(0, 0));
    try expectMatrixApprox(Matrix.identity.m, Matrix.identity.rotateFromVectorSelf(-0.0, 0));
    try testing.expect(Matrix.identity.rotateFromVectorSelf(3, 4).is_2d);
}

test "6.6 rotateAxisAngleSelf: the 3D rotation about a normalized axis; 3D when x or y is not 0" {
    // About z: 2D stays 2D.
    const z = Matrix.create2d(.{ 1, 1, 1, 1, 1, 1 }).rotateAxisAngleSelf(0, 0, 3, 90);
    try testing.expect(z.is_2d);
    try expectMatrixApprox(Matrix.create2d(.{ 1, 1, -1, -1, 1, 1 }).m, z);
    // About (1, 1, 1) by 120 degrees permutes the axes.
    const diagonal = Matrix.identity.rotateAxisAngleSelf(1, 1, 1, 120);
    try testing.expect(!diagonal.is_2d);
    try expectMatrixApprox(.{ 0, 1, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 1 }, diagonal);
    // A zero axis rotates nothing.
    try expectMatrixApprox(Matrix.identity.m, Matrix.identity.rotateAxisAngleSelf(0, 0, 0, 90));
    // The sign of the axis reverses the angle.
    try expectMatrixApprox(Matrix.identity.rotateAxisAngleSelf(0, 0, 1, -90).m, Matrix.identity.rotateAxisAngleSelf(0, 0, -1, 90));
}

test "6.6 skewXSelf and skewYSelf put tan(angle) in m21 and m12, and stay 2D" {
    const x = Matrix.identity.skewXSelf(45);
    try testing.expect(x.is_2d);
    try testing.expectApproxEqAbs(@as(f64, 1), x.m[index(2, 1)], 1e-12);
    try testing.expectEqual(@as(f64, 0), x.m[index(1, 2)]);
    const y = Matrix.identity.skewYSelf(45);
    try testing.expect(y.is_2d);
    try testing.expectApproxEqAbs(@as(f64, 1), y.m[index(1, 2)], 1e-12);
    try testing.expectEqual(@as(f64, 0), y.m[index(2, 1)]);
}

test "6.6 invertSelf: 2D and 3D inverses, and NaN for a matrix that has none" {
    const two_d = Matrix.create2d(.{ 4, 0, 0, -0.5, 10, 20 });
    const inverse = two_d.invertSelf();
    try testing.expect(inverse.is_2d);
    try testing.expectEqualSlices(f64, &Matrix.create2d(.{ 0.25, 0, 0, -2, -2.5, 40 }).m, &inverse.m);
    try expectMatrixApprox(Matrix.identity.m, two_d.multiplySelf(inverse));

    const three_d = Matrix.create3d(.{ 1, -0.5, 0.5, 0, 0.5, 2, -0.5, 0, 0, 0, 1, 0, 10, 20, 10, 1 });
    const back = three_d.invertSelf();
    try testing.expect(!back.is_2d);
    const product = three_d.multiplySelf(back);
    try expectMatrixApprox(Matrix.create3d(Matrix.identity.m).m, product);

    var singular = Matrix.identity;
    singular.m[index(1, 1)] = 0;
    const none = singular.invertSelf();
    try testing.expect(!none.is_2d);
    for (none.m) |value| try testing.expect(std.math.isNan(value));
    var singular_3d = Matrix.create3d(Matrix.identity.m);
    singular_3d.m[index(3, 3)] = 0;
    try testing.expect(std.math.isNan(singular_3d.invertSelf().m[0]));
    // Non-finite elements have no inverse either.
    var infinite = Matrix.identity;
    infinite.m[index(1, 1)] = std.math.inf(f64);
    try testing.expect(std.math.isNan(infinite.invertSelf().m[5]));
}

test "6.5 flipX and flipY post-multiply a mirror and keep is 2D" {
    const m = Matrix.create2d(.{ 1, 2, 3, 4, 5, 6 });
    try testing.expectEqualSlices(f64, &m.multiplySelf(Matrix.create2d(.{ -1, 0, 0, 1, 0, 0 })).m, &m.flipX().m);
    try testing.expectEqualSlices(f64, &m.multiplySelf(Matrix.create2d(.{ 1, 0, 0, -1, 0, 0 })).m, &m.flipY().m);
    try testing.expect(m.flipX().is_2d);
}

test "NaN-safe minimum and maximum: one NaN makes NaN, -0 is below +0" {
    try testing.expect(std.math.isNan(jsMin(1, std.math.nan(f64))));
    try testing.expect(std.math.isNan(jsMax(std.math.nan(f64), 1)));
    try testing.expect(std.math.isNan(jsMin(jsMin(0, 0), jsMin(std.math.nan(f64), 0))));
    try testing.expect(std.math.signbit(jsMin(0.0, -0.0)));
    try testing.expect(!std.math.signbit(jsMax(-0.0, 0.0)));
    try testing.expectEqual(@as(f64, -std.math.inf(f64)), jsMin(-std.math.inf(f64), 3));
}
