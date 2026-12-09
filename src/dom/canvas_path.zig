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
    /// 0) or not finite.
    pub fn invert(self: Transform) ?Transform {
        const determinant = self.a * self.d - self.b * self.c;
        if (determinant == 0 or !std.math.isFinite(determinant) or !self.isFiniteMatrix()) return null;
        const inverse: Transform = .{
            .a = self.d / determinant,
            .b = -self.b / determinant,
            .c = -self.c / determinant,
            .d = self.a / determinant,
            .e = (self.c * self.f - self.d * self.e) / determinant,
            .f = (self.b * self.e - self.a * self.f) / determinant,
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
/// clockwise otherwise" - never more than 2pi, and none when the two points
/// are the same.
pub fn sweepOf(start_angle: f64, end_angle: f64, counterclockwise: bool) f64 {
    const two_pi = 2 * std.math.pi;
    if (!counterclockwise and end_angle - start_angle >= two_pi) return two_pi;
    if (counterclockwise and start_angle - end_angle >= two_pi) return -two_pi;
    const turn = @mod(end_angle - start_angle, two_pi);
    if (!counterclockwise) return turn;
    return if (turn == 0) 0 else turn - two_pi;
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
    // The same point both ends, short of a full turn: no arc.
    try testing.expectEqual(@as(f64, 0), sweepOf(1, 1, false));
    try testing.expectEqual(@as(f64, 0), sweepOf(1, 1, true));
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
