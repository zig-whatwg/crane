//! The values an <animate> or <animateTransform> gives an SVG attribute
//! whose SVG DOM type is not a string, an enumeration or a boolean (SVG
//! Animations 2 2.17's table; dom.smil.attribute_types): numbers, integers,
//! lengths, angles, the number, length and point lists, rects, the
//! number-optional-number and integer-optional-integer pairs,
//! preserveAspectRatio and transform lists - parsed with the attribute's own
//! grammar (dom.svg_values), combined by SMIL Animation 3.2.2-3.3.6's
//! animation function (dom.smil.animation_function), and written back as
//! attribute text that the SVG DOM's animVal reads (dom.svg_reflection,
//! dom.svg_lists).
//!
//! Each type's arithmetic is the browsers' (Blink's CalculateAnimatedValue
//! of each SVG property type, LGPL: read, not copied; WebKit's
//! SVGAnimation*Function; Gecko's SVG*SMILType):
//! - numbers interpolate linearly; an integer is rounded half away from zero
//!   when written (Blink SVGInteger: roundf; Gecko SVGIntegerSMILType:
//!   NS_lround; WebKit SVGAnimationIntegerFunction: roundf);
//! - a length interpolates in user units, through the target's length
//!   context (dom.svg_lengths: its viewport and font size, the attribute's
//!   direction), and is written in the "from" value's unit before the
//!   middle and the "to" value's from it on; an addition is made in user
//!   units too, written in the animation's unit (Blink
//!   SVGLength::CalculateAnimatedValue: ComputeAnimatedNumber over
//!   Value(length_context), "unit_determining_length = (percentage < 0.5)
//!   ? from_length : to_length", "result += Value(length_context)");
//! - a list or a point list animates item by item when the two lists have
//!   the same number of items, else discretely, the first at the first half
//!   and the second at the second (Blink SVGListPropertyHelper::
//!   AdjustFromToListValues); an addition of lists of different lengths
//!   adds nothing (Blink SVGNumberList::Add);
//! - pairs, rects and angles component by component; an orient keyword
//!   (auto, auto-start-reverse) animates discretely;
//! - preserveAspectRatio has no addition and animates discretely (SVG
//!   Animations 2 2.17, "Additive? no").
//! The paced calculation mode (2.8) reads the distance between values: for
//! a number, an integer, an angle or a length, their difference (a length's
//! in user units); the lists, pairs, rects and points define none, and
//! animate as linear then (Blink: their CalculateDistance returns -1).
//!
//! Lane svgtyped1, batch D, #96.
const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const attribute_types = @import("smil/attribute_types.zig");
const af = @import("smil/animation_function.zig");
const values = @import("svg_values.zig");
const lengths = @import("svg_lengths.zig");

const Allocator = std.mem.Allocator;
const LengthUnit = values.LengthUnit;

/// What a length value resolves against: the target element (its
/// viewport and font size) and the attribute's directionality. No element:
/// a detached length's bases (100 and 16px, dom.svg_lengths).
pub const Context = struct {
    element: ?*runtime.Instance = null,
    direction: lengths.Direction = .other,

    fn lengthContext(self: Context) lengths.Context {
        return .{ .element = self.element, .direction = self.direction };
    }
};

/// The arithmetic a typed value has.
const Shape = enum {
    number,
    integer,
    length,
    number_list,
    length_list,
    points,
    rect,
    number_pair,
    integer_pair,
    angle,
    /// <animateTransform>'s arguments, normalized to the type's full count.
    transform,

    fn isLength(self: Shape) bool {
        return self == .length or self == .length_list;
    }

    /// Whether two values of this shape with different counts cannot be
    /// combined (the lists; every other shape has a fixed count).
    fn isList(self: Shape) bool {
        return switch (self) {
            .number_list, .length_list, .points => true,
            else => false,
        };
    }
};

/// A typed value as its components - a number, each list item, a point's x
/// and y, a rect's x, y, width and height, an angle in degrees, a length's
/// factor in its unit - with each length component's unit. `owned`: the
/// slices are this value's to free; a borrowed view (retain) is not.
const Value = struct {
    nums: []f64,
    units: []LengthUnit = &.{},
    owned: bool = true,

    fn borrowed(self: Value) Value {
        return .{ .nums = self.nums, .units = self.units, .owned = false };
    }
};

/// effectValue's operations (dom.smil.animation_function) over `Value`s of
/// one shape: results OWNED, inputs borrowed.
const Ops = struct {
    allocator: Allocator,
    shape: Shape,
    context: Context,

    fn make(self: Ops, count: usize, like: Value) !Value {
        const nums = try self.allocator.alloc(f64, count);
        errdefer self.allocator.free(nums);
        const units: []LengthUnit = if (self.shape.isLength()) blk: {
            const u = try self.allocator.alloc(LengthUnit, count);
            @memcpy(u, like.units[0..count]);
            break :blk u;
        } else &.{};
        return .{ .nums = nums, .units = units };
    }

    /// `v`'s component `i` in user units (a length's), or as it is.
    fn user(self: Ops, v: Value, i: usize) f64 {
        if (!self.shape.isLength()) return v.nums[i];
        return lengths.toUserUnits64(.{ .value = values.clampToFloat(v.nums[i]), .unit = v.units[i] }, self.context.lengthContext());
    }

    /// `user_units` expressed in `out`'s unit at `i` (a length's), or as
    /// it is.
    fn store(self: Ops, out: Value, i: usize, user_units: f64) void {
        out.nums[i] = if (self.shape.isLength()) lengths.fromUserUnits(user_units, out.units[i], self.context.lengthContext()) else user_units;
    }

    /// Whether `a` and `b` combine component by component.
    fn compatible(_: Ops, a: Value, b: Value) bool {
        return a.nums.len == b.nums.len;
    }

    /// Blink SVGLength::CalculateAnimatedValue: both values in user units,
    /// the result expressed in the "from" value's unit before the
    /// segment's middle and the "to" value's from it on.
    pub fn interpolate(self: Ops, a: Value, b: Value, t: f64) !Value {
        // Lists of different lengths: discretely, by halves.
        if (!self.compatible(a, b)) return if (t < 0.5) a.borrowed() else b.borrowed();
        const out = try self.make(b.nums.len, if (t < 0.5) a else b);
        for (0..out.nums.len) |i| {
            const from = self.user(a, i);
            self.store(out, i, from + (self.user(b, i) - from) * t);
        }
        return out;
    }

    /// underlying + value in user units, in `value`'s units (Blink
    /// SVGLength::CalculateAnimatedValue: "result += Value(length_context)"
    /// for an additive animation).
    pub fn add(self: Ops, underlying: Value, value: Value) !Value {
        if (!self.compatible(underlying, value)) return value.borrowed();
        const out = try self.make(value.nums.len, value);
        for (0..out.nums.len) |i| self.store(out, i, self.user(underlying, i) + self.user(value, i));
        return out;
    }

    /// value + last * count in user units, in `value`'s units.
    pub fn accumulate(self: Ops, value: Value, last: Value, count: u32) !Value {
        if (!self.compatible(value, last)) return value.borrowed();
        const out = try self.make(value.nums.len, value);
        const times: f64 = @floatFromInt(count);
        for (0..out.nums.len) |i| self.store(out, i, self.user(value, i) + self.user(last, i) * times);
        return out;
    }

    pub fn zero(self: Ops, like: Value) !Value {
        const out = try self.make(like.nums.len, like);
        @memset(out.nums, 0);
        return out;
    }

    pub fn retain(_: Ops, v: Value) Value {
        return v.borrowed();
    }

    pub fn release(self: Ops, v: Value) void {
        freeValue(self.allocator, v);
    }

    /// The paced distance from `a` to `b`, null where the type defines none.
    fn distance(self: Ops, a: Value, b: Value) ?f64 {
        return switch (self.shape) {
            .number, .integer, .angle => @abs(b.nums[0] - a.nums[0]),
            .length => @abs(self.user(b, 0) - self.user(a, 0)),
            // Blink's SVGTransformDistance::Distance: the square root of the
            // sum of the squared argument deltas.
            .transform => blk: {
                if (!self.compatible(a, b)) break :blk null;
                var sum: f64 = 0;
                for (a.nums, b.nums) |x, y| sum += (y - x) * (y - x);
                break :blk @sqrt(sum);
            },
            else => null,
        };
    }
};

fn numbers(allocator: Allocator, items: []const f32) !Value {
    const nums = try allocator.alloc(f64, items.len);
    for (nums, items) |*n, item| n.* = item;
    return .{ .nums = nums };
}

/// `text` as a value of `shape`, OWNED; null when it is not one (an illegal
/// value).
fn parse(allocator: Allocator, shape: Shape, text: []const u8) !?Value {
    switch (shape) {
        .number => {
            const n = values.parseNumber(text) orelse return null;
            return try numbers(allocator, &.{n});
        },
        .integer => {
            const n = values.parseInteger(text) orelse return null;
            return try numbers(allocator, &.{@floatFromInt(n)});
        },
        .angle => {
            const angle = values.parseAngle(text) orelse return null;
            return try numbers(allocator, &.{angle.inDegrees()});
        },
        .length => {
            const length = values.parseLength(text) orelse return null;
            const nums = try allocator.alloc(f64, 1);
            errdefer allocator.free(nums);
            const units = try allocator.alloc(LengthUnit, 1);
            nums[0] = length.value;
            units[0] = length.unit;
            return .{ .nums = nums, .units = units };
        },
        .number_list => {
            const items = (try values.parseList(f32, allocator, text, values.numberAt)) orelse return null;
            defer allocator.free(items);
            return try numbers(allocator, items);
        },
        .length_list => {
            const items = (try values.parseList(values.Length, allocator, text, values.lengthAt)) orelse return null;
            defer allocator.free(items);
            const nums = try allocator.alloc(f64, items.len);
            errdefer allocator.free(nums);
            const units = try allocator.alloc(LengthUnit, items.len);
            for (items, 0..) |item, i| {
                nums[i] = item.value;
                units[i] = item.unit;
            }
            return .{ .nums = nums, .units = units };
        },
        .points => {
            const points = (try values.parsePoints(allocator, text)) orelse return null;
            defer allocator.free(points);
            const nums = try allocator.alloc(f64, points.len * 2);
            for (points, 0..) |p, i| {
                nums[2 * i] = p.x;
                nums[2 * i + 1] = p.y;
            }
            return .{ .nums = nums };
        },
        // Four numbers: an animation value may be a negative delta (by="0 0
        // -100 -100"), which viewBox's own grammar refuses as a size (WPT
        // svg/animations/additive-type-by-animation.html passes in all
        // three browsers).
        .rect => {
            const items = (try values.parseList(f32, allocator, text, values.numberAt)) orelse return null;
            defer allocator.free(items);
            if (items.len != 4) return null;
            return try numbers(allocator, items);
        },
        // "<number> <number>?": one number stands for both (SVG 2
        // types.html, number-optional-number).
        .number_pair => {
            const pair = values.parseNumberOptionalNumber(text) orelse return null;
            return try numbers(allocator, &.{ pair.first, pair.second orelse pair.first });
        },
        .integer_pair => {
            const pair = values.parseIntegerOptionalInteger(text) orelse return null;
            return try numbers(allocator, &.{ @floatFromInt(pair.first), @floatFromInt(pair.second orelse pair.first) });
        },
        .transform => invariant.fail(@src(), "transform values take the animateTransform path"),
    }
}

/// The nearest integer, halves away from zero, within i32's range.
fn rounded(value: f64) i32 {
    const r = @round(value);
    if (!(r == r)) return 0;
    return @intFromFloat(std.math.clamp(r, @as(f64, std.math.minInt(i32)), @as(f64, std.math.maxInt(i32))));
}

fn float(value: f64) f32 {
    return values.clampToFloat(value);
}

/// `v`'s attribute text (dom.svg_values' serializers), OWNED.
fn serialize(allocator: Allocator, shape: Shape, v: Value) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    switch (shape) {
        .number, .angle => try values.appendNumber(&out, allocator, float(v.nums[0])),
        .integer => try values.appendInteger(&out, allocator, rounded(v.nums[0])),
        .length => try values.appendLength(&out, allocator, .{ .value = float(v.nums[0]), .unit = v.units[0] }),
        .number_list => for (v.nums, 0..) |n, i| {
            if (i > 0) try out.append(allocator, ' ');
            try values.appendNumber(&out, allocator, float(n));
        },
        .length_list => for (v.nums, 0..) |n, i| {
            if (i > 0) try out.append(allocator, ' ');
            try values.appendLength(&out, allocator, .{ .value = float(n), .unit = v.units[i] });
        },
        .points => {
            var i: usize = 0;
            while (i + 1 < v.nums.len) : (i += 2) {
                if (i > 0) try out.append(allocator, ' ');
                try values.appendPoint(&out, allocator, .{ .x = float(v.nums[i]), .y = float(v.nums[i + 1]) });
            }
        },
        .rect => try values.appendRect(&out, allocator, .{ .x = float(v.nums[0]), .y = float(v.nums[1]), .width = float(v.nums[2]), .height = float(v.nums[3]) }),
        .number_pair => try values.appendPair(f32, &out, allocator, float(v.nums[0]), float(v.nums[1])),
        .integer_pair => try values.appendPair(i32, &out, allocator, rounded(v.nums[0]), rounded(v.nums[1])),
        .transform => invariant.fail(@src(), "transform values take the animateTransform path"),
    }
    return out.toOwnedSlice(allocator);
}

/// The shape an attribute type animates with, null for a type that
/// animates discretely (no arithmetic) or not at all by <animate>.
fn shapeOf(value_type: attribute_types.Type) ?Shape {
    return switch (value_type) {
        .number => .number,
        .integer => .integer,
        .length => .length,
        .number_list => .number_list,
        .length_list => .length_list,
        .points => .points,
        .rect => .rect,
        .number_optional_number => .number_pair,
        .integer_optional_integer => .integer_pair,
        .orient => .angle,
        else => null,
    };
}

/// The values of `function`, parsed as `shape`, OWNED (free with
/// freeAll); null when one is illegal: "the animation will have no effect"
/// (SMIL Animation 3.2.2).
fn parseAll(allocator: Allocator, shape: Shape, function: *const af.Function) !?[]Value {
    const parsed = try allocator.alloc(Value, function.values.items.len);
    var done: usize = 0;
    errdefer freeAll(allocator, parsed, done);
    for (function.values.items) |text| {
        parsed[done] = (try parse(allocator, shape, text)) orelse {
            freeAll(allocator, parsed, done);
            return null;
        };
        done += 1;
    }
    return parsed;
}

fn freeValue(allocator: Allocator, v: Value) void {
    if (!v.owned) return;
    allocator.free(v.nums);
    if (v.units.len > 0) allocator.free(v.units);
}

/// The first `done` values of `parsed`, then `parsed`.
fn freeAll(allocator: Allocator, parsed: []Value, done: usize) void {
    for (parsed[0..done]) |v| freeValue(allocator, v);
    allocator.free(parsed);
}

/// The animation function's sample at `percent`: with paced key times
/// from the values' distances (SVG Animations 2 2.8) when calcMode is
/// paced and the type defines a distance.
fn sampleOf(ops: Ops, function: *const af.Function, parsed: []const Value, percent: f64, buffer: []f64) af.Sample {
    if (function.calc_mode != .paced or function.mode != .values or parsed.len < 2 or buffer.len < parsed.len) return function.sample(percent, null);
    var distances: [64]f64 = undefined;
    if (parsed.len - 1 > distances.len) return function.sample(percent, null);
    for (parsed[0 .. parsed.len - 1], parsed[1..], 0..) |a, b, i| {
        distances[i] = ops.distance(a, b) orelse return function.sample(percent, null);
    }
    const times = af.pacedKeyTimes(distances[0 .. parsed.len - 1], buffer);
    return function.sample(percent, times);
}

/// An <animate> of an attribute of `value_type`: its value at `percent`
/// (0 to 1) of the simple duration in iteration `repeat` (0-based), over
/// `underlying` - the text of the sandwich's layer below, the attribute's
/// base value at the bottom (SMIL Animation 3.5) - as attribute text,
/// OWNED; null when the animation has no effect (an illegal value, 3.2.2).
/// A type with no arithmetic (preserveAspectRatio, an orient keyword, a
/// string, an enumeration, a boolean) picks one of its value strings.
pub fn animateValue(allocator: Allocator, value_type: attribute_types.Type, function: *const af.Function, percent: f64, repeat: u32, underlying: ?[]const u8, context: Context) Allocator.Error!?[]u8 {
    const shape = shapeOf(value_type) orelse return discreteValue(allocator, value_type, function, percent, repeat, underlying);
    // <marker orient>: an angle, or a keyword that animates discretely.
    if (shape == .angle and !allAngles(function)) return discreteValue(allocator, value_type, function, percent, repeat, underlying);
    const ops: Ops = .{ .allocator = allocator, .shape = shape, .context = context };
    const parsed = (try parseAll(allocator, shape, function)) orelse return null;
    defer freeAll(allocator, parsed, parsed.len);
    // The underlying value; an absent or invalid attribute is its initial
    // value, taken as the type's zero (Blink resets the animated value to
    // the base value, which is then the initial one: orient's 0, a
    // length's 0) - a list's is the empty list.
    const base: Value = (if (underlying) |text| try parse(allocator, shape, text) else null) orelse
        (if (shape.isList()) Value{ .nums = &.{}, .owned = false } else try ops.zero(parsed[0]));
    defer ops.release(base);
    var times: [65]f64 = undefined;
    const sample = sampleOf(ops, function, parsed, percent, &times);
    const result = (try af.effectValue(Value, ops, function, parsed, sample, repeat, base)) orelse return null;
    defer ops.release(result);
    return try serialize(allocator, shape, result);
}

fn allAngles(function: *const af.Function) bool {
    for (function.values.items) |text| {
        if (values.parseAngle(text) == null) return false;
    }
    return true;
}

/// A type with no arithmetic: the value string the discrete sample falls on
/// (SMIL Animation 3.2.3: "the animation function will jump from one value
/// to the next"), OWNED; null when a value is illegal for the type.
fn discreteValue(allocator: Allocator, value_type: attribute_types.Type, function: *const af.Function, percent: f64, repeat: u32, underlying: ?[]const u8) Allocator.Error!?[]u8 {
    for (function.values.items) |text| {
        const legal = switch (value_type) {
            .preserve_aspect_ratio => values.parsePreserveAspectRatio(text) != null,
            .orient => values.parseAngle(text) != null or std.mem.eql(u8, std.mem.trim(u8, text, values.whitespace), "auto") or std.mem.eql(u8, std.mem.trim(u8, text, values.whitespace), "auto-start-reverse"),
            .boolean => std.mem.eql(u8, text, "true") or std.mem.eql(u8, text, "false"),
            .string, .enumeration => true,
            // <animate> leaves a transform list to <animateTransform>, and a
            // color or path data to the CSS properties they are.
            else => return null,
        };
        if (!legal) return null;
    }
    const sample = function.sample(percent, null);
    const picked = (af.effectValue([]const u8, StringOps{}, function, function.values.items, sample, repeat, underlying) catch return null) orelse return null;
    return try allocator.dupe(u8, picked);
}

/// A value chosen, never computed: the strings are the animation element's.
const StringOps = struct {
    /// Two values with no arithmetic between them (an orient angle and a
    /// keyword) switch at the middle: Blink SVGAngle::CalculateAnimatedValue
    /// "percentage < 0.5 ? from : to" for a keyword at either end.
    pub fn interpolate(_: StringOps, a: []const u8, b: []const u8, t: f64) ![]const u8 {
        return if (t < 0.5) a else b;
    }
    pub fn add(_: StringOps, underlying: []const u8, value: []const u8) ![]const u8 {
        _ = underlying;
        return value;
    }
    pub fn accumulate(_: StringOps, value: []const u8, last: []const u8, count: u32) ![]const u8 {
        _ = last;
        _ = count;
        return value;
    }
    pub fn zero(_: StringOps, like: []const u8) ![]const u8 {
        return like;
    }
    pub fn retain(_: StringOps, v: []const u8) []const u8 {
        return v;
    }
    pub fn release(_: StringOps, v: []const u8) void {
        _ = v;
    }
};

// ============================================================================
// <animateTransform> (SVG Animations 2 2.16)
// ============================================================================

/// <animateTransform>'s type attribute: the transform function its values
/// are the arguments of, and how many each takes: the required count and
/// the full count it is normalized to.
const TransformKind = struct {
    type: values.TransformType,
    required: usize,
    full: usize,
};

fn transformKind(text: ?[]const u8) ?TransformKind {
    // "If the attribute is not specified, then the effect is as if a value
    // of translate were specified."
    const name = text orelse return .{ .type = .translate, .required = 1, .full = 2 };
    const table = [_]struct { []const u8, TransformKind }{
        .{ "translate", .{ .type = .translate, .required = 1, .full = 2 } },
        .{ "scale", .{ .type = .scale, .required = 1, .full = 2 } },
        .{ "rotate", .{ .type = .rotate, .required = 1, .full = 3 } },
        .{ "skewX", .{ .type = .skew_x, .required = 1, .full = 1 } },
        .{ "skewY", .{ .type = .skew_y, .required = 1, .full = 1 } },
    };
    for (table) |entry| {
        if (std.mem.eql(u8, name, entry[0])) return entry[1];
    }
    return null;
}

/// One value of an <animateTransform>: the arguments of its type's function,
/// numbers separated by comma-wsp (2.16: "the from, by and to attributes
/// take a value expressed using the same syntax that is available for the
/// given transformation type"), normalized to the full count - a
/// translate's ty 0, a scale's sy its sx, a rotate's center the origin
/// (CSS Transforms 1 6.2) - OWNED; null when it is not one.
fn parseArguments(allocator: Allocator, kind: TransformKind, text: []const u8) !?Value {
    const items = (try values.parseList(f32, allocator, text, values.numberAt)) orelse return null;
    defer allocator.free(items);
    const count = items.len;
    const valid = switch (kind.type) {
        .rotate => count == 1 or count == 3,
        else => count >= kind.required and count <= kind.full,
    };
    if (!valid) return null;
    const nums = try allocator.alloc(f64, kind.full);
    for (nums, 0..) |*n, i| n.* = if (i < count) items[i] else switch (kind.type) {
        .scale => items[0],
        else => 0,
    };
    return .{ .nums = nums };
}

fn transformOf(kind: TransformKind, v: Value) values.Transform {
    const a = v.nums;
    return switch (kind.type) {
        .translate => .translate(float(a[0]), float(a[1])),
        .scale => .scale(float(a[0]), float(a[1])),
        .rotate => .rotate(float(a[0]), float(a[1]), float(a[2])),
        .skew_x => .skewX(float(a[0])),
        .skew_y => .skewY(float(a[0])),
        else => invariant.fail(@src(), "an animateTransform type is translate, scale, rotate, skewX or skewY"),
    };
}

/// An <animateTransform> whose type attribute is `transform_type` (null:
/// absent, translate): the transform list it gives at `percent` in
/// iteration `repeat` over `underlying` (the list below), OWNED; null when
/// it has no effect - a type that is none of the five, or a value that is
/// not its type's arguments (SMIL Animation 3.2.2).
///
/// The animation's own value is one transform of the type, its arguments
/// interpolated one by one (Blink SVGTransformList::CalculateAnimatedValue
/// through SVGTransformDistance; a by-animation's start is the type's zero
/// transform, all its arguments 0, as Blink's kConstructZeroTransform).
/// additive="sum" - and by-animation, which is additive - appends it to
/// the underlying list ("the transformation ... is post-multiplied", 2.16);
/// otherwise it replaces the list.
pub fn animateTransformValue(allocator: Allocator, transform_type: ?[]const u8, function: *const af.Function, percent: f64, repeat: u32, underlying: ?[]const u8) Allocator.Error!?[]u8 {
    const kind = transformKind(transform_type) orelse return null;
    const ops: Ops = .{ .allocator = allocator, .shape = .transform, .context = .{} };
    const parsed = try allocator.alloc(Value, function.values.items.len);
    var done: usize = 0;
    defer freeAll(allocator, parsed, done);
    for (function.values.items) |text| {
        parsed[done] = (try parseArguments(allocator, kind, text)) orelse return null;
        done += 1;
    }
    // The underlying value of the function itself is the type's zero (a
    // to-animation starts from it, as Blink's from list of the base value
    // parsed as this type's arguments is empty); the list below is combined
    // after.
    const zero = try ops.zero(.{ .nums = parsed[0].nums });
    defer ops.release(zero);
    var times: [65]f64 = undefined;
    const sample = sampleOf(ops, function, parsed, percent, &times);
    const result = (try af.effectValue(Value, ops, function, parsed, sample, repeat, zero)) orelse return null;
    defer ops.release(result);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    if ((function.additive or function.mode == .by) and function.mode != .to) {
        if (underlying) |text| {
            if (try values.parseTransformList(allocator, text)) |list| {
                defer allocator.free(list);
                try values.appendList(values.Transform, &out, allocator, list, values.appendTransform);
            }
        }
    }
    if (out.items.len > 0) try out.append(allocator, ' ');
    try values.appendTransform(&out, allocator, transformOf(kind, result));
    return try out.toOwnedSlice(allocator);
}
