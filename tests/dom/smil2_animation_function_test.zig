//! Lane smil2 (#89): the SMIL animation function of <animate> (dom.smil.
//! animation_function) - the animation modes of SMIL Animation 3.2.2
//! (values, from-to, from-by, by, to), the calculation modes and keyTimes/
//! keySplines of 3.2.3 (with SVG Animations 2 2.10's parsing rules and its
//! discrete to-animation exception), paced key times (SVG Animations 2 2.8),
//! cumulative (3.3.1) and additive (3.3.6) animation, and the "no effect"
//! errors (3.4). Engine-free: the values are numbers or strings here.
const std = @import("std");
const dom = @import("dom");
const testing = std.testing;
const af = dom.smil.animation_function;

const allocator = testing.allocator;

fn make(spec: af.Spec, options: af.Options) !?af.Function {
    return af.Function.init(allocator, spec, options);
}

const additive_type: af.Options = .{ .supports_addition = true };
const discrete_type: af.Options = .{ .supports_addition = false };

fn expectSample(f: *const af.Function, percent: f64, from: usize, to: usize, t: f64) !void {
    const s = f.sample(percent, null);
    errdefer std.debug.print("percent {d}: got {d}->{d} t={d}, want {d}->{d} t={d}\n", .{ percent, s.from, s.to, s.t, from, to, t });
    try testing.expectEqual(from, s.from);
    try testing.expectEqual(to, s.to);
    try testing.expectApproxEqAbs(t, s.t, 1e-6);
}

// ----------------------------------------------------------------------------
// Numbers: the effect step over f64 (interpolate, add, accumulate)
// ----------------------------------------------------------------------------

const NumberOps = struct {
    pub fn interpolate(_: NumberOps, a: f64, b: f64, t: f64) !f64 {
        return a + (b - a) * t;
    }
    pub fn add(_: NumberOps, underlying: f64, value: f64) !f64 {
        return underlying + value;
    }
    pub fn accumulate(_: NumberOps, value: f64, last: f64, count: u32) !f64 {
        return value + last * @as(f64, @floatFromInt(count));
    }
    pub fn zero(_: NumberOps, like: f64) !f64 {
        _ = like;
        return 0;
    }
    pub fn retain(_: NumberOps, v: f64) f64 {
        return v;
    }
    pub fn release(_: NumberOps, v: f64) void {
        _ = v;
    }
};

fn parseNumbers(f: *const af.Function, out: []f64) ![]f64 {
    for (f.values.items, 0..) |text, i| out[i] = try std.fmt.parseFloat(f64, text);
    return out[0..f.values.items.len];
}

/// The value of a numeric animation at `percent` of the simple duration in
/// iteration `repeat`, over `underlying`; null when it does not contribute.
fn numberAt(f: *const af.Function, percent: f64, repeat: u32, underlying: f64) !?f64 {
    var buffer: [16]f64 = undefined;
    const values = try parseNumbers(f, &buffer);
    var distances: [16]f64 = undefined;
    var paced: ?[]const f64 = null;
    var paced_times: [16]f64 = undefined;
    if (f.calc_mode == .paced and f.mode == .values and values.len > 1) {
        for (0..values.len - 1) |i| distances[i] = @abs(values[i + 1] - values[i]);
        paced = af.pacedKeyTimes(distances[0 .. values.len - 1], &paced_times);
    }
    const s = f.sample(percent, paced);
    return af.effectValue(f64, NumberOps{}, f, values, s, repeat, underlying);
}

fn expectNumber(f: *const af.Function, percent: f64, repeat: u32, underlying: f64, expected: f64) !void {
    const got = (try numberAt(f, percent, repeat, underlying)) orelse return error.TestExpectedValue;
    errdefer std.debug.print("percent {d} repeat {d}: got {d}, want {d}\n", .{ percent, repeat, got, expected });
    try testing.expectApproxEqAbs(expected, got, 1e-3);
}

// ----------------------------------------------------------------------------
// Modes (SMIL Animation 3.2.2)
// ----------------------------------------------------------------------------

test "mode: values wins over from/to/by; to wins over by; from alone is none" {
    try testing.expectEqual(af.Mode.values, af.modeOf(.{ .values = "1;2", .from = "0", .to = "5" }));
    try testing.expectEqual(af.Mode.from_to, af.modeOf(.{ .from = "0", .to = "5", .by = "3" }));
    try testing.expectEqual(af.Mode.to, af.modeOf(.{ .to = "5", .by = "3" }));
    try testing.expectEqual(af.Mode.from_by, af.modeOf(.{ .from = "0", .by = "3" }));
    try testing.expectEqual(af.Mode.by, af.modeOf(.{ .by = "3" }));
    try testing.expectEqual(af.Mode.none, af.modeOf(.{ .from = "0" }));
    try testing.expectEqual(af.Mode.none, af.modeOf(.{}));
    // No from/to/by/values: the animation has no effect.
    try testing.expect((try make(.{}, additive_type)) == null);
}

// ----------------------------------------------------------------------------
// values (SVG Animations 2 2.10)
// ----------------------------------------------------------------------------

test "values: split at ';', stripped, a final empty value removed - only one" {
    var f = (try make(.{ .values = " 0 ; 10 ;100; " }, additive_type)).?;
    defer f.deinit();
    try testing.expectEqual(@as(usize, 3), f.values.items.len);
    try testing.expectEqualStrings("0", f.values.items[0]);
    try testing.expectEqualStrings("10", f.values.items[1]);
    try testing.expectEqualStrings("100", f.values.items[2]);

    // "red;green;;" is three values, the last empty; "red;;green" keeps its
    // empty middle value (scripted/smil-values-empty-segments.html).
    var g = (try make(.{ .values = "red;green;;" }, discrete_type)).?;
    defer g.deinit();
    try testing.expectEqual(@as(usize, 3), g.values.items.len);
    try testing.expectEqualStrings("", g.values.items[2]);
    var h = (try make(.{ .values = "red;;green" }, discrete_type)).?;
    defer h.deinit();
    try testing.expectEqual(@as(usize, 3), h.values.items.len);
    try testing.expectEqualStrings("", h.values.items[1]);

    // An empty list: no effect. (" ; " is one value, the empty string.)
    try testing.expect((try make(.{ .values = "" }, discrete_type)) == null);
}

test "values, linear: n-1 even segments; the last value at the end" {
    var f = (try make(.{ .values = "0; 10; 100" }, additive_type)).?;
    defer f.deinit();
    try testing.expectEqual(af.CalcMode.linear, f.calc_mode);
    try expectSample(&f, 0, 0, 1, 0);
    try expectSample(&f, 0.25, 0, 1, 0.5);
    try expectSample(&f, 0.5, 1, 2, 0);
    try expectSample(&f, 0.75, 1, 2, 0.5);
    try expectSample(&f, 1, 2, 2, 0);
    // SMIL 3.2.3's example: 0 to 10 in the first 5 s, 10 to 100 in the next.
    try expectNumber(&f, 0.25, 0, 0, 5);
    try expectNumber(&f, 0.75, 0, 0, 55);
    try expectNumber(&f, 1, 0, 0, 100);
}

test "values, discrete: one equal period per value; calcMode is ignored for a type with no addition" {
    var f = (try make(.{ .values = "a;b;c;d", .calc_mode = "linear" }, discrete_type)).?;
    defer f.deinit();
    try testing.expectEqual(af.CalcMode.discrete, f.calc_mode);
    try expectSample(&f, 0, 0, 0, 0);
    try expectSample(&f, 0.2499, 0, 0, 0);
    try expectSample(&f, 0.25, 1, 1, 0);
    try expectSample(&f, 0.7501, 3, 3, 0);
    try expectSample(&f, 1, 3, 3, 0);

    // A single value is the value throughout.
    var g = (try make(.{ .values = "only" }, discrete_type)).?;
    defer g.deinit();
    try expectSample(&g, 0.6, 0, 0, 0);
}

test "keyTimes and keySplines are checked against the calcMode written, even for a type animated discretely" {
    // SMIL 3.2.3 has a string ignore calcMode, but Chrome, Firefox and Safari
    // all check keyTimes/keySplines against the calcMode attribute (Blink
    // SVGAnimationElement::CheckAnimationParameters, Gecko
    // SMILAnimationFunction::CheckKeyTimes/GetCalcMode, WebKit
    // SVGAnimationElement::startedActiveInterval): golden rule 2, the three
    // browsers agree. calcMode linear (the default) with keyTimes not ending
    // at 1: no effect.
    try testing.expect((try make(.{ .values = "p;q;r", .key_times = "0;0.1;0.2" }, discrete_type)) == null);
    // calcMode spline with no keySplines: no effect.
    try testing.expect((try make(.{ .values = "p;q", .calc_mode = "spline" }, discrete_type)) == null);
    // Written discrete: valid, and sampled at its key times.
    var f = (try make(.{ .values = "p;q;r", .key_times = "0;0.1;0.2", .calc_mode = "discrete" }, discrete_type)).?;
    defer f.deinit();
    try expectSample(&f, 0.15, 1, 1, 0);
    try expectSample(&f, 0.5, 2, 2, 0);
    // Written paced: keyTimes ignored; equal periods.
    var g = (try make(.{ .values = "p;q", .key_times = "bad", .calc_mode = "paced" }, discrete_type)).?;
    defer g.deinit();
    try expectSample(&g, 0.6, 1, 1, 0);
    // Written linear with a valid list: used, discretely.
    var h = (try make(.{ .values = "p;q;r", .key_times = "0;0.1;1" }, discrete_type)).?;
    defer h.deinit();
    try expectSample(&h, 0.15, 1, 1, 0);
}

test "values, discrete with keyTimes: each value from its key time" {
    var f = (try make(.{ .values = "0;5;9", .calc_mode = "discrete", .key_times = "0; 0.5; 0.6" }, additive_type)).?;
    defer f.deinit();
    try expectSample(&f, 0.49, 0, 0, 0);
    try expectSample(&f, 0.5, 1, 1, 0);
    try expectSample(&f, 0.59, 1, 1, 0);
    try expectSample(&f, 0.6, 2, 2, 0);
    try expectSample(&f, 0.99, 2, 2, 0);
    // A discrete keyTimes list need not end at 1.
    try testing.expect(f.key_times.items.len == 3);
}

test "values, linear with keyTimes: interpolate between the key times" {
    // SMIL 3.2.3: values="0; 50; 100" keyTimes="0; .8; 1" - 50 at 8 s of 10.
    var f = (try make(.{ .values = "0; 50; 100", .key_times = "0; .8; 1" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.4, 0, 0, 25);
    try expectNumber(&f, 0.8, 0, 0, 50);
    try expectNumber(&f, 0.9, 0, 0, 75);
}

test "keyTimes errors: wrong count, out of range, decreasing, not starting at 0, linear not ending at 1" {
    try testing.expect((try make(.{ .values = "0;1;2", .key_times = "0;1" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .key_times = "0;1.5" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1;2", .key_times = "0;0.6;0.5" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .key_times = "0.1;1" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .key_times = "0;0.9" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .key_times = "0;x" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .key_times = "0;;1" }, additive_type)) == null);
    // A trailing ';' and white space after it are ignored
    // (scripted/keytimes-attribute-trailing-semi.html).
    var f = (try make(.{ .values = "0; 1", .key_times = "0; 1; " }, additive_type)).?;
    f.deinit();
    // from/to/by: two key times.
    try testing.expect((try make(.{ .from = "0", .to = "1", .key_times = "0;0.5;1" }, additive_type)) == null);
    // paced ignores keyTimes, errors included.
    var g = (try make(.{ .values = "0;1", .calc_mode = "paced", .key_times = "bad" }, additive_type)).?;
    g.deinit();
    // An indefinite simple duration ignores keyTimes (3.2.3).
    var h = (try make(.{ .values = "0;1", .key_times = "0;0.5" }, .{ .supports_addition = true, .simple_duration_indefinite = true })).?;
    h.deinit();
}

// ----------------------------------------------------------------------------
// spline (3.2.3, keySplines)
// ----------------------------------------------------------------------------

test "spline: the SMIL 3.2.3 table for values 10;20 over 4 s" {
    const rows = [_]struct { splines: []const u8, at: [3]f64 }{
        .{ .splines = "0 0 1 1", .at = .{ 12.5, 15.0, 17.5 } },
        .{ .splines = ".5 0 .5 1", .at = .{ 11.0, 15.0, 19.0 } },
        .{ .splines = "0 .75 .25 1", .at = .{ 18.0, 19.3, 19.8 } },
        .{ .splines = "1,0,.25,.25", .at = .{ 10.1, 10.6, 16.9 } },
    };
    for (rows) |row| {
        var f = (try make(.{ .values = "10; 20", .key_times = "0; 1", .calc_mode = "spline", .key_splines = row.splines }, additive_type)).?;
        defer f.deinit();
        for (row.at, 0..) |expected, i| {
            const got = (try numberAt(&f, @as(f64, @floatFromInt(i + 1)) / 4.0, 0, 0)).?;
            // The table's values are "approximate" to one decimal (0 .75 .25 1
            // after 1 s is 18.1).
            try testing.expectApproxEqAbs(expected, got, 0.15);
        }
    }
}

test "spline errors: none given, wrong count, out of range; keySplines ignored unless spline" {
    try testing.expect((try make(.{ .values = "0;1", .calc_mode = "spline" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1;2", .calc_mode = "spline", .key_splines = "0 0 1 1" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .calc_mode = "spline", .key_splines = "0 0 1.5 1" }, additive_type)) == null);
    try testing.expect((try make(.{ .values = "0;1", .calc_mode = "spline", .key_splines = "0 0 1" }, additive_type)) == null);
    var f = (try make(.{ .values = "0;1", .key_splines = "garbage" }, additive_type)).?;
    f.deinit();
    // A trailing ';' is ignored.
    var g = (try make(.{ .values = "0;1", .calc_mode = "spline", .key_splines = "0 0 1 1;" }, additive_type)).?;
    g.deinit();
    // SMIL 3.2.3's last keySplines example (from-to, keyTimes "0; 0.7",
    // spline) contradicts its own normative rule that a linear or spline
    // keyTimes list ends at 1, which SVG Animations 2 2.10 repeats; the rule
    // decides, as in Blink (SVGAnimationElement::CheckAnimationParameters).
    var h = (try make(.{ .from = "10", .to = "20", .calc_mode = "spline", .key_times = "0; 0.7", .key_splines = ".5 0 .5 1" }, additive_type));
    try testing.expect(h == null);
    if (h) |*x| x.deinit();
}

// ----------------------------------------------------------------------------
// paced (SVG Animations 2 2.8)
// ----------------------------------------------------------------------------

test "paced: key times from the distances; keyTimes ignored" {
    // SMIL 3.2.3: values="0; 10; 100" paced - 10 at 1 s of 10.
    var f = (try make(.{ .values = "0; 10; 100", .calc_mode = "paced", .key_times = "0;0.5;1" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.05, 0, 0, 5);
    try expectNumber(&f, 0.1, 0, 0, 10);
    try expectNumber(&f, 0.55, 0, 0, 55);
    // All distances 0: even spacing.
    var times: [4]f64 = undefined;
    try testing.expect(af.pacedKeyTimes(&.{ 0, 0 }, &times) == null);
}

// ----------------------------------------------------------------------------
// from-to, to, by, from-by and their discrete forms
// ----------------------------------------------------------------------------

test "from-to: interpolate from 'from' to 'to'; discrete: from for the first half, to after" {
    var f = (try make(.{ .from = "50", .to = "100" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.5, 0, 999, 75);
    try expectNumber(&f, 1, 0, 999, 100);

    // A type with no addition: "from" up to and including the half, "to"
    // after it (Chrome and Safari; ruling small9-1, see the from-to tests
    // below).
    var d = (try make(.{ .from = "userSpaceOnUse", .to = "objectBoundingBox" }, discrete_type)).?;
    defer d.deinit();
    try expectSample(&d, 0.4999, 0, 0, 0);
    try expectSample(&d, 0.5, 0, 0, 0);
    try expectSample(&d, 0.5001, 1, 1, 0);
    try expectSample(&d, 1, 1, 1, 0);

    // Discrete from-to with keyTimes: "to" after the second key time.
    var k = (try make(.{ .from = "a", .to = "b", .key_times = "0; 0.25", .calc_mode = "discrete" }, discrete_type)).?;
    defer k.deinit();
    try expectSample(&k, 0.2, 0, 0, 0);
    try expectSample(&k, 0.25, 0, 0, 0);
    try expectSample(&k, 0.2501, 1, 1, 0);
}

// Ruling small9-1 (golden rule 2, no newer spec, Chrome + Safari against
// Firefox): a from-to or to-animation sampled discretely takes Blink's and
// WebKit's one from-to rule. svg/animations/svgboolean-animation-1.html
// samples a boolean from-to at exactly 2.0 s of 4 s and expects "from".

test "small9 R1: a type with no addition keeps 'from' at exactly the half of a from-to, and the underlying value of a to-animation" {
    var d = (try make(.{ .from = "false", .to = "true" }, discrete_type)).?;
    defer d.deinit();
    try expectSample(&d, 0.5, 0, 0, 0);
    try expectSample(&d, 0.500001, 1, 1, 0);
    // calcMode paced written: the same.
    var p = (try make(.{ .from = "false", .to = "true", .calc_mode = "paced" }, discrete_type)).?;
    defer p.deinit();
    try expectSample(&p, 0.5, 0, 0, 0);
    try expectSample(&p, 0.75, 1, 1, 0);

    // A to-animation: the underlying value (no contribution) at the half.
    var t = (try make(.{ .to = "b" }, discrete_type)).?;
    defer t.deinit();
    try testing.expect((try af.effectValue([]const u8, StringOps{}, &t, &.{"b"}, t.sample(0.5, null), 0, null)) == null);
    try testing.expectEqualStrings("b", (try af.effectValue([]const u8, StringOps{}, &t, &.{"b"}, t.sample(0.500001, null), 0, null)).?);
    // The end of the simple duration is "to" (Blink: percentage == 1).
    try expectSample(&t, 1, 1, 1, 0);
}

test "small9 R2: calcMode discrete from-to or to with keyTimes switches after the second key time, for any type" {
    var k = (try make(.{ .from = "10", .to = "20", .key_times = "0;0.25", .calc_mode = "discrete" }, additive_type)).?;
    defer k.deinit();
    try expectSample(&k, 0.2499, 0, 0, 0);
    try expectSample(&k, 0.25, 0, 0, 0);
    try expectSample(&k, 0.2501, 1, 1, 0);
    try expectNumber(&k, 0.25, 0, 0, 10);
    try expectNumber(&k, 0.26, 0, 0, 20);

    var t = (try make(.{ .to = "20", .key_times = "0;0.25", .calc_mode = "discrete" }, additive_type)).?;
    defer t.deinit();
    try expectSample(&t, 0.25, 0, 0, 0);
    try expectSample(&t, 0.2501, 1, 1, 0);
}

test "small9 R3: a type with no addition ignores calcMode linear's keyTimes 0;1 and switches after the half" {
    var d = (try make(.{ .from = "false", .to = "true", .key_times = "0;1" }, discrete_type)).?;
    defer d.deinit();
    try expectSample(&d, 0.25, 0, 0, 0);
    try expectSample(&d, 0.5, 0, 0, 0);
    try expectSample(&d, 0.75, 1, 1, 0);
    try expectSample(&d, 1, 1, 1, 0);
}

test "small9 unchanged: calcMode discrete without keyTimes switches AT the half; values lists switch at each boundary" {
    // Written discrete: Blink and WebKit snap the percentage to 0 below the
    // half and 1 from it, Gecko floors - all three "to" at exactly 0.5
    // (svg/animations/animate-elem-02-t-drt.html samples 2.0 s of 4 s).
    var n = (try make(.{ .from = "200", .to = "20", .calc_mode = "discrete" }, additive_type)).?;
    defer n.deinit();
    try expectSample(&n, 0.4999, 0, 0, 0);
    try expectSample(&n, 0.5, 1, 1, 0);
    var b = (try make(.{ .from = "false", .to = "true", .calc_mode = "discrete" }, discrete_type)).?;
    defer b.deinit();
    try expectSample(&b, 0.5, 1, 1, 0);
    var t = (try make(.{ .to = "b", .calc_mode = "discrete" }, discrete_type)).?;
    defer t.deinit();
    try testing.expectEqualStrings("b", (try af.effectValue([]const u8, StringOps{}, &t, &.{"b"}, t.sample(0.5, null), 0, null)).?);

    // A values list: floor(p * n) in all three browsers.
    var v = (try make(.{ .values = "false;true" }, discrete_type)).?;
    defer v.deinit();
    try expectSample(&v, 0.5, 1, 1, 0);
    var w = (try make(.{ .values = "a;b;c", .key_times = "0;0.25;0.5", .calc_mode = "discrete" }, discrete_type)).?;
    defer w.deinit();
    try expectSample(&w, 0.25, 1, 1, 0);
    try expectSample(&w, 0.5, 2, 2, 0);
}

test "to: from the underlying value; discrete to (SVG 2.10): the underlying value for the first half" {
    // SMIL 3.3.6 figure 5's A2 alone over x = 0: f(t) = t/d * 10.
    var f = (try make(.{ .to = "10" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.3, 0, 0, 3);
    try expectNumber(&f, 0.3, 0, -3, -3 + 13 * 0.3);
    // Neither additive nor cumulative.
    var g = (try make(.{ .to = "10", .additive = "sum", .accumulate = "sum" }, additive_type)).?;
    defer g.deinit();
    try expectNumber(&g, 1, 2, 4, 10);

    var d = (try make(.{ .to = "b" }, discrete_type)).?;
    defer d.deinit();
    // The first half is the underlying value: no contribution.
    const v = try af.effectValue([]const u8, StringOps{}, &d, &.{"b"}, d.sample(0.3, null), 0, null);
    try testing.expect(v == null);
    const w = try af.effectValue([]const u8, StringOps{}, &d, &.{"b"}, d.sample(0.6, null), 0, null);
    try testing.expectEqualStrings("b", w.?);
}

test "by: additive from a delta of 0; from-by: from 'from' to from+by" {
    // SMIL 3.2.2: width 40, by="30" -> 70.
    var f = (try make(.{ .by = "30" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0, 0, 40, 40);
    try expectNumber(&f, 0.5, 0, 40, 55);
    try expectNumber(&f, 1, 0, 40, 70);
    // from="50" by="25" -> 50 to 75, the underlying value ignored.
    var g = (try make(.{ .from = "50", .by = "25" }, additive_type)).?;
    defer g.deinit();
    try expectNumber(&g, 0.5, 0, 999, 62.5);
    try expectNumber(&g, 1, 0, 999, 75);
    // A type with no addition has no by animation.
    try testing.expect((try make(.{ .by = "x" }, discrete_type)) == null);
    try testing.expect((try make(.{ .from = "a", .by = "x" }, discrete_type)) == null);
}

// ----------------------------------------------------------------------------
// accumulate (3.3.1) and additive (3.3.6)
// ----------------------------------------------------------------------------

test "accumulate: each iteration adds the last value times the iteration" {
    // SMIL 3.3.1's formula f_i(t) = (ve * i) + f(t), ve the last value
    // specified (here "to"). The prose of its from="10px" to="20px" example
    // ("20 to 30 in the next 5 seconds ... 110") adds to - from instead; the
    // normative formula decides, as Blink computes it (ComputeAnimatedNumber:
    // + to_at_end_of_duration * repeat_count).
    var f = (try make(.{ .from = "10", .to = "20", .accumulate = "sum" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.5, 1, 20, 35);
    try expectNumber(&f, 1, 9, 20, 200);
    // values="0; 15; 10" additive=sum accumulate=sum over width 20: 30 after
    // the first iteration, 45 at the second's bulge, 120 after ten.
    var g = (try make(.{ .values = "0; 15; 10", .additive = "sum", .accumulate = "sum" }, additive_type)).?;
    defer g.deinit();
    try expectNumber(&g, 1, 0, 20, 30);
    try expectNumber(&g, 0.5, 1, 20, 45);
    try expectNumber(&g, 1, 9, 20, 120);
}

test "additive=sum adds to the underlying value; replace does not" {
    var f = (try make(.{ .from = "0", .to = "10", .additive = "sum" }, additive_type)).?;
    defer f.deinit();
    try expectNumber(&f, 0.5, 0, 20, 25);
    var g = (try make(.{ .from = "0", .to = "10", .additive = "replace" }, additive_type)).?;
    defer g.deinit();
    try expectNumber(&g, 0.5, 0, 20, 5);
    // additive and accumulate are ignored for a type with no addition.
    var d = (try make(.{ .values = "a;b", .additive = "sum", .accumulate = "sum" }, discrete_type)).?;
    defer d.deinit();
    const v = try af.effectValue([]const u8, StringOps{}, &d, &.{ "a", "b" }, d.sample(0.7, null), 3, "base");
    try testing.expectEqualStrings("b", v.?);
}

test "calcMode: unknown values are linear (Chrome and Safari)" {
    var f = (try make(.{ .values = "0;1", .calc_mode = "bogus" }, additive_type)).?;
    defer f.deinit();
    try testing.expectEqual(af.CalcMode.linear, f.calc_mode);
    var g = (try make(.{ .values = "0;1", .calc_mode = "discrete" }, additive_type)).?;
    defer g.deinit();
    try testing.expectEqual(af.CalcMode.discrete, g.calc_mode);
}

const StringOps = struct {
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
