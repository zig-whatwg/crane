//! /performance/'s charts as inline SVG, drawn by the generator (the results-site rules: the
//! content is in the HTML and every number is in the HTML beside its chart; no script is needed,
//! and each point carries a native tooltip). The classes are the WPT site's chart classes
//! (site.css: .chart-svg, .grid, .axis, .hit) plus the page's own (report.zig `style`), so light
//! and dark both read.
//!
//! - `trendChart`: one measure of Crane over its measurement rounds, as a share of its first
//!   round (1.0 = the same), on a linear scale from 0: ONE line, each point labelled with its
//!   value, the first round's level (100%) drawn as the reference line. The user, 2026-11-07,
//!   on the chart it replaces (one line per browser on a log scale, with a CPU-target point and
//!   a dashed step): "this graph is confusing for tracking Crane's progress". A point is a
//!   measurement round, never a methodology control (report.zig `progress`).
//! - `sparkline`: one workload's figure over the same rounds, for a table row.

const std = @import("std");
const Io = std.Io;
const html = @import("site_html");
const W = *Io.Writer;

/// One measurement round on the x axis: "Round 1", and under it the window's date and Crane's
/// commit.
pub const Point = struct {
    label: []const u8,
    /// The label where the whole one would collide with its neighbours: the round's number.
    short: []const u8 = "",
    date: []const u8 = "",
    commit: []const u8 = "",
};

pub const Trend = struct {
    /// The whole chart's accessible name: what it shows and its range.
    aria: []const u8,
    /// One per point: the share of the first round's figure (1.0 = the same), null where
    /// there is none.
    values: []const ?f64,
    /// One tooltip per point.
    titles: []const []const u8,
    /// What the points' short labels are ("Round"): drawn once under the axis when they are used.
    x_title: []const u8 = "",
    width: f64 = 360,
    height: f64 = 232,
    /// Each point's place on the x axis, 0 (the first) to 1 (the last): a date scale
    /// (`dateScale`). Null: the points evenly spaced, one round per step.
    x_at: ?[]const f64 = null,
    /// The changes of method on this chart, in order (`Break`): each one's marker, label and
    /// break in the line. Several stack their labels above the plot, the latest nearest it.
    breaks: []const Break = &.{},
};

/// A change of method just before a point (docs/performance.md, "The Linux series": round 14L
/// follows round 14 on another host and another measure; and from the first round that timed the
/// crane in place of the retired console, a change of instrument, GitHub #549): a marker between
/// the point and the one before, labelled, and the line broken there - the two sides are joined
/// only through their common point, never by a segment that reads as a change.
pub const Break = struct {
    before: usize,
    label: []const u8,
};

/// The days since 1970-01-01 of an ISO date ("2026-12-10"); null for anything else.
pub fn dayOf(date: []const u8) ?i64 {
    if (date.len < 10 or date[4] != '-' or date[7] != '-') return null;
    const y = std.fmt.parseInt(i64, date[0..4], 10) catch return null;
    const mo = std.fmt.parseInt(i64, date[5..7], 10) catch return null;
    const d = std.fmt.parseInt(i64, date[8..10], 10) catch return null;
    if (mo < 1 or mo > 12 or d < 1 or d > 31) return null;
    // Howard Hinnant's days_from_civil: the proleptic Gregorian calendar.
    const yy = if (mo <= 2) y - 1 else y;
    const era = @divFloor(yy, 400);
    const yoe = yy - era * 400;
    const mp = @mod(mo + 9, 12);
    const doy = @divFloor(153 * mp + 2, 5) + d - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}

/// Each date's place between the first and the last (0 to 1), for `Trend.x_at`: a date scale, so
/// that a week of daily points and five weekly rounds take the room their days took. All on one
/// day (or one point): evenly spaced instead. Null when a date does not read.
pub fn dateScale(arena: std.mem.Allocator, dates: []const []const u8) !?[]const f64 {
    const out = try arena.alloc(f64, dates.len);
    var first: i64 = std.math.maxInt(i64);
    var last: i64 = std.math.minInt(i64);
    for (dates) |d| {
        const day = dayOf(d) orelse return null;
        first = @min(first, day);
        last = @max(last, day);
    }
    for (dates, out, 0..) |d, *x, i| {
        if (last == first) {
            x.* = if (dates.len <= 1) 0 else @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(dates.len - 1));
        } else x.* = @as(f64, @floatFromInt(dayOf(d).? - first)) / @as(f64, @floatFromInt(last - first));
    }
    return out;
}

/// The height of one change of method's label line above a trend's plot.
const break_row = 12.0;

const pad = struct {
    const l = 42.0;
    const r = 10.0;
    const t = 24.0;
    /// Three lines of x label: the round, the date, the commit.
    const b = 60.0;
    /// The first and the last point sit this far inside the plot, so their labels fit.
    const inset = 40.0;
};

/// Below this many units between two points, an x label is the round alone (no date, no
/// commit: they would collide).
const full_label_spacing = 84.0;

/// The width of one character of an x label (.x-round: 12px, weight 600) and of a value label
/// (.trend-value: 12px, weight 600), in the chart's units, with room to breathe: what the
/// spacing rules below and their tests measure with.
const x_round_char = 7.4;
const value_char = 7.4;

/// The scale of a trend: from 0 to its top, 100% or the data's highest point, whichever is
/// higher, rounded up to a whole grid step - 25% up to 150%, 50% up to 300%, 100% beyond.
pub const Scale = struct { top: f64, step: f64 };

pub fn scaleOf(hi: f64) Scale {
    const h = @max(1.0, hi);
    const step: f64 = if (h <= 1.5) 0.25 else if (h <= 3.0) 0.5 else 1.0;
    // The epsilon keeps a top that is already a step (100%) from rounding up a step.
    return .{ .top = @ceil(h / step - 1e-9) * step, .step = step };
}

/// How many points apart two labels of `width` must be when neighbouring points are `spacing`
/// apart: 1 where each point's label fits.
fn strideFor(width: f64, spacing: f64) usize {
    if (spacing <= 0 or spacing >= width) return 1;
    return @intFromFloat(@ceil(width / spacing));
}

/// A share as a whole percentage ("81%", "0%"); a small one that is not whole keeps its decimal
/// ("12.5%").
fn writePercent(w: W, ratio: f64) !void {
    const pct = ratio * 100;
    if (ratio < 0.2 and @abs(pct - @round(pct)) > 1e-9) return w.print("{d:.1}%", .{pct});
    try w.print("{d}%", .{@as(u64, @intFromFloat(@round(pct)))});
}

pub fn trendChart(w: W, points: []const Point, t: Trend) !void {
    var hi: f64 = 0;
    for (t.values) |v| if (v) |x| {
        hi = @max(hi, x);
    };
    const s = scaleOf(hi);
    // Each change of method's label has a line of its own above the plot: the plot starts one
    // line lower for each beyond the first.
    const extra_rows: f64 = @floatFromInt(if (t.breaks.len > 1) t.breaks.len - 1 else 0);
    const top_pad = pad.t + break_row * extra_rows;
    const ih = t.height - top_pad - pad.b;
    const x0 = pad.l + pad.inset;
    const x1 = t.width - pad.r - pad.inset;
    const n = points.len;
    const even = if (n <= 1) x1 - x0 else (x1 - x0) / @as(f64, @floatFromInt(n - 1));
    const geo = struct {
        x0: f64,
        x1: f64,
        spacing: f64,
        n: usize,
        ih: f64,
        top: f64,
        t0: f64,
        at: ?[]const f64,
        fn x(g: @This(), i: usize) f64 {
            if (g.at) |at| return g.x0 + (g.x1 - g.x0) * at[i];
            if (g.n <= 1) return g.x0 + g.spacing / 2;
            return g.x0 + g.spacing * @as(f64, @floatFromInt(i));
        }
        fn y(g: @This(), v: f64) f64 {
            return g.t0 + g.ih * (1 - v / g.top);
        }
    }{ .x0 = x0, .x1 = x1, .spacing = even, .n = n, .ih = ih, .top = s.top, .t0 = top_pad, .at = if (t.x_at) |at| (if (at.len == n) at else null) else null };
    // On a date scale the labels' room is the closest two DISTINCT places' (two rounds of one
    // day share a place, and one label).
    const spacing = if (geo.at) |at| blk: {
        var closest: f64 = x1 - x0;
        for (1..n) |i| {
            const gap = (at[i] - at[i - 1]) * (x1 - x0);
            if (gap > 1e-9) closest = @min(closest, gap);
        }
        break :blk closest;
    } else even;

    try w.print("<svg class=\"chart-svg trend-svg\" viewBox=\"0 0 {d} {d}\" width=\"{d}\" height=\"{d}\" role=\"img\" aria-label=\"", .{ t.width, t.height, t.width, t.height });
    try html.text(w, t.aria);
    try w.writeAll("\">");
    // The grid, every step from 0 to the top, labelled; 0 is the axis, and 100% - the first
    // round's own level - the reference line.
    const steps: usize = @intFromFloat(@round(s.top / s.step));
    for (0..steps + 1) |k| {
        const v = s.step * @as(f64, @floatFromInt(k));
        const y = geo.y(v);
        const class = if (k == 0) "axis" else if (@abs(v - 1.0) < 1e-9) "ref" else "grid";
        try w.print("<line class=\"{s}\" x1=\"{d:.1}\" x2=\"{d:.1}\" y1=\"{d:.1}\" y2=\"{d:.1}\"/>", .{ class, pad.l, t.width - pad.r, y, y });
        try w.print("<text x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"end\">", .{ pad.l - 6, y + 4 });
        try writePercent(w, v);
        try w.writeAll("</text>");
    }
    // The x labels: the round; under it its date and Crane's commit, where they fit. Where the
    // whole label ("Round 6") would run into its neighbour, each point carries its short label
    // (the round's number) and the axis says once what the numbers are; where even those would
    // collide, every k-th round is labelled, counted back from the latest, which always is.
    const full = n <= 1 or spacing >= full_label_spacing;
    const base = top_pad + ih;
    var longest: usize = 0;
    var longest_short: usize = 0;
    for (points) |p| {
        longest = @max(longest, p.label.len);
        longest_short = @max(longest_short, if (p.short.len > 0) p.short.len else p.label.len);
    }
    const whole = n <= 1 or spacing >= @as(f64, @floatFromInt(longest)) * x_round_char;
    const x_stride = if (whole) 1 else strideFor(@as(f64, @floatFromInt(longest_short)) * x_round_char, spacing);
    if (!whole and t.x_title.len > 0) {
        try w.print("<text class=\"x-title\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"middle\">", .{ (x0 + x1) / 2, base + 32 });
        try html.text(w, t.x_title);
        try w.writeAll("</text>");
    }
    for (points, 0..) |p, i| {
        if ((n - 1 - i) % x_stride != 0) continue;
        // Two rounds in one place (14 and 14L, one day): the later one's label alone.
        if (i + 1 < n and @abs(geo.x(i + 1) - geo.x(i)) < 1e-9) continue;
        const x = geo.x(i);
        try w.print("<text class=\"x-round\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"middle\">", .{ x, base + 17 });
        try html.text(w, if (!whole and p.short.len > 0) p.short else p.label);
        try w.writeAll("</text>");
        if (!full) continue;
        if (p.date.len > 0) {
            try w.print("<text class=\"x-date\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"middle\">", .{ x, base + 32 });
            try html.text(w, p.date);
            try w.writeAll("</text>");
        }
        if (p.commit.len > 0) {
            try w.print("<text class=\"x-commit\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"middle\">", .{ x, base + 46 });
            try html.text(w, p.commit);
            try w.writeAll("</text>");
        }
    }
    // Each change of method: a marker between the two points, labelled at its top - the first
    // change's label on the top line, each later one's a line lower, nearer the plot.
    for (t.breaks, 0..) |b, k| if (b.before > 0 and b.before < n) {
        const bx = (geo.x(b.before - 1) + geo.x(b.before)) / 2;
        const label_y = pad.t - 12 + break_row * @as(f64, @floatFromInt(k));
        try w.print("<line class=\"break\" x1=\"{d:.1}\" x2=\"{d:.1}\" y1=\"{d:.1}\" y2=\"{d:.1}\"/>", .{ bx, bx, label_y + 4, base });
        try w.print("<text class=\"break-label\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"{s}\">", .{ bx, label_y, if (bx > t.width / 2) "end" else "start" });
        try html.text(w, b.label);
        try w.writeAll("</text>");
    };
    // ONE line through every round with a figure; a round without one breaks it, and so does a
    // change of method.
    try w.writeAll("<path class=\"trend-line\" d=\"");
    var pen = false;
    for (t.values, 0..) |v, i| {
        for (t.breaks) |b| if (i == b.before) {
            pen = false;
        };
        const x = v orelse {
            pen = false;
            continue;
        };
        try w.print("{s}{d:.1} {d:.1}", .{ if (pen) " L" else if (i == 0) "M" else " M", geo.x(i), geo.y(x) });
        pen = true;
    }
    try w.writeAll("\"/>");
    // Each round's dot, its value above it, and its tooltip. Every round keeps its dot and its
    // tooltip; the value is written above the first round, the latest, and every k-th counted
    // back from the latest, as many as fit side by side (every number is in the HTML beside
    // the chart: report.zig lists each round).
    const value_width = 4 * value_char; // "100%"
    const v_stride = if (n <= 1) 1 else strideFor(value_width, spacing);
    for (t.values, 0..) |v, i| {
        const x = v orelse continue;
        const cx = geo.x(i);
        const cy = geo.y(x);
        try w.print("<g><circle class=\"hit\" cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"10\"/><circle class=\"trend-dot\" cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"4.5\"/>", .{ cx, cy, cx, cy });
        const last = i == n - 1;
        const on_stride = (n - 1 - i) % v_stride == 0;
        // The first round's value is always written, so a strided one too close to it is not.
        const clear_of_first = last or @as(f64, @floatFromInt(i)) * spacing >= value_width;
        const shares_place = i + 1 < n and @abs(geo.x(i + 1) - cx) < 1e-9 and t.values[i + 1] != null;
        if (!shares_place and (i == 0 or (on_stride and clear_of_first))) {
            try w.print("<text class=\"trend-value\" x=\"{d:.1}\" y=\"{d:.1}\" text-anchor=\"middle\">", .{ cx, cy - 10 });
            try writePercent(w, x);
            try w.writeAll("</text>");
        }
        try w.writeAll("<title>");
        try html.text(w, t.titles[i]);
        try w.writeAll("</title></g>");
    }
    try w.writeAll("</svg>");
}

/// One row's figure over the rounds: its own scale (min to max, widened to span at least 20% of
/// the largest figure - the 10% noise band either side, report.zig `noiseBand` - so a move within
/// noise draws nearly flat instead of the sparkline's full height) and a dot on the latest round.
/// Nothing when fewer than two rounds have a figure.
const sw: f64 = 96;
const sh: f64 = 26;
const sp: f64 = 3;

pub fn sparkline(w: W, aria: []const u8, values: []const ?f64) !void {
    var lo: f64 = std.math.floatMax(f64);
    var hi: f64 = -std.math.floatMax(f64);
    var n: usize = 0;
    var last: usize = 0;
    for (values, 0..) |v, i| if (v) |x| {
        lo = @min(lo, x);
        hi = @max(hi, x);
        n += 1;
        last = i;
    };
    if (n < 2) return;
    const span = @max(@abs(hi) * 0.2, 1e-9);
    if (hi - lo < span) {
        const mid = (hi + lo) / 2;
        lo = mid - span / 2;
        hi = mid + span / 2;
    }
    const step = (sw - 2 * sp) / @as(f64, @floatFromInt(@max(values.len, 2) - 1));
    try w.print("<svg class=\"chart-svg spark\" viewBox=\"0 0 {d} {d}\" width=\"{d}\" height=\"{d}\" role=\"img\" aria-label=\"", .{ sw, sh, sw, sh });
    try html.text(w, aria);
    try w.writeAll("\">");
    const y = struct {
        fn f(v: f64, l: f64, h: f64) f64 {
            return sp + (sh - 2 * sp) * (1 - (v - l) / (h - l));
        }
    }.f;
    var prev: ?usize = null;
    for (values, 0..) |v, i| {
        const x = v orelse continue;
        if (prev) |j| try w.print("<line class=\"spark-line\" x1=\"{d:.1}\" x2=\"{d:.1}\" y1=\"{d:.1}\" y2=\"{d:.1}\"/>", .{
            sp + step * @as(f64, @floatFromInt(j)),
            sp + step * @as(f64, @floatFromInt(i)),
            y(values[j].?, lo, hi),
            y(x, lo, hi),
        });
        prev = i;
    }
    try w.print("<circle class=\"spark-dot\" cx=\"{d:.1}\" cy=\"{d:.1}\" r=\"2.5\"/>", .{ sp + step * @as(f64, @floatFromInt(last)), y(values[last].?, lo, hi) });
    try w.writeAll("</svg>");
}

const testing = std.testing;

test "Crane's trend: one line, each point labelled with its value, round 0's level the reference, no dashed segment" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const points = [_]Point{
        .{ .label = "Round 0", .date = "2026-11-06", .commit = "9b0f1b1f382" },
        .{ .label = "Round 1", .date = "2026-11-06", .commit = "0b6101f5f65" },
    };
    try trendChart(&out.writer, &points, .{ .aria = "Crane's time as a share of round 0's", .values = &.{ 1.0, 0.812 }, .titles = &.{ "a", "b" } });
    const svg = out.written();
    try testing.expect(std.mem.startsWith(u8, svg, "<svg class=\"chart-svg trend-svg\" viewBox=\"0 0 360 232\""));
    try testing.expect(std.mem.endsWith(u8, svg, "</svg>"));
    try testing.expect(std.mem.indexOf(u8, svg, "aria-label=\"Crane&#39;s time as a share of round 0&#39;s\"") != null);
    // ONE line: one path through every point.
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "class=\"trend-line\""));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "<path"));
    // Each point labelled with its value, a dot and a tooltip each.
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "<text class=\"trend-value\""));
    try testing.expect(std.mem.indexOf(u8, svg, ">100%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg, ">81%</text>") != null);
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "class=\"trend-dot\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "<title>"));
    // The x labels: the round, the date, the commit.
    try testing.expect(std.mem.indexOf(u8, svg, ">Round 0</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg, ">Round 1</text>") != null);
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, ">2026-11-06</text>"));
    try testing.expect(std.mem.indexOf(u8, svg, ">0b6101f5f65</text>") != null);
    // The scale: 0% to 100% in steps of 25%; 100% (round 0's level) is the reference line.
    try testing.expect(std.mem.indexOf(u8, svg, ">0%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg, ">25%</text>") != null);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "class=\"ref\""));
    // No dashed segment, no hollow point, no mark: a point is a round.
    try testing.expect(std.mem.indexOf(u8, svg, "dash") == null);
    try testing.expect(std.mem.indexOf(u8, svg, "step-target") == null);
    try testing.expect(std.mem.indexOf(u8, svg, "hollow") == null);
    try testing.expect(std.mem.indexOf(u8, svg, "mark-line") == null);
}

test "the trend's value labels: 100% and 81%, the whole percentage" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const points = [_]Point{ .{ .label = "Round 0" }, .{ .label = "Round 1" } };
    try trendChart(&out.writer, &points, .{ .aria = "t", .values = &.{ 1.0, 0.812 }, .titles = &.{ "a", "b" } });
    const svg = out.written();
    const first = std.mem.indexOf(u8, svg, "<text class=\"trend-value\"").?;
    try testing.expect(std.mem.indexOf(u8, svg[first..], ">100%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg[first..], ">81%</text>") != null);
}

test "the scale: from 0 to 100% or the data's top, in whole steps" {
    try testing.expectEqual(Scale{ .top = 1.0, .step = 0.25 }, scaleOf(0.7));
    try testing.expectEqual(Scale{ .top = 1.0, .step = 0.25 }, scaleOf(1.0));
    try testing.expectEqual(Scale{ .top = 1.25, .step = 0.25 }, scaleOf(1.2));
    try testing.expectEqual(Scale{ .top = 2.0, .step = 0.5 }, scaleOf(1.7));
    try testing.expectEqual(Scale{ .top = 5.0, .step = 1.0 }, scaleOf(4.2));
    // A round that got slower reaches above 100%: the axis goes to its step.
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const points = [_]Point{ .{ .label = "Round 0" }, .{ .label = "Round 1" }, .{ .label = "Round 2" } };
    try trendChart(&out.writer, &points, .{ .aria = "m", .values = &.{ 1.0, 1.16, null }, .titles = &.{ "a", "b", "" } });
    const svg = out.written();
    try testing.expect(std.mem.indexOf(u8, svg, ">125%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg, ">116%</text>") != null);
    // A round with no figure has no dot, no label, no tooltip.
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "class=\"trend-dot\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "<title>"));
}

test "many rounds: an x label is the round alone where the date and commit would collide" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var points: [8]Point = undefined;
    var values: [8]?f64 = undefined;
    var titles: [8][]const u8 = undefined;
    const labels = [_][]const u8{ "Round 0", "Round 1", "Round 2", "Round 3", "Round 4", "Round 5", "Round 6", "Round 7" };
    for (&points, &values, &titles, labels, 0..) |*p, *v, *t, l, i| {
        p.* = .{ .label = l, .date = "2026-11-06", .commit = "0b6101f5f65" };
        v.* = 1.0 - 0.05 * @as(f64, @floatFromInt(i));
        t.* = "x";
    }
    try trendChart(&out.writer, &points, .{ .aria = "t", .values = &values, .titles = &titles });
    const svg = out.written();
    // This test used to require all eight "Round N" labels: at this spacing (32.6 units for a
    // 52-unit label) that is the overlap the user reported on 2026-11-11. Points with no short
    // label are thinned instead: the latest is labelled and no two labels overlap.
    var buf: [16]Label = undefined;
    const rounds = try labelsOf(svg, "x-round", &buf);
    try testing.expectEqualStrings("Round 7", rounds[rounds.len - 1].text);
    try testing.expect(rounds.len < 8);
    try expectNoOverlap(rounds, x_round_char);
    try testing.expect(std.mem.indexOf(u8, svg, ">2026-11-06</text>") == null);
    try testing.expect(std.mem.indexOf(u8, svg, ">0b6101f5f65</text>") == null);
}

/// Every `class="<class>"` text of an SVG: its x and its content.
const Label = struct { x: f64, text: []const u8 };

fn labelsOf(svg: []const u8, comptime class: []const u8, buf: []Label) ![]Label {
    const open = "<text class=\"" ++ class ++ "\" x=\"";
    var n: usize = 0;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, svg, at, open)) |i| {
        const xs = i + open.len;
        const xe = std.mem.indexOfScalarPos(u8, svg, xs, '"').?;
        const ts = std.mem.indexOfScalarPos(u8, svg, xe, '>').? + 1;
        const te = std.mem.indexOfPos(u8, svg, ts, "</text>").?;
        buf[n] = .{ .x = try std.fmt.parseFloat(f64, svg[xs..xe]), .text = svg[ts..te] };
        n += 1;
        at = te;
    }
    return buf[0..n];
}

/// No two neighbouring centred labels overlap, by the widths the chart itself assumes.
fn expectNoOverlap(labels: []const Label, char_width: f64) !void {
    for (labels[0 .. labels.len - 1], labels[1..]) |a, b| {
        const need = (@as(f64, @floatFromInt(a.text.len)) + @as(f64, @floatFromInt(b.text.len))) / 2 * char_width;
        if (b.x - a.x < need) {
            std.debug.print("labels '{s}' at {d:.1} and '{s}' at {d:.1} overlap: {d:.1} apart, {d:.1} needed\n", .{ a.text, a.x, b.text, b.x, b.x - a.x, need });
            return error.LabelsOverlap;
        }
    }
}

fn trendOf(comptime n: usize, out: *Io.Writer.Allocating) !void {
    var points: [n]Point = undefined;
    var values: [n]?f64 = undefined;
    var titles: [n][]const u8 = undefined;
    var names: [n][16]u8 = undefined;
    var numbers: [n][8]u8 = undefined;
    for (&points, &values, &titles, 0..) |*p, *v, *t, i| {
        const label = try std.fmt.bufPrint(&names[i], "Round {d}", .{i});
        const number = try std.fmt.bufPrint(&numbers[i], "{d}", .{i});
        p.* = .{ .label = label, .short = number, .date = "2026-11-06", .commit = "0b6101f5f65" };
        v.* = 1.0 - 0.02 * @as(f64, @floatFromInt(i));
        t.* = "x";
    }
    try trendChart(&out.writer, &points, .{ .aria = "t", .values = &values, .titles = &titles, .x_title = "Round" });
}

test "seven rounds (the user, 2026-11-11: 'the x-axis label is starting to get crowded'): bare round numbers under one axis title, none overlapping" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try trendOf(7, &out);
    const svg = out.written();
    var buf: [64]Label = undefined;
    const rounds = try labelsOf(svg, "x-round", &buf);
    // Every round is still labelled, by its number alone.
    try testing.expectEqual(@as(usize, 7), rounds.len);
    try testing.expectEqualStrings("0", rounds[0].text);
    try testing.expectEqualStrings("6", rounds[6].text);
    try testing.expect(std.mem.indexOf(u8, svg, ">Round 6</text>") == null);
    try expectNoOverlap(rounds, x_round_char);
    // What the numbers are is said once, under them.
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "<text class=\"x-title\""));
    try testing.expect(std.mem.indexOf(u8, svg, ">Round</text>") != null);
    // Seven values still fit above their points.
    var vbuf: [64]Label = undefined;
    const vals = try labelsOf(svg, "trend-value", &vbuf);
    try testing.expectEqual(@as(usize, 7), vals.len);
    try expectNoOverlap(vals, value_char);
}

test "five rounds: the whole word still fits, and there is no axis title" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try trendOf(5, &out);
    const svg = out.written();
    var buf: [64]Label = undefined;
    const rounds = try labelsOf(svg, "x-round", &buf);
    try testing.expectEqual(@as(usize, 5), rounds.len);
    try testing.expectEqualStrings("Round 4", rounds[4].text);
    try expectNoOverlap(rounds, x_round_char);
    try testing.expectEqual(@as(usize, 0), std.mem.count(u8, svg, "<text class=\"x-title\""));
}

test "forty rounds: labels are thinned, the latest round and value always labelled, none overlapping, every point keeps its dot and tooltip" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try trendOf(40, &out);
    const svg = out.written();
    var buf: [64]Label = undefined;
    const rounds = try labelsOf(svg, "x-round", &buf);
    try testing.expect(rounds.len < 40);
    try testing.expect(rounds.len >= 4);
    try testing.expectEqualStrings("39", rounds[rounds.len - 1].text);
    try expectNoOverlap(rounds, x_round_char);
    var vbuf: [64]Label = undefined;
    const vals = try labelsOf(svg, "trend-value", &vbuf);
    try testing.expect(vals.len < 40);
    try testing.expectEqualStrings("100%", vals[0].text);
    try testing.expectEqualStrings("22%", vals[vals.len - 1].text);
    try expectNoOverlap(vals, value_char);
    // Thinning removes text only: a round is still a dot with its tooltip.
    try testing.expectEqual(@as(usize, 40), std.mem.count(u8, svg, "class=\"trend-dot\""));
    try testing.expectEqual(@as(usize, 40), std.mem.count(u8, svg, "<title>"));
}

test "a date scale: each point's place between the first date and the last; one day or one point evenly spaced; a date that does not read, none" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(@as(?i64, 20_432), dayOf("2025-12-10"));
    try testing.expectEqual(@as(?i64, 0), dayOf("1970-01-01"));
    try testing.expectEqual(@as(?i64, 59), dayOf("1970-03-01"));
    try testing.expectEqual(@as(?i64, null), dayOf("2026-13-01"));
    try testing.expectEqual(@as(?i64, null), dayOf("12/10/2026"));
    const x = (try dateScale(a, &.{ "2026-11-05", "2026-11-06", "2026-11-15" })).?;
    try testing.expectEqual(@as(usize, 3), x.len);
    try testing.expectApproxEqAbs(@as(f64, 0), x[0], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.1), x[1], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1), x[2], 1e-9);
    // Two rounds on the same day are one place: 14 and 14L.
    const same = (try dateScale(a, &.{ "2026-12-03", "2026-12-10", "2026-12-10", "2026-12-17" })).?;
    try testing.expectApproxEqAbs(same[1], same[2], 1e-9);
    const one_day = (try dateScale(a, &.{ "2026-12-10", "2026-12-10" })).?;
    try testing.expectApproxEqAbs(@as(f64, 0), one_day[0], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1), one_day[1], 1e-9);
    try testing.expectEqual(@as(?[]const f64, null), try dateScale(a, &.{ "2026-12-10", "soon" }));
}

test "a date-scaled trend: the points sit at their dates, the first and the last at the plot's insets" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const points = [_]Point{ .{ .label = "Round 0" }, .{ .label = "Round 1" }, .{ .label = "Round 2" } };
    try trendChart(&out.writer, &points, .{ .aria = "t", .values = &.{ 1.0, 0.9, 0.8 }, .titles = &.{ "a", "b", "c" }, .x_at = &.{ 0, 0.1, 1 } });
    const svg = out.written();
    // The plot runs from pad.l + inset (82) to width - pad.r - inset (310): 0.1 of 228 is 22.8.
    try testing.expect(std.mem.indexOf(u8, svg, "class=\"trend-dot\" cx=\"82.0\"") != null);
    try testing.expect(std.mem.indexOf(u8, svg, "class=\"trend-dot\" cx=\"104.8\"") != null);
    try testing.expect(std.mem.indexOf(u8, svg, "class=\"trend-dot\" cx=\"310.0\"") != null);
}

test "a change of method: a marker before the point, its label, and the line broken there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const points = [_]Point{ .{ .label = "13" }, .{ .label = "14" }, .{ .label = "14L" }, .{ .label = "15L" } };
    try trendChart(&out.writer, &points, .{
        .aria = "t",
        .values = &.{ 0.36, 0.35, 0.35, 0.34 },
        .titles = &.{ "a", "b", "c", "d" },
        .x_at = &.{ 0, 0.5, 0.5, 1 },
        .breaks = &.{.{ .before = 2, .label = "method change: macOS wall time -> Linux instructions" }},
    });
    const svg = out.written();
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "class=\"break\""));
    try testing.expect(std.mem.indexOf(u8, svg, "method change: macOS wall time -&gt; Linux instructions</text>") != null);
    // The marker stands where the two points are (x = 196.0, halfway).
    try testing.expect(std.mem.indexOf(u8, svg, "<line class=\"break\" x1=\"196.0\" x2=\"196.0\"") != null);
    // The line: two pieces, the second starting again at the first point after the change.
    const d_start = std.mem.indexOf(u8, svg, "class=\"trend-line\" d=\"").? + "class=\"trend-line\" d=\"".len;
    const d = svg[d_start..std.mem.indexOfScalarPos(u8, svg, d_start, '"').?];
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, d, " M"));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, d, " L"));
    // Without a change there is no marker.
    var plain: Io.Writer.Allocating = .init(a);
    try trendChart(&plain.writer, &points, .{ .aria = "t", .values = &.{ 0.36, 0.35, 0.35, 0.34 }, .titles = &.{ "a", "b", "c", "d" } });
    try testing.expect(std.mem.indexOf(u8, plain.written(), "class=\"break\"") == null);
}

test "two changes of method: a marker before each, each label on a line of its own above the plot, the line broken at both" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const points = [_]Point{ .{ .label = "13" }, .{ .label = "14" }, .{ .label = "14L" }, .{ .label = "15L" }, .{ .label = "16L" }, .{ .label = "17L" } };
    try trendChart(&out.writer, &points, .{
        .aria = "t",
        .values = &.{ 0.36, 0.35, 0.35, 0.34, 0.37, 0.36 },
        .titles = &.{ "a", "b", "c", "d", "e", "f" },
        .breaks = &.{
            .{ .before = 2, .label = "method change: macOS wall time -> Linux instructions" },
            .{ .before = 4, .label = "instrument change: repl -> crane" },
        },
    });
    const svg = out.written();
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "<line class=\"break\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "class=\"break-label\""));
    try testing.expect(std.mem.indexOf(u8, svg, "method change: macOS wall time -&gt; Linux instructions</text>") != null);
    try testing.expect(std.mem.indexOf(u8, svg, "instrument change: repl -&gt; crane</text>") != null);
    // Each label on its own line: the two labels' y differ, the later change's nearer the plot.
    const label_y = struct {
        fn f(s: []const u8, nth: usize) !f64 {
            var at: usize = 0;
            var i: usize = 0;
            while (true) : (i += 1) {
                at = (std.mem.indexOfPos(u8, s, at, "class=\"break-label\"") orelse return error.TestUnexpectedResult) + 1;
                if (i == nth) break;
            }
            const y_at = std.mem.indexOfPos(u8, s, at, " y=\"").? + 4;
            return std.fmt.parseFloat(f64, s[y_at..std.mem.indexOfScalarPos(u8, s, y_at, '"').?]);
        }
    }.f;
    try testing.expect(try label_y(svg, 0) < try label_y(svg, 1));
    try testing.expect(try label_y(svg, 0) > 0);
    // The line: three pieces, started again at each change.
    const d_start = std.mem.indexOf(u8, svg, "class=\"trend-line\" d=\"").? + "class=\"trend-line\" d=\"".len;
    const d = svg[d_start..std.mem.indexOfScalarPos(u8, svg, d_start, '"').?];
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, d, " M"));
    try testing.expectEqual(@as(usize, 3), std.mem.count(u8, d, " L"));
}

test "a sparkline: two rounds or more, the latest dotted, no dashed step" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try sparkline(&out.writer, "dom.a time", &.{ 40, 44, 20 });
    const svg = out.written();
    try testing.expect(std.mem.startsWith(u8, svg, "<svg class=\"chart-svg spark\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, svg, "<line class=\"spark-line\""));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, svg, "<circle"));
    try testing.expect(std.mem.indexOf(u8, svg, "step-target") == null);
    try testing.expect(std.mem.indexOf(u8, svg, "hollow") == null);
    try testing.expect(std.mem.indexOf(u8, svg, "mark-line") == null);
    // One figure: nothing to draw.
    var none: Io.Writer.Allocating = .init(testing.allocator);
    defer none.deinit();
    try sparkline(&none.writer, "x", &.{ 40, null, null });
    try testing.expectEqual(@as(usize, 0), none.written().len);
    // A flat row still draws, mid-height.
    var flat: Io.Writer.Allocating = .init(testing.allocator);
    defer flat.deinit();
    try sparkline(&flat.writer, "x", &.{ 10, 10 });
    try testing.expect(std.mem.indexOf(u8, flat.written(), "<line class=\"spark-line") != null);
}

test "a sparkline's scale spans at least the noise band: a 1% move draws nearly flat, a halving the full height" {
    const rise = struct {
        /// The line's drop from its first point to its second, in units of the sparkline.
        fn f(values: []const ?f64) !f64 {
            var out: Io.Writer.Allocating = .init(testing.allocator);
            defer out.deinit();
            try sparkline(&out.writer, "x", values);
            const svg = out.written();
            const y1 = try attr(svg, "y1=\"");
            const y2 = try attr(svg, "y2=\"");
            return y2 - y1;
        }
        fn attr(svg: []const u8, name: []const u8) !f64 {
            const i = std.mem.indexOf(u8, svg, name).? + name.len;
            const j = std.mem.indexOfScalarPos(u8, svg, i, '"').?;
            return std.fmt.parseFloat(f64, svg[i..j]);
        }
    }.f;
    // 100 -> 101: under a tenth of the height (20 units of drawing).
    try testing.expect(@abs(try rise(&.{ 100, 101 })) < 2.0);
    // 40 -> 20: top to bottom.
    try testing.expectApproxEqAbs(@as(f64, sh - 2 * sp), try rise(&.{ 40, 20 }), 0.05);
}
