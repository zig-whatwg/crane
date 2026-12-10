//! HTML 4.12.5.1.6 (Building paths), 4.12.5.1.7 (Path2D objects) and the
//! transformation matrix of 4.12.5.1.8: a path as CanvasPath builds it, for
//! both of its owners - a 2D context's current default path, built through
//! the current transformation matrix, and a Path2D, built untransformed -
//! and the 2D matrix CanvasTransform composes.
//!
//! A path is a list of subpaths, each one or more points joined by straight
//! or curved segments, and closed or open. It is kept as one flat list of
//! commands (`Command`): a subpath is a `move` and the segments after it, a
//! closed one ends with `close` (closePath's straight line back to its
//! first point), which is always followed by the `move` that starts the
//! next subpath at that same point. Points are stored as they were added:
//! already transformed by the matrix the caller applied (the spec's model:
//! "the points passed to the methods, and the resulting lines added to
//! current default path by these methods, must be transformed according to
//! the current transformation matrix before being added to the path").
//!
//! An arc of an ellipse is kept exactly, as the unit circle's arc between
//! two angles mapped by an affine matrix (`Arc`): the ellipse's center,
//! radii and rotation and every transform applied since compose into that
//! one matrix, so a transformed arc is still an arc and nothing is
//! flattened.
//!
//! The arithmetic is IEEE double throughout, as the IDL's unrestricted
//! doubles are (WebKit's AffineTransform is double, like this; Blink clamps
//! each argument to float first - canvas_2d_recorder_context.cc,
//! canvas_path.cc).

const std = @import("std");
const Allocator = std.mem.Allocator;
const css = @import("css");
const invariant = @import("invariant");
const path_values = css.path_values;

pub const Point = struct {
    x: f64,
    y: f64,

    fn eql(self: Point, other: Point) bool {
        return self.x == other.x and self.y == other.y;
    }
};

fn isFinite(values: anytype) bool {
    inline for (values) |value| {
        if (!std.math.isFinite(value)) return false;
    }
    return true;
}

/// A 2D affine matrix, named as CanvasTransform names its arguments:
///
///     a c e
///     b d f
///     0 0 1
///
/// so a point (x, y) maps to (a x + c y + e, b x + d y + f) (4.12.5.1.8).
pub const Transform = struct {
    a: f64 = 1,
    b: f64 = 0,
    c: f64 = 0,
    d: f64 = 1,
    e: f64 = 0,
    f: f64 = 0,

    pub const identity: Transform = .{};

    pub fn apply(self: Transform, point: Point) Point {
        return .{ .x = self.a * point.x + self.c * point.y + self.e, .y = self.b * point.x + self.d * point.y + self.f };
    }

    /// `self` x `other`: `other` applied first, then `self` - transform()'s
    /// "multiplying the current transformation matrix with the matrix
    /// described by" its arguments (WebKit AffineTransform::multiply).
    pub fn multiply(self: Transform, other: Transform) Transform {
        return .{
            .a = self.a * other.a + self.c * other.b,
            .b = self.b * other.a + self.d * other.b,
            .c = self.a * other.c + self.c * other.d,
            .d = self.b * other.c + self.d * other.d,
            .e = self.a * other.e + self.c * other.f + self.e,
            .f = self.b * other.e + self.d * other.f + self.f,
        };
    }

    /// scale(x, y)'s "add the scaling transformation": the product with
    /// [x 0 0; 0 y 0], computed as the scale's own entries (WebKit
    /// AffineTransform::scale(sx, sy), which Blink's scale() reaches through
    /// ScaleNonUniform; Source/WebCore/platform/graphics/transforms/
    /// AffineTransform.cpp, read 2026-12-09, BSD-2 - reproduced): the
    /// elements a zero of the scaling matrix would only multiply are left
    /// alone, so an overflow to Infinity never makes them 0 x Infinity =
    /// NaN.
    pub fn scale(self: Transform, x: f64, y: f64) Transform {
        var out = self;
        out.a *= x;
        out.b *= x;
        out.c *= y;
        out.d *= y;
        return out;
    }

    /// translate(x, y)'s "add the translation transformation": the product
    /// with [1 0 x; 0 1 y] (WebKit AffineTransform::translate: only e and f
    /// change).
    pub fn translate(self: Transform, x: f64, y: f64) Transform {
        var out = self;
        out.e += x * self.a + y * self.c;
        out.f += x * self.b + y * self.d;
        return out;
    }

    /// rotate(angle)'s "add the rotation transformation": the product with
    /// the clockwise (in the canvas's y-down space) rotation by `angle`
    /// radians, [cos -sin 0; sin cos 0].
    pub fn rotate(self: Transform, angle: f64) Transform {
        const cos = @cos(angle);
        const sin = @sin(angle);
        return self.multiply(.{ .a = cos, .b = sin, .c = -sin, .d = cos });
    }

    pub fn isIdentity(self: Transform) bool {
        return self.a == 1 and self.b == 0 and self.c == 0 and self.d == 1 and self.e == 0 and self.f == 0;
    }

    pub fn isFiniteMatrix(self: Transform) bool {
        return isFinite(.{ self.a, self.b, self.c, self.d, self.e, self.f });
    }

    /// The inverse, or null when the matrix is singular (its determinant is
    /// 0) or not finite. Computed on the 2x2 part scaled to its largest
    /// element first, so a matrix whose determinant alone would overflow
    /// (a scale by Number.MAX_VALUE: WPT 2d.path.isPointInPath.basic) still
    /// inverts.
    pub fn invert(self: Transform) ?Transform {
        if (!self.isFiniteMatrix()) return null;
        const k = @max(@max(@abs(self.a), @abs(self.b)), @max(@abs(self.c), @abs(self.d)));
        if (k == 0) return null;
        const a = self.a / k;
        const b = self.b / k;
        const c = self.c / k;
        const d = self.d / k;
        const determinant = a * d - b * c;
        if (determinant == 0 or !std.math.isFinite(determinant)) return null;
        // inverse(M) = inverse(M / k) / k for the 2x2 part.
        const factor = determinant * k;
        const ia = d / factor;
        const ib = -b / factor;
        const ic = -c / factor;
        const id = a / factor;
        const inverse: Transform = .{
            .a = ia,
            .b = ib,
            .c = ic,
            .d = id,
            .e = -(ia * self.e + ic * self.f),
            .f = -(ib * self.e + id * self.f),
        };
        if (!inverse.isFiniteMatrix()) return null;
        return inverse;
    }
};

/// "Creating a DOMMatrix from the 2D dictionary" `dict` (a
/// DOMMatrix2DInit as the binding converted it; Geometry Interfaces 6.3):
/// validate and fixup (2D) - a TypeError for a member and its alias that
/// are present and differ - then the 2d matrix of m11, m12, m21, m22, m41,
/// m42. The elements may be infinite or NaN: setTransform, addPath and
/// CanvasPattern's setTransform each check them next.
pub fn fromMatrix2DInit(dict: anytype) error{TypeError}!Transform {
    var init_dict = css.geometry.matrixInitFrom(dict);
    try css.geometry.validateAndFixup2d(&init_dict);
    return .{
        .a = init_dict.m11.?,
        .b = init_dict.m12.?,
        .c = init_dict.m21.?,
        .d = init_dict.m22.?,
        .e = init_dict.m41.?,
        .f = init_dict.m42.?,
    };
}

/// An arc of an ellipse: the points of the unit circle at the angles from
/// `start` through `start + sweep` (radians; a positive sweep runs
/// clockwise in the canvas's y-down space, as arc()'s angles do), mapped by
/// `transform`. An ellipse centered at (x, y) with radii (rx, ry) rotated by
/// r is translate(x, y) rotate(r) scale(rx, ry); every transform applied
/// to the path since multiplies onto it. `sweep` is at most 2 pi either
/// way.
pub const Arc = struct {
    transform: Transform,
    start: f64,
    sweep: f64,

    pub fn pointAt(self: Arc, angle: f64) Point {
        return self.transform.apply(.{ .x = @cos(angle), .y = @sin(angle) });
    }

    pub fn startPoint(self: Arc) Point {
        return self.pointAt(self.start);
    }

    pub fn endPoint(self: Arc) Point {
        return self.pointAt(self.start + self.sweep);
    }
};

/// One entry of a path's flat command list.
pub const Command = union(enum) {
    /// Starts a subpath at the point.
    move: Point,
    /// A straight line from the previous point.
    line: Point,
    /// A quadratic Bezier curve: its control point, then its end.
    quad: [2]Point,
    /// A cubic Bezier curve: its two control points, then its end.
    cubic: [3]Point,
    /// An arc, joined to the previous point by a straight line when its
    /// start is elsewhere.
    arc: Arc,
    /// Marks the subpath it ends as closed: "connected to the first point of
    /// the subpath by a straight line". Always followed by a `move`.
    close,

    /// The point the command ends at; null for `close`.
    fn end(self: Command) ?Point {
        return switch (self) {
            .move, .line => |p| p,
            .quad => |q| q[1],
            .cubic => |c| c[2],
            .arc => |arc| arc.endPoint(),
            .close => null,
        };
    }

    fn transformed(self: Command, t: Transform) Command {
        return switch (self) {
            .move => |p| .{ .move = t.apply(p) },
            .line => |p| .{ .line = t.apply(p) },
            .quad => |q| .{ .quad = .{ t.apply(q[0]), t.apply(q[1]) } },
            .cubic => |c| .{ .cubic = .{ t.apply(c[0]), t.apply(c[1]), t.apply(c[2]) } },
            .arc => |arc| .{ .arc = .{ .transform = t.multiply(arc.transform), .start = arc.start, .sweep = arc.sweep } },
            .close => .close,
        };
    }
};

/// The last point of the last subpath of the path `commands` describe;
/// null with no subpaths.
pub fn lastPointIn(commands: []const Command) ?Point {
    var i = commands.len;
    while (i > 0) {
        i -= 1;
        if (commands[i].end()) |p| return p;
    }
    return null;
}

/// A path: "a list of zero or more subpaths". OWNS its list.
pub const Path = struct {
    commands: std.ArrayList(Command) = .empty,

    pub fn deinit(self: *Path, allocator: Allocator) void {
        self.commands.deinit(allocator);
        self.* = .{};
    }

    /// beginPath(): "empty the list of subpaths ... so that it once again
    /// has zero subpaths".
    pub fn clear(self: *Path) void {
        self.commands.clearRetainingCapacity();
    }

    pub fn clone(self: *const Path, allocator: Allocator) Allocator.Error!Path {
        var copy: Path = .{};
        try copy.commands.appendSlice(allocator, self.commands.items);
        return copy;
    }

    /// Whether the path has any subpaths.
    pub fn hasSubpaths(self: *const Path) bool {
        return self.commands.items.len > 0;
    }

    /// The last point of the last subpath; null with no subpaths.
    pub fn lastPoint(self: *const Path) ?Point {
        return lastPointIn(self.commands.items);
    }

    /// The first point of the last subpath; null with no subpaths.
    fn lastSubpathStart(self: *const Path) ?Point {
        const items = self.commands.items;
        var i = items.len;
        while (i > 0) {
            i -= 1;
            switch (items[i]) {
                .move => |p| return p,
                else => {},
            }
        }
        return null;
    }

    /// "Create a new subpath with the specified point as its first (and
    /// only) point." A subpath that is only a point is replaced rather than
    /// kept: a subpath of one point paints nothing and joins nothing, and
    /// a run of moveTo calls would otherwise grow the list without bound.
    pub fn moveTo(self: *Path, allocator: Allocator, point: Point) Allocator.Error!void {
        const items = self.commands.items;
        if (items.len > 0 and items[items.len - 1] == .move) {
            items[items.len - 1] = .{ .move = point };
            return;
        }
        try self.commands.append(allocator, .{ .move = point });
    }

    /// "Ensure there is a subpath for (x, y)": a new subpath at the point
    /// when the path has none - its "need new subpath" flag, which is set
    /// while the path has no subpaths (a new path, and one beginPath()
    /// emptied).
    pub fn ensureSubpath(self: *Path, allocator: Allocator, point: Point) Allocator.Error!void {
        if (!self.hasSubpaths()) try self.commands.append(allocator, .{ .move = point });
    }

    /// Append a segment to the last subpath.
    pub fn append(self: *Path, allocator: Allocator, command: Command) Allocator.Error!void {
        try self.commands.append(allocator, command);
    }

    /// closePath(): "do nothing if the object's path has no subpaths.
    /// Otherwise, ... mark the last subpath as closed, create a new subpath
    /// whose first point is the same as the previous subpath's first point,
    /// and finally add this new subpath to the path."
    pub fn closePath(self: *Path, allocator: Allocator) Allocator.Error!void {
        const first = self.lastSubpathStart() orelse return;
        try self.commands.ensureUnusedCapacity(allocator, 2);
        self.commands.appendAssumeCapacity(.close);
        self.commands.appendAssumeCapacity(.{ .move = first });
    }

    /// Every point and segment of the path mapped by `t`.
    pub fn transformBy(self: *Path, t: Transform) void {
        if (t.isIdentity()) return;
        for (self.commands.items) |*command| command.* = command.transformed(t);
    }

    /// Add copies of `other`'s subpaths, mapped by `t`, after this path's.
    pub fn appendTransformed(self: *Path, allocator: Allocator, other: []const Command, t: Transform) Allocator.Error!void {
        try self.commands.ensureUnusedCapacity(allocator, other.len);
        for (other) |command| self.commands.appendAssumeCapacity(command.transformed(t));
    }
};

/// A Path2D's path and the allocator its list belongs to: the state a
/// Path2D object keeps (its impl owns one; dom.image_sources reaches it).
pub const Owned = struct {
    allocator: Allocator,
    path: Path = .{},

    /// Path2D's CanvasPath: no transformation matrix applies.
    pub fn builder(self: *Owned) Builder {
        return .{ .allocator = self.allocator, .path = &self.path };
    }

    pub fn deinit(self: *Owned) void {
        self.path.deinit(self.allocator);
    }
};

// ---------------------------------------------------------------------------
// CanvasPath's methods (4.12.5.1.6), for a path and the matrix its owner
// applies: a context's current transformation matrix, a Path2D's identity.
// ---------------------------------------------------------------------------

/// A CanvasPath's path and how its points are added: mapped by `transform`
/// (the context's current transformation matrix; the identity for a
/// Path2D).
pub const Builder = struct {
    allocator: Allocator,
    path: *Path,
    transform: Transform = .identity,

    fn map(self: Builder, x: f64, y: f64) Point {
        return self.transform.apply(.{ .x = x, .y = y });
    }

    /// moveTo(x, y).
    pub fn moveTo(self: Builder, x: f64, y: f64) Allocator.Error!void {
        // 1. If either of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ x, y })) return;
        // 2. Create a new subpath with the specified point as its first (and
        //    only) point.
        try self.path.moveTo(self.allocator, self.map(x, y));
    }

    /// lineTo(x, y).
    pub fn lineTo(self: Builder, x: f64, y: f64) Allocator.Error!void {
        // 1. If either of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ x, y })) return;
        const point = self.map(x, y);
        // 2. If the object's path has no subpaths, then ensure there is a
        //    subpath for (x, y).
        if (!self.path.hasSubpaths()) return self.path.ensureSubpath(self.allocator, point);
        // 3. Otherwise, connect the last point in the subpath to the given
        //    point (x, y) using a straight line, and then add the given
        //    point (x, y) to the subpath.
        try self.path.append(self.allocator, .{ .line = point });
    }

    /// quadraticCurveTo(cpx, cpy, x, y).
    pub fn quadraticCurveTo(self: Builder, cpx: f64, cpy: f64, x: f64, y: f64) Allocator.Error!void {
        // 1. If any of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ cpx, cpy, x, y })) return;
        const control = self.map(cpx, cpy);
        // 2. Ensure there is a subpath for (cpx, cpy).
        try self.path.ensureSubpath(self.allocator, control);
        // 3-4. Connect the last point in the subpath to (x, y) using a
        //      quadratic Bezier curve with control point (cpx, cpy), and add
        //      (x, y) to the subpath.
        try self.path.append(self.allocator, .{ .quad = .{ control, self.map(x, y) } });
    }

    /// bezierCurveTo(cp1x, cp1y, cp2x, cp2y, x, y).
    pub fn bezierCurveTo(self: Builder, cp1x: f64, cp1y: f64, cp2x: f64, cp2y: f64, x: f64, y: f64) Allocator.Error!void {
        // 1. If any of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ cp1x, cp1y, cp2x, cp2y, x, y })) return;
        const control1 = self.map(cp1x, cp1y);
        // 2. Ensure there is a subpath for (cp1x, cp1y).
        try self.path.ensureSubpath(self.allocator, control1);
        // 3-4. Connect the last point in the subpath to (x, y) using a cubic
        //      Bezier curve with control points (cp1x, cp1y) and (cp2x,
        //      cp2y), and add (x, y) to the subpath.
        try self.path.append(self.allocator, .{ .cubic = .{ control1, self.map(cp2x, cp2y), self.map(x, y) } });
    }

    /// arcTo(x1, y1, x2, y2, radius).
    pub fn arcTo(self: Builder, x1: f64, y1: f64, x2: f64, y2: f64, radius: f64) (Allocator.Error || error{IndexSizeError})!void {
        // 1. If any of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ x1, y1, x2, y2, radius })) return;
        // 2. Ensure there is a subpath for (x1, y1).
        try self.path.ensureSubpath(self.allocator, self.map(x1, y1));
        // 3. If radius is negative, then throw an "IndexSizeError"
        //    DOMException.
        if (radius < 0) return error.IndexSizeError;
        // 4. Let the point (x0, y0) be the last point in the subpath,
        //    transformed by the inverse of the current transformation matrix
        //    (so that it is in the same coordinate system as the points
        //    passed to the method). A matrix with no inverse maps every
        //    point onto a line or a point; the arc collapses with it, and
        //    step 5's straight line to (x1, y1) is what is left of it.
        const last = self.path.lastPoint().?;
        const inverse = self.transform.invert() orelse return self.path.append(self.allocator, .{ .line = self.map(x1, y1) });
        const p0 = inverse.apply(last);
        const p1: Point = .{ .x = x1, .y = y1 };
        const p2: Point = .{ .x = x2, .y = y2 };
        // 5. If the point (x0, y0) is equal to the point (x1, y1), or if the
        //    point (x1, y1) is equal to the point (x2, y2), or if radius is
        //    zero, then add the point (x1, y1) to the subpath, and connect
        //    that point to the previous point (x0, y0) by a straight line.
        if (p0.eql(p1) or p1.eql(p2) or radius == 0) return self.path.append(self.allocator, .{ .line = self.map(x1, y1) });
        // 6. Otherwise, if the points (x0, y0), (x1, y1), and (x2, y2) all
        //    lie on a single straight line, then add the point (x1, y1) to
        //    the subpath, and connect that point to the previous point (x0,
        //    y0) by a straight line.
        const v1: Point = .{ .x = p0.x - p1.x, .y = p0.y - p1.y };
        const v2: Point = .{ .x = p2.x - p1.x, .y = p2.y - p1.y };
        const cross = v1.x * v2.y - v1.y * v2.x;
        if (cross == 0) return self.path.append(self.allocator, .{ .line = self.map(x1, y1) });
        // 7. Otherwise, let The Arc be the shortest arc given by
        //    circumference of the circle that has radius radius, and that
        //    has one point tangent to the half-infinite line that crosses
        //    the point (x0, y0) and ends at the point (x1, y1), and that has
        //    a different point tangent to the half-infinite line that ends at
        //    the point (x1, y1) and crosses the point (x2, y2). ... Connect
        //    the point (x0, y0) to the start tangent point by a straight
        //    line, adding the start tangent point to the subpath, and then
        //    connect the start tangent point to the end tangent point by The
        //    Arc, adding the end tangent point to the subpath.
        const len1 = std.math.hypot(v1.x, v1.y);
        const len2 = std.math.hypot(v2.x, v2.y);
        const unit1: Point = .{ .x = v1.x / len1, .y = v1.y / len1 };
        const unit2: Point = .{ .x = v2.x / len2, .y = v2.y / len2 };
        // The angle at (x1, y1) between the two lines, and the distance from
        // (x1, y1) to each tangent point: radius / tan(angle / 2).
        const cos_angle = std.math.clamp(unit1.x * unit2.x + unit1.y * unit2.y, -1, 1);
        const angle = std.math.acos(cos_angle);
        const tangent_distance = radius / @tan(angle / 2);
        const start: Point = .{ .x = p1.x + unit1.x * tangent_distance, .y = p1.y + unit1.y * tangent_distance };
        const end: Point = .{ .x = p1.x + unit2.x * tangent_distance, .y = p1.y + unit2.y * tangent_distance };
        // The center lies on the bisector, radius / sin(angle / 2) from
        // (x1, y1).
        var bisector: Point = .{ .x = unit1.x + unit2.x, .y = unit1.y + unit2.y };
        const bisector_length = std.math.hypot(bisector.x, bisector.y);
        bisector = .{ .x = bisector.x / bisector_length, .y = bisector.y / bisector_length };
        const center_distance = radius / @sin(angle / 2);
        const center: Point = .{ .x = p1.x + bisector.x * center_distance, .y = p1.y + bisector.y * center_distance };
        const start_angle = std.math.atan2(start.y - center.y, start.x - center.x);
        const end_angle = std.math.atan2(end.y - center.y, end.x - center.x);
        // The shorter way round: its sweep is under pi in magnitude.
        var sweep = end_angle - start_angle;
        if (sweep > std.math.pi) sweep -= 2 * std.math.pi;
        if (sweep < -std.math.pi) sweep += 2 * std.math.pi;
        try self.path.commands.ensureUnusedCapacity(self.allocator, 2);
        self.path.commands.appendAssumeCapacity(.{ .line = self.transform.apply(start) });
        self.path.commands.appendAssumeCapacity(.{ .arc = .{
            .transform = self.transform.multiply(.{ .a = radius, .d = radius, .e = center.x, .f = center.y }),
            .start = start_angle,
            .sweep = sweep,
        } });
    }

    /// arc(x, y, radius, startAngle, endAngle, counterclockwise): "the
    /// ellipse method steps with this, x, y, radius, radius, 0, startAngle,
    /// endAngle, and counterclockwise".
    pub fn arc(self: Builder, x: f64, y: f64, radius: f64, start_angle: f64, end_angle: f64, counterclockwise: bool) (Allocator.Error || error{IndexSizeError})!void {
        return self.ellipse(x, y, radius, radius, 0, start_angle, end_angle, counterclockwise);
    }

    /// The ellipse method steps.
    pub fn ellipse(
        self: Builder,
        x: f64,
        y: f64,
        radius_x: f64,
        radius_y: f64,
        rotation: f64,
        start_angle: f64,
        end_angle: f64,
        counterclockwise: bool,
    ) (Allocator.Error || error{IndexSizeError})!void {
        // 1. If any of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ x, y, radius_x, radius_y, rotation, start_angle, end_angle })) return;
        // 2. If either radiusX or radiusY are negative, then throw an
        //    "IndexSizeError" DOMException.
        if (radius_x < 0 or radius_y < 0) return error.IndexSizeError;
        // 4. The ellipse: origin (x, y), major-axis radius radiusX, minor-axis
        //    radius radiusY, "rotated about its origin such that its
        //    semi-major axis is inclined rotation radians clockwise from the
        //    x-axis" - the unit circle under translate, rotate, scale. The
        //    "determine the point on an ellipse steps" read the eccentric
        //    angle, which is the unit circle's angle under that matrix.
        const ellipse_transform = Transform.identity.translate(x, y).rotate(rotation).scale(radius_x, radius_y);
        const shape: Arc = .{
            .transform = self.transform.multiply(ellipse_transform),
            .start = start_angle,
            .sweep = sweepOf(start_angle, end_angle, counterclockwise),
        };
        // 3. If canvasPath's path has any subpaths, then add a straight line
        //    from the last point in the subpath to the start point of the
        //    arc. (With none, the arc's start point begins one.)
        const start = shape.startPoint();
        try self.path.commands.ensureUnusedCapacity(self.allocator, 2);
        if (self.path.hasSubpaths()) {
            self.path.commands.appendAssumeCapacity(.{ .line = start });
        } else {
            self.path.commands.appendAssumeCapacity(.{ .move = start });
        }
        // 4. Add the start and end points of the arc to the subpath, and
        //    connect them with an arc.
        self.path.commands.appendAssumeCapacity(.{ .arc = shape });
    }

    /// rect(x, y, w, h).
    pub fn rect(self: Builder, x: f64, y: f64, w: f64, h: f64) Allocator.Error!void {
        // 1. If any of the arguments are infinite or NaN, then return.
        if (!isFinite(.{ x, y, w, h })) return;
        // 2. Create a new subpath containing just the four points (x, y),
        //    (x+w, y), (x+w, y+h), (x, y+h), in that order, with those four
        //    points connected by straight lines.
        // 3. Mark the subpath as closed.
        // 4. Create a new subpath with the point (x, y) as the only point in
        //    the subpath.
        try self.path.moveTo(self.allocator, self.map(x, y));
        try self.path.commands.ensureUnusedCapacity(self.allocator, 5);
        self.path.commands.appendAssumeCapacity(.{ .line = self.map(x + w, y) });
        self.path.commands.appendAssumeCapacity(.{ .line = self.map(x + w, y + h) });
        self.path.commands.appendAssumeCapacity(.{ .line = self.map(x, y + h) });
        self.path.commands.appendAssumeCapacity(.close);
        self.path.commands.appendAssumeCapacity(.{ .move = self.map(x, y) });
    }

    /// roundRect(x, y, w, h, radii) steps 6-14, given steps 1-5's
    /// normalizedRadii (`roundRectRadii`): one to four corner radii, each
    /// finite and non-negative.
    pub fn roundRect(self: Builder, x: f64, y: f64, w: f64, h: f64, normalized: []const Point) Allocator.Error!void {
        invariant.assert(normalized.len >= 1 and normalized.len <= 4, @src());
        // 6-10. Each corner's radius from the list, as border-radius reads
        //       one to four values.
        var upper_left: Point, var upper_right: Point, var lower_right: Point, var lower_left: Point = switch (normalized.len) {
            4 => .{ normalized[0], normalized[1], normalized[2], normalized[3] },
            3 => .{ normalized[0], normalized[1], normalized[2], normalized[1] },
            2 => .{ normalized[0], normalized[1], normalized[0], normalized[1] },
            else => .{ normalized[0], normalized[0], normalized[0], normalized[0] },
        };
        // 11. Corner curves must not overlap. Scale all radii to prevent
        //     this. The edges' lengths are |w| and |h|: a negative width or
        //     height flips the rectangle ("the rounded rectangle is flipped
        //     horizontally"), it does not shorten an edge - as Blink takes
        //     them (CanvasPath::roundRect, which flips the rectangle first).
        const width = @abs(w);
        const height = @abs(h);
        const top = upper_left.x + upper_right.x; // 11.1.
        const right = upper_right.y + lower_right.y; // 11.2.
        const bottom = lower_right.x + lower_left.x; // 11.3.
        const left = upper_left.y + lower_left.y; // 11.4.
        // 11.5. Let scale be the minimum value of the ratios w / top,
        //       h / right, w / bottom, h / left. (A sum of zero radii scales
        //       nothing: its ratio is not a number, or infinite.)
        var scale_factor: f64 = std.math.inf(f64);
        for ([_]f64{ width / top, height / right, width / bottom, height / left }) |ratio| {
            if (!std.math.isNan(ratio)) scale_factor = @min(scale_factor, ratio);
        }
        // 11.6. If scale is less than 1, then set the x and y members of
        //       upperLeft, upperRight, lowerLeft, and lowerRight to their
        //       current values multiplied by scale.
        if (scale_factor < 1) {
            inline for (.{ &upper_left, &upper_right, &lower_right, &lower_left }) |corner| {
                corner.x *= scale_factor;
                corner.y *= scale_factor;
            }
        }
        // 12. Create a new subpath. A negative w (h) flips the shape across
        //     its vertical (horizontal) edge: each radius offset points back
        //     into the rectangle, and the subpath runs counterclockwise once
        //     (as Blink's AddRoundedRect(..., clockwise = false) does).
        const sx: f64 = if (w < 0) -1 else 1;
        const sy: f64 = if (h < 0) -1 else 1;
        const path = self.path;
        // 12.1. Move to the point (x + upperLeft["x"], y).
        try path.moveTo(self.allocator, self.map(x + sx * upper_left.x, y));
        try path.commands.ensureUnusedCapacity(self.allocator, 11);
        // 12.2. Draw a straight line to (x + w - upperRight["x"], y).
        path.commands.appendAssumeCapacity(.{ .line = self.map(x + w - sx * upper_right.x, y) });
        // 12.3. Draw an arc to (x + w, y + upperRight["y"]).
        self.cornerArc(x + w - sx * upper_right.x, y + sy * upper_right.y, sx * upper_right.x, sy * upper_right.y, -std.math.pi / 2.0);
        // 12.4. Draw a straight line to (x + w, y + h - lowerRight["y"]).
        path.commands.appendAssumeCapacity(.{ .line = self.map(x + w, y + h - sy * lower_right.y) });
        // 12.5. Draw an arc to (x + w - lowerRight["x"], y + h).
        self.cornerArc(x + w - sx * lower_right.x, y + h - sy * lower_right.y, sx * lower_right.x, sy * lower_right.y, 0);
        // 12.6. Draw a straight line to (x + lowerLeft["x"], y + h).
        path.commands.appendAssumeCapacity(.{ .line = self.map(x + sx * lower_left.x, y + h) });
        // 12.7. Draw an arc to (x, y + h - lowerLeft["y"]).
        self.cornerArc(x + sx * lower_left.x, y + h - sy * lower_left.y, sx * lower_left.x, sy * lower_left.y, std.math.pi / 2.0);
        // 12.8. Draw a straight line to (x, y + upperLeft["y"]).
        path.commands.appendAssumeCapacity(.{ .line = self.map(x, y + sy * upper_left.y) });
        // 12.9. Draw an arc to (x + upperLeft["x"], y).
        self.cornerArc(x + sx * upper_left.x, y + sy * upper_left.y, sx * upper_left.x, sy * upper_left.y, std.math.pi);
        // 13. Mark the subpath as closed.
        path.commands.appendAssumeCapacity(.close);
        // 14. Create a new subpath with the point (x, y) as the only point in
        //     the subpath.
        path.commands.appendAssumeCapacity(.{ .move = self.map(x, y) });
    }

    /// A quarter of the ellipse centered at (cx, cy) with (signed) radii
    /// (rx, ry), from the unit circle's angle `start` a quarter turn on -
    /// clockwise for the unflipped rectangle; the radii's signs flip it with
    /// the rectangle. A corner with a zero radius is a point: no arc.
    fn cornerArc(self: Builder, cx: f64, cy: f64, rx: f64, ry: f64, start: f64) void {
        if (rx == 0 or ry == 0) return;
        self.path.commands.appendAssumeCapacity(.{ .arc = .{
            .transform = self.transform.multiply(.{ .a = rx, .d = ry, .e = cx, .f = cy }),
            .start = start,
            .sweep = std.math.pi / 2.0,
        } });
    }

    /// closePath().
    pub fn closePath(self: Builder) Allocator.Error!void {
        try self.path.closePath(self.allocator);
    }
};

/// The ellipse method steps' step 4: the signed sweep from startAngle to
/// endAngle. "If counterclockwise is false and endAngle - startAngle is
/// greater than or equal to 2pi, or, if counterclockwise is true and
/// startAngle - endAngle is greater than or equal to 2pi, then the arc is
/// the whole circumference of this ellipse" from startAngle; "otherwise ...
/// the path along the circumference of this ellipse from the start point to
/// the end point, going counterclockwise if counterclockwise is true, and
/// clockwise otherwise" - never more than 2pi.
///
/// When the angles differ by a whole number of turns the other way (start
/// 2pi, end 0, clockwise), the two points are one, and the spec's text
/// does not say whether the way round is nothing or the whole
/// circumference. Chrome, Firefox and Safari all take the whole
/// circumference - Blink's AdjustEndAngle (start + 2pi - fmod(start - end,
/// 2pi): canvas_path.cc), Gecko's ArcToBezier (2pi + fmod(sweep, 2pi) for a
/// negative sweep: gfx/2d/PathHelpers.h, read 2026-12-09) - and WPT
/// html/canvas/element/path-objects/2d.path.isPointInStroke.scaleddashes
/// strokes such an arc, ellipse(6, 10, 5, 5, 0, 2pi, 0), as a whole circle
/// (Chrome 159, Firefox 162 and Safari 27.2 pass it: wpt.fyi aligned
/// stable runs of 2026-12-09, WPT 4b24294e92); golden rule 2: so does
/// Crane. Equal angles are no arc.
pub fn sweepOf(start_angle: f64, end_angle: f64, counterclockwise: bool) f64 {
    const two_pi = 2 * std.math.pi;
    const sign: f64 = if (counterclockwise) -1 else 1;
    // The sweep the way the arc runs, positive.
    var sweep = (end_angle - start_angle) * sign;
    if (sweep >= two_pi) {
        sweep = two_pi;
    } else if (sweep < 0) {
        sweep = two_pi + @rem(sweep, two_pi);
    }
    return sweep * sign;
}

/// roundRect() step 5's radius, before normalization: an unrestricted double
/// or a DOMPointInit's x and y.
pub const Radius = union(enum) {
    number: f64,
    point: Point,
};

/// roundRect() steps 3-5: `radii` (steps 2's list) as normalizedRadii in
/// `out`, its length the result; null when a radius is infinite or NaN
/// ("then return").
pub fn roundRectRadii(radii: []const Radius, out: *[4]Point) error{RangeError}!?usize {
    // 3. If radii is not a list of size one, two, three, or four, then throw
    //    a RangeError.
    if (radii.len < 1 or radii.len > 4) return error.RangeError;
    // 4. Let normalizedRadii be an empty list.
    // 5. For each radius of radii:
    for (radii, 0..) |radius, i| {
        switch (radius) {
            // 5.1. radius is a DOMPointInit:
            .point => |p| {
                // 5.1.1. If radius["x"] or radius["y"] is infinite or NaN, then
                //        return.
                if (!isFinite(.{ p.x, p.y })) return null;
                // 5.1.2. If radius["x"] or radius["y"] is negative, then throw a
                //        RangeError.
                if (p.x < 0 or p.y < 0) return error.RangeError;
                // 5.1.3. Otherwise, append radius to normalizedRadii.
                out[i] = p;
            },
            // 5.2. radius is an unrestricted double:
            .number => |n| {
                // 5.2.1. If radius is infinite or NaN, then return.
                if (!std.math.isFinite(n)) return null;
                // 5.2.2. If radius is negative, then throw a RangeError.
                if (n < 0) return error.RangeError;
                // 5.2.3. Otherwise, append <<[ "x" -> radius, "y" -> radius ]>>
                //        to normalizedRadii.
                out[i] = .{ .x = n, .y = n };
            },
        }
    }
    return radii.len;
}

// ---------------------------------------------------------------------------
// Path2D (4.12.5.1.7)
// ---------------------------------------------------------------------------

/// The Path2D(path) constructor's steps 4-7 for a string `data`, into the
/// new object's (empty) path `output`.
pub fn buildFromPathData(allocator: Allocator, output: *Path, data: []const u8) Allocator.Error!void {
    // 4. Let svgPath be the result of parsing and interpreting path according
    //    to SVG 2's rules for path data. "The resulting path could be empty.
    //    SVG defines error handling rules for parsing and applying path
    //    data": the commands before the first error (css.path_values).
    const text = try path_values.parsePrefix(allocator, data);
    defer allocator.free(text);
    var svg_path: Path = .{};
    defer svg_path.deinit(allocator);
    try interpretPathData(allocator, &svg_path, text);
    // 5. Let (x, y) be the last point in svgPath. (An empty svgPath has
    //    none, and adds nothing.)
    const last = svg_path.lastPoint() orelse return;
    // 6. Add all the subpaths, if any, from svgPath to output.
    try output.appendTransformed(allocator, svg_path.commands.items, .identity);
    // 7. Create a new subpath in output with (x, y) as the only point in the
    //    subpath.
    try output.moveTo(allocator, last);
}

/// SVG 2 9.3 (Path data): `text`, valid canonical path data, as a path. The
/// commands map onto the canvas's (a moveto starts a subpath, a closepath
/// closes it and the next segment starts at its first point - 9.3.4); the
/// smooth curves reflect the previous control point (9.3.6, 9.3.7), and an
/// elliptical arc is converted from its endpoint parameterization to its
/// center one (Appendix B.2.4, with B.2.5's out-of-range radii).
fn interpretPathData(allocator: Allocator, path: *Path, text: []const u8) Allocator.Error!void {
    var segments = path_values.Absolutizer.init(text);
    const builder: Builder = .{ .allocator = allocator, .path = path };
    var current: Point = .{ .x = 0, .y = 0 };
    // The reflection point of S and T: the previous segment's second
    // control point when it was the same kind of curve, else the current
    // point.
    var last_cubic_control: ?Point = null;
    var last_quad_control: ?Point = null;
    while (true) {
        // A relative segment whose sum overflows is an error at that segment:
        // the path ends before it.
        const segment = (segments.next() catch return) orelse return;
        const a = segment.args;
        var cubic_control: ?Point = null;
        var quad_control: ?Point = null;
        switch (segment.command) {
            'M' => try builder.moveTo(a[0], a[1]),
            'L' => try builder.lineTo(a[0], a[1]),
            'H' => try builder.lineTo(a[0], current.y),
            'V' => try builder.lineTo(current.x, a[0]),
            'C' => {
                try builder.bezierCurveTo(a[0], a[1], a[2], a[3], a[4], a[5]);
                cubic_control = .{ .x = a[2], .y = a[3] };
            },
            'S' => {
                const first = reflect(last_cubic_control, current);
                try builder.bezierCurveTo(first.x, first.y, a[0], a[1], a[2], a[3]);
                cubic_control = .{ .x = a[0], .y = a[1] };
            },
            'Q' => {
                try builder.quadraticCurveTo(a[0], a[1], a[2], a[3]);
                quad_control = .{ .x = a[0], .y = a[1] };
            },
            'T' => {
                const control = reflect(last_quad_control, current);
                try builder.quadraticCurveTo(control.x, control.y, a[0], a[1]);
                quad_control = control;
            },
            'A' => try appendSvgArc(builder, current, a[0], a[1], a[2], a[3] != 0, a[4] != 0, .{ .x = a[5], .y = a[6] }),
            'Z' => try builder.closePath(),
            else => invariant.fail(@src(), "canonical path data holds only the ten SVG 2 commands"),
        }
        last_cubic_control = cubic_control;
        last_quad_control = quad_control;
        current = path.lastPoint() orelse current;
    }
}

/// The reflection of `control` about `current`; `current` with no previous
/// control point (SVG 2 9.3.6: "the first control point is assumed to be
/// coincident with the current point").
fn reflect(control: ?Point, current: Point) Point {
    const c = control orelse return current;
    return .{ .x = 2 * current.x - c.x, .y = 2 * current.y - c.y };
}

/// An SVG elliptical arc from `from` to `to` (SVG 2 B.2.4 and B.2.5).
fn appendSvgArc(builder: Builder, from: Point, rx_in: f64, ry_in: f64, angle_degrees: f64, large_arc: bool, sweep_flag: bool, to: Point) Allocator.Error!void {
    // B.2.5 step 1: "If the endpoints are identical, then this is equivalent
    // to omitting the elliptical arc segment entirely."
    if (from.eql(to)) return;
    // Step 2: "If rx = 0 or ry = 0 then this arc is treated as a straight
    // line segment joining the endpoints."
    if (rx_in == 0 or ry_in == 0) return builder.lineTo(to.x, to.y);
    // Step 3: take the absolute values of rx and ry.
    var rx = @abs(rx_in);
    var ry = @abs(ry_in);
    const phi = std.math.degreesToRadians(@mod(angle_degrees, 360));
    const cos_phi = @cos(phi);
    const sin_phi = @sin(phi);
    // B.2.4 F.6.5.1: (x1', y1').
    const dx = (from.x - to.x) / 2;
    const dy = (from.y - to.y) / 2;
    const x1p = cos_phi * dx + sin_phi * dy;
    const y1p = -sin_phi * dx + cos_phi * dy;
    // B.2.5 step 4: radii too small are scaled up to just reach.
    const lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
    if (lambda > 1) {
        const root = @sqrt(lambda);
        rx *= root;
        ry *= root;
    }
    // F.6.5.2: (cx', cy'), the sign + when the flags differ.
    const numerator = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
    const denominator = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
    var coefficient = @sqrt(@max(numerator / denominator, 0));
    if (large_arc == sweep_flag) coefficient = -coefficient;
    const cxp = coefficient * rx * y1p / ry;
    const cyp = -coefficient * ry * x1p / rx;
    // F.6.5.3: (cx, cy).
    const cx = cos_phi * cxp - sin_phi * cyp + (from.x + to.x) / 2;
    const cy = sin_phi * cxp + cos_phi * cyp + (from.y + to.y) / 2;
    // F.6.5.5-6: theta1 and delta theta, the sweep's sign from the sweep
    // flag.
    const ux = (x1p - cxp) / rx;
    const uy = (y1p - cyp) / ry;
    const vx = (-x1p - cxp) / rx;
    const vy = (-y1p - cyp) / ry;
    const theta1 = std.math.atan2(uy, ux);
    var delta = std.math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
    if (!sweep_flag and delta > 0) delta -= 2 * std.math.pi;
    if (sweep_flag and delta < 0) delta += 2 * std.math.pi;
    // The arc continues the subpath from `from`, which is its start point.
    const shape: Transform = Transform.identity.translate(cx, cy).rotate(phi).scale(rx, ry);
    try builder.path.append(builder.allocator, .{ .arc = .{
        .transform = builder.transform.multiply(shape),
        .start = theta1,
        .sweep = delta,
    } });
}

// ---------------------------------------------------------------------------
// Hit testing (4.12.5.1.13's "is point in path" and "is point in stroke"
// steps): the path's area under a fill rule, and the area its trace with
// line styles covers (4.12.5.1.4's "trace a path"). Curves and arcs are
// flattened to within `Flattening.tolerance` of the curve; straight lines
// are exact.
// ---------------------------------------------------------------------------

/// CanvasFillRule: "nonzero" or "evenodd".
pub const FillRule = enum { nonzero, evenodd };

/// How finely curves become lines: no point of the polyline is further
/// than `tolerance` (in the path's units) from the curve, and no curve
/// becomes more than `max_pieces` lines.
pub const Flattening = struct {
    tolerance: f64 = 1e-3,

    const max_pieces: usize = 4096;

    fn pieces(estimate: f64) usize {
        if (!(estimate > 1)) return 1;
        if (estimate >= max_pieces) return max_pieces;
        return @intFromFloat(@ceil(estimate));
    }
};

/// A vertex of a flattened subpath. `smooth`: a vertex inside a flattened
/// curve, which the curve passes through without a corner - it joins
/// nothing (the trace's joins are at the points where segments meet).
pub const Vertex = struct {
    point: Point,
    smooth: bool = false,
};

/// A path as polylines: each subpath's vertices, in order, and whether it
/// is closed. OWNED.
pub const Polylines = struct {
    vertices: std.ArrayList(Vertex) = .empty,
    subpaths: std.ArrayList(Span) = .empty,

    pub const Span = struct { start: usize, end: usize, closed: bool };

    pub fn deinit(self: *Polylines, allocator: Allocator) void {
        self.vertices.deinit(allocator);
        self.subpaths.deinit(allocator);
    }

    pub fn of(self: *const Polylines, span: Span) []const Vertex {
        return self.vertices.items[span.start..span.end];
    }
};

/// The flattening of a path traced in the space a transform `t` maps to the
/// canvas: the tolerance in that space that keeps the canvas's to the
/// default.
pub fn flatteningUnder(t: Transform) Flattening {
    const scale = maxScale(t);
    const default: Flattening = .{};
    if (!(scale > 0) or !std.math.isFinite(scale)) return default;
    return .{ .tolerance = default.tolerance / scale };
}

/// The largest factor by which `t` stretches a length: its larger singular
/// value.
fn maxScale(t: Transform) f64 {
    const sum = (t.a * t.a + t.b * t.b + t.c * t.c + t.d * t.d) / 2;
    const half_difference = (t.a * t.a + t.b * t.b - t.c * t.c - t.d * t.d) / 2;
    const cross = t.a * t.c + t.b * t.d;
    return @sqrt(sum + @sqrt(half_difference * half_difference + cross * cross));
}

/// `commands` as polylines, every curve and arc flattened.
pub fn flatten(allocator: Allocator, commands: []const Command, flattening: Flattening) Allocator.Error!Polylines {
    var out: Polylines = .{};
    errdefer out.deinit(allocator);
    var current: ?Polylines.Span = null;
    for (commands) |command| {
        switch (command) {
            .move => |p| {
                if (current) |span| try out.subpaths.append(allocator, .{ .start = span.start, .end = out.vertices.items.len, .closed = span.closed });
                current = .{ .start = out.vertices.items.len, .end = 0, .closed = false };
                try out.vertices.append(allocator, .{ .point = p });
            },
            .line => |p| try out.vertices.append(allocator, .{ .point = p }),
            .quad => |q| {
                const p0 = out.vertices.items[out.vertices.items.len - 1].point;
                // Wang's formula: n = sqrt(d(d - 1) / 8 * L / tolerance), L the
                // largest second difference of the control points.
                const l = std.math.hypot(p0.x - 2 * q[0].x + q[1].x, p0.y - 2 * q[0].y + q[1].y);
                const n = Flattening.pieces(@sqrt(0.25 * l / flattening.tolerance));
                try out.vertices.ensureUnusedCapacity(allocator, n);
                for (1..n + 1) |i| {
                    const t = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n));
                    const u = 1 - t;
                    out.vertices.appendAssumeCapacity(.{
                        .point = .{ .x = u * u * p0.x + 2 * u * t * q[0].x + t * t * q[1].x, .y = u * u * p0.y + 2 * u * t * q[0].y + t * t * q[1].y },
                        .smooth = i < n,
                    });
                }
            },
            .cubic => |c| {
                const p0 = out.vertices.items[out.vertices.items.len - 1].point;
                const l = @max(
                    std.math.hypot(p0.x - 2 * c[0].x + c[1].x, p0.y - 2 * c[0].y + c[1].y),
                    std.math.hypot(c[0].x - 2 * c[1].x + c[2].x, c[0].y - 2 * c[1].y + c[2].y),
                );
                const n = Flattening.pieces(@sqrt(0.75 * l / flattening.tolerance));
                try out.vertices.ensureUnusedCapacity(allocator, n);
                for (1..n + 1) |i| {
                    const t = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n));
                    const u = 1 - t;
                    const k0 = u * u * u;
                    const k1 = 3 * u * u * t;
                    const k2 = 3 * u * t * t;
                    const k3 = t * t * t;
                    out.vertices.appendAssumeCapacity(.{
                        .point = .{
                            .x = k0 * p0.x + k1 * c[0].x + k2 * c[1].x + k3 * c[2].x,
                            .y = k0 * p0.y + k1 * c[0].y + k2 * c[1].y + k3 * c[2].y,
                        },
                        .smooth = i < n,
                    });
                }
            },
            .arc => |arc| {
                // The straight line from the previous point to the arc's
                // start, when they differ.
                const start = arc.startPoint();
                if (!start.eql(out.vertices.items[out.vertices.items.len - 1].point)) try out.vertices.append(allocator, .{ .point = start });
                // A chord of angle theta on a circle of radius r is at most
                // r (1 - cos(theta / 2)) from it.
                const radius = maxScale(arc.transform);
                const step = if (radius > flattening.tolerance) 2 * std.math.acos(1 - flattening.tolerance / radius) else std.math.pi / 2.0;
                const n = Flattening.pieces(@abs(arc.sweep) / step);
                try out.vertices.ensureUnusedCapacity(allocator, n);
                for (1..n + 1) |i| {
                    const angle = arc.start + arc.sweep * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n));
                    out.vertices.appendAssumeCapacity(.{ .point = arc.pointAt(angle), .smooth = i < n });
                }
            },
            .close => if (current) |*span| {
                span.closed = true;
            },
        }
    }
    if (current) |span| try out.subpaths.append(allocator, .{ .start = span.start, .end = out.vertices.items.len, .closed = span.closed });
    return out;
}

/// Whether `p` lies on the segment from `a` to `b`, to within a relative
/// 1e-9 of its coordinates (a point on the path is inside it). False when
/// the arithmetic is not finite.
fn onSegment(a: Point, b: Point, p: Point) bool {
    const epsilon = 1e-9 * @max(1, @max(@abs(p.x), @abs(p.y)));
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const length_squared = dx * dx + dy * dy;
    var t: f64 = 0;
    if (length_squared > 0) t = std.math.clamp(((p.x - a.x) * dx + (p.y - a.y) * dy) / length_squared, 0, 1);
    const distance = std.math.hypot(a.x + t * dx - p.x, a.y + t * dy - p.y);
    return distance <= epsilon;
}

/// The sign of which side of the line a -> b `p` is on: positive to the
/// left (in a y-down space: counterclockwise), computed so that a vertical
/// or horizontal edge with an infinite end (a path under a huge scale)
/// still answers.
fn side(a: Point, b: Point, p: Point) f64 {
    if (a.x == b.x) return std.math.sign(a.x - p.x) * std.math.sign(b.y - a.y);
    if (a.y == b.y) return std.math.sign(p.y - a.y) * std.math.sign(b.x - a.x);
    return (b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y);
}

/// The is point in path steps' step 2: whether `p` is inside the area of
/// `commands` (open subpaths implicitly closed) under `rule`; a point on
/// the path itself is inside.
pub fn contains(allocator: Allocator, commands: []const Command, p: Point, rule: FillRule) Allocator.Error!bool {
    var lines = try flatten(allocator, commands, .{});
    defer lines.deinit(allocator);
    var winding: i64 = 0;
    for (lines.subpaths.items) |span| {
        const vertices = lines.of(span);
        // "Subpaths with only one point are ignored."
        if (vertices.len < 2) continue;
        for (vertices, 0..) |vertex, i| {
            const a = vertex.point;
            const b = vertices[(i + 1) % vertices.len].point;
            if (onSegment(a, b, p)) return true;
            // The nonzero winding number: an edge crossing the half-line to
            // the right of p upwards counts +1, downwards -1.
            if (a.y <= p.y) {
                if (b.y > p.y and side(a, b, p) > 0) winding += 1;
            } else if (b.y <= p.y and side(a, b, p) < 0) {
                winding -= 1;
            }
        }
    }
    return switch (rule) {
        .nonzero => winding != 0,
        .evenodd => @mod(winding, 2) != 0,
    };
}

/// The line styles "trace a path" reads (CanvasPathDrawingStyles), in the
/// path's units.
pub const LineStyle = struct {
    width: f64 = 1,
    cap: enum { butt, round, square } = .butt,
    join: enum { round, bevel, miter } = .miter,
    miter_limit: f64 = 10,
    /// The dash list: empty, or an even number of non-negative finite
    /// numbers (setLineDash's guarantee).
    dash: []const f64 = &.{},
    dash_offset: f64 = 0,
};

/// The is point in stroke steps' step 2: whether `p` is inside the path
/// that tracing `commands` with `style` results in, under the nonzero
/// winding rule - the union of the areas a line of the style's width swept
/// along each subpath covers, with its caps and joins - a point on its edge
/// being inside. The trace itself (4.12.5.1.4):
/// 1-3. a copy of the path, its zero-length lines pruned, and subpaths with
///      no lines removed;
/// 4-5. joins at the inner points, and each closed subpath's closing line
///      and the join at its first point;
/// 6-8. the dash list cut into each subpath, from lineDashOffset;
/// 9. the area: the swept line, each point replaced by its cap and each
///    join by its join.
pub fn strokeContains(allocator: Allocator, commands: []const Command, p: Point, style: LineStyle, flattening: Flattening) Allocator.Error!bool {
    var lines = try flatten(allocator, commands, flattening);
    defer lines.deinit(allocator);
    var pruned: std.ArrayList(Vertex) = .empty;
    defer pruned.deinit(allocator);
    const half = style.width / 2;
    const tolerance = 1e-9 * @max(1, @max(@abs(p.x), @abs(p.y)));
    for (lines.subpaths.items) |span| {
        // 2. Prune all zero-length line segments.
        pruned.clearRetainingCapacity();
        for (lines.of(span)) |vertex| {
            if (pruned.items.len > 0 and pruned.items[pruned.items.len - 1].point.eql(vertex.point)) {
                // The vertex kept is a corner if either was.
                pruned.items[pruned.items.len - 1].smooth = pruned.items[pruned.items.len - 1].smooth and vertex.smooth;
                continue;
            }
            try pruned.append(allocator, vertex);
        }
        // 5. A closed subpath's closing line ends at its first point; a
        //    last point that is the first already closes it.
        if (span.closed and pruned.items.len > 1 and pruned.items[pruned.items.len - 1].point.eql(pruned.items[0].point)) _ = pruned.pop();
        // 3. Remove subpaths containing no lines.
        if (pruned.items.len < 2) continue;
        const closed = span.closed and pruned.items.len > 1;
        if (style.dash.len == 0) {
            if (polylineCovers(pruned.items, closed, p, half, style, tolerance)) return true;
        } else {
            if (try dashedCovers(allocator, pruned.items, closed, p, half, style, tolerance)) return true;
        }
    }
    return false;
}

fn sub(a: Point, b: Point) Point {
    return .{ .x = a.x - b.x, .y = a.y - b.y };
}

fn length(v: Point) f64 {
    return std.math.hypot(v.x, v.y);
}

/// Whether `p` is in the band a line of half-width `half` swept from `a` to
/// `b` covers, ends flat (a butt).
fn inSegmentBand(a: Point, b: Point, p: Point, half: f64, tolerance: f64) bool {
    const d = sub(b, a);
    const len = length(d);
    if (!(len > 0)) return false;
    const along = ((p.x - a.x) * d.x + (p.y - a.y) * d.y) / len;
    if (along < -tolerance or along > len + tolerance) return false;
    const across = @abs((p.x - a.x) * d.y - (p.y - a.y) * d.x) / len;
    return across <= half + tolerance;
}

/// Whether `p` is in the cap the style puts at `end`, the line leaving it in
/// the unit direction `outward`.
fn inCap(end: Point, outward: Point, p: Point, half: f64, style: LineStyle, tolerance: f64) bool {
    return switch (style.cap) {
        .butt => false,
        // "a semi-circle with the diameter equal to the line width".
        .round => length(sub(p, end)) <= half + tolerance,
        // "a rectangle with the length of the line width and the width of
        // half the line width, placed flat against the edge".
        .square => blk: {
            const along = (p.x - end.x) * outward.x + (p.y - end.y) * outward.y;
            const across = @abs((p.x - end.x) * outward.y - (p.y - end.y) * outward.x);
            break :blk along >= -tolerance and along <= half + tolerance and across <= half + tolerance;
        },
    };
}

/// Whether `p` is inside the triangle a, b, c (either orientation), its
/// edges included.
fn inTriangle(a: Point, b: Point, c: Point, p: Point, tolerance: f64) bool {
    const d1 = side(a, b, p);
    const d2 = side(b, c, p);
    const d3 = side(c, a, p);
    const negative = d1 < -tolerance or d2 < -tolerance or d3 < -tolerance;
    const positive = d1 > tolerance or d2 > tolerance or d3 > tolerance;
    return !(negative and positive);
}

/// Whether `p` is in the join at `at` between the line arriving in the unit
/// direction `in_direction` and the one leaving in `out_direction`.
fn inJoin(at: Point, in_direction: Point, out_direction: Point, p: Point, half: f64, style: LineStyle, smooth: bool, tolerance: f64) bool {
    // A vertex inside a flattened curve is no corner of the path: the bevel
    // triangle fills the sliver between its two pieces' bands, as the curve
    // does to within the flattening tolerance, and - unlike a disc - reaches
    // no further along the curve than the pieces themselves (a dash cut just
    // past such a vertex ends there).
    const join = if (smooth) .bevel else style.join;
    if (join == .round) return length(sub(p, at)) <= half + tolerance;
    // "the two corners found half the line width away from the join point,
    // one perpendicular to each line, each on the side furthest from the
    // other line": the outside of the turn.
    const turn = in_direction.x * out_direction.y - in_direction.y * out_direction.x;
    if (turn == 0) return false;
    const outward: f64 = if (turn > 0) -1 else 1;
    const n1: Point = .{ .x = -in_direction.y * outward, .y = in_direction.x * outward };
    const n2: Point = .{ .x = -out_direction.y * outward, .y = out_direction.x * outward };
    const corner1: Point = .{ .x = at.x + n1.x * half, .y = at.y + n1.y * half };
    const corner2: Point = .{ .x = at.x + n2.x * half, .y = at.y + n2.y * half };
    // "A triangle connecting these two opposite corners with a straight
    // line, with the third point of the triangle being the join point, must
    // be added at all joins."
    if (inTriangle(at, corner1, corner2, p, tolerance)) return true;
    if (join == .bevel) return false;
    // "miter": the second triangle, out to where the outside edges meet,
    // unless the miter length exceeds miterLimit times half the width.
    const cos_theta = std.math.clamp(-(in_direction.x * out_direction.x + in_direction.y * out_direction.y), -1, 1);
    // theta: the angle between the two lines at the join.
    const sin_half = @sqrt((1 - cos_theta) / 2);
    if (sin_half == 0) return false;
    const miter_ratio = 1 / sin_half;
    if (miter_ratio > style.miter_limit) return false;
    const bisector = sub(n1, .{ .x = -n2.x, .y = -n2.y });
    const bisector_length = length(bisector);
    if (!(bisector_length > 0)) return false;
    const tip: Point = .{ .x = at.x + bisector.x / bisector_length * half * miter_ratio, .y = at.y + bisector.y / bisector_length * half * miter_ratio };
    return inTriangle(corner1, tip, corner2, p, tolerance);
}

fn direction(a: Point, b: Point) Point {
    const d = sub(b, a);
    const len = length(d);
    return .{ .x = d.x / len, .y = d.y / len };
}

/// Step 9 for one undashed polyline of at least two distinct points.
fn polylineCovers(vertices: []const Vertex, closed: bool, p: Point, half: f64, style: LineStyle, tolerance: f64) bool {
    const count = vertices.len;
    const segments = if (closed) count else count - 1;
    for (0..segments) |i| {
        if (inSegmentBand(vertices[i].point, vertices[(i + 1) % count].point, p, half, tolerance)) return true;
    }
    // Joins: at every inner point, and - closed - at the first point too.
    for (0..count) |i| {
        if (!closed and (i == 0 or i == count - 1)) continue;
        const before = vertices[(i + count - 1) % count].point;
        const at = vertices[i].point;
        const after = vertices[(i + 1) % count].point;
        if (inJoin(at, direction(before, at), direction(at, after), p, half, style, vertices[i].smooth, tolerance)) return true;
    }
    if (closed) return false;
    // Caps at the two ends.
    if (inCap(vertices[0].point, direction(vertices[1].point, vertices[0].point), p, half, style, tolerance)) return true;
    return inCap(vertices[count - 1].point, direction(vertices[count - 2].point, vertices[count - 1].point), p, half, style, tolerance);
}

/// Steps 6-9 for one polyline: the dash list cut into it from the offset,
/// each "on" piece a polyline with its own caps, and each zero-length "on"
/// dash a point with two caps "placed back-to-back ... in the direction of
/// the point's directionality".
fn dashedCovers(allocator: Allocator, vertices: []const Vertex, closed: bool, p: Point, half: f64, style: LineStyle, tolerance: f64) Allocator.Error!bool {
    // 7. pattern width: the dash list's sum.
    var pattern_width: f64 = 0;
    for (style.dash) |entry| pattern_width += entry;
    const count = vertices.len;
    const segments = if (closed) count else count - 1;
    // A pattern with no length dashes nothing: every "on" dash is the whole
    // line (the browsers ignore an all-zero list).
    if (!(pattern_width > 0)) return polylineCovers(vertices, closed, p, half, style, tolerance);
    // 8.1. subpath width: the length of all the lines.
    var subpath_width: f64 = 0;
    for (0..segments) |i| subpath_width += length(sub(vertices[(i + 1) % count].point, vertices[i].point));
    // 8.2-8.3. The offset, wrapped into [0, pattern width].
    var offset = @rem(style.dash_offset, pattern_width);
    if (offset < 0) offset += pattern_width;
    var piece: std.ArrayList(Vertex) = .empty;
    defer piece.deinit(allocator);
    // 8.5-8.22: walk the pattern from 0 - offset.
    var position = -offset;
    var index: usize = 0;
    // Every two entries advance the position by at least one positive
    // entry per cycle of the list; a cap on the dashes looked at keeps a
    // pattern far finer than the path bounded.
    var dashes: usize = 0;
    while (position <= subpath_width and dashes < max_dashes) : (dashes += 1) {
        const on_length = style.dash[index];
        const on_start = position;
        const on_end = position + on_length;
        index = (index + 1) % style.dash.len;
        const off_length = style.dash[index];
        index = (index + 1) % style.dash.len;
        position = on_end + off_length;
        if (on_end < 0) continue;
        if (on_length == 0) {
            // A point, capped both ways in the line's direction there.
            const at = pointAlong(vertices, closed, on_start);
            if (inCap(at.point, at.direction, p, half, style, tolerance)) return true;
            if (inCap(at.point, .{ .x = -at.direction.x, .y = -at.direction.y }, p, half, style, tolerance)) return true;
            continue;
        }
        // The dash, clipped to the subpath, as a polyline of its own.
        try dashPiece(allocator, vertices, closed, @max(on_start, 0), @min(on_end, subpath_width), &piece);
        if (piece.items.len >= 2 and polylineCovers(piece.items, false, p, half, style, tolerance)) return true;
    }
    return false;
}

/// The most dashes one subpath's hit test looks at.
const max_dashes: usize = 1 << 20;

const Along = struct { point: Point, direction: Point };

/// The point at `distance` along the polyline (and its closing line when
/// closed), with the direction of the line it is on.
fn pointAlong(vertices: []const Vertex, closed: bool, distance: f64) Along {
    const count = vertices.len;
    const segments = if (closed) count else count - 1;
    var travelled: f64 = 0;
    var last: Along = undefined;
    for (0..segments) |i| {
        const a = vertices[i].point;
        const b = vertices[(i + 1) % count].point;
        const len = length(sub(b, a));
        const dir = direction(a, b);
        last = .{ .point = b, .direction = dir };
        if (distance <= travelled + len) {
            const t = @max(distance - travelled, 0);
            return .{ .point = .{ .x = a.x + dir.x * t, .y = a.y + dir.y * t }, .direction = dir };
        }
        travelled += len;
    }
    return last;
}

/// The part of the polyline from `from` to `to` along it, into `out`; its
/// inner vertices keep their kind (a corner joins, a curve's does not).
fn dashPiece(allocator: Allocator, vertices: []const Vertex, closed: bool, from: f64, to: f64, out: *std.ArrayList(Vertex)) Allocator.Error!void {
    out.clearRetainingCapacity();
    const count = vertices.len;
    const segments = if (closed) count else count - 1;
    var travelled: f64 = 0;
    for (0..segments) |i| {
        const a = vertices[i].point;
        const b = vertices[(i + 1) % count].point;
        const len = length(sub(b, a));
        const segment_start = travelled;
        const segment_end = travelled + len;
        travelled = segment_end;
        if (segment_end < from or segment_start > to) continue;
        const dir = direction(a, b);
        if (out.items.len == 0) {
            const t = @max(from - segment_start, 0);
            try out.append(allocator, .{ .point = .{ .x = a.x + dir.x * t, .y = a.y + dir.y * t } });
        }
        if (to <= segment_end) {
            const t = to - segment_start;
            const end: Point = .{ .x = a.x + dir.x * t, .y = a.y + dir.y * t };
            if (!end.eql(out.items[out.items.len - 1].point)) try out.append(allocator, .{ .point = end });
            return;
        }
        const next = vertices[(i + 1) % count];
        if (!next.point.eql(out.items[out.items.len - 1].point)) try out.append(allocator, next);
    }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

fn expectCommands(want: []const Command, got: []const Command) !void {
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqual(w, g);
}

fn expectPoint(want: Point, got: Point) !void {
    try testing.expectApproxEqAbs(want.x, got.x, 1e-9);
    try testing.expectApproxEqAbs(want.y, got.y, 1e-9);
}

test "Transform composes as CanvasTransform's methods do" {
    const t = Transform.identity.scale(2, 3).rotate(std.math.pi / 2.0).translate(1, -1);
    try testing.expectApproxEqAbs(@as(f64, 0), t.a, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 3), t.b, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, -2), t.c, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0), t.d, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 2), t.e, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 3), t.f, 1e-12);
    // transform(): the current matrix times the argument.
    const m = (Transform{ .a = 1, .b = 3, .c = 2, .d = 4, .e = 5, .f = 6 }).multiply(.{ .e = 10, .f = 20 });
    try testing.expectEqual(Transform{ .a = 1, .b = 3, .c = 2, .d = 4, .e = 55, .f = 116 }, m);
    // An overflowing scale keeps the zero elements zero.
    var big = Transform.identity;
    for (0..11) |_| big = big.scale(1e30, 1);
    try testing.expectEqual(Transform{ .a = std.math.inf(f64) }, big);
    // The inverse undoes the matrix; a singular one has none.
    const inverse = t.invert().?;
    try expectPoint(.{ .x = 7, .y = -2 }, inverse.apply(t.apply(.{ .x = 7, .y = -2 })));
    try testing.expect(Transform.identity.scale(0, 1).invert() == null);
}

test "moveTo, lineTo and closePath build subpaths with the matrix applied" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path, .transform = Transform.identity.translate(10, 0) };
    // closePath on an empty path does nothing; lineTo on one starts a
    // subpath at its point.
    try builder.closePath();
    try testing.expect(!path.hasSubpaths());
    try builder.lineTo(0, 0);
    try builder.lineTo(5, 0);
    try builder.lineTo(NaN, 1);
    try builder.closePath();
    try expectCommands(&.{
        .{ .move = .{ .x = 10, .y = 0 } }, .{ .line = .{ .x = 15, .y = 0 } }, .close, .{ .move = .{ .x = 10, .y = 0 } },
    }, path.commands.items);
    // A run of moveTo calls keeps one point-only subpath.
    try builder.moveTo(1, 1);
    try builder.moveTo(2, 2);
    try testing.expectEqual(@as(usize, 4), path.commands.items.len);
    try expectPoint(.{ .x = 12, .y = 2 }, path.lastPoint().?);
    path.clear();
    try testing.expect(path.lastPoint() == null);
}

const NaN = std.math.nan(f64);

test "the curves ensure a subpath at their first control point" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    try builder.quadraticCurveTo(1, 2, 3, 4);
    try builder.bezierCurveTo(5, 6, 7, 8, 9, 10);
    try builder.bezierCurveTo(5, 6, 7, 8, 9, std.math.inf(f64));
    try expectCommands(&.{
        .{ .move = .{ .x = 1, .y = 2 } },
        .{ .quad = .{ .{ .x = 1, .y = 2 }, .{ .x = 3, .y = 4 } } },
        .{ .cubic = .{ .{ .x = 5, .y = 6 }, .{ .x = 7, .y = 8 }, .{ .x = 9, .y = 10 } } },
    }, path.commands.items);
}

test "rect adds a closed subpath and starts a new one at its corner" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path, .transform = Transform.identity.scale(2, 2) };
    try builder.rect(1, 1, 2, -1);
    try expectCommands(&.{
        .{ .move = .{ .x = 2, .y = 2 } }, .{ .line = .{ .x = 6, .y = 2 } }, .{ .line = .{ .x = 6, .y = 0 } },
        .{ .line = .{ .x = 2, .y = 0 } }, .close,                           .{ .move = .{ .x = 2, .y = 2 } },
    }, path.commands.items);
}

test "the ellipse's sweep follows the angles and the direction" {
    const two_pi = 2 * std.math.pi;
    try testing.expectEqual(two_pi, sweepOf(0, two_pi, false));
    try testing.expectEqual(two_pi, sweepOf(1, 10, false));
    try testing.expectEqual(-two_pi, sweepOf(0, -two_pi, true));
    // Clockwise from 0 to -pi/2 is three quarters of a turn.
    try testing.expectApproxEqAbs(1.5 * std.math.pi, sweepOf(0, -std.math.pi / 2.0, false), 1e-12);
    // Counterclockwise from 0 to pi/2: three quarters the other way.
    try testing.expectApproxEqAbs(-1.5 * std.math.pi, sweepOf(0, std.math.pi / 2.0, true), 1e-12);
    // Equal angles: no arc.
    try testing.expectEqual(@as(f64, 0), sweepOf(1, 1, false));
    try testing.expectEqual(@as(f64, 0), sweepOf(1, 1, true));
    // A whole turn the other way: the whole circumference, as the browsers
    // draw it.
    try testing.expectEqual(two_pi, sweepOf(two_pi, 0, false));
    try testing.expectEqual(-two_pi, sweepOf(0, two_pi, true));
    // Clockwise from 1 back to 0.5: all but half a radian.
    try testing.expectApproxEqAbs(two_pi - 0.5, sweepOf(1, 0.5, false), 1e-12);
}

test "arc joins the last point to its start and records the ellipse exactly" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    try testing.expectError(error.IndexSizeError, builder.arc(0, 0, -1, 0, 1, false));
    try builder.arc(NaN, 0, -1, 0, 1, false);
    try testing.expect(!path.hasSubpaths());
    // An arc on an empty path begins a subpath at its start point.
    try builder.arc(10, 10, 5, 0, std.math.pi / 2.0, false);
    try expectPoint(.{ .x = 15, .y = 10 }, path.commands.items[0].move);
    try expectPoint(.{ .x = 10, .y = 15 }, path.lastPoint().?);
    // A second one draws a line from there to its start.
    try builder.ellipse(0, 0, 2, 1, std.math.pi / 2.0, 0, std.math.pi, false);
    try expectPoint(.{ .x = 0, .y = 2 }, path.commands.items[2].line);
    try expectPoint(.{ .x = 0, .y = -2 }, path.lastPoint().?);
    try testing.expectError(error.IndexSizeError, builder.ellipse(0, 0, 1, -1, 0, 0, 1, false));
}

test "arcTo: the tangent points of a right angle, the degenerate cases, and its errors" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    try builder.moveTo(0, 0);
    // A corner at (10, 0) turning down to (10, 10), radius 5: a line to
    // (5, 0), then a quarter arc centered at (5, 5) to (10, 5).
    try builder.arcTo(10, 0, 10, 10, 5);
    try expectPoint(.{ .x = 5, .y = 0 }, path.commands.items[1].line);
    const quarter = path.commands.items[2].arc;
    try expectPoint(.{ .x = 5, .y = 0 }, quarter.startPoint());
    try expectPoint(.{ .x = 10, .y = 5 }, quarter.endPoint());
    try testing.expectApproxEqAbs(std.math.pi / 2.0, quarter.sweep, 1e-12);
    // Collinear points and a zero radius: a straight line to (x1, y1).
    try builder.arcTo(20, 5, 30, 5, 3);
    try expectPoint(.{ .x = 20, .y = 5 }, path.commands.items[3].line);
    try builder.arcTo(25, 0, 30, 5, 0);
    try expectPoint(.{ .x = 25, .y = 0 }, path.lastPoint().?);
    // The radius is checked after the subpath is ensured.
    var empty: Path = .{};
    defer empty.deinit(allocator);
    const other: Builder = .{ .allocator = allocator, .path = &empty };
    try testing.expectError(error.IndexSizeError, other.arcTo(1, 1, 2, 2, -1));
    try expectPoint(.{ .x = 1, .y = 1 }, empty.commands.items[0].move);
}

test "roundRect: radii lists, their checks, scaling and flipping" {
    var out: [4]Point = undefined;
    try testing.expectError(error.RangeError, roundRectRadii(&.{}, &out));
    try testing.expectError(error.RangeError, roundRectRadii(&.{ .{ .number = 1 }, .{ .number = 1 }, .{ .number = 1 }, .{ .number = 1 }, .{ .number = 1 } }, &out));
    try testing.expectError(error.RangeError, roundRectRadii(&.{.{ .number = -1 }}, &out));
    try testing.expectError(error.RangeError, roundRectRadii(&.{.{ .point = .{ .x = 1, .y = -1 } }}, &out));
    // A non-finite radius returns before a later negative one throws.
    try testing.expectEqual(@as(?usize, null), try roundRectRadii(&.{ .{ .number = NaN }, .{ .number = -1 } }, &out));
    try testing.expectEqual(@as(?usize, 2), try roundRectRadii(&.{ .{ .number = 3 }, .{ .point = .{ .x = 1, .y = 2 } } }, &out));
    try expectPoint(.{ .x = 3, .y = 3 }, out[0]);

    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    // Radii of 30 on a 40 x 40 square overlap: scaled by 40 / 60.
    try builder.roundRect(0, 0, 40, 40, &.{.{ .x = 30, .y = 30 }});
    try expectPoint(.{ .x = 20, .y = 0 }, path.commands.items[0].move);
    try expectPoint(.{ .x = 20, .y = 0 }, path.commands.items[1].line);
    try expectPoint(.{ .x = 40, .y = 20 }, path.commands.items[2].arc.endPoint());
    try testing.expectEqual(Command.close, path.commands.items[path.commands.items.len - 2]);
    try expectPoint(.{ .x = 0, .y = 0 }, path.lastPoint().?);
    // A negative width flips the shape about x: it starts at (x - r, y)
    // and its first corner arc ends at (x + w, y + r).
    path.clear();
    try builder.roundRect(100, 0, -50, 20, &.{.{ .x = 5, .y = 5 }});
    try expectPoint(.{ .x = 95, .y = 0 }, path.commands.items[0].move);
    try expectPoint(.{ .x = 55, .y = 0 }, path.commands.items[1].line);
    try expectPoint(.{ .x = 50, .y = 5 }, path.commands.items[2].arc.endPoint());
    // Zero radii draw a plain rectangle: no arcs.
    path.clear();
    try builder.roundRect(0, 0, 10, 10, &.{.{ .x = 0, .y = 0 }});
    for (path.commands.items) |command| try testing.expect(command != .arc);
}

test "Path2D from path data: the prefix before the first error, then a subpath at its last point" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    try buildFromPathData(allocator, &path, "M 10 10 h 20 v 20 z L 5 5 Q 0 0 1 1 T 4 4 nonsense");
    try expectCommands(&.{
        .{ .move = .{ .x = 10, .y = 10 } },
        .{ .line = .{ .x = 30, .y = 10 } },
        .{ .line = .{ .x = 30, .y = 30 } },
        .close,
        .{ .move = .{ .x = 10, .y = 10 } },
        .{ .line = .{ .x = 5, .y = 5 } },
        .{ .quad = .{ .{ .x = 0, .y = 0 }, .{ .x = 1, .y = 1 } } },
        // T reflects Q's control point (0, 0) about (1, 1).
        .{ .quad = .{ .{ .x = 2, .y = 2 }, .{ .x = 4, .y = 4 } } },
        // Step 7: a new subpath at the last point.
        .{ .move = .{ .x = 4, .y = 4 } },
    }, path.commands.items);
    // Nothing valid: nothing added.
    var empty: Path = .{};
    defer empty.deinit(allocator);
    try buildFromPathData(allocator, &empty, "L 1 1");
    try testing.expect(!empty.hasSubpaths());
}

test "Path2D from path data: an elliptical arc reaches its endpoint" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    // A half circle of radius 5 from (0, 0) to (10, 0), sweeping clockwise
    // (through (5, -5) in a y-down space: the sweep flag's positive angle).
    try buildFromPathData(allocator, &path, "M 0 0 A 5 5 0 0 1 10 0");
    const half = path.commands.items[1].arc;
    try expectPoint(.{ .x = 0, .y = 0 }, half.startPoint());
    try expectPoint(.{ .x = 10, .y = 0 }, half.endPoint());
    try expectPoint(.{ .x = 5, .y = -5 }, half.pointAt(half.start + half.sweep / 2));
    // Radii too small to reach are scaled up; zero radii are a line;
    // identical endpoints add nothing.
    path.clear();
    try buildFromPathData(allocator, &path, "M 0 0 A 1 1 0 0 0 10 0 A 0 3 0 0 0 20 0 A 3 3 0 0 0 20 0");
    try expectPoint(.{ .x = 10, .y = 0 }, path.commands.items[1].arc.endPoint());
    try testing.expectEqual(Command{ .line = .{ .x = 20, .y = 0 } }, path.commands.items[2]);
    try testing.expectEqual(@as(usize, 4), path.commands.items.len);
}

test "appendTransformed maps arcs by composing their matrices" {
    const allocator = testing.allocator;
    var source: Path = .{};
    defer source.deinit(allocator);
    try (Builder{ .allocator = allocator, .path = &source }).arc(0, 0, 1, 0, std.math.pi, false);
    var target: Path = .{};
    defer target.deinit(allocator);
    try target.appendTransformed(allocator, source.commands.items, Transform.identity.translate(5, 0).scale(2, 2));
    try expectPoint(.{ .x = 7, .y = 0 }, target.commands.items[0].move);
    try expectPoint(.{ .x = 3, .y = 0 }, target.lastPoint().?);
}

test "invert: a huge scale still inverts; a singular matrix does not" {
    const huge = Transform.identity.scale(std.math.floatMax(f64), std.math.floatMax(f64));
    const inverse = huge.invert().?;
    try testing.expect(inverse.a > 0 and inverse.d > 0);
    try expectPoint(.{ .x = 0, .y = 0 }, inverse.apply(.{ .x = 0, .y = 0 }));
    try testing.expect((Transform{ .a = 1, .b = 2, .c = 2, .d = 4 }).invert() == null);
}

test "contains: winding rules, implicit closing, edges inside, infinite edges" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    try builder.rect(0, 0, 100, 100);
    try builder.rect(25, 25, 50, 50);
    try testing.expect(try contains(allocator, path.commands.items, .{ .x = 50, .y = 50 }, .nonzero));
    try testing.expect(!try contains(allocator, path.commands.items, .{ .x = 50, .y = 50 }, .evenodd));
    try testing.expect(try contains(allocator, path.commands.items, .{ .x = 100, .y = 50 }, .evenodd));
    try testing.expect(!try contains(allocator, path.commands.items, .{ .x = 100.01, .y = 50 }, .nonzero));
    // A rectangle whose corners overflowed to infinity still holds its
    // center.
    path.clear();
    try (Builder{ .allocator = allocator, .path = &path, .transform = Transform.identity.scale(std.math.floatMax(f64), std.math.floatMax(f64)) }).rect(-10, -10, 20, 20);
    try testing.expect(try contains(allocator, path.commands.items, .{ .x = 0, .y = 0 }, .nonzero));
}

test "strokeContains: width, caps, joins, the miter limit and dashes" {
    const allocator = testing.allocator;
    var path: Path = .{};
    defer path.deinit(allocator);
    const builder: Builder = .{ .allocator = allocator, .path = &path };
    try builder.moveTo(0, 10);
    try builder.lineTo(40, 10);
    try builder.lineTo(40, 50);
    const items = path.commands.items;
    const style: LineStyle = .{ .width = 10 };
    try testing.expect(try strokeContains(allocator, items, .{ .x = 20, .y = 14 }, style, .{}));
    try testing.expect(!try strokeContains(allocator, items, .{ .x = 20, .y = 16 }, style, .{}));
    // The miter's corner, cut off by a bevel or a low limit.
    try testing.expect(try strokeContains(allocator, items, .{ .x = 44, .y = 6 }, style, .{}));
    try testing.expect(!try strokeContains(allocator, items, .{ .x = 44, .y = 6 }, .{ .width = 10, .join = .bevel }, .{}));
    try testing.expect(!try strokeContains(allocator, items, .{ .x = 44, .y = 6 }, .{ .width = 10, .miter_limit = 1 }, .{}));
    // Caps at the start: none for butt, a square past it, a disc.
    try testing.expect(!try strokeContains(allocator, items, .{ .x = -2, .y = 10 }, style, .{}));
    try testing.expect(try strokeContains(allocator, items, .{ .x = -4, .y = 14 }, .{ .width = 10, .cap = .square }, .{}));
    try testing.expect(!try strokeContains(allocator, items, .{ .x = -4, .y = 14 }, .{ .width = 10, .cap = .round }, .{}));
    try testing.expect(try strokeContains(allocator, items, .{ .x = -3, .y = 12 }, .{ .width = 10, .cap = .round }, .{}));
    // Dashes [10, 10]: on from 0 to 10, off to 20, on from 20.
    const dashed: LineStyle = .{ .width = 2, .dash = &.{ 10, 10 } };
    try testing.expect(try strokeContains(allocator, items, .{ .x = 5, .y = 10 }, dashed, .{}));
    try testing.expect(!try strokeContains(allocator, items, .{ .x = 15, .y = 10 }, dashed, .{}));
    try testing.expect(try strokeContains(allocator, items, .{ .x = 25, .y = 10 }, dashed, .{}));
    // The offset shifts the pattern: 5 into it, (5, 10) falls in the gap.
    try testing.expect(!try strokeContains(allocator, items, .{ .x = 7, .y = 10 }, .{ .width = 2, .dash = &.{ 10, 10 }, .dash_offset = 5 }, .{}));
}
