//! The Crane mark the installer's menu draws (`install`, its `mark_frames`
//! data, [ruling inst1-2]) is crane-www's mark, rasterized here into tonal
//! ASCII, and its settle is the site's: this file computes every frame and
//! holds the installer's data to them byte for byte.
//!
//! The source (zig-whatwg/crane-www at 2809a26):
//! - assets/mark.svg and index.html's hero mark: three plates in 2:1
//!   dimetric projection in a 32-unit viewBox, each a diamond 26 wide and 12
//!   tall - the bottom one at y 24.5 filled and stroked (1.5), the middle at
//!   y 17 filled with a paper-coloured stroke that carves the gap between
//!   them, the top at y 8 an empty outline dashed 2.2 on, 1.6 off (the
//!   hero's dash; mark.svg's is 3 2.2);
//! - assets/site.css, the one authored motion: `settle-top` lifts the top
//!   plate 9px and `settle-mid` the middle 4px on the 72px hero (4 and 1.78
//!   units), both easing back over 0.9 s after a 0.1 s delay with `--ease`,
//!   cubic-bezier(0.16, 1, 0.3, 1).
//!
//! The rasterization (approved by the user, 2026-12-08 10:50 AM ET): 40
//! columns across x 1.9 to 30.1, rows twice a column's height, 24 rows up
//! from y 31.4 - an 80x24 terminal holds the mark and the menu beside it,
//! the settle included ([ruling inst1-3]). Each cell is sampled
//! 8 x 16 times in the SVG's painter's order. A plate's tone is lit from
//! straight behind: brighter toward its back corner, a chamfer along its
//! back edges lit and along its front edges shaded, and a lit spot on the
//! middle plate's back corner. A cell takes the ramp `.:+*#%@` (darkest to
//! lightest) by its mean tone, dimmed where the mark covers little of it;
//! the dashed plate is a line, not a surface: `=` or `-` by coverage, drawn
//! over the ground only (ink on ink, as the SVG paints it over the middle
//! plate). Each frame is computed for its left half and mirrored, so it is
//! symmetric about the mark's axis as the mark is. The settle is 30 frames
//! at 30 per second: three at the lifted start (the delay), then 27 along
//! the easing curve. On the terminal the top plate drops two rows, the most
//! 24 rows leave room for, and the middle plate 4/9 of that, the site's
//! settle-mid to settle-top; the mark at rest is the approved art.
//!
//! No code from elsewhere: the Xbox CLI's terminal art was the user's
//! measure of quality only.

const std = @import("std");
const testing = std.testing;
const fixtures = @import("release_fixtures");

pub const cols = 40;
pub const rows = 24;

/// A plate: its centre and half-extents in the SVG's units.
const Plate = struct { cx: f64, cy: f64, hw: f64, hh: f64 };

const bottom: Plate = .{ .cx = 16, .cy = 24.5, .hw = 13, .hh = 6 };
const middle: Plate = .{ .cx = 16, .cy = 17, .hw = 13, .hh = 6 };
const top: Plate = .{ .cx = 16, .cy = 8, .hw = 13, .hh = 6 };

const stroke: f64 = 1.5;
/// The middle plate's paper-coloured ring, a little wider than the SVG's
/// 1.5 so the gap reads at this size.
const gap: f64 = 2.4;
const dash_on: f64 = 2.2;
const dash_off: f64 = 1.6;
const top_stroke: f64 = 1.9;
const top_tone: f64 = 0.80;

const x0: f64 = 1.9;
const x1: f64 = 30.1;
const scale: f64 = @as(f64, cols) / (x1 - x0);
const row_h: f64 = 2.0 / scale;
const y_bot: f64 = 31.4;
const y_top: f64 = y_bot - @as(f64, rows) * row_h;
const sub_x = 8;
const sub_y = 16;

const ramp = ".:+*#%@";

/// The settle's lifts, in the SVG's units: two rows for the top plate, and
/// 4/9 of that for the middle one (settle-mid's 4px to settle-top's 9px).
const top_lift: f64 = 2 * row_h;
const mid_lift: f64 = top_lift * 4 / 9;
pub const hold_frames = 3;
pub const settle_frames = 27;
pub const frame_count = hold_frames + settle_frames;

/// How far (x, y) is outside the plate's edge, in units (negative inside).
fn edgeDist(p: Plate, x: f64, y: f64) f64 {
    const d = @abs(x - p.cx) / p.hw + @abs(y - p.cy) / p.hh - 1.0;
    return d / std.math.hypot(1 / p.hw, 1 / p.hh);
}

/// Where (x, y) is along the plate's outline, measured from its top corner
/// down either side - so the dashes mirror about the axis.
fn mirroredPos(p: Plate, x: f64, y: f64) f64 {
    const side = std.math.hypot(p.hw, p.hh);
    const k = @min(1.0, @abs(x - p.cx) / p.hw);
    return if (y < p.cy) k * side else side + (1 - k) * side;
}

const Which = enum { bottom, middle };

fn plateTone(which: Which, p: Plate, x: f64, y: f64) f64 {
    const base: f64 = switch (which) {
        .bottom => 0.40,
        .middle => 0.66,
    };
    // -1 at the back corner, +1 at the front one.
    const v = (y - p.cy) / p.hh;
    var tone = base - 0.12 * v;
    const inward = -edgeDist(p, x, y) + stroke / 2;
    if (inward < 1.0) tone += if (v < 0) 0.26 else -0.16;
    if (which == .middle) {
        const d = std.math.hypot((x - p.cx) / 7.5, (y - p.cy + 2.2) / 2.8);
        tone += 0.22 * @max(0.0, 1 - d);
    }
    return std.math.clamp(tone, 0.0, 1.0);
}

const Owner = enum { none, bottom, middle, top };
const Sample = struct { tone: f64 = 0, owner: Owner = .none };

/// The SVG's painter's order: the bottom plate, the middle one (its paper
/// ring carves the gap), the dashed outline only where nothing is inked.
fn sample(mid: Plate, tp: Plate, x: f64, y: f64) Sample {
    var s: Sample = .{};
    if (edgeDist(bottom, x, y) <= stroke / 2) s = .{ .tone = plateTone(.bottom, bottom, x, y), .owner = .bottom };
    const e = edgeDist(mid, x, y);
    if (e <= gap / 2) {
        s = if (e > 0) .{} else .{ .tone = plateTone(.middle, mid, x, y), .owner = .middle };
    }
    const et = edgeDist(tp, x, y);
    if (@abs(et) <= top_stroke / 2 and @mod(mirroredPos(tp, x, y), dash_on + dash_off) < dash_on) {
        if (s.owner == .none) s = .{ .tone = top_tone, .owner = .top };
    }
    return s;
}

pub const Frame = [rows][cols]u8;

/// The mark with its top plate moved `top_dy` units and its middle plate
/// `mid_dy` (negative: up).
pub fn frame(top_dy: f64, mid_dy: f64) Frame {
    const mid: Plate = .{ .cx = middle.cx, .cy = middle.cy + mid_dy, .hw = middle.hw, .hh = middle.hh };
    const tp: Plate = .{ .cx = top.cx, .cy = top.cy + top_dy, .hw = top.hw, .hh = top.hh };
    var grid: Frame = @splat(@splat(' '));
    for (0..rows) |r| for (0..cols / 2) |c| {
        var hits: u32 = 0;
        var tones: f64 = 0;
        var tops: u32 = 0;
        for (0..sub_y) |sy| for (0..sub_x) |sx| {
            const x = x0 + (@as(f64, @floatFromInt(c)) + (@as(f64, @floatFromInt(sx)) + 0.5) / sub_x) / scale;
            const y = y_top + (@as(f64, @floatFromInt(r)) + (@as(f64, @floatFromInt(sy)) + 0.5) / sub_y) * row_h;
            const s = sample(mid, tp, x, y);
            if (s.owner == .top) tops += 1;
            if (s.owner != .none) {
                hits += 1;
                tones += s.tone;
            }
        };
        const cov = @as(f64, @floatFromInt(hits)) / (sub_x * sub_y);
        if (cov < 0.22) continue;
        const glyph: u8 = glyph: {
            if (tops * 2 > hits) break :glyph if (cov >= 0.45) '=' else '-';
            const tone = tones / @as(f64, @floatFromInt(hits));
            // An edge cell is dimmer in proportion to how little of it the
            // mark covers.
            const t2 = tone * (0.45 + 0.55 * @min(1.0, cov / 0.7));
            const level: usize = @intFromFloat(@floor(t2 * ramp.len));
            break :glyph ramp[@min(ramp.len - 1, level)];
        };
        grid[r][c] = glyph;
        grid[r][cols - 1 - c] = glyph;
    };
    return grid;
}

/// cubic-bezier(0.16, 1, 0.3, 1), the site's --ease, solved for x = t.
fn ease(t: f64) f64 {
    const ax: f64 = 0.16;
    const ay: f64 = 1.0;
    const bx: f64 = 0.3;
    const by: f64 = 1.0;
    var lo: f64 = 0;
    var hi: f64 = 1;
    for (0..40) |_| {
        const s = (lo + hi) / 2;
        const x = 3 * ((1 - s) * (1 - s)) * s * ax + 3 * (1 - s) * (s * s) * bx + s * s * s;
        if (x < t) lo = s else hi = s;
    }
    const s = (lo + hi) / 2;
    return 3 * ((1 - s) * (1 - s)) * s * ay + 3 * (1 - s) * (s * s) * by + s * s * s;
}

/// The settle, frame by frame.
pub fn settle() [frame_count]Frame {
    var out: [frame_count]Frame = undefined;
    for (0..hold_frames) |i| out[i] = frame(-top_lift, -mid_lift);
    for (1..settle_frames + 1) |i| {
        const p = 1 - ease(@as(f64, @floatFromInt(i)) / settle_frames);
        out[hold_frames + i - 1] = frame(-top_lift * p, -mid_lift * p);
    }
    return out;
}

/// A frame as the installer keeps it: each row without its trailing spaces.
fn frameText(a: std.mem.Allocator, f: *const Frame) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (f) |*row| {
        try out.appendSlice(a, std.mem.trimEnd(u8, row, " "));
        try out.append(a, '\n');
    }
    return out.items;
}

/// The installer's data for `frames`: "~order" and the index of each
/// frame's text, then each distinct text once after its "~frame <n>".
fn markData(a: std.mem.Allocator, frames: []const Frame) ![]const u8 {
    var texts: std.ArrayList([]const u8) = .empty;
    var order: std.ArrayList(u8) = .empty;
    try order.appendSlice(a, "~order");
    for (frames) |*f| {
        const text = try frameText(a, f);
        const index = for (texts.items, 0..) |t, i| {
            if (std.mem.eql(u8, t, text)) break i;
        } else index: {
            try texts.append(a, text);
            break :index texts.items.len - 1;
        };
        try order.print(a, " {d}", .{index});
    }
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(a, order.items);
    try out.append(a, '\n');
    for (texts.items, 0..) |t, i| {
        try out.print(a, "~frame {d}\n", .{i});
        try out.appendSlice(a, t);
    }
    return out.items;
}

/// The installer's `mark_frames` here-document.
fn scriptData(a: std.mem.Allocator) ![]const u8 {
    const script = try std.Io.Dir.cwd().readFileAlloc(testing.io, fixtures.install_script, a, .limited(1 << 20));
    const open = "\tcat <<'MARK'\n";
    const start = (std.mem.indexOf(u8, script, open) orelse return error.NoMarkData) + open.len;
    const end = std.mem.indexOfPos(u8, script, start, "\nMARK\n") orelse return error.NoMarkData;
    return script[start .. end + 1];
}

test "install: the mark's frames are crane-www's mark rasterized, settling as the site's hero does, byte for byte" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const frames = settle();
    const want = try markData(a, &frames);
    const got = try scriptData(a);
    if (!std.mem.eql(u8, want, got)) {
        var w = std.mem.splitScalar(u8, want, '\n');
        var g = std.mem.splitScalar(u8, got, '\n');
        var line: usize = 1;
        while (true) : (line += 1) {
            const wl = w.next();
            const gl = g.next();
            if (wl == null and gl == null) break;
            if (wl != null and gl != null and std.mem.eql(u8, wl.?, gl.?)) continue;
            std.debug.print("first difference at data line {d}:\n  install:    '{s}'\n  rasterized: '{s}'\n", .{ line, gl orelse "(end)", wl orelse "(end)" });
            break;
        }
        std.debug.print("the rasterized data:\n{s}", .{want});
        return error.MarkIsNotTheRasterization;
    }
}

test "install: every frame of the mark is symmetric about its axis, 7-bit ASCII from its ramp, 40 columns by 24 rows" {
    const frames = settle();
    for (&frames, 0..) |*f, i| {
        for (f, 0..) |*row, r| {
            for (0..cols) |c| {
                if (row[c] != row[cols - 1 - c]) {
                    std.debug.print("frame {d} row {d} is not symmetric: '{s}'\n", .{ i, r, row });
                    return error.NotSymmetric;
                }
                try testing.expect(row[c] == ' ' or row[c] == '-' or row[c] == '=' or std.mem.indexOfScalar(u8, ramp, row[c]) != null);
            }
        }
    }
    // The installer's own copy, as it reads it back.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, try scriptData(arena.allocator()), "\n"), '\n');
    var frame_rows: usize = 0;
    while (it.next()) |line| {
        if (std.mem.startsWith(u8, line, "~")) {
            try testing.expect(frame_rows == 0 or frame_rows == rows);
            frame_rows = 0;
            continue;
        }
        frame_rows += 1;
        try testing.expect(line.len <= cols);
        for (line, 0..) |byte, c| {
            try testing.expect(byte >= ' ' and byte <= '~');
            // Mirrored within the line padded to 40 columns.
            const other = cols - 1 - c;
            try testing.expectEqual(byte, if (other < line.len) line[other] else ' ');
        }
    }
    try testing.expectEqual(@as(usize, rows), frame_rows);
}

test "install: the settle starts lifted, holds for the site's 0.1 s delay and ends on the mark at rest" {
    const frames = settle();
    const rest = frame(0, 0);
    try testing.expect(std.mem.eql(u8, std.mem.asBytes(&frames[frame_count - 1]), std.mem.asBytes(&rest)));
    for (1..hold_frames) |i| try testing.expect(std.mem.eql(u8, std.mem.asBytes(&frames[i]), std.mem.asBytes(&frames[0])));
    try testing.expect(!std.mem.eql(u8, std.mem.asBytes(&frames[0]), std.mem.asBytes(&rest)));
    // At rest the room above for the lift is empty: the two top rows; the
    // lifted apex is on the first.
    for (rest[0..2]) |*row| try testing.expect(std.mem.indexOfNone(u8, row, " ") == null);
    try testing.expect(std.mem.indexOfNone(u8, &frames[0][0], " ") != null);
    // The site's curve: at its ends 0 and 1, and past halfway by a quarter
    // of the time (cubic-bezier(0.16, 1, 0.3, 1) starts fast).
    try testing.expect(ease(0) < 1e-9);
    try testing.expect(ease(1) > 1 - 1e-9);
    try testing.expect(ease(0.25) > 0.5);
}
