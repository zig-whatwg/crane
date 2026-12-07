//! The animation function of an <animate> element: which values it moves
//! between at a point of its simple duration, and how the result combines
//! with the underlying value - SMIL Animation 3.2.2 ("Animation function
//! values"), 3.2.3 ("Animation function calculation modes"), 3.3.1
//! (cumulative animation), 3.3.6 (additive animation, and "How from, to and
//! by attributes affect additive behavior") and 3.4 (syntax errors: "no
//! effect"), with SVG Animations 2's rules on top: 2.8 (paced distances),
//! 2.10 (parsing values/keyTimes/keySplines, and the discrete to-animation
//! exception) and 2.11.
//!
//! Engine-free and generic over the animated value: the caller parses each
//! value string for its target (dom.smil.document_animations: strings and
//! enumerations; CSS properties) and supplies the value operations
//! (`effectValue`'s `ops`). Where the time comes from is the timed element's
//! (TimedElement.calculateProgress: the fraction of the simple duration and
//! the iteration, frozen at the active end, and 0 for an indefinite simple
//! duration - 3.2.2 "the first value of the animation function (i.e., f(0))
//! should be used").
//!
//! Blink's SVGAnimationElement (CalculateAnimationMode, CheckAnimationParameters,
//! CurrentValuesForValuesAnimation, CalculateKeyTimesForCalcModePaced) and
//! SVGAnimateElement (CalculateAnimationValue) were read for the shape
//! (third_party/blink/renderer/core/svg/svg_animation_element.cc and
//! svg_animate_element.cc, chromium main 5f374d94, 2026-12-02). Those files are
//! LGPL: the algorithm is reproduced from the specifications, no code is
//! copied.
const std = @import("std");
const invariant = @import("invariant");
const easing = @import("../animations/easing.zig");

const Allocator = std.mem.Allocator;

/// SVG 2's white space characters (struct.html "white space"): space, tab,
/// line feed, carriage return.
const whitespace = " \t\r\n";

/// The animation value attributes as written (SVG Animations 2 2.10, 2.11).
/// Every slice is borrowed for the life of the Function made from it.
pub const Spec = struct {
    values: ?[]const u8 = null,
    from: ?[]const u8 = null,
    to: ?[]const u8 = null,
    by: ?[]const u8 = null,
    calc_mode: ?[]const u8 = null,
    key_times: ?[]const u8 = null,
    key_splines: ?[]const u8 = null,
    additive: ?[]const u8 = null,
    accumulate: ?[]const u8 = null,
};

/// What the target's value type allows.
pub const Options = struct {
    /// Whether the type defines addition (SVG Animations 2 2.17's
    /// "Additive?" column). One that does not is animated discretely
    /// whatever calcMode says, and has no by or from-by animation.
    supports_addition: bool,
    /// The simple duration is indefinite: keyTimes is ignored (3.2.3).
    simple_duration_indefinite: bool = false,
};

/// SMIL Animation 3.2.2's classes of animation.
pub const Mode = enum { none, values, from_to, from_by, by, to };

pub const CalcMode = enum { discrete, linear, paced, spline };

/// 3.2.2: "If a list of values is used ... any from, to and by attribute
/// values are ignored"; "one of by or to must be specified; a from value
/// is optional"; "if both are specified, only the to attribute will be
/// used".
pub fn modeOf(spec: Spec) Mode {
    if (spec.values != null) return .values;
    if (spec.to != null) return if (spec.from != null) .from_to else .to;
    if (spec.by != null) return if (spec.from != null) .from_by else .by;
    return .none;
}

/// calcMode (3.2.3; SVG Animations 2 2.10): the keyword, else linear, the
/// default for <animate>. A value that is no keyword is the default, as in
/// Chrome and Safari (Blink SVGAnimationElement::SetCalcMode, WebKit
/// SVGAnimationElement::attributeChanged -> setCalcMode); golden rule 2's
/// majority, no newer spec.
fn parseCalcMode(text: ?[]const u8) CalcMode {
    const value = text orelse return .linear;
    if (std.mem.eql(u8, value, "discrete")) return .discrete;
    if (std.mem.eql(u8, value, "paced")) return .paced;
    if (std.mem.eql(u8, value, "spline")) return .spline;
    return .linear;
}

/// Where in the keyframes a point of the simple duration falls: between
/// keyframe `from` and keyframe `to` at fraction `t` of the segment. A
/// discrete sample, or one at an end, has from == to and t == 0.
///
/// The keyframes are the values list's, or for the from/to/by forms two:
/// 0 is the start (the from value; the underlying value for to-animation;
/// a zero delta for by-animation) and 1 the end (to; by; from + by).
pub const Sample = struct {
    from: usize,
    to: usize,
    t: f64,
};

pub const Function = struct {
    allocator: Allocator,
    mode: Mode,
    /// The calcMode the animation samples with: the attribute's, or
    /// discrete for a type with no addition.
    calc_mode: CalcMode,
    /// The calcMode attribute's, which keyTimes and keySplines are checked
    /// against (see readKeyTimes).
    written_calc_mode: CalcMode,
    supports_addition: bool,
    /// additive="sum" (2.11; 3.3.6).
    additive: bool,
    /// accumulate="sum" (2.11; 3.3.1).
    accumulate: bool,
    /// The value strings, stripped: the values list; [from, to] for
    /// from-to; [to]; [from, by] for from-by; [by]. Borrowed from the Spec.
    values: std.ArrayListUnmanaged([]const u8) = .empty,
    /// The keyTimes list in effect (empty: none - even spacing).
    key_times: std.ArrayListUnmanaged(f64) = .empty,
    /// The keySplines control points in effect (calcMode spline only).
    key_splines: std.ArrayListUnmanaged([4]f64) = .empty,

    /// The animation function `spec` describes, or null when the animation
    /// has no effect (3.2.2 "if none of the from, to, by or values attributes
    /// are specified"; 3.2.3's keyTimes and keySplines errors; 3.4: its
    /// timing goes on regardless).
    pub fn init(allocator: Allocator, spec: Spec, options: Options) Allocator.Error!?Function {
        const mode = modeOf(spec);
        if (mode == .none) return null;
        // 3.2.2: from-by and by animation "may only be used with attributes
        // that support addition" (Blink SVGAnimateElement::
        // CalculateAnimationMode: no animation otherwise).
        if (!options.supports_addition and (mode == .by or mode == .from_by)) return null;
        const written_calc_mode = parseCalcMode(spec.calc_mode);
        var self: Function = .{
            .allocator = allocator,
            .mode = mode,
            .written_calc_mode = written_calc_mode,
            // 3.2.3: "if the attribute does not support linear interpolation
            // (e.g. for strings), the calcMode attribute is ignored and
            // discrete interpolation is used."
            .calc_mode = if (options.supports_addition) written_calc_mode else .discrete,
            .supports_addition = options.supports_addition,
            // 3.3.6, 3.3.1: "Attribute types such as strings and Booleans for
            // which addition is not defined, cannot support additive
            // animation"; accumulate "is ignored if the target attribute
            // value does not support addition".
            .additive = options.supports_addition and eqlOpt(spec.additive, "sum"),
            .accumulate = options.supports_addition and eqlOpt(spec.accumulate, "sum"),
        };
        errdefer self.deinit();
        if (!try self.readValues(spec)) {
            self.deinit();
            return null;
        }
        if (!try self.readKeyTimes(spec, options)) {
            self.deinit();
            return null;
        }
        if (!try self.readKeySplines(spec)) {
            self.deinit();
            return null;
        }
        return self;
    }

    pub fn deinit(self: *Function) void {
        self.values.deinit(self.allocator);
        self.key_times.deinit(self.allocator);
        self.key_splines.deinit(self.allocator);
        self.* = undefined;
    }

    /// The number of keyframes: the values list's, else 2 (start and end).
    pub fn keyframeCount(self: *const Function) usize {
        return if (self.mode == .values) self.values.items.len else 2;
    }

    fn readValues(self: *Function, spec: Spec) Allocator.Error!bool {
        switch (self.mode) {
            .values => {
                // SVG Animations 2 2.10, the values attribute:
                // 1. Let attribute be the value of the values attribute.
                const attribute = spec.values.?;
                // 2. Let values be a list of strings formed by splitting
                //    attribute at each U+003B SEMICOLON character.
                var it = std.mem.splitScalar(u8, attribute, ';');
                // 3. Strip any leading and trailing white space characters
                //    from each value of values.
                while (it.next()) |part| try self.values.append(self.allocator, std.mem.trim(u8, part, whitespace));
                // 4. Remove the final value in values if it is the empty
                //    string.
                if (self.values.items.len != 0 and self.values.items[self.values.items.len - 1].len == 0) _ = self.values.pop();
                // 5. (Parse each value: the caller's, for the target.)
                // An empty list describes no animation function (3.2.2).
                return self.values.items.len != 0;
            },
            .from_to => {
                try self.values.append(self.allocator, strip(spec.from.?));
                try self.values.append(self.allocator, strip(spec.to.?));
            },
            .to => try self.values.append(self.allocator, strip(spec.to.?)),
            .from_by => {
                try self.values.append(self.allocator, strip(spec.from.?));
                try self.values.append(self.allocator, strip(spec.by.?));
            },
            .by => try self.values.append(self.allocator, strip(spec.by.?)),
            .none => invariant.fail(@src(), "a mode-none animation builds no animation function (mode returns null above)"),
        }
        return true;
    }

    /// keyTimes (SMIL 3.2.3; SVG Animations 2 2.10). False: in error.
    ///
    /// The list is checked against the calcMode WRITTEN, also for a type
    /// animated discretely whatever calcMode says: SMIL 3.2.3 has such a type
    /// ignore the attribute, but Chrome, Firefox and Safari all check
    /// keyTimes and keySplines against it (Blink SVGAnimationElement::
    /// CheckAnimationParameters and CalculateKeyTimesIndex; Gecko
    /// SMILAnimationFunction::CheckKeyTimes with GetCalcMode, the attribute;
    /// WebKit SVGAnimationElement::startedActiveInterval; read 2026-12-02).
    /// Golden rule 2: no newer spec, the three browsers agree.
    fn readKeyTimes(self: *Function, spec: Spec, options: Options) Allocator.Error!bool {
        const text = spec.key_times orelse return true;
        // "If the interpolation mode is paced, the keyTimes attribute is
        // ignored"; "If the simple duration is indefinite, any keyTimes
        // specification will be ignored."
        if (self.written_calc_mode == .paced or options.simple_duration_indefinite) return true;
        if (!try parseNumberList(self.allocator, text, &self.key_times)) return false;
        const times = self.key_times.items;
        // "there must be exactly as many values in the keyTimes list as in
        // the values list"; "For from/to/by animations, the keyTimes
        // attribute if specified must have two values." The second is SVG
        // Animations 2 2.10's, newer than SMIL 3.2.3, and Firefox ships it
        // (SMILAnimationFunction::CheckKeyTimes: "For to-animation the number
        // of values is considered to be 2"); Chrome and Safari do not count a
        // from/to/by list (Blink CheckAnimationParameters, WebKit
        // startedActiveInterval). Golden rule 2's newer-spec case (ruling
        // smil2-5; probes 2026-12-02, from=a to=b keyTimes="0;0.5;1"
        // discrete: Chrome and Safari a then b, Firefox no effect).
        if (times.len != self.keyframeCount()) return false;
        for (times, 0..) |time, i| {
            // "Each time value ... between 0 and 1 (inclusive)"; "Each
            // successive time value must be greater than or equal to the
            // preceding time value."
            if (!(time >= 0 and time <= 1)) return false;
            if (i > 0 and time < times[i - 1]) return false;
        }
        // "For linear and spline animation, the first time value in the list
        // must be 0, and the last time value in the list must be 1"; "For
        // discrete animation, the first time value in the list must be 0."
        if (times[0] != 0) return false;
        if (self.written_calc_mode != .discrete and times[times.len - 1] != 1) return false;
        return true;
    }

    /// keySplines (SMIL 3.2.3; SVG Animations 2 2.10): "ignored unless the
    /// calcMode is set to spline" - the calcMode written (readKeyTimes).
    /// False: in error.
    fn readKeySplines(self: *Function, spec: Spec) Allocator.Error!bool {
        if (self.written_calc_mode != .spline) return true;
        // A spline animation needs its control points (Blink
        // CheckAnimationParameters: no keySplines, no animation).
        const text = spec.key_splines orelse return false;
        if (!try parseKeySplines(self.allocator, text, &self.key_splines)) return false;
        // "there must be one fewer sets of control points than there are
        // keyTimes" - or than values, when keyTimes is implied.
        return self.key_splines.items.len + 1 == self.keyframeCount();
    }

    /// The keyframes and segment fraction at `percent` of the simple
    /// duration (0 to 1). `paced_times` (calcMode paced, values animation):
    /// the key times `pacedKeyTimes` gave, or null for even spacing.
    pub fn sample(self: *const Function, percent: f64, paced_times: ?[]const f64) Sample {
        const n = self.keyframeCount();
        const p = std.math.clamp(percent, 0, 1);
        // The end of the simple duration is the last value.
        if (n == 1 or p == 1) return .{ .from = n - 1, .to = n - 1, .t = 0 };
        const key_times: ?[]const f64 = if (self.calc_mode == .paced) paced_times else if (self.key_times.items.len != 0) self.key_times.items else null;
        if (self.calc_mode == .discrete) {
            // A discrete from-to (and, SVG Animations 2 2.10, to) animation is
            // the first value for the first half and the second after - and
            // where the switch falls is the browsers' (fromToSwitched).
            if (self.mode == .from_to or self.mode == .to) {
                const index: usize = if (self.fromToSwitched(p)) 1 else 0;
                return .{ .from = index, .to = index, .t = 0 };
            }
            // "For discrete animation, the duration is divided into equal
            // time periods, one per value. The animation function takes on
            // the values in order"; with keyTimes, "the animation function
            // uses that value until the next time defined in keyTimes" -
            // SMIL 3.0 12.6.2's f(t) = value[floor(t*n/d)], as Chrome,
            // Firefox and Safari sample a values list.
            var index: usize = 0;
            if (key_times) |times| {
                for (times, 0..) |time, i| {
                    if (time <= p) index = i;
                }
            } else {
                index = @min(@as(usize, @intFromFloat(@floor(p * @as(f64, @floatFromInt(n))))), n - 1);
            }
            return .{ .from = index, .to = index, .t = 0 };
        }
        // "For linear and spline animation, the duration is divided into n-1
        // even periods, and the animation function is a linear interpolation
        // between the values at the associated times" - or between the key
        // times (keyTimes, or paced's).
        var index: usize = 0;
        var t: f64 = 0;
        if (key_times) |times| {
            for (0..n - 1) |i| {
                if (times[i] <= p) index = i;
            }
            const span = times[index + 1] - times[index];
            t = if (span > 0) (p - times[index]) / span else 0;
        } else {
            const scaled = p * @as(f64, @floatFromInt(n - 1));
            index = @min(@as(usize, @intFromFloat(@floor(scaled))), n - 2);
            t = scaled - @as(f64, @floatFromInt(index));
        }
        t = std.math.clamp(t, 0, 1);
        if (self.calc_mode == .spline) {
            // keySplines: the segment's cubic Bezier from its unit input
            // time to its unit output time (P0 = 0,0 and P3 = 1,1).
            t = easing.evaluateFunction(.{ .cubic = self.key_splines.items[index] }, t, false);
        }
        return .{ .from = index, .to = index + 1, .t = t };
    }

    /// Whether a from-to or to-animation sampled discretely has switched to
    /// its "to" value at `p` (0 <= p < 1; the end is "to", `sample`).
    ///
    /// SMIL Animation 3.2.3 says only "the 'from' value for the first half
    /// of the simple duration and the 'to' value for the second half", and
    /// SVG Animations 2 2.10 a discrete to-animation's underlying value
    /// "until" keyTimes' second value; SMIL 3.0 12.6.2 makes it f(t) =
    /// value[floor(t*n/d)], "to" AT the half and AT keyTimes[1], which
    /// Firefox does (dom/smil/SMILAnimationFunction.cpp InterpolateResult and
    /// ScaleSimpleProgress). Chrome and Safari share one rule instead:
    ///
    /// 1. With calcMode="discrete" and keyTimes "0;k", the percentage is 1
    ///    only after k (Blink SVGAnimationElement::CalculatePercentForFromTo
    ///    `percent > keyTimes[1] ? 1 : 0`; WebKit SVGAnimationElement::
    ///    calculatePercentForFromTo, the same).
    /// 2. calcMode="discrete" snaps the percentage, 0 below the half and 1
    ///    from it (Blink SVGAnimateElement::CalculateAnimationValue; WebKit
    ///    SVGAnimateElementBase::calculateAnimatedValue).
    /// 3. A type with no addition then takes "to" only after the half or at
    ///    1 (Blink DiscreteSelectValue, WebKit SVGAnimationDiscreteFunction::
    ///    animate: `percentage > 0.5 || percentage == 1`), "from" - or for a
    ///    to-animation the underlying value - otherwise. Its calcMode
    ///    linear's keyTimes "0;1" do not move the switch: only calcMode
    ///    discrete's keyTimes reach step 1.
    ///
    /// So calcMode discrete switches AT the half (all three browsers agree)
    /// or after k; a type animated discretely only because it has no
    /// addition switches after the half. Golden rule 2, no newer spec SVG
    /// references, Chrome and Safari against Firefox: the majority (ruling
    /// small9-1; svg/animations/svgboolean-animation-1.html "from" at
    /// exactly 2.0 s of 4 s - wpt.fyi WPT a4f7757da1, 2026-12-03: Chrome 158
    /// PASS, Safari 27.2 PASS, Firefox 161 FAIL). Read 2026-12-04: Blink
    /// third_party/blink/renderer/core/svg/svg_animate_element.cc and
    /// svg_animation_element.cc at chromium 9f66860a (LGPL: the algorithm
    /// is reproduced, no code copied); WebKit Source/WebCore/svg/properties/
    /// SVGAnimationDiscreteFunction.h, svg/SVGAnimateElementBase.cpp and
    /// svg/SVGAnimationElement.cpp at f8feccb8. Their calcMode spline with
    /// keyTimes applies the bezier before step 3 (queue 199, not here).
    fn fromToSwitched(self: *const Function, p: f64) bool {
        if (self.written_calc_mode == .discrete) {
            // 1. (A from-to or to keyTimes list has exactly two values,
            //    readKeyTimes.)
            if (self.key_times.items.len == 2) return p > self.key_times.items[1];
            // 2.
            return p >= 0.5;
        }
        // 3.
        return p > 0.5;
    }
};

/// calcMode paced over a values list (SVG Animations 2 2.8): key times
/// spacing the values by their distances, distances[i] being from value i to
/// value i+1 - "an even pace of change across the animation". Written into
/// `out` (at least distances.len + 1 long). Null when the distances sum to 0
/// or are not finite: the values are then evenly spaced, as linear (2.8: a
/// user agent "may choose to perform the animation as if calcMode=linear";
/// Blink CalculateKeyTimesForCalcModePaced keeps no paced key times then).
pub fn pacedKeyTimes(distances: []const f64, out: []f64) ?[]const f64 {
    var total: f64 = 0;
    for (distances) |d| {
        if (!(d >= 0) or !std.math.isFinite(d)) return null;
        total += d;
    }
    if (!(total > 0) or !std.math.isFinite(total)) return null;
    out[0] = 0;
    var sum: f64 = 0;
    for (distances, 0..) |d, i| {
        sum += d;
        out[i + 1] = sum / total;
    }
    out[distances.len] = 1;
    return out[0 .. distances.len + 1];
}

/// The animation's value at `sample` in iteration `repeat` (0-based) over
/// `underlying`: SMIL Animation 3.2.2's f(t), its cumulative form f_i(t)
/// (3.3.1) and its combination with the underlying value (3.3.6). `values`
/// are the parsed `f.values` (same order). Null when the animation does not
/// contribute: a discrete to-animation's first half, which is the underlying
/// value itself (SVG Animations 2 2.10), with no underlying value given.
///
/// `ops` (V a value; inputs borrowed, results OWNED):
///   interpolate(ops, a, b, t) !V; add(ops, underlying, value) !V;
///   accumulate(ops, value, last, count) !V  // value + last * count
///   zero(ops, like) !V                      // the type's zero (by: a delta of 0)
///   retain(ops, v) V; release(ops, v) void
/// `underlying` is required for to-, by- and additive animation of a type
/// with addition.
pub fn effectValue(comptime V: type, ops: anytype, f: *const Function, values: []const V, s: Sample, repeat: u32, underlying: ?V) !?V {
    // 1. The simple animation function f(t) between the sample's keyframes.
    var value: V = undefined;
    if (s.from == s.to or s.t == 0) {
        value = (try keyframeValue(V, ops, f, values, s.from, underlying)) orelse return null;
    } else {
        const a = (try keyframeValue(V, ops, f, values, s.from, underlying)) orelse return null;
        defer ops.release(a);
        const b = (try keyframeValue(V, ops, f, values, s.to, underlying)) orelse return null;
        defer ops.release(b);
        value = try ops.interpolate(a, b, s.t);
    }
    if (!f.supports_addition) return value;
    errdefer ops.release(value);
    // 2. 3.3.1: "Each iteration after the first must add in the last value of
    //    the previous iteration ... f_i(t) = (ve * i) + f(t)", ve "the last
    //    value specified for the animation function (e.g., the "to" value,
    //    the last value in a "values" list". "Cumulative animation is not
    //    defined for to animation."
    if (f.accumulate and f.mode != .to and repeat > 0) {
        const last = (try keyframeValue(V, ops, f, values, f.keyframeCount() - 1, underlying)).?;
        defer ops.release(last);
        const accumulated = try ops.accumulate(value, last, repeat);
        ops.release(value);
        value = accumulated;
    }
    // 3. 3.3.6: additive="sum" adds to the underlying value; "If by is used
    //    without from, (by animation) the animation is defined to be
    //    additive"; a to-animation is neither (its f(t) already starts at
    //    the underlying value: f(t) = v_cur + ((v_to - v_cur) * (t/d))).
    if ((f.additive or f.mode == .by) and f.mode != .to) {
        const base = underlying orelse return value;
        const sum = try ops.add(base, value);
        ops.release(value);
        value = sum;
    }
    return value;
}

/// The value of keyframe `index` (see Sample), OWNED; null for a
/// to-animation's start when no underlying value is given.
fn keyframeValue(comptime V: type, ops: anytype, f: *const Function, values: []const V, index: usize, underlying: ?V) !?V {
    return switch (f.mode) {
        .values, .from_to => ops.retain(values[index]),
        .to => if (index == 0) (if (underlying) |u| ops.retain(u) else null) else ops.retain(values[0]),
        .by => if (index == 0) try ops.zero(values[0]) else ops.retain(values[0]),
        // from-by: "to start with the from value, and to change this over
        // the course of the simple duration by a delta specified with the
        // by attribute" - the end is from + by.
        .from_by => if (index == 0) ops.retain(values[0]) else try ops.add(values[0], values[1]),
        .none => invariant.fail(@src(), "a mode-none animation builds no animation function (mode returns null above)"),
    };
}

fn strip(text: []const u8) []const u8 {
    return std.mem.trim(u8, text, whitespace);
}

fn eqlOpt(text: ?[]const u8, expected: []const u8) bool {
    const value = text orelse return false;
    return std.mem.eql(u8, value, expected);
}

/// A semicolon-separated list of numbers (keyTimes): each stripped; "If the
/// last semicolon separator is followed by either just white space or no
/// more characters, ignore both"; any other empty item or non-number is an
/// error (false).
fn parseNumberList(allocator: Allocator, text: []const u8, out: *std.ArrayListUnmanaged(f64)) Allocator.Error!bool {
    var it = std.mem.splitScalar(u8, text, ';');
    while (it.next()) |part| {
        const item = strip(part);
        if (item.len == 0) {
            if (it.peek() == null and out.items.len != 0) break;
            return false;
        }
        var i: usize = 0;
        const number = scanNumber(item, &i) orelse return false;
        if (i != item.len) return false;
        try out.append(allocator, number);
    }
    return out.items.len != 0;
}

/// keySplines: control-point sets "x1 y1 x2 y2", the numbers separated by
/// white space or a comma (SVG Animations 2 2.10's <control-point>), the
/// sets by ';' (a trailing one ignored); every number in [0, 1].
fn parseKeySplines(allocator: Allocator, text: []const u8, out: *std.ArrayListUnmanaged([4]f64)) Allocator.Error!bool {
    var it = std.mem.splitScalar(u8, text, ';');
    while (it.next()) |part| {
        const item = strip(part);
        if (item.len == 0) {
            if (it.peek() == null and out.items.len != 0) break;
            return false;
        }
        var points: [4]f64 = undefined;
        var i: usize = 0;
        for (&points, 0..) |*point, k| {
            if (k > 0) {
                // comma-wsp: white space, an optional comma, white space.
                const before = i;
                while (i < item.len and isWhitespace(item[i])) i += 1;
                if (i < item.len and item[i] == ',') {
                    i += 1;
                    while (i < item.len and isWhitespace(item[i])) i += 1;
                }
                if (i == before) return false;
            }
            point.* = scanNumber(item, &i) orelse return false;
            if (!(point.* >= 0 and point.* <= 1)) return false;
        }
        if (i != item.len) return false;
        try out.append(allocator, points);
    }
    return out.items.len != 0;
}

fn isWhitespace(c: u8) bool {
    return std.mem.indexOfScalar(u8, whitespace, c) != null;
}

/// A <number> at text[i.*] (an optional sign, digits with an optional
/// fraction - either part may be empty, not both - and an optional
/// exponent); advances i past it.
fn scanNumber(text: []const u8, i: *usize) ?f64 {
    const start = i.*;
    var at = start;
    if (at < text.len and (text[at] == '+' or text[at] == '-')) at += 1;
    var digits: usize = 0;
    while (at < text.len and std.ascii.isDigit(text[at])) : (at += 1) digits += 1;
    if (at < text.len and text[at] == '.') {
        at += 1;
        while (at < text.len and std.ascii.isDigit(text[at])) : (at += 1) digits += 1;
    }
    if (digits == 0) return null;
    if (at < text.len and (text[at] == 'e' or text[at] == 'E')) {
        var e = at + 1;
        if (e < text.len and (text[e] == '+' or text[e] == '-')) e += 1;
        const exponent_start = e;
        while (e < text.len and std.ascii.isDigit(text[e])) e += 1;
        if (e > exponent_start) at = e;
    }
    const value = std.fmt.parseFloat(f64, text[start..at]) catch return null;
    if (!std.math.isFinite(value)) return null;
    i.* = at;
    return value;
}
