//! The Crane mark the installer draws (`install`, its `logo` function) is
//! crane-www's assets/mark.svg, rasterized here from the SVG's own paths so
//! the art keeps the mark's proportions (GitHub #215):
//!
//!   <path d="M16 18.5 L29 24.5 L16 30.5 L3 24.5 Z" fill="currentColor" stroke="currentColor" stroke-width="1.5"/>
//!   <path d="M16 11 L29 17 L16 23 L3 17 Z" fill="currentColor" stroke="var(--paper, #f7f8f9)" stroke-width="1.5"/>
//!   <path d="M16 2 L29 8 L16 14 L3 8 Z" stroke="currentColor" stroke-width="1.6" stroke-dasharray="3 2.2"/>
//!
//! Three plates in 2:1 dimetric projection in a 32-unit viewBox: the bottom
//! one filled and stroked in ink, the middle one filled in ink with a
//! paper-coloured stroke (the gap that separates it from the bottom one), the
//! top one an empty dashed outline. A terminal cell is taken as twice as tall
//! as it is wide; 12 rows span the mark's ink (y 1.2 to 31.25), so 22 columns
//! span its width (x 2.25 to 29.75, centred on its axis, x = 16).
//!
//! - The lower plates: each cell is sampled 8 x 16 times; '#' when both its
//!   upper and lower half are at least half ink, '.' for the lower half
//!   alone, "'" for the upper half alone.
//! - The top plate: the cells its centreline crosses for at least 0.3 units,
//!   in the order the path reaches them, two on and two off (at this size the
//!   SVG's 3-on, 2.2-off dashes are about two cells each), the right half
//!   mirrored onto the left so the outline is as symmetric as the mark; each
//!   cell's character by where the line crosses it ('-' its middle third,
//!   '.' lower, "'" upper). A cell the lower plates already ink stays theirs
//!   (the SVG draws the outline's lower tip over the middle plate, ink on
//!   ink).
//! - The wordmark, "C R A N E", beside the mark on its sixth row.

const std = @import("std");
const testing = std.testing;
const fixtures = @import("release_fixtures");

const Point = struct { x: f64, y: f64 };

const bottom_plate = [4]Point{ .{ .x = 16, .y = 18.5 }, .{ .x = 29, .y = 24.5 }, .{ .x = 16, .y = 30.5 }, .{ .x = 3, .y = 24.5 } };
const middle_plate = [4]Point{ .{ .x = 16, .y = 11 }, .{ .x = 29, .y = 17 }, .{ .x = 16, .y = 23 }, .{ .x = 3, .y = 17 } };
const top_plate = [4]Point{ .{ .x = 16, .y = 2 }, .{ .x = 29, .y = 8 }, .{ .x = 16, .y = 14 }, .{ .x = 3, .y = 8 } };
/// Half of each plate's stroke-width.
const bottom_half_stroke = 0.75;
const middle_half_stroke = 0.75;

const rows = 12;
const cols = 22;
const top: f64 = 1.2;
const bottom: f64 = 31.25;
const left: f64 = 2.25;
const row_height: f64 = (bottom - top) / @as(f64, rows);
const col_width: f64 = row_height / 2;

const wordmark = "C R A N E";
const wordmark_row = 5;
const wordmark_col = 25;

/// Whether `p` is inside the convex polygon `poly` (or on its edge).
fn inside(p: Point, poly: [4]Point) bool {
    var sign: ?bool = null;
    for (0..4) |i| {
        const a = poly[i];
        const b = poly[(i + 1) % 4];
        const cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
        if (cross == 0) continue;
        if (sign) |s| {
            if ((cross > 0) != s) return false;
        } else sign = cross > 0;
    }
    return true;
}

fn segmentDistance(p: Point, a: Point, b: Point) f64 {
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const t = std.math.clamp(((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx * dx + dy * dy), 0, 1);
    return std.math.hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy));
}

fn edgeDistance(p: Point, poly: [4]Point) f64 {
    var d = std.math.inf(f64);
    for (0..4) |i| d = @min(d, segmentDistance(p, poly[i], poly[(i + 1) % 4]));
    return d;
}

/// Ink of the lower two plates at `p`: the bottom plate (fill and stroke)
/// and the middle plate's fill, less the middle plate's paper stroke.
fn lowerInk(p: Point) bool {
    const covered = inside(p, bottom_plate) or edgeDistance(p, bottom_plate) <= bottom_half_stroke or inside(p, middle_plate);
    return covered and edgeDistance(p, middle_plate) > middle_half_stroke;
}

const Crossing = struct {
    /// Where along the half-outline the line first reaches the cell.
    first: f64 = 0,
    samples: u32 = 0,
    /// The sum of each sample's height within its cell, 0 (top) to 1.
    height_sum: f64 = 0,
};

fn markGrid() [rows][cols]u8 {
    var grid: [rows][cols]u8 = @splat(@splat(' '));
    for (0..rows) |r| for (0..cols) |c| {
        var upper: u32 = 0;
        var lower: u32 = 0;
        for (0..16) |j| for (0..8) |i| {
            const p: Point = .{
                .x = left + (@as(f64, @floatFromInt(c)) + (@as(f64, @floatFromInt(i)) + 0.5) / 8) * col_width,
                .y = top + (@as(f64, @floatFromInt(r)) + (@as(f64, @floatFromInt(j)) + 0.5) / 16) * row_height,
            };
            if (!lowerInk(p)) continue;
            if (j < 8) upper += 1 else lower += 1;
        };
        grid[r][c] = if (upper >= 32 and lower >= 32) '#' else if (lower >= 32) '.' else if (upper >= 32) '\'' else ' ';
    };

    // The top plate's right half, from its top corner clockwise to its
    // bottom one, sampled every 0.01 units of its centreline.
    var crossings: [rows][cols]Crossing = @splat(@splat(.{}));
    const half_outline = [_][2]Point{ .{ top_plate[0], top_plate[1] }, .{ top_plate[1], top_plate[2] } };
    var along: f64 = 0;
    for (half_outline) |edge| {
        const a = edge[0];
        const b = edge[1];
        const length = std.math.hypot(b.x - a.x, b.y - a.y);
        const steps: u32 = @intFromFloat(@round(length / 0.01));
        for (0..steps) |k| {
            const t = (@as(f64, @floatFromInt(k)) + 0.5) / @as(f64, @floatFromInt(steps));
            const x = a.x + t * (b.x - a.x);
            const y = a.y + t * (b.y - a.y);
            const fc = @floor((x - left) / col_width);
            const fr = @floor((y - top) / row_height);
            if (fc < 0 or fr < 0 or fc >= cols or fr >= rows) continue;
            const cell = &crossings[@intFromFloat(fr)][@intFromFloat(fc)];
            if (cell.samples == 0) cell.first = along + t * length;
            cell.samples += 1;
            cell.height_sum += (y - top) / row_height - fr;
        }
        along += length;
    }
    const Hit = struct { first: f64, r: usize, c: usize };
    var hits: [rows * cols]Hit = undefined;
    var n: usize = 0;
    for (0..rows) |r| for (0..cols) |c| {
        // At least 0.3 units of the line in the cell (30 samples).
        if (crossings[r][c].samples < 30) continue;
        hits[n] = .{ .first = crossings[r][c].first, .r = r, .c = c };
        n += 1;
    };
    std.mem.sort(Hit, hits[0..n], {}, struct {
        fn lessThan(_: void, x: Hit, y: Hit) bool {
            return x.first < y.first;
        }
    }.lessThan);
    for (hits[0..n], 0..) |hit, index| {
        // Two on, two off, starting one cell before an "off" pair.
        if ((index + 3) % 4 >= 2) continue;
        if (grid[hit.r][hit.c] != ' ') continue;
        const cell = crossings[hit.r][hit.c];
        const height = cell.height_sum / @as(f64, @floatFromInt(cell.samples));
        const ch: u8 = if (height < 0.34) '\'' else if (height > 0.66) '.' else '-';
        grid[hit.r][hit.c] = ch;
        grid[hit.r][cols - 1 - hit.c] = ch;
    }
    return grid;
}

/// The art: the mark's rows, trailing spaces dropped, the wordmark beside
/// the sixth.
fn art(a: std.mem.Allocator) ![]const u8 {
    const grid = markGrid();
    var out: std.ArrayList(u8) = .empty;
    for (grid, 0..) |row, r| {
        const line = std.mem.trimEnd(u8, &row, " ");
        try out.appendSlice(a, line);
        if (r == wordmark_row) {
            try out.appendNTimes(a, ' ', wordmark_col - line.len);
            try out.appendSlice(a, wordmark);
        }
        try out.append(a, '\n');
    }
    return out.items;
}

/// The lines `install`'s logo function prints: its here-document.
fn scriptLogo(a: std.mem.Allocator) ![]const u8 {
    const script = try std.Io.Dir.cwd().readFileAlloc(testing.io, fixtures.install_script, a, .limited(1 << 20));
    const open = "\tcat <<'LOGO'\n";
    const start = (std.mem.indexOf(u8, script, open) orelse return error.NoLogo) + open.len;
    const end = std.mem.indexOfPos(u8, script, start, "\nLOGO\n") orelse return error.NoLogo;
    return script[start .. end + 1];
}

test "install: the logo is mark.svg's three plates rasterized for the terminal, the wordmark beside it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const want = try art(a);
    const got = try scriptLogo(a);
    if (!std.mem.eql(u8, want, got)) {
        std.debug.print("install's logo:\n{s}\nmark.svg rasterized:\n{s}\n", .{ got, want });
        return error.LogoIsNotTheMark;
    }
}

test "install: the logo is 7-bit ASCII and fits in 40 columns by 12 rows" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const logo = try scriptLogo(arena.allocator());
    var lines: usize = 0;
    var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, logo, "\n"), '\n');
    while (it.next()) |line| {
        lines += 1;
        try testing.expect(line.len <= 40);
        for (line) |byte| try testing.expect(byte >= ' ' and byte <= '~');
    }
    try testing.expectEqual(@as(usize, 12), lines);
}

test "install: the rasterization's own checks - the lower plates filled, the top one an outline" {
    const grid = markGrid();
    // The bottom plate's widest row spans the mark: ink from the first
    // column to the last.
    try testing.expect(grid[9][0] != ' ' and grid[9][cols - 1] != ' ');
    // The top plate is empty: no '#' above the middle plate's top corner.
    for (grid[0..4]) |row| try testing.expect(std.mem.indexOfScalar(u8, &row, '#') == null);
    // Symmetric about the mark's axis.
    for (grid) |row| for (0..cols) |c| try testing.expectEqual(row[c], row[cols - 1 - c]);
}
