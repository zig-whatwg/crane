//! `perf_bench cost`: a lane's cost pair - the new Crane (`crane`, the tip)
//! against the Crane it is based on (`crane_base`), measured in alternation
//! by `perf_bench run` - read against the 3% bar (AGENTS.md, "The 3% memory
//! bar reads what Crane holds"; docs/performance.md, "A lane's cost pair").
//! It replaces the tables each lane wrote for itself (lane wb1's
//! w-perfsum.py and memrows.sh, lane mem2's cost_sum.py).
//!
//! Two passes of the pair:
//! - the DEFAULT pass: time, CPU and instructions are read and judged
//!   here; its steady and peak memory are printed for information and
//!   never judged (the allocator's ring is on: the same bytes read in two
//!   levels by chance);
//! - the MEMORY pass, memory only, both sides with macOS malloc's
//!   deferred-reclamation ring off (`MallocLargeCache=0`) and one malloc
//!   magazine (`MallocMaxMagazines=1`, the user 2026-11-23) and, when it was
//!   run with `--collected`, each workload's footprint read once more after
//!   a full collection the page asked for (`footprint_collected`).
//!
//! THE RULE (AGENTS.md; the user, 2026-11-15, 2026-11-17 and 2026-11-25):
//! a memory row is judged on the steady figure and the peak of the MEMORY
//! pass - the tip's median over the base's, over all its launches - and
//! only there. A figure above the bar may be CLEARED, with every launch's
//! value printed, when
//! (a) both sides reached a common level and each such level's tip / base
//!     ratio is within the bar, or
//! (b) the row's collected figure is within the bar - or, when the
//!     collected launches of both sides form two modes (`jointCollected`),
//!     both sides reached a shared mode and each shared mode's tip / base
//!     ratio is within the bar, as (a) does for steady and peak.
//! A figure above the bar that neither clears is OVER (`Verdict`), and the
//! command then exits 1. The collected figure never replaces steady and
//! peak: it is read only to clear a row they put over the bar.
//!
//! What the two clearing readings are, for the rows a median cannot read (lane
//! wb1, 2026-11-16: the streams, attributes, page-growth and fetch rows sit
//! on two memory levels; a median of 3 or 9 launches flips between them,
//! and two consoles can sit on different levels with disjoint ranges in
//! either direction - +3.3% on one pair of trees, -3.3% on the next, the
//! same lane diff):
//! 1. LEVELS OF BOTH SIDES TOGETHER (`Joint`). The two sides run the same
//!    page on the same host in alternation, so a level belongs to the page:
//!    it is looked for in the launches of both sides at once, and each
//!    launch is then put on the low or the high one (`jointLevels`).
//!    report.zig's own levels (`levelsOf`, lane mem1) need two tight groups
//!    on ONE side, so
//!    they miss a side with 8 launches low and 1 high, any pass of 3
//!    launches, and two sides that each sit on one level. Per level both
//!    sides reached, the tip's median over the base's; and each side's
//!    share of high launches, with the chance of shares that far apart from
//!    one coin (Fisher's exact test).
//! 2. THE COLLECTED FIGURE. With the ring off, what is left of a level is
//!    garbage waiting for a collection at the settle mark: whether V8
//!    started a marking task in the idle half second (the streams page),
//!    whether a full collection landed inside the page (the attributes
//!    page). After a collection the page asks for, the footprint is what
//!    the workload keeps, and the collector's schedule cannot choose it.
//!    Since [ruling perf-2] (the user, 2026-11-30) the collection is
//!    followed by the critical memory-pressure notice over CDP, which gives
//!    the heap's emptied spans back at once (runner.zig `PressureLink`);
//!    each record says whether it was answered (`pressure_notice`), and the
//!    figure is compared only between sides read the same way
//!    (`collectedComparable`): a side read after the notice and one read
//!    without it measure different things.
//! A row whose sides share no level ("apart") is the one the steady figure
//! cannot settle: the tip may hold more, or the two builds may each prefer
//! a level. The collected figure is printed for it; where there is none,
//! the row says so.
//!
//! TIME AND INSTRUCTIONS, rule (a) too ([ruling tools2-6], GitHub #82): a
//! time or instruction row is over when the tip's median over the base's is
//! above the bar and the two sides' launches are apart - unless both sides'
//! launches together form two levels (`joint`, the steady figure's
//! grouping) and the sides share one: then it is read level against level
//! (`speedVerdictOf`). A level both sides reached that reads above the bar
//! with that level's launches apart is OVER (a real change on a level, which
//! the medians of a two-level row can hide); a row above the bar whose every
//! shared level reads within it is CLEARED (a): the medians only changed
//! level. Sides that share no level are read by the plain rule. blob.slice
//! reads one of two levels in instructions and in its median sample, the
//! same build against itself (lane tools2's A/A of main 3047b4ab2 on
//! chat.local: 2763-2813 | 3119-3140 M, 9.1-9.75 | 11.25-11.9 ms), as other
//! rows do (docs/performance.md, "A lane's cost pair").
//!
//! Engine-free and file-free: records in, text out.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const journal = @import("journal.zig");
const stats = @import("stats.zig");
const report = @import("report.zig");

const W = *Io.Writer;

/// The cost bar: a ratio above it is over.
pub const default_bar = 1.03;

/// Shares of high launches that differ with less than this chance under
/// one coin are named as differing.
pub const share_chance = 0.05;

pub const Measure = enum {
    time,
    cpu,
    instructions,
    steady,
    peak,
    collected,

    pub fn isMemory(m: Measure) bool {
        return switch (m) {
            .time, .cpu, .instructions => false,
            .steady, .peak, .collected => true,
        };
    }
};

const measure_count = @typeInfo(Measure).@"enum".field_names.len;

/// The launches of both sides for one row and one memory measure, read
/// together.
pub const Joint = struct {
    /// The tip's median over the base's, all launches: the rule's figure.
    plain: f64,
    /// Null: the launches of both sides form one level.
    levels: ?Levels = null,

    pub const Levels = struct {
        /// Each level: the median of every launch on it, either side (bytes).
        low: u64,
        high: u64,
        tip_low: u32,
        tip_high: u32,
        base_low: u32,
        base_high: u32,
        /// The tip's median on the level over the base's; null when a side
        /// has no launch on it.
        low_ratio: ?f64 = null,
        high_ratio: ?f64 = null,
        /// The chance of high-launch shares at least this far apart when
        /// both sides draw their level from one coin (Fisher's exact test,
        /// two-sided).
        share_chance: f64,
        /// On each level both sides reached: the tip's launches there do not
        /// overlap the base's (time and instructions read a level's ratio
        /// with the plain rule's guard, `speedVerdictOf`).
        low_apart: bool = false,
        high_apart: bool = false,

        /// Whether the sides reached a level in common.
        pub fn shared(l: Levels) bool {
            return l.low_ratio != null or l.high_ratio != null;
        }

        /// Level against level: the geometric mean of the ratios on the
        /// levels both sides reached; null when they share none.
        pub fn ratio(l: Levels) ?f64 {
            if (l.low_ratio) |a| {
                if (l.high_ratio) |b| return @sqrt(a * b);
                return a;
            }
            return l.high_ratio;
        }

        /// Whether the tip's launches are on the high level more often than
        /// the base's by more than one coin would give.
        pub fn tipHigherShare(l: Levels) bool {
            const tip_n = l.tip_low + l.tip_high;
            const base_n = l.base_low + l.base_high;
            if (tip_n == 0 or base_n == 0) return false;
            return l.share_chance < share_chance and l.tip_high * base_n > l.base_high * tip_n;
        }
    };
};

fn f64Of(v: u64) f64 {
    return @floatFromInt(v);
}

/// Whether `v` is nearer `low` than `high`, in ratio.
fn nearerLow(low: u64, high: u64, v: u64) bool {
    return @abs(@log(f64Of(v) / f64Of(low))) <= @abs(@log(f64Of(v) / f64Of(high)));
}

/// Two groups of both sides' launches are two levels when each is closer
/// together than half the gap between them: its own range at most the gap
/// over this. report.zig asks a quarter of one side's launches
/// (`level_tightness`); two sides together double the launches a group
/// holds and add the difference between two builds on one level, and a
/// level found here is evidence beside the rule, never the rule (lane
/// impls8's cost window: events.dispatch read 35.3-35.7 and 36.6-37.3 MB on
/// both sides, 1.1 MB apart, and 1.035 by the medians).
pub const joint_tightness = 2;

const Grouping = enum {
    /// Steady and peak: both groups tighter than half the gap (`joint_tightness`).
    levels,
    /// Collected launches only: split at the widest gap, at least `level_gap`
    /// (3%) of the lower mode's median, `level_min_runs` (2+) in each mode,
    /// and the gap wider than the LOWER mode's span (the upper mode may be
    /// wide: retained allocator pages, docs/performance.md).
    collected_modes,
};

const Split = struct {
    low: u64,
    high: u64,
    /// Highest launch in the lower group; every launch `<= low_max` is in the
    /// lower group and every launch `> low_max` is in the upper group.
    low_max: u64,
};

/// The two groups of both sides' launches, `all`, under `grouping`.
fn findSplit(gpa: Allocator, all: []const u64, grouping: Grouping) Allocator.Error!?Split {
    if (all.len < 2 * report.level_min_runs) return null;
    const sorted = try gpa.dupe(u64, all);
    defer gpa.free(sorted);
    std.mem.sort(u64, sorted, {}, std.sort.asc(u64));
    if (sorted[0] == 0) return null;
    var split: usize = 1;
    for (1..sorted.len) |i| {
        if (sorted[i] - sorted[i - 1] > sorted[split] - sorted[split - 1]) split = i;
    }
    const low = sorted[0..split];
    const high = sorted[split..];
    if (low.len < report.level_min_runs or high.len < report.level_min_runs) return null;
    const gap = high[0] - low[low.len - 1];
    const low_level = (try stats.medianU64(gpa, low)).?;
    if (f64Of(gap) < report.level_gap * f64Of(low_level)) return null;
    const low_span = low[low.len - 1] - low[0];
    switch (grouping) {
        .levels => {
            const widest = @max(low_span, high[high.len - 1] - high[0]);
            if (widest * joint_tightness > gap) return null;
        },
        .collected_modes => {
            if (low_span >= gap) return null;
        },
    }
    return .{
        .low = low_level,
        .high = (try stats.medianU64(gpa, high)).?,
        .low_max = low[low.len - 1],
    };
}

fn jointWith(gpa: Allocator, tip: []const u64, base: []const u64, grouping: Grouping) Allocator.Error!?Joint {
    const tip_median = (try stats.medianU64(gpa, tip)) orelse return null;
    const base_median = (try stats.medianU64(gpa, base)) orelse return null;
    if (base_median == 0 or tip_median == 0) return null;
    var out: Joint = .{ .plain = f64Of(tip_median) / f64Of(base_median) };
    const all = try gpa.alloc(u64, tip.len + base.len);
    defer gpa.free(all);
    @memcpy(all[0..tip.len], tip);
    @memcpy(all[tip.len..], base);
    const found = (try findSplit(gpa, all, grouping)) orelse return out;
    var levels: Joint.Levels = .{ .low = found.low, .high = found.high, .tip_low = 0, .tip_high = 0, .base_low = 0, .base_high = 0, .share_chance = 1 };
    const sides = [_][]const u64{ tip, base };
    var medians: [2][2]?u64 = @splat(@splat(null));
    // Each side's range on each level: [side][level] = .{ min, max }.
    var ranges: [2][2]?[2]u64 = @splat(@splat(null));
    for (sides, 0..) |values, side| {
        const low = try gpa.alloc(u64, values.len);
        defer gpa.free(low);
        const high = try gpa.alloc(u64, values.len);
        defer gpa.free(high);
        var n_low: usize = 0;
        var n_high: usize = 0;
        for (values) |v| {
            const in_low = switch (grouping) {
                .levels => nearerLow(found.low, found.high, v),
                .collected_modes => v <= found.low_max,
            };
            if (in_low) {
                low[n_low] = v;
                n_low += 1;
            } else {
                high[n_high] = v;
                n_high += 1;
            }
        }
        medians[side][0] = try stats.medianU64(gpa, low[0..n_low]);
        medians[side][1] = try stats.medianU64(gpa, high[0..n_high]);
        if (n_low > 0) ranges[side][0] = .{ std.mem.min(u64, low[0..n_low]), std.mem.max(u64, low[0..n_low]) };
        if (n_high > 0) ranges[side][1] = .{ std.mem.min(u64, high[0..n_high]), std.mem.max(u64, high[0..n_high]) };
        if (side == 0) {
            levels.tip_low = @intCast(n_low);
            levels.tip_high = @intCast(n_high);
        } else {
            levels.base_low = @intCast(n_low);
            levels.base_high = @intCast(n_high);
        }
    }
    if (medians[0][0]) |t| if (medians[1][0]) |b| {
        levels.low_ratio = f64Of(t) / f64Of(b);
    };
    if (medians[0][1]) |t| if (medians[1][1]) |b| {
        levels.high_ratio = f64Of(t) / f64Of(b);
    };
    levels.share_chance = fisherTwoSided(levels.tip_high, levels.tip_low, levels.base_high, levels.base_low);
    levels.low_apart = rangesApart(ranges[0][0], ranges[1][0]);
    levels.high_apart = rangesApart(ranges[0][1], ranges[1][1]);
    out.levels = levels;
    return out;
}

/// Whether two sides' ranges on one level do not overlap (false when a side
/// has no launch there).
fn rangesApart(tip: ?[2]u64, base: ?[2]u64) bool {
    const t = tip orelse return false;
    const b = base orelse return false;
    return t[0] > b[1] or t[1] < b[0];
}

/// Both sides' launches of one row (steady or peak), read together; null
/// when a side has none, or a median is zero.
///
/// The levels are looked for in the launches of both sides at once
/// (`Grouping.levels`: two groups at least 3% apart, two launches or more
/// in each, each closer together than half the gap).
pub fn joint(gpa: Allocator, tip: []const u64, base: []const u64) Allocator.Error!?Joint {
    return jointWith(gpa, tip, base, .levels);
}

/// Both sides' collected launches of one row, read together; null when a
/// side has none, or a median is zero.
///
/// Modes are looked for in both sides' collected launches at once
/// (`Grouping.collected_modes`: split at the widest gap, gap >= 3% of the
/// lower mode's median, 2+ launches in each mode, and gap wider than the
/// lower mode's span; the upper mode may be wide — retained allocator pages).
pub fn jointCollected(gpa: Allocator, tip: []const u64, base: []const u64) Allocator.Error!?Joint {
    return jointWith(gpa, tip, base, .collected_modes);
}

/// The number of ways to choose `k` of `n`, as a float (exact to a float's
/// precision for the launch counts a pass has).
fn choose(n: u32, k: u32) f64 {
    if (k > n) return 0;
    const m = @min(k, n - k);
    var c: f64 = 1;
    var i: u32 = 0;
    while (i < m) : (i += 1) c = c * @as(f64, @floatFromInt(n - i)) / @as(f64, @floatFromInt(i + 1));
    return c;
}

/// Fisher's exact test, two-sided, of the table (a b / c d): the chance,
/// with the row and column totals fixed, of a table no more likely than
/// this one. For two sides' launches on the high and the low level, the
/// chance of shares at least this far apart from one coin. 1 for an empty
/// row or column.
pub fn fisherTwoSided(a: u32, b: u32, c: u32, d: u32) f64 {
    const row1 = a + b;
    const row2 = c + d;
    const col1 = a + c;
    const n = row1 + row2;
    if (row1 == 0 or row2 == 0 or col1 == 0 or col1 == n) return 1;
    const total = choose(n, col1);
    const observed = choose(row1, a) * choose(row2, c) / total;
    const least = col1 -| row2;
    const most = @min(col1, row1);
    var sum: f64 = 0;
    var x = least;
    while (x <= most) : (x += 1) {
        const p = choose(row1, x) * choose(row2, col1 - x) / total;
        // No more likely than the observed table (a hair of tolerance for
        // the float arithmetic).
        if (p <= observed * (1 + 1e-9)) sum += p;
    }
    return @min(sum, 1);
}

/// One side of one row in one pass: each ok launch's figure, per measure.
pub const SideRuns = struct {
    version: []const u8 = "",
    launches: u32 = 0,
    values: [measure_count]std.ArrayList(f64) = @splat(.empty),
    /// Of its collected figures, how many were read after the critical
    /// memory-pressure notice was answered (`pressure_notice` 1), and how
    /// many without it (0, or a record from before the counter).
    collected_notice: u32 = 0,
    collected_plain: u32 = 0,
    /// Each launch's instructions and, of them, the instructions off the main
    /// thread (instructions - the record's `main_thread_instructions`): Linux
    /// records with both (GitHub #443, `gcPlacement`).
    instr_off_main: std.ArrayList([2]f64) = .empty,

    pub fn of(s: *const SideRuns, m: Measure) []const f64 {
        return s.values[@backingInt(m)].items;
    }
};

/// A launch's figure for `m`, as report.zig's cells read it
/// (`Cell.memoryFigure`, `Cell.peakFigure`, `summarise`): the steady
/// footprint where the record has it, else the one at the workload's end;
/// the level a page chain's footprint reaches for memory.page-growth; the
/// growth per instance for an instances row; nothing for a start-up row.
pub fn figureOf(gpa: Allocator, r: journal.Record, m: Measure) Allocator.Error!?f64 {
    if (r.status != .ok) return null;
    switch (m) {
        .time => return try stats.median(gpa, r.wall_ms),
        .cpu => return r.cpu_ms,
        .instructions => return if (r.instructions) |v| f64Of(v) else null,
        .steady => {
            if (std.mem.eql(u8, r.workload, "memory.page-growth")) {
                if (r.series.len < 4) return null;
                const level = (try stats.medianU64(gpa, r.series[r.series.len / 2 ..])) orelse return null;
                return f64Of(level);
            }
            if (r.kind == .instances) {
                const g = stats.slope(r.series) orelse return null;
                return if (g > 0) g else null;
            }
            if (r.kind == .startup) return null;
            const mem = r.memory orelse return null;
            return f64Of(mem.footprint_settled orelse mem.footprint_end);
        },
        .peak => {
            if (r.kind == .startup) return null;
            const mem = r.memory orelse return null;
            // The kernel's high-water mark where the record has it ([ruling
            // tools3-2], queue 81): the most the footprint reached, every
            // spike between two 50 ms samples included; the sampler's peak
            // otherwise (Linux, an older journal).
            return f64Of(mem.footprint_peak_hw orelse mem.footprint_peak);
        },
        .collected => {
            const mem = r.memory orelse return null;
            return if (mem.footprint_collected) |v| f64Of(v) else null;
        },
    }
}

/// Whether `r`'s collected figure was read after the critical
/// memory-pressure notice was answered (runner.zig `annotatePressure`).
pub fn readAfterNotice(r: journal.Record) bool {
    for (r.counters) |c| if (std.mem.eql(u8, c.name, "pressure_notice")) return c.value == 1;
    return false;
}

/// How one side's collected figures of a row were read.
pub const CollectedMethod = enum {
    /// It has none.
    none,
    /// Every one after the critical notice ([ruling perf-2]).
    notice,
    /// Every one without it (a pass from before the notice, or a console
    /// that refused it).
    plain,
    /// Some each way.
    mixed,

    pub fn of(s: *const SideRuns) CollectedMethod {
        if (s.collected_notice == 0 and s.collected_plain == 0) return .none;
        if (s.collected_plain == 0) return .notice;
        if (s.collected_notice == 0) return .plain;
        return .mixed;
    }
};

/// One row of one pass: both sides' launches.
pub const Row = struct {
    workload: []const u8,
    page: []const u8,
    tip: SideRuns = .{},
    base: SideRuns = .{},

    /// Whether rule (b) may set the two sides' collected figures side by
    /// side: both read the same way, every launch of each.
    pub fn collectedComparable(row: *const Row) bool {
        const t = CollectedMethod.of(&row.tip);
        return t != .mixed and t == CollectedMethod.of(&row.base);
    }

    /// Both sides have collected figures, read differently.
    pub fn collectedDiffer(row: *const Row) bool {
        return row.tip.of(.collected).len > 0 and row.base.of(.collected).len > 0 and !row.collectedComparable();
    }
};

/// One pass of the pair: every workload both sides ran, in the journal's
/// order.
pub const Pass = struct {
    rows: []Row,
    tip_version: []const u8 = "",
    base_version: []const u8 = "",
    /// The most launches a row has, per side.
    tip_launches: u32 = 0,
    base_launches: u32 = 0,
    /// Peak readings from the kernel's high-water mark, and from the
    /// sampler (`figureOf`, .peak).
    peak_hw: u32 = 0,
    peak_sampled: u32 = 0,

    /// Whether any row has a collected figure (the pass was run with
    /// `--collected`). Every row is asked, not the headline's mean: a pass
    /// of rows outside the headline (`--only=overhead`) has them too.
    pub fn readCollected(p: *const Pass) bool {
        for (p.rows) |*r| if (r.tip.of(.collected).len > 0 or r.base.of(.collected).len > 0) return true;
        return false;
    }

    pub fn row(p: *const Pass, workload: []const u8) ?*const Row {
        for (p.rows) |*r| if (std.mem.eql(u8, r.workload, workload)) return r;
        return null;
    }
};

pub const PassError = error{
    /// No record of `crane`, or none of `crane_base`.
    NoTip,
    NoBase,
    /// Two versions of one side in one pass: which is compared?
    TwoTips,
    TwoBases,
} || Allocator.Error;

/// The pass `records` hold. gc_bench's rows and the retained pages (memory
/// per element) are not a cost pair's rows.
pub fn passOf(arena: Allocator, records: []const journal.Record) PassError!Pass {
    var rows: std.ArrayList(Row) = .empty;
    var pass: Pass = .{ .rows = &.{} };
    for (records) |r| {
        const is_tip = switch (r.engine.name) {
            .crane => true,
            .crane_base => false,
            else => continue,
        };
        if (r.kind == .gc_bench or r.kind == .retained) continue;
        const version: *[]const u8 = if (is_tip) &pass.tip_version else &pass.base_version;
        if (version.len == 0) {
            version.* = r.engine.version;
        } else if (!std.mem.eql(u8, version.*, r.engine.version)) {
            return if (is_tip) error.TwoTips else error.TwoBases;
        }
        const at = for (rows.items, 0..) |row, i| {
            if (std.mem.eql(u8, row.workload, r.workload)) break i;
        } else blk: {
            try rows.append(arena, .{ .workload = r.workload, .page = r.page });
            break :blk rows.items.len - 1;
        };
        const side: *SideRuns = if (is_tip) &rows.items[at].tip else &rows.items[at].base;
        if (r.status != .ok) continue;
        side.launches += 1;
        inline for (@typeInfo(Measure).@"enum".field_values) |fv| {
            const m: Measure = @fromBackingInt(@intCast(fv));
            if (try figureOf(arena, r, m)) |v| try side.values[@backingInt(m)].append(arena, v);
        }
        if (try figureOf(arena, r, .collected) != null) {
            if (readAfterNotice(r)) side.collected_notice += 1 else side.collected_plain += 1;
        }
        if (r.instructions) |all| for (r.counters) |c| {
            if (!std.mem.eql(u8, c.name, "main_thread_instructions")) continue;
            if (c.value >= 0 and c.value <= f64Of(all)) try side.instr_off_main.append(arena, .{ f64Of(all), f64Of(all) - c.value });
            break;
        };
        if (try figureOf(arena, r, .peak) != null) {
            if (r.memory.?.footprint_peak_hw != null) pass.peak_hw += 1 else pass.peak_sampled += 1;
        }
    }
    if (pass.tip_version.len == 0) return error.NoTip;
    if (pass.base_version.len == 0) return error.NoBase;
    for (rows.items) |row| {
        pass.tip_launches = @max(pass.tip_launches, row.tip.launches);
        pass.base_launches = @max(pass.base_launches, row.base.launches);
    }
    pass.rows = rows.items;
    return pass;
}

/// One row's reading of one measure in one pass.
pub const Reading = struct {
    /// The tip's median over the base's, all launches: the rule's figure.
    ratio: f64,
    tip_median: f64,
    base_median: f64,
    /// The two sides' launches do not overlap.
    apart: bool,
    /// The levels of both sides together (`Joint`): memory measures, and
    /// time and instructions ([ruling tools2-6]); in `levelUnits` of the
    /// measure.
    levels: ?Joint.Levels = null,
};

/// `row`'s reading of `m`; null when either side has no figure for it -
/// or, for the collected figure, when the two sides' figures were read
/// differently (`Row.collectedComparable`).
pub fn reading(gpa: Allocator, row: *const Row, m: Measure) Allocator.Error!?Reading {
    if (m == .collected and !row.collectedComparable()) return null;
    const tip = row.tip.of(m);
    const base = row.base.of(m);
    const tip_median = (try stats.median(gpa, tip)) orelse return null;
    const base_median = (try stats.median(gpa, base)) orelse return null;
    if (!(base_median > 0) or !(tip_median > 0)) return null;
    var out: Reading = .{
        .ratio = tip_median / base_median,
        .tip_median = tip_median,
        .base_median = base_median,
        .apart = std.mem.min(f64, tip) > std.mem.max(f64, base) or std.mem.max(f64, tip) < std.mem.min(f64, base),
    };
    if (m.isMemory() or m == .time or m == .instructions) {
        const t = try gpa.alloc(u64, tip.len);
        defer gpa.free(t);
        const b = try gpa.alloc(u64, base.len);
        defer gpa.free(b);
        const scale = levelUnits(m);
        for (tip, t) |v, *o| o.* = @intFromFloat(@round(v * scale));
        for (base, b) |v, *o| o.* = @intFromFloat(@round(v * scale));
        const j = if (m == .collected) try jointCollected(gpa, t, b) else try joint(gpa, t, b);
        if (j) |found| out.levels = found.levels;
    }
    return out;
}

/// The integer units a measure's levels are found in (`joint` reads u64):
/// bytes for memory, instructions, and nanoseconds for a time in ms.
fn levelUnits(m: Measure) f64 {
    return if (m == .time) 1e6 else 1;
}

/// The geometric mean of `m`'s ratios over a pass's rows, and how many.
/// Over the headline's workloads, as report.zig's means are (`inHeadline`:
/// start-up, the harness's own floor and a page's own row are not in it).
pub fn mean(gpa: Allocator, pass: *const Pass, m: Measure) Allocator.Error!struct { ratio: ?f64, n: usize } {
    var ratios: std.ArrayList(f64) = .empty;
    defer ratios.deinit(gpa);
    for (pass.rows) |*row| {
        if (!report.inHeadline(row.workload)) continue;
        if (try reading(gpa, row, m)) |r| try ratios.append(gpa, r.ratio);
    }
    return .{ .ratio = stats.geometricMean(ratios.items), .n = ratios.items.len };
}

pub const Options = struct {
    bar: f64 = default_bar,
    /// What the passes are, for the header (a directory each).
    default_name: []const u8 = "",
    memory_name: []const u8 = "",
    /// A memory pass alone (`perf_bench cost --memory=<dir>` with no
    /// --default, a window run with --steps=M,C): the memory pass is judged
    /// by the rule, and time and instructions are not - a collected pass's
    /// page runs at another pace, so its times are never read (main,
    /// 2026-11-30). `default` is then the memory pass itself, and nothing of
    /// it is read as a default pass's.
    memory_only: bool = false,
    /// The pressure pass ([ruling mempress1-3]): rule (b) reads its collected
    /// figure (`collectedOf`), and nothing else of it is read - its launches
    /// got the critical notice, which relieves the heap the next workload
    /// starts from, so their steady and peak figures are not the bar's.
    pressure: ?*const Pass = null,
    pressure_name: []const u8 = "",
    /// The near-bar second read (lane nearbar1, [ruling nearbar1-1], the
    /// user's rule of 2026-12-09): the pages of the rows `nearBarRows` named,
    /// timed again in the same window at the full launch count. A row over in
    /// the default pass that qualifies is over only if this pass reads it
    /// over too. Null: no second read ran (an older window, or none was
    /// needed), and the report is the report it always was.
    second: ?*const Pass = null,
    second_name: []const u8 = "",
    /// Whether time is judged (`perf_bench cost --judge=instructions`: an
    /// instruction verdict, a Linux job timed beside the builds - lane
    /// linperf1, the user's approval of 2026-12-10). False: a time row above
    /// the bar is reported in a section of its own and never fails the
    /// verdict; instructions are judged by the same rule, levels and second
    /// read included.
    judge_time: bool = true,
};

/// A memory-pass figure over the bar that rule (a) does not clear: what
/// the on-demand pressure pass is run for ([ruling mempress1-3]).
pub const Trigger = struct {
    page: []const u8,
    workload: []const u8,
    measure: Measure,
    ratio: f64,
};

/// The memory pass's figures over the bar that (a) does not clear - the
/// ones rule (b) is asked about, so the ones the on-demand pressure pass is
/// run for. Steady and peak only: the memory pass's own collected figure is
/// never asked.
pub fn pressureTriggers(gpa: Allocator, memory: *const Pass, bar: f64) Allocator.Error![]const Trigger {
    var out: std.ArrayList(Trigger) = .empty;
    for (memory.rows) |*row| {
        inline for (.{ Measure.steady, Measure.peak }) |m| {
            if (try reading(gpa, row, m)) |r| if (verdictOf(r, null, bar) == .over) {
                try out.append(gpa, .{ .page = row.page, .workload = row.workload, .measure = m, .ratio = r.ratio });
            };
        }
    }
    return out.items;
}

/// The pages of `triggers`, each once, in their order.
pub fn triggerPages(gpa: Allocator, triggers: []const Trigger) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (triggers) |t| {
        for (out.items) |p| {
            if (std.mem.eql(u8, p, t.page)) break;
        } else try out.append(gpa, t.page);
    }
    return out.items;
}

/// Where a row's collected figure comes from.
const CollectedFrom = enum {
    /// The memory pass's own (no pressure pass was given).
    memory_pass,
    /// The pressure pass's ([ruling mempress1-3]).
    pressure_pass,
    /// The pressure pass read the two sides differently (a base from before
    /// the notice answers "wasn't found"): the memory pass's own, read the
    /// old way on both sides.
    fallback,
};

const CollectedSource = struct {
    /// The row whose collected figure rule (b) reads, or null (the pressure
    /// pass did not run its page).
    row: ?*const Row,
    from: CollectedFrom,
    /// The pressure pass's row, where it has one.
    pressure_row: ?*const Row = null,
};

/// Where rule (b) reads memory-pass row `mrow`'s collected figure.
fn collectedOf(options: Options, mrow: *const Row) CollectedSource {
    const p = options.pressure orelse return .{ .row = mrow, .from = .memory_pass };
    const prow = p.row(mrow.workload) orelse return .{ .row = null, .from = .pressure_pass };
    if (prow.collectedDiffer()) return .{ .row = mrow, .from = .fallback, .pressure_row = prow };
    return .{ .row = prow, .from = .pressure_pass, .pressure_row = prow };
}

/// Rule (b)'s reading of `mrow`, from where `collectedOf` says.
fn collectedReading(gpa: Allocator, options: Options, mrow: *const Row) Allocator.Error!?Reading {
    const row = collectedOf(options, mrow).row orelse return null;
    return reading(gpa, row, .collected);
}

/// What the rule says of one steady or peak figure.
pub const Verdict = enum {
    /// At or under the bar.
    within,
    /// Above the bar, and cleared: (a) both sides reached a common level
    /// and each such level's ratio is within the bar.
    cleared_by_levels,
    /// Above the bar, and cleared: (b) the collected figure is within it
    /// (or, when both sides' collected launches form two modes, each shared
    /// mode's tip / base ratio is within it).
    cleared_by_collected,
    /// Above the bar and not cleared.
    over,

    pub fn cleared(v: Verdict) bool {
        return v == .cleared_by_levels or v == .cleared_by_collected;
    }
};

fn levelsWithin(l: Joint.Levels, bar: f64) bool {
    if (!l.shared()) return false;
    const low_ok = if (l.low_ratio) |x| x <= bar else true;
    const high_ok = if (l.high_ratio) |x| x <= bar else true;
    return low_ok and high_ok;
}

/// The rule's verdict on a steady or peak reading `r`, with the row's
/// collected reading where the memory pass read one.
pub fn verdictOf(r: Reading, collected: ?Reading, bar: f64) Verdict {
    if (!(r.ratio > bar)) return .within;
    if (r.levels) |l| if (levelsWithin(l, bar)) return .cleared_by_levels;
    if (collected) |c| {
        if (c.levels) |l| if (l.shared()) {
            return if (levelsWithin(l, bar)) .cleared_by_collected else .over;
        };
        if (c.ratio <= bar) return .cleared_by_collected;
    }
    return .over;
}

/// The default pass's rule for a time or instruction reading `r`
/// ([ruling tools2-6]). Where both sides' launches form two levels and the
/// sides share one, level against level: OVER when a level both sides
/// reached reads above the bar with that level's launches apart; CLEARED
/// (a) when the medians read above the bar and every shared level reads
/// within it. Otherwise - one level, or sides that share none - the plain
/// rule: over when the ratio is above the bar and the two sides' launches
/// are apart.
pub fn speedVerdictOf(r: Reading, bar: f64) Verdict {
    if (r.levels) |l| if (l.shared()) {
        var all_within = true;
        const shared = [_]struct { ratio: ?f64, apart: bool }{
            .{ .ratio = l.low_ratio, .apart = l.low_apart },
            .{ .ratio = l.high_ratio, .apart = l.high_apart },
        };
        for (shared) |level| if (level.ratio) |ratio| if (ratio > bar) {
            if (level.apart) return .over;
            all_within = false;
        };
        if (all_within) return if (r.ratio > bar) .cleared_by_levels else .within;
    };
    return if (r.ratio > bar and r.apart) .over else .within;
}

// ---------------------------------------------------------------------------
// Adaptive launches (lane costfast1, [ruling costfast1-1]; the user's decision
// of 2026-12-09: targeted and adaptive lane cost checks). A window starts
// every page at `start_launches` a side, and only a page with a row whose
// verdict is not yet clear goes on to the full count (7 default, 9 memory).
// What "clear" is was chosen by replaying the 91 cost windows whose full
// journals were kept (docs/performance.md, "Adaptive launches"): with this
// rule none of them changes an over-bar row.

/// The launches a side every page starts with.
pub const start_launches = 3;

/// A time or instruction row whose launches, both sides together, spread
/// wider than this (largest over smallest) may hide a second level.
pub const clear_spread = 1.05;

/// Why a row's verdict is not clear after the first launches.
pub const Unclear = enum {
    /// Not within: over the bar, or above it and cleared level against level.
    not_within,
    /// Both sides' launches form two levels: rules (a) and (b) need theirs.
    two_levels,
    /// Within, but above half the bar.
    near_bar,
    /// Time or instructions: the launches spread wider than `clear_spread`.
    wide,
};

/// Why `row`'s `m` is not clear, or null when it is (or has no figure).
/// Time and instructions are read as the default pass's rule reads them,
/// steady and peak as the memory pass's.
pub fn rowUnclear(gpa: Allocator, row: *const Row, m: Measure, bar: f64) Allocator.Error!?Unclear {
    const r = (try reading(gpa, row, m)) orelse return null;
    const half = 1 + (bar - 1) / 2;
    if (m.isMemory()) {
        if (r.ratio > bar) return .not_within;
        if (r.levels != null) return .two_levels;
        if (r.ratio > half) return .near_bar;
        return null;
    }
    if (speedVerdictOf(r, bar) != .within) return .not_within;
    if (r.levels != null) return .two_levels;
    if (r.ratio > half) return .near_bar;
    // The launches of both sides together: a spread wider than the bar's
    // allowance may hide a second level the next launches would show.
    const tip = row.tip.of(m);
    const base = row.base.of(m);
    const lo = @min(std.mem.min(f64, tip), std.mem.min(f64, base));
    const hi = @max(std.mem.max(f64, tip), std.mem.max(f64, base));
    if (lo > 0 and hi / lo > clear_spread) return .wide;
    return null;
}

/// A page that goes on to the full count, and the first row that sent it.
pub const Extend = struct {
    page: []const u8,
    workload: []const u8,
    measure: Measure,
    why: Unclear,
    ratio: f64,
};

/// The pages of `pass` with a row whose verdict is not clear: the default
/// pass's time and instructions, or (`memory`) the memory pass's steady and
/// peak. One entry a page, in the pass's order.
pub fn pagesToExtend(gpa: Allocator, pass: *const Pass, memory: bool, bar: f64) Allocator.Error![]const Extend {
    var out: std.ArrayList(Extend) = .empty;
    const measures: []const Measure = if (memory) &.{ .steady, .peak } else &.{ .time, .instructions };
    for (pass.rows) |*row| {
        const listed = for (out.items) |e| {
            if (std.mem.eql(u8, e.page, row.page)) break true;
        } else false;
        if (listed) continue;
        for (measures) |m| if (try rowUnclear(gpa, row, m, bar)) |why| {
            const r = (try reading(gpa, row, m)).?;
            try out.append(gpa, .{ .page = row.page, .workload = row.workload, .measure = m, .why = why, .ratio = r.ratio });
            break;
        };
    }
    return out.items;
}

/// The p95 of how far a row's ratio moved from one window to another over
/// one pair of consoles (.034 over 150 time rows, lane costfast1, docs/
/// performance.md "The full method's own spread"), rounded up: a row over the
/// bar by no more than this much may be a window's luck.
pub const near_bar_spread = 0.035;

/// The largest median ratio a row over the bar may read and still be read a
/// second time: the bar plus `near_bar_spread` (1.065 at the 3% bar), in
/// thousandths as the report prints it.
pub fn nearBarLimit(bar: f64) f64 {
    return @round((bar + near_bar_spread) * 1000) / 1000;
}

/// Whether a time or instruction reading is read a second time: over the
/// bar by the default pass's rule (`speedVerdictOf`) and over it by the
/// medians by at most `nearBarLimit` - whatever the levels say. A row over
/// by more goes to a ruling as it always did, even where the sides share no
/// level (`main`, [ruling nearbar1-4]: the user approved a re-measure for a
/// row between 3.0% and 6.5% over, never for a larger one: a noisy second
/// read could clear a real 60% regression).
pub fn nearBar(r: Reading, bar: f64) bool {
    return speedVerdictOf(r, bar) == .over and r.ratio <= nearBarLimit(bar);
}

/// A row that is read a second time.
pub const SecondRow = struct {
    page: []const u8,
    workload: []const u8,
    measure: Measure,
    ratio: f64,
};

/// The default pass's time and instruction rows that are read a second time,
/// in the pass's order.
pub fn nearBarRows(gpa: Allocator, pass: *const Pass, bar: f64) Allocator.Error![]const SecondRow {
    var out: std.ArrayList(SecondRow) = .empty;
    for (pass.rows) |*row| {
        for ([_]Measure{ .time, .instructions }) |m| {
            const r = (try reading(gpa, row, m)) orelse continue;
            if (nearBar(r, bar)) try out.append(gpa, .{ .page = row.page, .workload = row.workload, .measure = m, .ratio = r.ratio });
        }
    }
    return out.items;
}

/// `nearBarRows` of the figures a verdict judges: time and instructions, or
/// (`judge_time` false: an instruction verdict) instructions alone.
pub fn nearBarRowsFor(gpa: Allocator, pass: *const Pass, bar: f64, judge_time: bool) Allocator.Error![]const SecondRow {
    const all = try nearBarRows(gpa, pass, bar);
    if (judge_time) return all;
    var out: std.ArrayList(SecondRow) = .empty;
    for (all) |r| if (r.measure != .time) try out.append(gpa, r);
    return out.items;
}

/// The mean and the median of |tip / base - 1| of `m` over the headline's
/// rows: an A/A's reading (a host joins the cost hosts when its A/A's mean is
/// within the bar's, docs/performance.md).
pub const Spread = struct { mean: ?f64 = null, median: ?f64 = null, n: usize = 0 };

pub fn spreadOf(gpa: Allocator, pass: *const Pass, m: Measure) Allocator.Error!Spread {
    var devs: std.ArrayList(f64) = .empty;
    defer devs.deinit(gpa);
    for (pass.rows) |*row| {
        if (!report.inHeadline(row.workload)) continue;
        const r = (try reading(gpa, row, m)) orelse continue;
        try devs.append(gpa, @abs(r.ratio - 1));
    }
    if (devs.items.len == 0) return .{};
    var sum: f64 = 0;
    for (devs.items) |d| sum += d;
    return .{ .mean = sum / @as(f64, @floatFromInt(devs.items.len)), .median = try stats.median(gpa, devs.items), .n = devs.items.len };
}

/// The pages of `nearBarRows`, once each, in the pass's order.
pub fn nearBarPages(gpa: Allocator, rows: []const SecondRow) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (rows) |r| {
        for (out.items) |p| {
            if (std.mem.eql(u8, p, r.page)) break;
        } else try out.append(gpa, r.page);
    }
    return out.items;
}

/// How the second read ended a row.
pub const SecondOutcome = union(enum) {
    /// The second read does not read the row over: within the bar, or above
    /// it and cleared level against level.
    cleared: Reading,
    /// The second read is over too.
    confirmed: Reading,
    /// No second reading of the row (its page is not in the second pass): the
    /// first read stands.
    no_read,
};

/// What the second pass says of a default-pass row's reading `r` of `m`; null
/// when the row is not read a second time (no second pass, or `r` does not
/// qualify).
pub fn secondOf(gpa: Allocator, options: Options, row: *const Row, m: Measure, r: Reading) Allocator.Error!?SecondOutcome {
    const pass = options.second orelse return null;
    // An instruction verdict reads its time once: reported, never judged.
    if (m == .time and !options.judge_time) return null;
    if (!nearBar(r, options.bar)) return null;
    const srow = pass.row(row.workload) orelse return .no_read;
    const sr = (try reading(gpa, srow, m)) orelse return .no_read;
    return if (speedVerdictOf(sr, options.bar) == .over) .{ .confirmed = sr } else .{ .cleared = sr };
}

/// What the cost command decided, beside its text.
pub const Summary = struct {
    /// Time and instruction rows over the bar (`speedVerdictOf`).
    time_over: usize = 0,
    instructions_over: usize = 0,
    /// Time and instruction rows above the bar and cleared level against
    /// level ([ruling tools2-6]).
    time_cleared_levels: usize = 0,
    instructions_cleared_levels: usize = 0,
    /// Time and instruction rows over the bar in the default pass and
    /// cleared by the second read (`secondOf`).
    time_cleared_second: usize = 0,
    instructions_cleared_second: usize = 0,
    /// An instruction verdict's time rows above the bar: reported, never
    /// judged (`Options.judge_time` false).
    time_reported: usize = 0,
    /// Steady and peak figures of the MEMORY pass above the bar...
    memory_over: usize = 0,
    /// ... of which cleared by (a), by (b), and not cleared.
    memory_cleared_levels: usize = 0,
    memory_cleared_collected: usize = 0,
    memory_not_cleared: usize = 0,
    /// Memory figures whose sides share no level (in the pass the bar is
    /// read on): the figure alone cannot settle them.
    memory_apart_levels: usize = 0,
    /// Steady and peak figures of the DEFAULT pass above the bar: printed
    /// for information, never part of the verdict (the ring is on).
    default_pass_above: usize = 0,
    /// Whether a memory pass was read: without one, memory is not judged.
    memory_judged: bool = false,

    /// Whether the pair is over the bar: a time or instruction row, or a
    /// memory figure the rule does not clear.
    pub fn failed(s: Summary) bool {
        return s.time_over + s.instructions_over + s.memory_not_cleared > 0;
    }
};

const mb = 1024.0 * 1024.0;

fn writeUnit(w: W, m: Measure, v: f64) !void {
    switch (m) {
        .time, .cpu => try w.print("{d:.3} ms", .{v}),
        .instructions => try w.print("{d:.1} M", .{v / 1e6}),
        .steady, .peak, .collected => try w.print("{d:.1} MB", .{v / mb}),
    }
}

fn writeLaunches(w: W, gpa: Allocator, m: Measure, label: []const u8, values: []const f64) !void {
    const sorted = try gpa.dupe(f64, values);
    defer gpa.free(sorted);
    std.mem.sort(f64, sorted, {}, std.sort.asc(f64));
    try w.print("      {s}", .{label});
    for (sorted) |v| switch (m) {
        .time, .cpu => try w.print(" {d:.3}", .{v}),
        .instructions => try w.print(" {d:.1}", .{v / 1e6}),
        .steady, .peak, .collected => try w.print(" {d:.1}", .{v / mb}),
    };
    try w.writeByte('\n');
}

/// A level's figure in the measure's unit, without the unit: "297.0"
/// (MB), "2753.0" (M), "9.375" (ms).
fn writeLevelNumber(w: W, m: Measure, v: u64) !void {
    switch (m) {
        .time, .cpu => try w.print("{d:.3}", .{f64Of(v) / levelUnits(m)}),
        .instructions => try w.print("{d:.1}", .{f64Of(v) / 1e6}),
        .steady, .peak, .collected => try w.print("{d:.1}", .{f64Of(v) / mb}),
    }
}

fn levelUnit(m: Measure) []const u8 {
    return switch (m) {
        .time, .cpu => "ms",
        .instructions => "M",
        .steady, .peak, .collected => "MB",
    };
}

/// A level's figure with its unit: "297.0 MB", "2753.0 M", "9.375 ms".
fn writeLevelValue(w: W, m: Measure, v: u64) !void {
    try writeLevelNumber(w, m, v);
    try w.print(" {s}", .{levelUnit(m)});
}

/// The levels line of a reading: "levels of both sides together: 297.3
/// and 308.1 MB; tip 2 low / 7 high, base 6 low / 3 high (...)".
fn writeLevels(w: W, m: Measure, l: Joint.Levels) !void {
    try w.writeAll("      levels of both sides together: ");
    try writeLevelNumber(w, m, l.low);
    try w.writeAll(" and ");
    try writeLevelValue(w, m, l.high);
    try w.print("; tip {d} low / {d} high, base {d} low / {d} high", .{ l.tip_low, l.tip_high, l.base_low, l.base_high });
    if (!l.shared()) {
        if (m.isMemory()) {
            try w.writeAll(": the sides share no level - this figure cannot say whether the tip holds more or the two builds each prefer a level\n");
        } else try w.writeAll(": the sides share no level - the plain rule reads it (the medians, the launches apart)\n");
        return;
    }
    try w.writeAll("; level against level:");
    if (l.low_ratio) |r| try w.print(" low {d:.3}", .{r});
    if (l.high_ratio) |r| try w.print(" high {d:.3}", .{r});
    try w.print("; the chance of these shares from one coin {d:.3}{s}\n", .{ l.share_chance, if (l.tipHigherShare()) " - the tip is on the high level more often" else "" });
}

/// The table's line under a row marked L, one per leveled figure of the
/// memory pass (decision 5 of the audit-fix round, main 2026-11-29: "report a
/// row's two V8 levels separately"): "      L steady:    low 297.0 MB (tip 2 /
/// base 6) 1.000 | high 308.0 MB (tip 7 / base 3) 1.000" - each level's
/// footprint, each side's launches on it, and the tip / base ratio on it
/// ("-" where one side never reached it).
fn writeLevelsRow(w: W, m: Measure, label: []const u8, l: Joint.Levels) !void {
    try w.print("      L {s}:", .{label});
    try w.splatByteAll(' ', 10 -| label.len);
    try w.writeAll("low ");
    try writeLevelValue(w, m, l.low);
    try w.print(" (tip {d} / base {d}) ", .{ l.tip_low, l.base_low });
    if (l.low_ratio) |r| try w.print("{d:.3}", .{r}) else try w.writeByte('-');
    try w.writeAll(" | high ");
    try writeLevelValue(w, m, l.high);
    try w.print(" (tip {d} / base {d}) ", .{ l.tip_high, l.base_high });
    if (l.high_ratio) |r| try w.print("{d:.3}", .{r}) else try w.writeByte('-');
    if (!l.shared()) try w.writeAll(" : the sides share no level");
    try w.writeByte('\n');
}

/// One memory finding in full: the figure's ratio, every launch, the
/// levels, and the row's collected figure from the memory pass where it
/// has one, with every launch of that too; for a steady or peak figure
/// above `bar`, the rule's verdict (null: no verdict is printed).
///
/// `other_pass_row`: for a figure of the default pass, the same row of the
/// memory pass, whose reading of the same figure is printed - with the ring
/// off it is the nearer of the two to what Crane holds, and it is judged in
/// its own right.
fn writeMemoryFinding(w: W, gpa: Allocator, row: *const Row, m: Measure, r: Reading, pass_label: []const u8, collected_src: ?CollectedSource, bar: ?f64, other_pass_row: ?*const Row) !void {
    try w.print("  {s}  {s}, {s}: {d:.3} (tip ", .{ row.workload, pass_label, @tagName(m), r.ratio });
    try writeUnit(w, m, r.tip_median);
    try w.writeAll(" | base ");
    try writeUnit(w, m, r.base_median);
    try w.writeAll(")\n");
    try writeLaunches(w, gpa, m, "launches, MB   tip: ", row.tip.of(m));
    try writeLaunches(w, gpa, m, "               base:", row.base.of(m));
    if (r.levels) |l| {
        try writeLevels(w, m, l);
    } else try w.writeAll("      one level: the launches of both sides form no two groups\n");
    if (m == .collected) return;
    if (other_pass_row) |other| {
        if (try reading(gpa, other, m)) |o| {
            try w.print("      the same figure on the memory pass (the ring off): {d:.3} (tip {d:.1} MB | base {d:.1} MB)\n", .{ o.ratio, o.tip_median / mb, o.base_median / mb });
        } else try w.writeAll("      the same figure on the memory pass: not read\n");
    }
    const collected_row: ?*const Row = if (collected_src) |s| s.row else null;
    var collected: ?Reading = null;
    if (collected_row) |c_row| collected = try reading(gpa, c_row, .collected);
    if (collected_src) |s| if (s.from == .fallback) {
        const prow = s.pressure_row.?;
        try w.print("      the pressure pass read the two sides differently (tip: after the notice in {d} of {d} launches; base: in {d} of {d}): the memory pass's own collected figure\n", .{
            prow.tip.collected_notice, prow.tip.collected_notice + prow.tip.collected_plain, prow.base.collected_notice, prow.base.collected_notice + prow.base.collected_plain,
        });
    };
    const collected_label: []const u8 = if (collected_src) |s| switch (s.from) {
        .memory_pass => "collected (after a full collection the page asked for)",
        .pressure_pass => "collected (the pressure pass: after a full collection and the critical memory-pressure notice)",
        .fallback => "collected (the memory pass's own: after a full collection)",
    } else "collected";
    if (collected) |c| {
        try w.print("      {s}: {d:.3} (tip {d:.1} MB | base {d:.1} MB)", .{ collected_label, c.ratio, c.tip_median / mb, c.base_median / mb });
        if (c.levels) |l| {
            try w.writeAll(" - it reads two modes:\n");
            try writeLevels(w, .collected, l);
        } else try w.writeAll(", one level\n");
        try writeLaunches(w, gpa, .collected, "collected, MB  tip: ", collected_row.?.tip.of(.collected));
        try writeLaunches(w, gpa, .collected, "               base:", collected_row.?.base.of(.collected));
    } else if (collected_row != null and collected_row.?.collectedDiffer()) {
        const c_row = collected_row.?;
        try w.print("      collected: NOT COMPARED - the two sides' collected figures were read differently (tip: after the critical memory-pressure notice in {d} of {d} launches; base: in {d} of {d}): rule (b) cannot clear this row\n", .{
            c_row.tip.collected_notice, c_row.tip.collected_notice + c_row.tip.collected_plain, c_row.base.collected_notice, c_row.base.collected_notice + c_row.base.collected_plain,
        });
    } else if (collected_src != null and collected_src.?.from == .pressure_pass and collected_row == null) {
        try w.writeAll("      collected: not read - the pressure pass did not run this row's page\n");
    } else try w.writeAll("      collected: not read (run the memory pass with --collected)\n");
    const limit = bar orelse return;
    switch (verdictOf(r, collected, limit)) {
        .within => {},
        .cleared_by_levels => try w.writeAll("      VERDICT: CLEARED (a) - both sides reached a common level, and each level they share reads within the bar\n"),
        .cleared_by_collected => if (collected.?.levels != null and collected.?.levels.?.shared())
            try w.writeAll("      VERDICT: CLEARED (b) - the collected launches form two modes, and each mode they share reads within the bar\n")
        else
            try w.print("      VERDICT: CLEARED (b) - the collected figure reads within the bar ({d:.3})\n", .{collected.?.ratio}),
        .over => {
            try w.writeAll("      VERDICT: OVER THE BAR - (a) ");
            if (r.levels) |l| {
                if (l.shared()) try w.writeAll("a level both sides reached reads over the bar") else try w.writeAll("the sides share no level");
            } else try w.writeAll("the launches form one level");
            if (collected) |c| {
                if (c.levels) |l| {
                    if (l.shared())
                        try w.print("; (b) the collected figure reads {d:.3}, and a collected mode both sides reached reads over the bar\n", .{c.ratio})
                    else
                        try w.print("; (b) the collected figure reads {d:.3} (the sides share no collected mode)\n", .{c.ratio});
                } else try w.print("; (b) the collected figure reads {d:.3}\n", .{c.ratio});
            } else try w.writeAll("; (b) no collected figure was read\n");
        },
    }
}

/// Where a two-level instruction row's gap between levels was spent, for a
/// row whose sides share no level (GitHub #443): the mean instructions off the
/// main thread (instructions - `main_thread_instructions`) of the launches on
/// each level, and that difference's share of the gap. `signature`: at least
/// half off the main thread - a V8 concurrent major collection landing inside
/// the timed loop in one side's launches and not the other's reads so.
pub const GcPlacement = struct {
    off_main_share: f64,
    off_main_gap: f64,
    gap: f64,
    signature: bool,
};

/// Null where a launch has no main-thread count (a Mac record, an older
/// journal) or a level has no launch with one.
pub fn gcPlacement(gpa: Allocator, row: *const Row, l: Joint.Levels) Allocator.Error!?GcPlacement {
    _ = gpa;
    const tip = row.tip.instr_off_main.items;
    const base = row.base.instr_off_main.items;
    // Every launch the reading counted has its main-thread count, or nothing is said.
    if (tip.len == 0 or base.len == 0) return null;
    if (tip.len != row.tip.of(.instructions).len or base.len != row.base.of(.instructions).len) return null;
    if (l.high <= l.low) return null;
    var high_sum: f64 = 0;
    var high_n: f64 = 0;
    var low_sum: f64 = 0;
    var low_n: f64 = 0;
    for ([_][]const [2]f64{ tip, base }) |side| for (side) |launch| {
        if (nearerLow(l.low, l.high, @intFromFloat(@round(launch[0])))) {
            low_sum += launch[1];
            low_n += 1;
        } else {
            high_sum += launch[1];
            high_n += 1;
        }
    };
    if (high_n == 0 or low_n == 0) return null;
    const gap = f64Of(l.high) - f64Of(l.low);
    const off_gap = high_sum / high_n - low_sum / low_n;
    const share = off_gap / gap;
    return .{ .off_main_share = share, .off_main_gap = off_gap, .gap = gap, .signature = share >= 0.5 };
}

/// The label under an instruction row OVER the bar whose sides share no
/// level (GitHub #443, [ruling build443-4]: evidence only - the row stays
/// over, for a ruling to read): where the levels' gap was spent.
fn writeSeparateLevels(w: W, gpa: Allocator, row: *const Row, m: Measure, r: Reading) !void {
    if (m != .instructions) return;
    const l = r.levels orelse return;
    if (l.shared()) return;
    const g = (try gcPlacement(gpa, row, l)) orelse return;
    const counts = "tip {d} low / {d} high, base {d} low / {d} high, the chance of these shares from one coin {d:.3}";
    const args = .{ l.tip_low, l.tip_high, l.base_low, l.base_high, l.share_chance };
    if (g.signature) {
        try w.print("      OVER - SEPARATE LEVELS WITH THE GC PLACEMENT SIGNATURE: {d:.1} M ({d:.0}%) of the levels' gap is off the main thread (the gap {d:.1} M); ", .{ g.off_main_gap / 1e6, g.off_main_share * 100, g.gap / 1e6 });
        try w.print(counts, args);
        try w.writeAll(". A V8 concurrent major collection that lands inside the timed loop in one side's launches and not the other's reads so (docs/lessons/testing-a-bimodal-instruction-row-is-a-gc-landing-in-the-timed-loop.md); a real change that allocates more reads so too: it stays over, for a ruling to read\n");
    } else {
        try w.print("      OVER - SEPARATE LEVELS: {d:.1} M ({d:.0}%) of the levels' gap is off the main thread (the gap {d:.1} M), no GC placement signature; ", .{ g.off_main_gap / 1e6, g.off_main_share * 100, g.gap / 1e6 });
        try w.print(counts, args);
        try w.writeAll("\n");
    }
}

/// One time or instruction finding in full: the ratio, every launch, and
/// the levels of both sides together where there are two.
fn writeSpeedFinding(w: W, gpa: Allocator, row: *const Row, m: Measure, r: Reading) !void {
    try w.print("  {s}  {s}: {d:.3} (tip ", .{ row.workload, @tagName(m), r.ratio });
    try writeUnit(w, m, r.tip_median);
    try w.writeAll(" | base ");
    try writeUnit(w, m, r.base_median);
    try w.writeAll(")\n");
    try writeLaunches(w, gpa, m, if (m == .time) "launches, ms   tip: " else "launches, M    tip: ", row.tip.of(m));
    try writeLaunches(w, gpa, m, "               base:", row.base.of(m));
    if (r.levels) |l| try writeLevels(w, m, l);
}

/// What a table cell's figure is to the verdict.
const CellKind = union(enum) {
    /// Time or instructions: `!` above the bar, `c` above it and cleared
    /// level against level ([ruling tools2-6]).
    speed: Verdict,
    /// A memory figure of the default pass: `i` above the bar (for
    /// information; memory is judged on the memory pass).
    information,
    /// A memory figure of the memory pass: `!` above the bar and not
    /// cleared, `c` above it and cleared.
    judged: Verdict,
    /// A time or instruction figure over the bar in the default pass that
    /// the second read cleared: `s`.
    second_cleared,
};

/// A table cell: the ratio, its flag (`CellKind`), and `*` when the two
/// sides' launches are apart.
fn writeCell(w: W, r: ?Reading, bar: f64, kind: CellKind) !void {
    const x = r orelse return w.writeAll("       -  ");
    const flag: []const u8 = if (!(x.ratio > bar)) " " else switch (kind) {
        .speed => |verdict| if (verdict.cleared()) "c" else "!",
        .information => "i",
        .judged => |verdict| if (verdict.cleared()) "c" else "!",
        .second_cleared => "s",
    };
    try w.print("  {d:>6.3}{s}{s}", .{ x.ratio, flag, if (x.apart) "*" else " " });
}

/// The cost pair's table. `memory` is the memory-only pass (null: none was
/// run, and the memory bar is read on the default pass alone).
/// The pressure pass's header lines: its pages, how its collected figures
/// were read, and why it ran - every page (a full pressure pass), or the
/// memory pass's figures over the bar that (a) does not clear (on demand,
/// [ruling mempress1-3]).
fn writePressureHeader(w: W, gpa: Allocator, memory: *const Pass, pressure: *const Pass, options: Options) !void {
    var pages: std.ArrayList([]const u8) = .empty;
    var notice: [2]u32 = .{ 0, 0 };
    var plain: [2]u32 = .{ 0, 0 };
    var differ: usize = 0;
    for (pressure.rows) |*r| {
        for (pages.items) |p| {
            if (std.mem.eql(u8, p, r.page)) break;
        } else try pages.append(gpa, r.page);
        notice[0] += r.tip.collected_notice;
        plain[0] += r.tip.collected_plain;
        notice[1] += r.base.collected_notice;
        plain[1] += r.base.collected_plain;
        if (r.collectedDiffer()) differ += 1;
    }
    try w.print("  pressure pass{s}{s}: {d} page{s} (", .{ if (options.pressure_name.len > 0) " " else "", options.pressure_name, pages.items.len, if (pages.items.len == 1) "" else "s" });
    for (pages.items, 0..) |p, i| try w.print("{s}{s}", .{ if (i > 0) ", " else "", p });
    try w.print("), {d} launches of the tip and {d} of the base; its collected figure after the critical memory-pressure notice in {d} of the tip's {d} readings and {d} of the base's {d}", .{
        pressure.tip_launches, pressure.base_launches, notice[0], notice[0] + plain[0], notice[1], notice[1] + plain[1],
    });
    if (differ > 0) try w.print("; {d} rows read differently on the two sides: rule (b) reads the memory pass's own collected figure there", .{differ});
    try w.writeByte('\n');
    var every = true;
    for (memory.rows) |*r| {
        for (pages.items) |p| {
            if (std.mem.eql(u8, p, r.page)) break;
        } else every = false;
    }
    const triggers = try pressureTriggers(gpa, memory, options.bar);
    if (every) {
        try w.writeAll("    a full pressure pass (every page); the memory pass's figures over the bar that rule (a) does not clear:");
    } else try w.writeAll("    run on demand for the memory pass's figures over the bar that rule (a) does not clear:");
    if (triggers.len == 0) try w.writeAll(" none");
    for (triggers, 0..) |t, i| try w.print("{s} {s} {t} {d:.3}", .{ if (i > 0) "," else "", t.workload, t.measure, t.ratio });
    try w.writeByte('\n');
}

pub fn write(w: W, gpa: Allocator, default: *const Pass, memory: ?*const Pass, options: Options) !Summary {
    var summary: Summary = .{};
    const bar = options.bar;
    try w.print("perf_bench cost: tip {s} against base {s}; the bar is {d:.2} (tip / base)\n", .{ default.tip_version, default.base_version, bar });
    if (options.memory_only) {
        try w.writeAll("  default pass: none - TIME AND INSTRUCTIONS ARE NOT JUDGED (a memory pass alone: its times are not read)\n");
    } else try w.print("  default pass{s}{s}: {d} rows, {d} launches of the tip and {d} of the base\n", .{ if (options.default_name.len > 0) " " else "", options.default_name, default.rows.len, default.tip_launches, default.base_launches });
    if (memory) |p| {
        try w.print("  memory pass{s}{s}: {d} rows, {d} launches of the tip and {d} of the base; the collected figure {s}", .{ if (options.memory_name.len > 0) " " else "", options.memory_name, p.rows.len, p.tip_launches, p.base_launches, if (p.readCollected()) "was read" else "was not read (no --collected)" });
        // Which peak the bar read ([ruling tools3-2]).
        if (p.peak_hw > 0) try w.print("; the peak is the kernel's high-water mark in {d} of its {d} peak readings{s}", .{ p.peak_hw, p.peak_hw + p.peak_sampled, if (p.peak_sampled > 0) " (the 50 ms sampler's in the rest)" else "" });
        if (p.readCollected()) {
            var notice: [2]u32 = .{ 0, 0 };
            var plain: [2]u32 = .{ 0, 0 };
            var differ: usize = 0;
            for (p.rows) |*r| {
                notice[0] += r.tip.collected_notice;
                plain[0] += r.tip.collected_plain;
                notice[1] += r.base.collected_notice;
                plain[1] += r.base.collected_plain;
                if (r.collectedDiffer()) differ += 1;
            }
            // A pass from lane mempress1's first form read every collected
            // figure after the notice; the memory pass reads none so.
            if (notice[0] + notice[1] > 0) {
                try w.print(" - after the critical memory-pressure notice in {d} of the tip's {d} collected readings and {d} of the base's {d}", .{ notice[0], notice[0] + plain[0], notice[1], notice[1] + plain[1] });
                if (differ > 0) try w.print("; {d} rows read differently on the two sides: NOT COMPARED by rule (b)", .{differ});
            }
        }
        try w.writeByte('\n');
        if (options.pressure) |pp| try writePressureHeader(w, gpa, p, pp, options);
        if (!std.mem.eql(u8, p.tip_version, default.tip_version) or !std.mem.eql(u8, p.base_version, default.base_version)) {
            try w.print("  NOTE: the memory pass compares {s} against {s}: not the default pass's builds\n", .{ p.tip_version, p.base_version });
        }
    } else try w.writeAll("  memory pass: none - MEMORY IS NOT JUDGED (the bar is read on a memory-only pass with the allocator's ring off; the default pass's memory figures are for information)\n");
    summary.memory_judged = memory != null;
    if (!options.judge_time and !options.memory_only) try w.writeAll("  judged: instructions; time is reported, never judged (an instruction verdict)\n");

    try w.writeAll("GEOMETRIC MEANS (tip / base, over the headline's workloads)\n  default pass:");
    if (options.memory_only) {
        try w.writeAll(" none");
    } else inline for (.{ Measure.time, Measure.cpu, Measure.instructions, Measure.steady, Measure.peak }) |m| {
        const g = try mean(gpa, default, m);
        if (g.ratio) |r| try w.print(" {s} {d:.4} (n={d})", .{ @tagName(m), r, g.n }) else try w.print(" {s} not measured", .{@tagName(m)});
    }
    try w.writeByte('\n');
    if (memory) |p| {
        try w.writeAll("  memory pass: ");
        inline for (.{ Measure.steady, Measure.peak, Measure.collected }) |m| {
            const g = try mean(gpa, p, m);
            if (g.ratio) |r| try w.print(" {s} {d:.4} (n={d})", .{ @tagName(m), r, g.n }) else try w.print(" {s} not measured", .{@tagName(m)});
        }
        if (options.pressure) |pp| {
            const g = try mean(gpa, pp, .collected);
            if (g.ratio) |r| try w.print("; pressure pass collected {d:.4} (n={d})", .{ r, g.n }) else try w.writeAll("; pressure pass collected not measured");
        }
        try w.writeByte('\n');
    }

    // Time and instructions: the default pass. A row is over when its ratio
    // is above the bar and the two sides' launches do not overlap (a ratio
    // inside the launches' own range is their spread).
    var any = false;
    if (options.memory_only) {
        try w.writeAll("TIME AND INSTRUCTIONS: not judged - no default pass\n");
    } else try w.writeAll("TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart; a row on two levels both sides reached is read level against level, rule (a) - [ruling tools2-6])\n");
    for (default.rows) |*row| {
        if (options.memory_only) break;
        inline for (.{ Measure.time, Measure.instructions }) |m| {
            if (m != .time or options.judge_time) if (try reading(gpa, row, m)) |r| if (speedVerdictOf(r, bar) == .over) {
                const second = try secondOf(gpa, options, row, m, r);
                if (second != null and second.? == .cleared) {
                    // Over by the first read, not by the second: listed in
                    // the section below, never an over row.
                    if (m == .time) summary.time_cleared_second += 1 else summary.instructions_cleared_second += 1;
                } else {
                    any = true;
                    if (m == .time) summary.time_over += 1 else summary.instructions_over += 1;
                    try writeSpeedFinding(w, gpa, row, m, r);
                    try writeSeparateLevels(w, gpa, row, m, r);
                }
            };
        }
    }
    if (!any and !options.memory_only) try w.writeAll("  none\n");
    // Above the bar and cleared level against level: printed whole, never
    // part of the verdict (a header of its own: merge_gate and the shared
    // window read the section above as the rows over the bar).
    if (!options.memory_only) {
        try w.writeAll("TIME AND INSTRUCTIONS ABOVE THE BAR, CLEARED BY (a) LEVEL AGAINST LEVEL\n");
        any = false;
        for (default.rows) |*row| {
            inline for (.{ Measure.time, Measure.instructions }) |m| {
                if (m != .time or options.judge_time) if (try reading(gpa, row, m)) |r| if (speedVerdictOf(r, bar) == .cleared_by_levels) {
                    any = true;
                    if (m == .time) summary.time_cleared_levels += 1 else summary.instructions_cleared_levels += 1;
                    try writeSpeedFinding(w, gpa, row, m, r);
                    try w.writeAll("      VERDICT: CLEARED (a) - both sides reached a common level, and each level they share reads within the bar\n");
                };
            }
        }
        if (!any) try w.writeAll("  none\n");
    }
    // An instruction verdict's time: every row above the bar, reported in a
    // section of its own (merge_gate reads the section above as the rows
    // over), never part of the verdict.
    if (!options.judge_time and !options.memory_only) {
        try w.writeAll("TIME ABOVE THE BAR, REPORTED - NOT JUDGED (an instruction verdict: a job's time on a shared host)\n");
        any = false;
        for (default.rows) |*row| {
            if (try reading(gpa, row, .time)) |r| if (r.ratio > bar) {
                any = true;
                summary.time_reported += 1;
                try writeSpeedFinding(w, gpa, row, .time, r);
            };
        }
        if (!any) try w.writeAll("  none\n");
    }

    // The near-bar second read: every row read a second time, both
    // readings in full.
    if (options.second != null and !options.memory_only) {
        try w.print("TIME AND INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME (second read: {s}; a row over the bar by its medians at most {d:.3} is read again at the full launch count in the same window, and is over only if the second read is over too - [ruling nearbar1-1])\n", .{ options.second_name, nearBarLimit(bar) });
        any = false;
        for (default.rows) |*row| {
            inline for (.{ Measure.time, Measure.instructions }) |m| {
                if (m != .time or options.judge_time) if (try reading(gpa, row, m)) |r| if (try secondOf(gpa, options, row, m, r)) |outcome| {
                    any = true;
                    try w.print("  {s}  {s}: first read {d:.3}, second read ", .{ row.workload, @tagName(m), r.ratio });
                    switch (outcome) {
                        .cleared => |sr| try w.print("{d:.3}: CLEARED BY SECOND READ\n", .{sr.ratio}),
                        .confirmed => |sr| try w.print("{d:.3}: OVER IN BOTH READS\n", .{sr.ratio}),
                        .no_read => try w.writeAll("none: OVER, NO SECOND READ OF THIS ROW (the first read stands)\n"),
                    }
                    try w.writeAll("    first read:\n");
                    try writeSpeedFinding(w, gpa, row, m, r);
                    switch (outcome) {
                        .cleared, .confirmed => |sr| {
                            try w.writeAll("    second read:\n");
                            try writeSpeedFinding(w, gpa, options.second.?.row(row.workload).?, m, sr);
                        },
                        .no_read => {},
                    }
                };
            }
        }
        if (!any) try w.writeAll("  none\n");
    }

    // Memory by the rule: the memory pass's medians, steady and peak; a
    // figure above the bar with the two readings that may clear it.
    try w.writeAll("MEMORY ABOVE THE BAR ON STEADY OR PEAK (the memory pass: the medians of all its launches), AND THE RULE'S VERDICT\n");
    any = false;
    if (memory) |pass| {
        for (pass.rows) |*row| {
            inline for (.{ Measure.steady, Measure.peak }) |m| {
                if (try reading(gpa, row, m)) |r| if (r.ratio > bar) {
                    any = true;
                    summary.memory_over += 1;
                    switch (verdictOf(r, try collectedReading(gpa, options, row), bar)) {
                        .within => unreachable,
                        .cleared_by_levels => summary.memory_cleared_levels += 1,
                        .cleared_by_collected => summary.memory_cleared_collected += 1,
                        .over => summary.memory_not_cleared += 1,
                    }
                    try writeMemoryFinding(w, gpa, row, m, r, "memory pass", collectedOf(options, row), bar, null);
                };
            }
        }
        if (!any) try w.writeAll("  none\n");
    } else try w.writeAll("  not judged: no memory pass\n");

    // The default pass's memory, for information: the ring is on, so the
    // same bytes read in two levels by chance, and the verdict never reads
    // these figures. Each says what the memory pass read for it.
    if (options.memory_only) {
        try w.writeAll("MEMORY ABOVE THE BAR ON THE DEFAULT PASS: not read - no default pass\n");
    } else try w.writeAll("MEMORY ABOVE THE BAR ON THE DEFAULT PASS (the ring on: FOR INFORMATION, never part of the verdict)\n");
    any = false;
    for (default.rows) |*row| {
        if (options.memory_only) break;
        const memory_row: ?*const Row = if (memory) |p| p.row(row.workload) else null;
        inline for (.{ Measure.steady, Measure.peak }) |m| {
            if (try reading(gpa, row, m)) |r| if (r.ratio > bar) {
                any = true;
                summary.default_pass_above += 1;
                try writeMemoryFinding(w, gpa, row, m, r, "default pass", if (memory_row) |mr| collectedOf(options, mr) else null, null, memory_row);
            };
        }
    }
    if (!any and !options.memory_only) try w.writeAll("  none\n");

    // What the medians do not show, in the pass the bar is read on: sides
    // on different levels with the tip the lower (the next pair of trees
    // may read the other way), and shares of high launches that differ.
    const judged = memory orelse default;
    const judged_label: []const u8 = if (memory != null) "memory pass" else "default pass";
    try w.print("LEVELS THE MEDIANS DO NOT SHOW ({s}; rows at or under the bar)\n", .{judged_label});
    any = false;
    for (judged.rows) |*row| {
        inline for (.{ Measure.steady, Measure.peak, Measure.collected }) |m| {
            // The collected figure from where rule (b) reads it.
            const src = collectedOf(options, row);
            const shown: ?*const Row = if (m == .collected) src.row else row;
            const read = if (shown) |sr| try reading(gpa, sr, m) else null;
            if (read) |r| {
                if (r.levels) |l| {
                    if (m != .collected and !l.shared()) summary.memory_apart_levels += 1;
                    const over_by_rule = m != .collected and r.ratio > bar;
                    if (!over_by_rule and (!l.shared() or l.tipHigherShare() or m == .collected)) {
                        any = true;
                        try writeMemoryFinding(w, gpa, shown.?, m, r, judged_label, if (m == .collected) null else src, null, null);
                    }
                }
            }
        }
    }
    if (!any) try w.writeAll("  none\n");

    // Every row.
    try w.print("ALL ROWS (tip / base; ! = above the bar, c = above the bar and cleared by the rule (a time or instruction figure level against level; a memory-pass figure by (a) or (b)), i = a default-pass memory figure above the bar: for information, * = the two sides' launches apart, L = two levels{s})\n", .{if (options.second != null) ", s = a time or instruction figure over the bar in the default pass and cleared by the second read" else ""});
    try w.print("  {s:<34} {s:>9} {s:>9} {s:>9} {s:>9}", .{ "default pass, then | memory pass", "time", "instr", "steady", "peak" });
    if (memory != null) try w.print(" | {s:>9} {s:>9} {s:>9}", .{ "steady", "peak", "collected" });
    try w.writeByte('\n');
    for (default.rows) |*row| {
        try w.print("  {s:<34}", .{row.workload});
        var speed_levels: [2]?Joint.Levels = .{ null, null };
        inline for (.{ Measure.time, Measure.instructions, Measure.steady, Measure.peak }, 0..) |m, mi| {
            // A memory pass alone has no default pass's figures to show.
            const r = if (options.memory_only) null else try reading(gpa, row, m);
            if (comptime m.isMemory()) {
                try writeCell(w, r, bar, .information);
            } else if (m == .time and !options.judge_time) {
                try writeCell(w, r, bar, .information);
                if (r) |x| speed_levels[mi] = x.levels;
            } else {
                const cleared_second = if (r) |x| (if (try secondOf(gpa, options, row, m, x)) |o| o == .cleared else false) else false;
                if (cleared_second) {
                    try writeCell(w, r, bar, .second_cleared);
                } else try writeCell(w, r, bar, .{ .speed = if (r) |x| speedVerdictOf(x, bar) else .within });
                if (r) |x| speed_levels[mi] = x.levels;
            }
        }
        var row_levels: [3]?Joint.Levels = .{ null, null, null };
        if (memory) |p| {
            try w.writeAll(" |");
            var leveled = false;
            if (p.row(row.workload)) |mrow| {
                const collected = try collectedReading(gpa, options, mrow);
                inline for (.{ Measure.steady, Measure.peak, Measure.collected }, 0..) |m, mi| {
                    const r = if (m == .collected) collected else try reading(gpa, mrow, m);
                    if (r) |x| if (x.levels) |l| {
                        leveled = true;
                        row_levels[mi] = l;
                    };
                    // The collected figure is not a figure of the bar: no flag.
                    if (m == .collected) {
                        if (r) |x| try w.print("  {d:>6.3}  ", .{x.ratio}) else try w.writeAll("       -  ");
                    } else try writeCell(w, r, bar, .{ .judged = if (r) |x| verdictOf(x, collected, bar) else .within });
                }
            } else try w.writeAll("       -         -         -  ");
            if (leveled) try w.writeAll(" L");
        }
        if (memory == null and (speed_levels[0] != null or speed_levels[1] != null)) try w.writeAll(" L");
        if (memory != null and row_levels[0] == null and row_levels[1] == null and row_levels[2] == null and (speed_levels[0] != null or speed_levels[1] != null)) try w.writeAll(" L");
        try w.writeByte('\n');
        // A row marked L: each leveled figure's two levels, under the row.
        inline for (.{ .{ Measure.time, "time" }, .{ Measure.instructions, "instr" } }, 0..) |figure, mi| {
            if (speed_levels[mi]) |l| try writeLevelsRow(w, figure[0], figure[1], l);
        }
        inline for (.{ .{ Measure.steady, "steady" }, .{ Measure.peak, "peak" }, .{ Measure.collected, "collected" } }, 0..) |figure, mi| {
            if (row_levels[mi]) |l| try writeLevelsRow(w, figure[0], figure[1], l);
        }
    }
    // The spread: an A/A's reading (a host joins the cost hosts with an A/A
    // whose mean is within the bar's: docs/performance.md).
    try w.writeAll("SPREAD (mean / median |tip / base - 1| over the headline's rows):");
    if (!options.memory_only) {
        try w.writeAll(" default pass");
        inline for (.{ Measure.time, Measure.instructions }, 0..) |m, i| {
            const sp = try spreadOf(gpa, default, m);
            try w.print("{s} {s} ", .{ if (i > 0) "," else "", @tagName(m) });
            if (sp.mean) |x| try w.print("{d:.4} / {d:.4} (n={d})", .{ x, sp.median.?, sp.n }) else try w.writeAll("not measured");
        }
    }
    if (memory) |p| {
        try w.writeAll(if (options.memory_only) " memory pass" else "; memory pass");
        inline for (.{ Measure.steady, Measure.peak, Measure.collected }, 0..) |m, i| {
            const sp = try spreadOf(gpa, p, m);
            try w.print("{s} {s} ", .{ if (i > 0) "," else "", @tagName(m) });
            if (sp.mean) |x| try w.print("{d:.4} / {d:.4} (n={d})", .{ x, sp.median.?, sp.n }) else try w.writeAll("not measured");
        }
    }
    try w.writeByte('\n');
    try w.print("SUMMARY: time {d} and instructions {d} rows over the bar ({d} and {d} above it, cleared level against level); memory (the memory pass) {d} steady or peak figures above it - {d} cleared by (a) common levels within the bar, {d} cleared by (b) the collected figure, {d} NOT CLEARED; {d} memory figures whose sides share no level; {d} default-pass memory figures above the bar, for information\n", .{
        summary.time_over, summary.instructions_over, summary.time_cleared_levels, summary.instructions_cleared_levels, summary.memory_over, summary.memory_cleared_levels, summary.memory_cleared_collected, summary.memory_not_cleared, summary.memory_apart_levels, summary.default_pass_above,
    });
    if (options.second != null) try w.print("SECOND READ: {d} time and {d} instruction rows over the bar in the default pass were cleared by the second read; the rows over above are over in both reads, or are not near the bar\n", .{ summary.time_cleared_second, summary.instructions_cleared_second });
    if (!options.judge_time and !options.memory_only) try w.print("TIME REPORTED: {d} time rows above the bar, reported and not judged (an instruction verdict)\n", .{summary.time_reported});
    const judged_text: []const u8 = if (options.memory_only)
        " on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)"
    else if (!options.judge_time)
        (if (summary.memory_judged) " on instructions and memory; TIME REPORTED, NOT JUDGED" else " on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)")
    else if (summary.memory_judged)
        ""
    else
        " on time and instructions; MEMORY NOT JUDGED (no memory pass)";
    try w.print("VERDICT: {s}{s}\n", .{ if (summary.failed()) "OVER THE BAR" else "within the bar", judged_text });
    return summary;
}

// ---------------------------------------------------------------------------

const testing = std.testing;

const mib = 1024 * 1024;

test "levels of both sides together: a side with one launch on the other level, and the per-level ratios" {
    const a = testing.allocator;
    // Lane wb1's streams rows: both sides read 297 and 308 MB, the tip high
    // in 7 launches of 9 and the base in 3 - neither side's medians are on
    // one level, and the medians' ratio reads +3.4%.
    const tip = [_]u64{ 297_100_000, 297_300_000, 307_900_000, 308_000_000, 308_100_000, 308_200_000, 308_200_000, 308_300_000, 308_400_000 };
    const base = [_]u64{ 297_000_000, 297_200_000, 297_300_000, 297_500_000, 297_900_000, 298_000_000, 307_800_000, 308_000_000, 308_300_000 };
    const j = (try joint(a, &tip, &base)).?;
    try testing.expect(j.plain > 1.03);
    const l = j.levels.?;
    try testing.expectEqual(@as(u32, 2), l.tip_low);
    try testing.expectEqual(@as(u32, 7), l.tip_high);
    try testing.expectEqual(@as(u32, 6), l.base_low);
    try testing.expectEqual(@as(u32, 3), l.base_high);
    try testing.expect(l.shared());
    // On each level the two builds hold the same.
    try testing.expectApproxEqAbs(@as(f64, 1.0), l.low_ratio.?, 0.002);
    try testing.expectApproxEqAbs(@as(f64, 1.0), l.high_ratio.?, 0.002);
    try testing.expectApproxEqAbs(@as(f64, 1.0), l.ratio().?, 0.002);
    // 7 of 9 against 3 of 9: not beyond one coin at nine launches a side.
    try testing.expectApproxEqAbs(@as(f64, 0.153), l.share_chance, 0.001);
    try testing.expect(!l.tipHigherShare());

    // 8 low and 1 high against 1 low and 8 high: no side alone has two
    // levels of two launches (report.levelsOf says one level with an
    // outlier, and the medians are compared: +3.6%); together they do.
    const t2 = [_]u64{ 100 * mib, 100 * mib + 4096, 100 * mib, 100 * mib + 8192, 100 * mib, 100 * mib + 4096, 100 * mib, 100 * mib, 104 * mib };
    const b2 = [_]u64{ 100 * mib, 104 * mib, 104 * mib + 4096, 104 * mib, 104 * mib + 8192, 104 * mib, 104 * mib, 104 * mib + 4096, 104 * mib };
    try testing.expectEqual(@as(?report.Levels, null), try report.levelsOf(a, &t2));
    try testing.expectEqual(@as(?report.Levels, null), try report.levelsOf(a, &b2));
    const j2 = (try joint(a, &t2, &b2)).?;
    try testing.expect(j2.plain < 0.97);
    const l2 = j2.levels.?;
    try testing.expectEqual(@as(u32, 8), l2.tip_low);
    try testing.expectEqual(@as(u32, 1), l2.tip_high);
    try testing.expectEqual(@as(u32, 1), l2.base_low);
    try testing.expectEqual(@as(u32, 8), l2.base_high);
    try testing.expectApproxEqAbs(@as(f64, 1.0), l2.ratio().?, 0.001);
    // 1 of 9 against 8 of 9 is beyond one coin - and it is the BASE that is
    // high more often.
    try testing.expect(l2.share_chance < 0.01);
    try testing.expect(!l2.tipHigherShare());
    const reversed = (try joint(a, &b2, &t2)).?.levels.?;
    try testing.expect(reversed.tipHigherShare());
}

test "levels of both sides together: a pass of three launches a side, sides that share no level, and one level" {
    const a = testing.allocator;
    // Three launches a side: no side can show two levels of two launches.
    const tip = [_]u64{ 297 * mib, 308 * mib, 308 * mib + 8192 };
    const base = [_]u64{ 297 * mib + 4096, 297 * mib + 8192, 308 * mib + 4096 };
    const l = (try joint(a, &tip, &base)).?.levels.?;
    try testing.expectEqual(@as(u32, 1), l.tip_low);
    try testing.expectEqual(@as(u32, 2), l.tip_high);
    try testing.expectEqual(@as(u32, 2), l.base_low);
    try testing.expectEqual(@as(u32, 1), l.base_high);
    try testing.expectApproxEqAbs(@as(f64, 1.0), l.ratio().?, 0.001);

    // Lane wb1's merged pair: every launch of the tip at 271 MB, every
    // launch of the base at 280 MB. Two levels, none shared: no ratio, and
    // the row is not settled by this figure.
    const t3 = [_]u64{ 271 * mib, 271 * mib + 65536, 271 * mib + 4096, 271 * mib + 8192 };
    const b3 = [_]u64{ 280 * mib, 280 * mib + 4096, 280 * mib + 65536, 280 * mib + 8192 };
    const j3 = (try joint(a, &t3, &b3)).?;
    try testing.expectApproxEqAbs(@as(f64, 271.0 / 280.0), j3.plain, 0.001);
    const l3 = j3.levels.?;
    try testing.expect(!l3.shared());
    try testing.expectEqual(@as(?f64, null), l3.ratio());
    try testing.expectEqual(@as(u32, 4), l3.tip_low);
    try testing.expectEqual(@as(u32, 0), l3.tip_high);
    try testing.expectEqual(@as(u32, 4), l3.base_high);

    // One level: both sides within a fraction of a percent.
    const t4 = [_]u64{ 150 * mib, 150 * mib + 65536, 150 * mib + 4096 };
    const b4 = [_]u64{ 150 * mib + 8192, 150 * mib, 150 * mib + 32768 };
    const j4 = (try joint(a, &t4, &b4)).?;
    try testing.expectEqual(@as(?Joint.Levels, null), j4.levels);
    try testing.expectApproxEqAbs(@as(f64, 1.0), j4.plain, 0.001);
    // A side with no launch reads nothing.
    try testing.expectEqual(@as(?Joint, null), try joint(a, &.{}, &b4));
}

test "levels of both sides together: groups wider than a quarter of the gap, as two builds on one level are" {
    const a = testing.allocator;
    // Lane impls8's cost window, events.dispatch on the default pass: both
    // sides read about 35.4 and about 36.9 MB, the groups 0.4 and 0.7 MB
    // wide and 0.9 MB apart; the medians read 1.035.
    const mb10 = mib / 10;
    const tip = [_]u64{ 354 * mb10, 355 * mb10, 357 * mb10, 368 * mb10, 368 * mb10, 372 * mb10, 373 * mb10 };
    const base = [_]u64{ 353 * mb10, 354 * mb10, 354 * mb10, 355 * mb10, 368 * mb10, 368 * mb10, 369 * mb10 };
    const j = (try joint(a, &tip, &base)).?;
    try testing.expect(j.plain > 1.03);
    const l = j.levels.?;
    try testing.expectEqual(@as(u32, 3), l.tip_low);
    try testing.expectEqual(@as(u32, 4), l.tip_high);
    try testing.expectEqual(@as(u32, 4), l.base_low);
    try testing.expectEqual(@as(u32, 3), l.base_high);
    try testing.expect(l.low_ratio.? < 1.01 and l.high_ratio.? < 1.01);
    try testing.expect(!l.tipHigherShare());
    // A spread with no gap that wide is one level: 81-83 MB and five
    // launches from 92 to 97 (the streams page's collected figure, lane
    // tl2's demonstration) - the upper group is wider than half the gap.
    const spread = [_]u64{ 817 * mb10, 819 * mb10, 820 * mb10, 821 * mb10, 824 * mb10, 825 * mb10, 923 * mb10, 964 * mb10 };
    const spread_base = [_]u64{ 817 * mb10, 818 * mb10, 820 * mb10, 822 * mb10, 822 * mb10, 917 * mb10, 967 * mb10, 972 * mb10 };
    try testing.expectEqual(@as(?Joint.Levels, null), (try joint(a, &spread, &spread_base)).?.levels);
}

test "Fisher's exact test, two-sided: the chance of shares this far apart from one coin" {
    // The classic tea-tasting table (3 1 / 1 3): 34 / 70.
    try testing.expectApproxEqAbs(@as(f64, 34.0 / 70.0), fisherTwoSided(3, 1, 1, 3), 1e-12);
    // Every launch of one side high, every launch of the other low, four a
    // side: 2 / 70.
    try testing.expectApproxEqAbs(@as(f64, 2.0 / 70.0), fisherTwoSided(4, 0, 0, 4), 1e-12);
    // Lane wrap2's streams.reader: 17 of 19 high against 8 of 19.
    try testing.expect(fisherTwoSided(17, 2, 8, 11) < 0.01);
    // Equal shares, and a table with an empty row or column.
    try testing.expectApproxEqAbs(@as(f64, 1.0), fisherTwoSided(3, 3, 3, 3), 1e-12);
    try testing.expectEqual(@as(f64, 1), fisherTwoSided(0, 0, 3, 3));
    try testing.expectEqual(@as(f64, 1), fisherTwoSided(0, 5, 0, 5));
    try testing.expectEqual(@as(f64, 1), fisherTwoSided(5, 0, 5, 0));
}

fn testRecord(arena: Allocator, name: journal.EngineName, version: []const u8, workload: []const u8, run: u32, wall: f64, instructions: u64, settled: u64, peak: u64, collected: ?u64) !journal.Record {
    return .{
        .format = journal.format_name,
        .round = 0,
        .time = "2026-11-17T10:00:00Z",
        .host = .{ .name = "h", .os = "macOS", .arch = "aarch64", .cpu = "M", .cores = 8, .memory_bytes = 1 },
        .engine = .{ .name = name, .version = version, .build = "release", .commit = version, .optimize = "o", .v8 = "v8", .binary = "/b/crane", .binary_sha256 = "abababababababababababababababababababababababababababababababab", .flags = &.{} },
        .page = "workloads/streams.html",
        .workload = workload,
        .kind = .timed,
        .run = run,
        .status = .ok,
        .ops = 100,
        .wall_ms = try arena.dupe(f64, &.{ wall, wall, wall }),
        .cpu_ms = wall * 3,
        .instructions = instructions,
        .memory = .{ .footprint_start = settled, .footprint_end = settled, .footprint_peak = peak, .resident_end = settled, .processes = 1, .footprint_settled = settled, .footprint_collected = collected },
    };
}

test "a pass: both sides' launches per row, read as the report's cells read them; other engines and gc_bench rows are not a pair's" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..3) |i| {
        const run: u32 = @intCast(i);
        try records.append(a, try testRecord(a, .crane, "tip1", "streams.reader", run, 10.0 + @as(f64, @floatFromInt(i)), 1_000_000, 300 * mib, 400 * mib, 250 * mib));
        try records.append(a, try testRecord(a, .crane_base, "base1", "streams.reader", run, 10.0, 1_000_000, 300 * mib, 400 * mib, 250 * mib));
        try records.append(a, try testRecord(a, .chrome, "157", "streams.reader", run, 5.0, 1, 1, 1, null));
    }
    var gc = try testRecord(a, .crane, "tip1", "gc-bench.getter-loop", 0, 1, 1, 1, 1, null);
    gc.kind = .gc_bench;
    try records.append(a, gc);
    var failed = try testRecord(a, .crane, "tip1", "streams.reader", 3, 1, 1, 1, 1, null);
    failed.status = .timeout;
    failed.message = "no result in 300 s";
    try records.append(a, failed);

    const pass = try passOf(a, records.items);
    try testing.expectEqual(@as(usize, 1), pass.rows.len);
    try testing.expectEqualStrings("tip1", pass.tip_version);
    try testing.expectEqualStrings("base1", pass.base_version);
    try testing.expectEqual(@as(u32, 3), pass.tip_launches);
    const row = pass.row("streams.reader").?;
    // The failed launch has no figure; the three ok ones have each.
    try testing.expectEqualSlices(f64, &.{ 10, 11, 12 }, row.tip.of(.time));
    try testing.expectEqual(@as(usize, 3), row.base.of(.steady).len);
    try testing.expectEqual(@as(f64, 250 * mib), row.tip.of(.collected)[0]);
    const time = (try reading(a, row, .time)).?;
    try testing.expectApproxEqAbs(@as(f64, 1.1), time.ratio, 1e-12);
    // 10, 11, 12 against 10, 10, 10: they touch at 10, so not apart.
    try testing.expect(!time.apart);

    // The steady figure is the cell's: report.zig's median over the same
    // records is this pass's median.
    const model = try report.build(a, records.items);
    const cell = model.current(0, .crane, "streams.reader").?;
    try testing.expectEqual(cell.memoryFigure().?, (try stats.median(a, row.tip.of(.steady))).?);
    try testing.expectEqual(cell.peakFigure().?, (try stats.median(a, row.tip.of(.peak))).?);

    // A pass needs both sides, one version of each.
    try testing.expectError(error.NoBase, passOf(a, records.items[0..1]));
    try testing.expectError(error.NoTip, passOf(a, records.items[1..2]));
    try records.append(a, try testRecord(a, .crane, "tip2", "streams.reader", 4, 1, 1, 1, 1, null));
    try testing.expectError(error.TwoTips, passOf(a, records.items));
}

test "the cost table: the rule's verdict stays the medians'; the levels and the collected figure stand beside it" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // The default pass: one row, no change.
    var default_records: std.ArrayList(journal.Record) = .empty;
    for (0..3) |i| {
        const run: u32 = @intCast(i);
        try default_records.append(a, try testRecord(a, .crane, "tip1", "streams.reader", run, 10, 1_000_000, 320 * mib, 400 * mib, null));
        try default_records.append(a, try testRecord(a, .crane_base, "base1", "streams.reader", run, 10, 1_000_000, 320 * mib, 400 * mib, null));
        // A row whose time is over the bar with the sides apart.
        try default_records.append(a, try testRecord(a, .crane, "tip1", "dom.clone-node", run, 10.5, 1_050_000, 100 * mib, 110 * mib, null));
        try default_records.append(a, try testRecord(a, .crane_base, "base1", "dom.clone-node", run, 10, 1_000_000, 100 * mib, 110 * mib, null));
    }
    // The memory pass: streams.reader on two levels, the tip high in 7 of 9
    // and the base in 3 of 9; collected, both read 250 MB.
    var memory_records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const jitter: u64 = @as(u64, i) * 4096;
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "streams.reader", run, 10, 1, (if (i < 2) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "streams.reader", run, 10, 1, (if (i < 6) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        // A row whose sides share no level, the tip the lower one.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "dom.clone-node", run, 10, 1, 271 * mib + jitter, 300 * mib, 200 * mib));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "dom.clone-node", run, 10, 1, 280 * mib + jitter, 300 * mib, 200 * mib));
    }
    const default = try passOf(a, default_records.items);
    const memory = try passOf(a, memory_records.items);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &default, &memory, .{ .default_name = "d", .memory_name = "m" });
    const text = out.written();

    // The rule: the medians. streams.reader steady is over in the memory
    // pass (308 against 297), and it is the one memory figure over.
    try testing.expectEqual(@as(usize, 1), summary.memory_over);
    try testing.expectEqual(@as(usize, 1), summary.memory_cleared_levels);
    try testing.expectEqual(@as(usize, 0), summary.memory_not_cleared);
    // The time and instruction rows put the pair over all the same.
    try testing.expect(summary.failed());
    try testing.expectEqual(@as(usize, 1), summary.time_over);
    try testing.expectEqual(@as(usize, 1), summary.instructions_over);
    try testing.expectEqual(@as(usize, 1), summary.memory_apart_levels);
    try testing.expect(std.mem.indexOf(u8, text, "perf_bench cost: tip tip1 against base base1; the bar is 1.03") != null);
    try testing.expect(std.mem.indexOf(u8, text, "streams.reader  memory pass, steady: 1.037 (tip 308.0 MB | base 297.0 MB)") != null);
    // Beside it: every launch, the levels of both sides together, level
    // against level, and the collected figure.
    try testing.expect(std.mem.indexOf(u8, text, "launches, MB   tip:  297.0 297.0 308.0 308.0 308.0 308.0 308.0 308.0 308.0") != null);
    try testing.expect(std.mem.indexOf(u8, text, "tip 2 low / 7 high, base 6 low / 3 high; level against level: low 1.000 high 1.000; the chance of these shares from one coin 0.153") != null);
    try testing.expect(std.mem.indexOf(u8, text, "collected (after a full collection the page asked for): 1.000 (tip 250.0 MB | base 250.0 MB), one level") != null);
    try testing.expect(std.mem.indexOf(u8, text, "collected, MB  tip:  250.0 250.0 250.0 250.0 250.0 250.0 250.0 250.0 250.0") != null);
    try testing.expect(std.mem.indexOf(u8, text, "VERDICT: CLEARED (a) - both sides reached a common level, and each level they share reads within the bar") != null);
    // Time and instructions over the bar, with their launches.
    try testing.expect(std.mem.indexOf(u8, text, "dom.clone-node  time: 1.050 (tip 10.500 ms | base 10.000 ms)") != null);
    try testing.expect(std.mem.indexOf(u8, text, "dom.clone-node  instructions: 1.050") != null);
    // The row whose sides share no level is under the bar (0.968) and is
    // named all the same: the next pair may read it the other way.
    try testing.expect(std.mem.indexOf(u8, text, "LEVELS THE MEDIANS DO NOT SHOW (memory pass; rows at or under the bar)\n  dom.clone-node  memory pass, steady: 0.968") != null);
    try testing.expect(std.mem.indexOf(u8, text, "tip 9 low / 0 high, base 0 low / 9 high: the sides share no level") != null);
    // Every row once, in the journal's order.
    const table = text[std.mem.indexOf(u8, text, "ALL ROWS").?..];
    try testing.expect(std.mem.indexOf(u8, table, "streams.reader").? < std.mem.indexOf(u8, table, "dom.clone-node").?);
    try testing.expect(std.mem.indexOf(u8, table, " 1.037c ") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: OVER THE BAR\n"));
    try testing.expect(std.mem.indexOf(u8, table, " 1.050!*") != null);

    // With no memory pass the bar is read on the default pass, and says so.
    var alone: Io.Writer.Allocating = .init(a);
    const s2 = try write(&alone.writer, a, &default, null, .{});
    try testing.expectEqual(@as(usize, 0), s2.memory_over);
    try testing.expect(std.mem.indexOf(u8, alone.written(), "memory pass: none - MEMORY IS NOT JUDGED") != null);
    try testing.expect(!s2.memory_judged);
    try testing.expect(std.mem.endsWith(u8, alone.written(), "VERDICT: OVER THE BAR on time and instructions; MEMORY NOT JUDGED (no memory pass)\n"));
    try testing.expect(std.mem.indexOf(u8, alone.written(), "AND THE RULE'S VERDICT\n  not judged: no memory pass\n") != null);
}

test "the cost table: a row marked L prints its two levels' figures, not just the mark" {
    // Decision 5 of the audit-fix round (main, 2026-11-29: "report a row's
    // two V8 levels separately"): a table row whose memory-pass figure sits
    // on two levels says, under the row, each level's footprint, how many
    // launches of each side reached it, and the tip / base ratio on it - so a
    // reader of the table sees both levels of a bimodal row, not one median.
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var default_records: std.ArrayList(journal.Record) = .empty;
    var memory_records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const jitter: u64 = @as(u64, i) * 4096;
        if (i < 3) {
            try default_records.append(a, try testRecord(a, .crane, "tip1", "streams.reader", run, 10, 1_000_000, 320 * mib, 400 * mib, null));
            try default_records.append(a, try testRecord(a, .crane_base, "base1", "streams.reader", run, 10, 1_000_000, 320 * mib, 400 * mib, null));
            try default_records.append(a, try testRecord(a, .crane, "tip1", "dom.clone-node", run, 10, 1_000_000, 100 * mib, 110 * mib, null));
            try default_records.append(a, try testRecord(a, .crane_base, "base1", "dom.clone-node", run, 10, 1_000_000, 100 * mib, 110 * mib, null));
            try default_records.append(a, try testRecord(a, .crane, "tip1", "dom.flat", run, 10, 1_000_000, 100 * mib, 110 * mib, null));
            try default_records.append(a, try testRecord(a, .crane_base, "base1", "dom.flat", run, 10, 1_000_000, 100 * mib, 110 * mib, null));
        }
        // Two levels both sides reached: the tip high in 7 of 9, the base in 3.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "streams.reader", run, 10, 1, (if (i < 2) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "streams.reader", run, 10, 1, (if (i < 6) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        // Two levels no side shares: the tip on the low one, the base on the high one.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "dom.clone-node", run, 10, 1, 271 * mib + jitter, 300 * mib, 200 * mib));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "dom.clone-node", run, 10, 1, 280 * mib + jitter, 300 * mib, 200 * mib));
        // One level: no L, and no levels line.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "dom.flat", run, 10, 1, 150 * mib + jitter, 300 * mib, 200 * mib));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "dom.flat", run, 10, 1, 150 * mib + jitter, 300 * mib, 200 * mib));
    }
    const default = try passOf(a, default_records.items);
    const memory = try passOf(a, memory_records.items);
    var out: Io.Writer.Allocating = .init(a);
    _ = try write(&out.writer, a, &default, &memory, .{});
    const text = out.written();
    const table = text[std.mem.indexOf(u8, text, "ALL ROWS").?..std.mem.indexOf(u8, text, "SUMMARY:").?];

    const reader_row = std.mem.indexOf(u8, table, "  streams.reader").?;
    const reader_line_end = reader_row + std.mem.indexOfScalar(u8, table[reader_row..], '\n').?;
    try testing.expect(std.mem.endsWith(u8, table[reader_row..reader_line_end], " L"));
    // The next line: both levels, each side's count on each, the ratio on each.
    try testing.expect(std.mem.startsWith(u8, table[reader_line_end + 1 ..], "      L steady:    low 297.0 MB (tip 2 / base 6) 1.000 | high 308.0 MB (tip 7 / base 3) 1.000\n"));

    const clone_row = std.mem.indexOf(u8, table, "  dom.clone-node").?;
    const clone_line_end = clone_row + std.mem.indexOfScalar(u8, table[clone_row..], '\n').?;
    try testing.expect(std.mem.endsWith(u8, table[clone_row..clone_line_end], " L"));
    try testing.expect(std.mem.startsWith(u8, table[clone_line_end + 1 ..], "      L steady:    low 271.0 MB (tip 9 / base 0) - | high 280.0 MB (tip 0 / base 9) - : the sides share no level\n"));

    const flat_row = std.mem.indexOf(u8, table, "  dom.flat").?;
    const flat_line_end = flat_row + std.mem.indexOfScalar(u8, table[flat_row..], '\n').?;
    try testing.expect(!std.mem.endsWith(u8, table[flat_row..flat_line_end], " L"));
    try testing.expect(!std.mem.startsWith(u8, table[flat_line_end + 1 ..], "      L "));
}

fn levelsFor(low_ratio: ?f64, high_ratio: ?f64) Joint.Levels {
    return .{ .low = 297 * mib, .high = 308 * mib, .tip_low = 4, .tip_high = 5, .base_low = 5, .base_high = 4, .low_ratio = low_ratio, .high_ratio = high_ratio, .share_chance = 1 };
}

test "the rule's verdict on a figure above the bar: cleared by common levels, cleared by the collected figure, or over" {
    const bar = default_bar;
    const over: Reading = .{ .ratio = 1.037, .tip_median = 308, .base_median = 297, .apart = false };
    const collected_same: Reading = .{ .ratio = 1.001, .tip_median = 250, .base_median = 250, .apart = false };
    const collected_more: Reading = .{ .ratio = 1.035, .tip_median = 259, .base_median = 250, .apart = true };
    // At or under the bar there is nothing to clear.
    try testing.expectEqual(Verdict.within, verdictOf(.{ .ratio = 1.03, .tip_median = 1, .base_median = 1, .apart = false }, null, bar));
    try testing.expectEqual(Verdict.within, verdictOf(.{ .ratio = 0.9, .tip_median = 1, .base_median = 1, .apart = true }, collected_more, bar));
    // (a) Both sides reached a common level and each such level is within
    // the bar - both levels, or the one level they share.
    var by_levels = over;
    by_levels.levels = levelsFor(1.004, 0.995);
    try testing.expectEqual(Verdict.cleared_by_levels, verdictOf(by_levels, null, bar));
    try testing.expectEqual(Verdict.cleared_by_levels, verdictOf(by_levels, collected_more, bar));
    by_levels.levels = levelsFor(null, 1.01);
    try testing.expectEqual(Verdict.cleared_by_levels, verdictOf(by_levels, null, bar));
    // (b) The collected figure within the bar: for sides that share no
    // level, for one level, and for a shared level that reads over.
    var apart_levels = over;
    apart_levels.levels = levelsFor(null, null);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(apart_levels, collected_same, bar));
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(over, collected_same, bar));
    var one_level_over = over;
    one_level_over.levels = levelsFor(1.002, 1.04);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(one_level_over, collected_same, bar));
    // Not cleared: a real change - over on both levels and on the collected
    // figure - and every case with no reading that clears it.
    var real = over;
    real.levels = levelsFor(1.035, 1.036);
    try testing.expectEqual(Verdict.over, verdictOf(real, collected_more, bar));
    try testing.expectEqual(Verdict.over, verdictOf(real, null, bar));
    try testing.expectEqual(Verdict.over, verdictOf(one_level_over, collected_more, bar));
    try testing.expectEqual(Verdict.over, verdictOf(apart_levels, null, bar));
    try testing.expectEqual(Verdict.over, verdictOf(apart_levels, collected_more, bar));
    try testing.expectEqual(Verdict.over, verdictOf(over, null, bar));
    try testing.expect(Verdict.cleared_by_levels.cleared() and Verdict.cleared_by_collected.cleared());
    try testing.expect(!Verdict.over.cleared() and !Verdict.within.cleared());
}

test "a pair's verdict from its journals: one row cleared by levels, one by the collected figure, and a real 3.5% on both levels and collected is over" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const rows = [_][]const u8{ "streams.reader", "streams.enqueue-read", "streams.blob-stream" };
    var default_records: std.ArrayList(journal.Record) = .empty;
    var memory_records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const jitter: u64 = @as(u64, i) * 4096;
        // The default pass: no row moved.
        for (rows) |name| {
            try default_records.append(a, try testRecord(a, .crane, "tip1", name, run, 10, 1_000_000, 320 * mib + jitter, 400 * mib, null));
            try default_records.append(a, try testRecord(a, .crane_base, "base1", name, run, 10, 1_000_000, 320 * mib + jitter, 400 * mib, null));
        }
        // (a) Both sides on 297 and 308 MB, the tip high more often.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", rows[0], run, 10, 1, (if (i < 2) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", rows[0], run, 10, 1, (if (i < 6) @as(u64, 297) else 308) * mib + jitter, 400 * mib, 250 * mib + jitter));
        // (b) Every launch of the tip on the high level, every launch of
        // the base on the low one; collected, they hold the same.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", rows[1], run, 10, 1, 308 * mib + jitter, 400 * mib, 250 * mib + jitter));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", rows[1], run, 10, 1, 297 * mib + jitter, 400 * mib, 250 * mib + jitter));
        // A real change: the tip holds 3.5% more on the low level, on the
        // high level and collected; both sides 4 launches low and 5 high.
        const level: u64 = (if (i < 4) @as(u64, 297) else 340) * mib;
        try memory_records.append(a, try testRecord(a, .crane, "tip1", rows[2], run, 10, 1, level * 1035 / 1000 + jitter, 400 * mib, 250 * mib * 1035 / 1000 + jitter));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", rows[2], run, 10, 1, level + jitter, 400 * mib, 250 * mib + jitter));
    }
    const default = try passOf(a, default_records.items);
    const memory = try passOf(a, memory_records.items);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &default, &memory, .{});
    const text = out.written();
    try testing.expectEqual(@as(usize, 3), summary.memory_over);
    try testing.expectEqual(@as(usize, 1), summary.memory_cleared_levels);
    try testing.expectEqual(@as(usize, 1), summary.memory_cleared_collected);
    try testing.expectEqual(@as(usize, 1), summary.memory_not_cleared);
    try testing.expectEqual(@as(usize, 0), summary.time_over);
    try testing.expect(summary.failed());
    // Each row's verdict follows its own finding, in the journal's order.
    const first = std.mem.indexOf(u8, text, "streams.reader  memory pass, steady: 1.037").?;
    const second = std.mem.indexOf(u8, text, "streams.enqueue-read  memory pass, steady: 1.037").?;
    const third = std.mem.indexOf(u8, text, "streams.blob-stream  memory pass, steady: 1.035").?;
    try testing.expect(first < second and second < third);
    try testing.expect(std.mem.indexOf(u8, text[first..second], "VERDICT: CLEARED (a)") != null);
    try testing.expect(std.mem.indexOf(u8, text[second..third], "the sides share no level") != null);
    try testing.expect(std.mem.indexOf(u8, text[second..third], "VERDICT: CLEARED (b) - the collected figure reads within the bar (1.000)") != null);
    // Every launch of the figure that clears it is printed.
    try testing.expect(std.mem.indexOf(u8, text[second..third], "collected, MB  tip:  250.0 250.0 250.0 250.0 250.0 250.0 250.0 250.0 250.0") != null);
    const tail = text[third..];
    try testing.expect(std.mem.indexOf(u8, tail, "tip 4 low / 5 high, base 4 low / 5 high; level against level: low 1.035 high 1.035") != null);
    try testing.expect(std.mem.indexOf(u8, tail, "VERDICT: OVER THE BAR - (a) a level both sides reached reads over the bar; (b) the collected figure reads 1.035") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: OVER THE BAR\n"));

    // A memory figure of the DEFAULT pass above the bar is printed for
    // information, with what the same figure reads with the ring off, and
    // is never part of the verdict: memory is judged on the memory pass.
    var ring_on: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        try ring_on.append(a, try testRecord(a, .crane, "tip1", rows[1], run, 10, 1_000_000, 105 * mib + @as(u64, i) * 4096, 400 * mib, null));
        try ring_on.append(a, try testRecord(a, .crane_base, "base1", rows[1], run, 10, 1_000_000, 100 * mib + @as(u64, i) * 4096, 400 * mib, null));
    }
    const ring_on_pass = try passOf(a, ring_on.items);
    var out3: Io.Writer.Allocating = .init(a);
    const s3 = try write(&out3.writer, a, &ring_on_pass, &memory, .{});
    try testing.expect(std.mem.indexOf(u8, out3.written(), "streams.enqueue-read  default pass, steady: 1.050") != null);
    try testing.expect(std.mem.indexOf(u8, out3.written(), "the same figure on the memory pass (the ring off): 1.037 (tip 308.0 MB | base 297.0 MB)") != null);
    try testing.expectEqual(@as(usize, 1), s3.default_pass_above);
    // The verdict counts the memory pass's figures alone: the same three.
    try testing.expectEqual(@as(usize, 3), s3.memory_over);
    try testing.expectEqual(@as(usize, 1), s3.memory_cleared_collected);
    try testing.expectEqual(@as(usize, 1), s3.memory_not_cleared);
    const information = out3.written()[std.mem.indexOf(u8, out3.written(), "MEMORY ABOVE THE BAR ON THE DEFAULT PASS").?..];
    try testing.expect(std.mem.indexOf(u8, information[0..std.mem.indexOf(u8, information, "LEVELS THE MEDIANS").?], "VERDICT:") == null);

    // A rise on the ring-on pass ALONE does not fail the pair: the memory
    // pass reads the row level, so nothing is above the bar where memory is
    // judged.
    var level_memory: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        try level_memory.append(a, try testRecord(a, .crane, "tip1", rows[1], run, 10, 1, 100 * mib + @as(u64, i) * 4096, 400 * mib, null));
        try level_memory.append(a, try testRecord(a, .crane_base, "base1", rows[1], run, 10, 1, 100 * mib + @as(u64, i) * 4096, 400 * mib, null));
    }
    const level_memory_pass = try passOf(a, level_memory.items);
    var out4: Io.Writer.Allocating = .init(a);
    const s4 = try write(&out4.writer, a, &ring_on_pass, &level_memory_pass, .{});
    try testing.expectEqual(@as(usize, 1), s4.default_pass_above);
    try testing.expectEqual(@as(usize, 0), s4.memory_over);
    try testing.expectEqual(@as(usize, 0), s4.memory_not_cleared);
    try testing.expect(!s4.failed());
    try testing.expect(std.mem.indexOf(u8, out4.written(), "streams.enqueue-read  default pass, steady: 1.050") != null);
    try testing.expect(std.mem.indexOf(u8, out4.written(), "the same figure on the memory pass (the ring off): 1.000") != null);
    try testing.expect(std.mem.indexOf(u8, out4.written(), " 1.050i*") != null);
    try testing.expect(std.mem.endsWith(u8, out4.written(), "VERDICT: within the bar\n"));

    // Without the row that really moved, the pair is within the bar: two
    // figures above it, both cleared.
    var cleared_records: std.ArrayList(journal.Record) = .empty;
    for (memory_records.items) |r| if (!std.mem.eql(u8, r.workload, rows[2])) try cleared_records.append(a, r);
    const cleared_pass = try passOf(a, cleared_records.items);
    var out2: Io.Writer.Allocating = .init(a);
    const s2 = try write(&out2.writer, a, &default, &cleared_pass, .{});
    try testing.expectEqual(@as(usize, 2), s2.memory_over);
    try testing.expectEqual(@as(usize, 0), s2.memory_not_cleared);
    try testing.expect(!s2.failed());
    try testing.expect(std.mem.endsWith(u8, out2.written(), "VERDICT: within the bar\n"));
}

// Rule (a)'s level grouping against its text (lane tool1, queue item 10,
// 2026-11-24): docs/performance.md, "A lane's cost pair" - "two groups at
// least 3% apart, two launches or more in each, each closer together than
// half the gap between them". The launches are the two windows the queue
// names; each test says which clause decides.

fn tenths(comptime values: anytype) [values.len]u64 {
    var out: [values.len]u64 = undefined;
    inline for (values, 0..) |v, i| out[i] = v * (mib / 10);
    return out;
}

test "rule (a)'s grouping, tab1's timers.message-channel: the tip between the base's two groups is one level by the text, and must be" {
    const a = testing.allocator;
    // The queue's ranges (the launches themselves were deleted with tab1's
    // bins): base 22.7-23.2 MB x6 and 24.3-24.9 x3, tip 23.8-24.6 x9.
    const base = tenths(.{ 227, 228, 229, 230, 231, 232, 243, 246, 249 });
    const tip = tenths(.{ 238, 239, 240, 241, 242, 243, 244, 245, 246 });
    const j = (try joint(a, &tip, &base)).?;
    // The medians: 24.2 over 23.1.
    try testing.expect(j.plain > 1.03);
    // Both sides together: the widest gap between neighbours is 23.2 ->
    // 23.8 MB, 0.6 MB, 2.6% of the lower group's median - under "at least
    // 3% apart". One level, as the tool said.
    try testing.expectEqual(@as(?Joint.Levels, null), j.levels);
    // The base alone looks bimodal (1.1 MB apart, 4.8%), but its upper
    // group is 0.6 MB wide, more than half that gap (and report.zig's own
    // test, a quarter, refuses it too): one level by both texts.
    try testing.expectEqual(@as(?report.Levels, null), try report.levelsOf(a, &base));
    // Why the text must not group these: were the base's upper group and
    // the tip one level, every tip launch would be on it (23.8 is nearer
    // 24.6 than 22.95 in ratio) and the level against level would read
    // within the bar - clearing a tip that sits on NEITHER of the base's
    // levels. The user ruled on this row instead (2026-11-23).
    try testing.expect(!nearerLow(229 * (mib / 10) + mib / 20, 246 * (mib / 10), 238 * (mib / 10)));
}

test "rule (a)'s grouping, cs1's observers.resize-construct: peak one level; collected bimodal but its upper mode too wide to be a level by the text" {
    const a = testing.allocator;
    // cs1's 9-launch pair, memory pass (chat.local
    // ~/crane-work/cs1-c-bins/costpair-635d7dfd6, 2026-11-24), MB.
    const tip_peak = tenths(.{ 658, 690, 693, 699, 699, 703, 712, 717, 744 });
    const base_peak = tenths(.{ 588, 662, 670, 670, 677, 693, 745, 746, 767 });
    const peak = (try joint(a, &tip_peak, &base_peak)).?;
    try testing.expectApproxEqAbs(@as(f64, 1.033), peak.plain, 0.001);
    // The widest gap is the base's lowest launch (58.8 -> 65.8): one launch
    // below it, not "two launches or more in each". One level.
    try testing.expectEqual(@as(?Joint.Levels, null), peak.levels);

    const tip_collected = tenths(.{ 193, 193, 203, 258, 262, 271, 279, 283, 284 });
    const base_collected = tenths(.{ 194, 204, 204, 204, 247, 271, 274, 283, 318 });
    const collected = (try joint(a, &tip_collected, &base_collected)).?;
    // 1.059 in the window's table, whose launches had more digits.
    try testing.expectApproxEqAbs(@as(f64, 1.059), collected.plain, 0.003);
    // Two modes by eye: 19.3-20.4 MB (7 launches) and 24.7-31.8 (11), 4.3
    // MB apart (21%). The upper one spans 7.1 MB - not "closer together
    // than half the gap" (2.15 MB) - so the text says one level, and the
    // code reads it so.
    try testing.expectEqual(@as(?Joint.Levels, null), collected.levels);
    // Without its widest launch (the base's 31.8) the upper mode still
    // spans 3.7 MB: the text's clause, not one stray launch, decides.
    try testing.expectEqual(@as(?Joint.Levels, null), (try joint(a, &tip_collected, base_collected[0..8])).?.levels);

    // The verdict the window printed: rule (a) has no levels to clear the
    // peak by, and rule (b) reads the collected median, which the 9-launch
    // sample put on different modes (tip median 26.2 high, base 24.7 high
    // but the base has 4 of 9 low against the tip's 3).
    const r: Reading = .{ .ratio = peak.plain, .tip_median = 69.9, .base_median = 67.7, .apart = false, .levels = peak.levels };
    const c: Reading = .{ .ratio = collected.plain, .tip_median = 26.2, .base_median = 24.7, .apart = false, .levels = collected.levels };
    try testing.expectEqual(Verdict.over, verdictOf(r, c, default_bar));
}

test "the peak is the kernel's high-water mark where the records carry it: a sampler's phase is no difference ([ruling tools3-2], queue 81)" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // observers.intersection-construct on one console (queue 81's probe): the
    // 50 ms sampler read 53-58 MB, the kernel's mark 66.6-66.7 MB.
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        var tip = try testRecord(a, .crane, "tip1", "observers.intersection-construct", run, 10, 1, 30 * mib, (if (i % 2 == 0) @as(u64, 53) else 58) * mib, null);
        tip.memory.?.footprint_peak_hw = 667 * mib / 10;
        var base = try testRecord(a, .crane_base, "base1", "observers.intersection-construct", run, 10, 1, 30 * mib, 58 * mib, null);
        base.memory.?.footprint_peak_hw = 667 * mib / 10;
        try records.append(a, tip);
        try records.append(a, base);
    }
    const pass = try passOf(a, records.items);
    try testing.expectEqual(@as(u32, 18), pass.peak_hw);
    const r = (try reading(a, pass.row("observers.intersection-construct").?, .peak)).?;
    try testing.expectApproxEqAbs(@as(f64, 1.0), r.ratio, 1e-9);
    var out: Io.Writer.Allocating = .init(a);
    _ = try write(&out.writer, a, &pass, &pass, .{});
    try testing.expect(std.mem.indexOf(u8, out.written(), "the peak is the kernel's high-water mark in 18 of its 18 peak readings") != null);
    // Without the mark (Linux, an older journal): the sampler's peak, and the
    // header says nothing new.
    for (records.items) |*rec| rec.memory.?.footprint_peak_hw = null;
    const sampled = try passOf(a, records.items);
    try testing.expectEqual(@as(u32, 0), sampled.peak_hw);
    const s = (try reading(a, sampled.row("observers.intersection-construct").?, .peak)).?;
    try testing.expect(s.ratio < 0.97);
    var out2: Io.Writer.Allocating = .init(a);
    _ = try write(&out2.writer, a, &sampled, &sampled, .{});
    try testing.expect(std.mem.indexOf(u8, out2.written(), "high-water") == null);
}

test "the memory pass's header says the collected figure was read when any row has it, in the headline or not" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // A pass of the harness's floor alone (`--only=overhead`), which is not
    // in the headline: lane tool1's dry window said "was not read" over
    // records that carry it.
    var records: std.ArrayList(journal.Record) = .empty;
    for ([_]journal.EngineName{ .crane, .crane_base }) |name| try records.append(a, try testRecord(a, name, if (name == .crane) "tip1" else "base1", "overhead.empty", 0, 1, 1, 30 * mib, 31 * mib, 29 * mib));
    const memory = try passOf(a, records.items);
    try testing.expect(memory.readCollected());
    var out: Io.Writer.Allocating = .init(a);
    _ = try write(&out.writer, a, &memory, &memory, .{});
    try testing.expect(std.mem.indexOf(u8, out.written(), "the collected figure was read") != null);
    // And a pass with none says so.
    for (records.items) |*r| r.memory.?.footprint_collected = null;
    const plain = try passOf(a, records.items);
    try testing.expect(!plain.readCollected());
}

test "rule (b) mode against mode: cs1's 9-launch bimodal collected figure clears, while steady/peak grouping stays unchanged" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    // cs1's 9-launch observers.resize-construct (chat.local 2026-11-24), MB.
    const tip_peak = tenths(.{ 658, 690, 693, 699, 699, 703, 712, 717, 744 });
    const base_peak = tenths(.{ 588, 662, 670, 670, 677, 693, 745, 746, 767 });
    const tip_collected = tenths(.{ 193, 193, 203, 258, 262, 271, 279, 283, 284 });
    const base_collected = tenths(.{ 194, 204, 204, 204, 247, 271, 274, 283, 318 });

    var default_records: std.ArrayList(journal.Record) = .empty;
    var memory_records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        try default_records.append(a, try testRecord(a, .crane, "tip1", "observers.resize-construct", run, 10, 1_000_000, 30 * mib, 65 * mib, null));
        try default_records.append(a, try testRecord(a, .crane_base, "base1", "observers.resize-construct", run, 10, 1_000_000, 30 * mib, 65 * mib, null));
        // Steady is level; peak is cs1's 1.033; collected is cs1's bimodal 1.059.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "observers.resize-construct", run, 10, 1, 30 * mib, tip_peak[i], tip_collected[i]));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "observers.resize-construct", run, 10, 1, 30 * mib, base_peak[i], base_collected[i]));
        // Putting the exact same bimodal launches in steady must still read as
        // one level: rule (a) and steady/peak grouping are unchanged.
        try memory_records.append(a, try testRecord(a, .crane, "tip1", "steady.same-numbers", run, 10, 1, tip_collected[i], 40 * mib, null));
        try memory_records.append(a, try testRecord(a, .crane_base, "base1", "steady.same-numbers", run, 10, 1, base_collected[i], 40 * mib, null));
    }

    const default = try passOf(a, default_records.items);
    const memory = try passOf(a, memory_records.items);
    const row = memory.row("observers.resize-construct").?;
    const peak = (try reading(a, row, .peak)).?;
    try testing.expect(peak.ratio > default_bar);
    try testing.expectEqual(@as(?Joint.Levels, null), peak.levels);

    // Steady/peak grouping stays unchanged on the same bimodal numbers.
    const steady_same = (try reading(a, memory.row("steady.same-numbers").?, .steady)).?;
    try testing.expectEqual(@as(?Joint.Levels, null), steady_same.levels);

    // Collected launches form two modes: 19.3-20.4 (span 1.1) and 24.7-31.8,
    // gap 4.3 MB (21% of lower mode median 20.3, wider than lower span 1.1).
    const collected = (try reading(a, row, .collected)).?;
    try testing.expectApproxEqAbs(@as(f64, 1.059), collected.ratio, 0.003);
    const l = collected.levels.?;
    try testing.expectEqual(@as(u32, 3), l.tip_low);
    try testing.expectEqual(@as(u32, 6), l.tip_high);
    try testing.expectEqual(@as(u32, 4), l.base_low);
    try testing.expectEqual(@as(u32, 5), l.base_high);
    try testing.expectApproxEqAbs(@as(f64, 193.0 / 204.0), l.low_ratio.?, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 275.0 / 274.0), l.high_ratio.?, 0.001);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(peak, collected, default_bar));

    // Full cost output on the cs1 row alone clears the pair.
    var cs1_only: std.ArrayList(journal.Record) = .empty;
    for (memory_records.items) |rec| if (std.mem.eql(u8, rec.workload, "observers.resize-construct")) try cs1_only.append(a, rec);
    const cs1_pass = try passOf(a, cs1_only.items);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &default, &cs1_pass, .{});
    const text = out.written();
    try testing.expectEqual(@as(usize, 1), summary.memory_over);
    try testing.expectEqual(@as(usize, 1), summary.memory_cleared_collected);
    try testing.expectEqual(@as(usize, 0), summary.memory_not_cleared);
    try testing.expect(!summary.failed());
    try testing.expect(std.mem.indexOf(u8, text, "low 0.946 high 1.004") != null);
    try testing.expect(std.mem.indexOf(u8, text, "VERDICT: CLEARED (b) - the collected launches form two modes, and each mode they share reads within the bar") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: within the bar\n"));
}

test "rule (b) mode against mode: tab1's ranges stay one mode, real +3% regressions across modes stay over, and boundary clauses hold" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    const makeCollectedRow = struct {
        fn build(alloc: Allocator, workload: []const u8, tip_c: []const u64, base_c: []const u64) !Pass {
            var recs: std.ArrayList(journal.Record) = .empty;
            for (tip_c, 0..) |v, i| {
                try recs.append(alloc, try testRecord(alloc, .crane, "tip1", workload, @intCast(i), 10, 1, 105 * mib, 110 * mib, v));
            }
            for (base_c, 0..) |v, i| {
                try recs.append(alloc, try testRecord(alloc, .crane_base, "base1", workload, @intCast(i), 10, 1, 100 * mib, 105 * mib, v));
            }
            return passOf(alloc, recs.items);
        }
    }.build;

    // 1. tab1's ranges (gap 0.6 MB = 2.6% of 22.95 MB < 3%): one mode, unchanged.
    const tab1_base = tenths(.{ 227, 228, 229, 230, 231, 232, 243, 246, 249 });
    const tab1_tip = tenths(.{ 238, 239, 240, 241, 242, 243, 244, 245, 246 });
    const tab1_pass = try makeCollectedRow(a, "timers.message-channel", &tab1_tip, &tab1_base);
    const tab1_row = tab1_pass.row("timers.message-channel").?;
    const tab1_steady = (try reading(a, tab1_row, .steady)).?;
    const tab1_c = (try reading(a, tab1_row, .collected)).?;
    try testing.expectEqual(@as(?Joint.Levels, null), tab1_c.levels);
    try testing.expect(tab1_c.ratio > default_bar);
    try testing.expectEqual(Verdict.over, verdictOf(tab1_steady, tab1_c, default_bar));

    // 2. Real +3.5% regression across both modes (same split as cs1): stays OVER.
    const reg_base = tenths(.{ 194, 200, 200, 204, 250, 270, 274, 283, 318 });
    const reg_tip = tenths(.{ 206, 207, 208, 260, 272, 283, 284, 293, 329 });
    const reg_pass = try makeCollectedRow(a, "observers.resize-construct", &reg_tip, &reg_base);
    const reg_row = reg_pass.row("observers.resize-construct").?;
    const reg_steady = (try reading(a, reg_row, .steady)).?;
    const reg_c = (try reading(a, reg_row, .collected)).?;
    const reg_l = reg_c.levels.?;
    try testing.expect(reg_l.low_ratio.? > default_bar and reg_l.high_ratio.? > default_bar);
    try testing.expectEqual(Verdict.over, verdictOf(reg_steady, reg_c, default_bar));

    // Confirm write() reports the mode-against-mode failure reason.
    var default_recs: std.ArrayList(journal.Record) = .empty;
    for (0..3) |i| {
        try default_recs.append(a, try testRecord(a, .crane, "tip1", "observers.resize-construct", @intCast(i), 10, 1_000_000, 100 * mib, 105 * mib, null));
        try default_recs.append(a, try testRecord(a, .crane_base, "base1", "observers.resize-construct", @intCast(i), 10, 1_000_000, 100 * mib, 105 * mib, null));
    }
    const default_pass = try passOf(a, default_recs.items);
    var out: Io.Writer.Allocating = .init(a);
    const reg_summary = try write(&out.writer, a, &default_pass, &reg_pass, .{});
    try testing.expect(reg_summary.failed());
    try testing.expect(std.mem.indexOf(u8, out.written(), "and a collected mode both sides reached reads over the bar") != null);

    // 3. Real +3.5% regression across both modes when tip happens to have more
    // low launches than base (plain collected median < 1.00): mode-against-mode
    // STILL catches the regression and keeps the verdict OVER.
    const flipped_base = tenths(.{ 198, 200, 200, 250, 270, 274, 283, 290, 318 });
    const flipped_tip = tenths(.{ 205, 206, 207, 207, 208, 260, 289, 289, 329 });
    const flipped_pass = try makeCollectedRow(a, "observers.resize-construct", &flipped_tip, &flipped_base);
    const flipped_row = flipped_pass.row("observers.resize-construct").?;
    const flipped_c = (try reading(a, flipped_row, .collected)).?;
    try testing.expect(flipped_c.ratio < 1.0);
    try testing.expect(flipped_c.levels.?.low_ratio.? > default_bar);
    try testing.expect(flipped_c.levels.?.high_ratio.? > default_bar);
    try testing.expectEqual(Verdict.over, verdictOf(reg_steady, flipped_c, default_bar));

    // 4. Regression on only one shared mode (low ok, high over): stays OVER.
    const one_over_base = tenths(.{ 198, 200, 200, 202, 250, 270, 274, 283, 318 });
    const one_over_tip = tenths(.{ 199, 200, 201, 260, 272, 283, 284, 293, 329 });
    const one_over_pass = try makeCollectedRow(a, "observers.resize-construct", &one_over_tip, &one_over_base);
    const one_over_c = (try reading(a, one_over_pass.row("observers.resize-construct").?, .collected)).?;
    try testing.expect(one_over_c.levels.?.low_ratio.? <= default_bar);
    try testing.expect(one_over_c.levels.?.high_ratio.? > default_bar);
    try testing.expectEqual(Verdict.over, verdictOf(reg_steady, one_over_c, default_bar));

    // 5. Sides share no collected mode: tip all high stays OVER; tip all low
    // (every launch genuinely lower than base) clears by the collected ratio.
    const apart_base = tenths(.{ 198, 199, 200, 200, 201, 202 });
    const apart_tip = tenths(.{ 260, 270, 280, 290, 300, 310 });
    const apart_pass = try makeCollectedRow(a, "observers.resize-construct", &apart_tip, &apart_base);
    const apart_c = (try reading(a, apart_pass.row("observers.resize-construct").?, .collected)).?;
    try testing.expect(!apart_c.levels.?.shared());
    try testing.expectEqual(Verdict.over, verdictOf(reg_steady, apart_c, default_bar));
    var out_apart: Io.Writer.Allocating = .init(a);
    _ = try write(&out_apart.writer, a, &default_pass, &apart_pass, .{});
    try testing.expect(std.mem.indexOf(u8, out_apart.written(), "(the sides share no collected mode)") != null);
    const improved_pass = try makeCollectedRow(a, "observers.resize-construct", &apart_base, &apart_tip);
    const improved_c = (try reading(a, improved_pass.row("observers.resize-construct").?, .collected)).?;
    try testing.expect(!improved_c.levels.?.shared());
    try testing.expect(improved_c.ratio < 1.0);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(reg_steady, improved_c, default_bar));

    // 6. Lower mode span >= gap (lower mode too wide): rejected as one mode.
    const wide_low_base = tenths(.{ 180, 200, 225, 265, 290, 310 });
    const wide_low_tip = tenths(.{ 185, 205, 220, 270, 295, 315 });
    const wide_low_pass = try makeCollectedRow(a, "observers.resize-construct", &wide_low_tip, &wide_low_base);
    try testing.expectEqual(@as(?Joint.Levels, null), (try reading(a, wide_low_pass.row("observers.resize-construct").?, .collected)).?.levels);

    // 7. Wide upper mode: an upper-mode launch near the widest gap (26.0, gap
    // 6.0 MB vs internal upper steps of 5.0 MB) stays in the upper mode even
    // though log-ratio midpoint between 20.0 and 36.0 is 26.8.
    const wide_hi_tip = tenths(.{ 200, 200, 260, 310, 360, 410, 460 });
    const wide_hi_base = tenths(.{ 200, 200, 260, 310, 360, 410, 460 });
    const wide_hi_pass = try makeCollectedRow(a, "observers.resize-construct", &wide_hi_tip, &wide_hi_base);
    const wide_hi_l = (try reading(a, wide_hi_pass.row("observers.resize-construct").?, .collected)).?.levels.?;
    try testing.expect(nearerLow(wide_hi_l.low, wide_hi_l.high, 260 * (mib / 10)));
    try testing.expectEqual(@as(u32, 2), wide_hi_l.tip_low);
    try testing.expectEqual(@as(u32, 5), wide_hi_l.tip_high);
    try testing.expectEqual(@as(u32, 2), wide_hi_l.base_low);
    try testing.expectEqual(@as(u32, 5), wide_hi_l.base_high);
}

test "rule (b) mode against mode when the sides share ONE mode: that mode's ratio decides, never the plain medians" {
    // Audit report-I L1: P1 (271105de6, the user's approval 2026-11-25 6:22 AM
    // ET) judges "each mode they share"; these are the sides that reach only
    // one of the two modes both together form.
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    const makeCollectedRow = struct {
        fn build(alloc: Allocator, tip_c: []const u64, base_c: []const u64) !Pass {
            var recs: std.ArrayList(journal.Record) = .empty;
            for (tip_c, 0..) |v, i| try recs.append(alloc, try testRecord(alloc, .crane, "tip1", "observers.resize-construct", @intCast(i), 10, 1, 105 * mib, 110 * mib, v));
            for (base_c, 0..) |v, i| try recs.append(alloc, try testRecord(alloc, .crane_base, "base1", "observers.resize-construct", @intCast(i), 10, 1, 100 * mib, 105 * mib, v));
            return passOf(alloc, recs.items);
        }
    }.build;
    // A steady reading over the bar (1.05), for the verdict to be asked.
    const over = (try reading(a, (try makeCollectedRow(a, &tenths(.{ 300, 300, 300 }), &tenths(.{ 300, 300, 300 }))).row("observers.resize-construct").?, .steady)).?;
    try testing.expect(over.ratio > default_bar);

    // The base on both modes (20.0-20.1 and 30.0-30.1 MB), the tip on the low
    // one only. Together: two modes, gap 7.9 MB, the lower mode's span 1.4.
    const base = tenths(.{ 200, 200, 201, 201, 300, 300, 301, 301 });

    // 1. The tip's launches sit on the base's low level: the one mode they
    //    share reads within, and the pair clears by (b).
    const level_pass = try makeCollectedRow(a, &tenths(.{ 200, 201, 201, 202, 201, 200, 202, 201 }), &base);
    const level = (try reading(a, level_pass.row("observers.resize-construct").?, .collected)).?;
    const l1 = level.levels.?;
    try testing.expect(l1.shared());
    try testing.expectEqual(@as(u32, 8), l1.tip_low);
    try testing.expectEqual(@as(u32, 0), l1.tip_high);
    try testing.expectEqual(@as(u32, 4), l1.base_low);
    try testing.expectEqual(@as(u32, 4), l1.base_high);
    try testing.expect(l1.low_ratio.? <= default_bar);
    try testing.expectEqual(@as(?f64, null), l1.high_ratio);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(over, level, default_bar));

    // 2. The tip 5.7% over the base on the one mode they share (21.0-21.4
    //    against 20.0-20.1 MB). Its plain collected median (21.2) is far under
    //    the base's (25.05: half its launches on the high mode), 0.846 - but
    //    the shared mode is over, and the verdict is OVER.
    const up_pass = try makeCollectedRow(a, &tenths(.{ 210, 211, 211, 212, 212, 213, 213, 214 }), &base);
    const up = (try reading(a, up_pass.row("observers.resize-construct").?, .collected)).?;
    try testing.expect(up.ratio < 1.0);
    const l2 = up.levels.?;
    try testing.expect(l2.shared());
    try testing.expectEqual(@as(u32, 0), l2.tip_high);
    try testing.expect(l2.low_ratio.? > default_bar);
    try testing.expectEqual(@as(?f64, null), l2.high_ratio);
    try testing.expectEqual(Verdict.over, verdictOf(over, up, default_bar));

    // 3. The same on the HIGH mode alone: the tip on the base's high level,
    //    5% over it, stays over; on it within, clears.
    const high_up = (try reading(a, (try makeCollectedRow(a, &tenths(.{ 315, 316, 316, 317 }), &base)).row("observers.resize-construct").?, .collected)).?;
    try testing.expectEqual(@as(?f64, null), high_up.levels.?.low_ratio);
    try testing.expect(high_up.levels.?.high_ratio.? > default_bar);
    try testing.expectEqual(Verdict.over, verdictOf(over, high_up, default_bar));
    const high_level = (try reading(a, (try makeCollectedRow(a, &tenths(.{ 300, 301, 301, 300 }), &base)).row("observers.resize-construct").?, .collected)).?;
    try testing.expect(high_level.levels.?.high_ratio.? <= default_bar);
    try testing.expectEqual(Verdict.cleared_by_collected, verdictOf(over, high_level, default_bar));
}

/// `r` with the counter a collected pass's runner writes ([ruling perf-2],
/// runner.zig `annotatePressure`): 1 when the critical memory-pressure
/// notice was answered before its collected reading, 0 when it was not.
fn withNotice(arena: Allocator, r: journal.Record, notice: f64) !journal.Record {
    var out = r;
    out.counters = try arena.dupe(journal.Counter, &.{.{ .name = "pressure_notice", .value = notice }});
    return out;
}

test "rule (b) compares collected figures only between sides read the same way: after the critical notice on both, or on neither" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // Steady over the bar with the sides apart (no shared level), collected
    // the same on both: rule (b) clears it - when it may read the figure.
    const Case = struct { tip: ?f64, base: ?f64, cleared: bool };
    const cases = [_]Case{
        // Both read after the notice ([ruling perf-2]'s pass).
        .{ .tip = 1, .base = 1, .cleared = true },
        // Neither (a pass from before lane mempress1): read as it always was.
        .{ .tip = null, .base = null, .cleared = true },
        // The tip after the notice, the base without it (a base console from
        // before Memory.simulatePressureNotification answered "wasn't found"):
        // the two figures measure different things.
        .{ .tip = 1, .base = 0, .cleared = false },
        .{ .tip = 0, .base = 1, .cleared = false },
        .{ .tip = 1, .base = null, .cleared = false },
    };
    for (cases) |case| {
        var default_records: std.ArrayList(journal.Record) = .empty;
        var memory_records: std.ArrayList(journal.Record) = .empty;
        for (0..9) |i| {
            const run: u32 = @intCast(i);
            const jitter: u64 = @as(u64, i) * 4096;
            try default_records.append(a, try testRecord(a, .crane, "tip1", "timers.message-channel", run, 10, 1_000_000, 20 * mib + jitter, 60 * mib, null));
            try default_records.append(a, try testRecord(a, .crane_base, "base1", "timers.message-channel", run, 10, 1_000_000, 20 * mib + jitter, 60 * mib, null));
            var tip = try testRecord(a, .crane, "tip1", "timers.message-channel", run, 10, 1, 21 * mib + jitter, 60 * mib, 14 * mib + jitter);
            var base = try testRecord(a, .crane_base, "base1", "timers.message-channel", run, 10, 1, 20 * mib + jitter, 60 * mib, 14 * mib + jitter);
            if (case.tip) |n| tip = try withNotice(a, tip, n);
            if (case.base) |n| base = try withNotice(a, base, n);
            try memory_records.append(a, tip);
            try memory_records.append(a, base);
        }
        const default = try passOf(a, default_records.items);
        const memory = try passOf(a, memory_records.items);
        var out: Io.Writer.Allocating = .init(a);
        const summary = try write(&out.writer, a, &default, &memory, .{});
        const text = out.written();
        try testing.expectEqual(@as(usize, 1), summary.memory_over);
        if (case.cleared) {
            try testing.expectEqual(@as(usize, 1), summary.memory_cleared_collected);
            try testing.expect(std.mem.indexOf(u8, text, "NOT COMPARED") == null);
        } else {
            try testing.expectEqual(@as(usize, 0), summary.memory_cleared_collected);
            try testing.expectEqual(@as(usize, 1), summary.memory_not_cleared);
            // It says why, with each side's count.
            try testing.expect(std.mem.indexOf(u8, text, "collected: NOT COMPARED - the two sides' collected figures were read differently") != null);
            try testing.expect(std.mem.indexOf(u8, text, "after the critical memory-pressure notice in") != null);
            try testing.expect(summary.failed());
        }
    }
}

test "a memory pass alone (no default pass in the window): memory judged by the rule, time and instructions not judged" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // A memory pass's own times are not read (its page runs at another pace):
    // the tip's are twice the base's here, and nothing is said of them.
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const jitter: u64 = @as(u64, i) * 4096;
        try records.append(a, try testRecord(a, .crane, "tip1", "timers.message-channel", run, 20, 2_000_000, 20 * mib + jitter, 60 * mib, 14 * mib + jitter));
        try records.append(a, try testRecord(a, .crane_base, "base1", "timers.message-channel", run, 10, 1_000_000, 20 * mib + jitter, 60 * mib, 14 * mib + jitter));
        // A real 5% on steady, peak and collected alike: over the bar.
        try records.append(a, try testRecord(a, .crane, "tip1", "timers.promise-chain", run, 10, 1, 21 * mib + jitter, 63 * mib, 15 * mib + jitter));
        try records.append(a, try testRecord(a, .crane_base, "base1", "timers.promise-chain", run, 10, 1, 20 * mib + jitter, 60 * mib, 14 * mib + jitter));
    }
    const memory = try passOf(a, records.items);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &memory, &memory, .{ .memory_only = true });
    const text = out.written();
    try testing.expectEqual(@as(usize, 0), summary.time_over);
    try testing.expectEqual(@as(usize, 0), summary.instructions_over);
    try testing.expect(summary.memory_judged);
    try testing.expectEqual(@as(usize, 2), summary.memory_not_cleared);
    try testing.expect(summary.failed());
    try testing.expect(std.mem.indexOf(u8, text, "default pass: none - TIME AND INSTRUCTIONS ARE NOT JUDGED") != null);
    try testing.expect(std.mem.indexOf(u8, text, "TIME AND INSTRUCTIONS OVER THE BAR (default pass") == null);
    try testing.expect(std.mem.indexOf(u8, text, "VERDICT: OVER THE BAR on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)") != null);
    // The same pass within the bar says so, with the same caveat.
    var within: std.ArrayList(journal.Record) = .empty;
    for (records.items) |r| if (std.mem.eql(u8, r.workload, "timers.message-channel")) try within.append(a, r);
    const memory2 = try passOf(a, within.items);
    var out2: Io.Writer.Allocating = .init(a);
    const summary2 = try write(&out2.writer, a, &memory2, &memory2, .{ .memory_only = true });
    try testing.expect(!summary2.failed());
    try testing.expect(std.mem.indexOf(u8, out2.written(), "VERDICT: within the bar on memory; TIME AND INSTRUCTIONS NOT JUDGED (no default pass)") != null);
}

/// `testRecord` on another page.
fn testRecordOn(arena: Allocator, name: journal.EngineName, version: []const u8, page: []const u8, workload: []const u8, run: u32, settled: u64, peak: u64, collected: ?u64) !journal.Record {
    var r = try testRecord(arena, name, version, workload, run, 10, 1, settled, peak, collected);
    r.page = page;
    return r;
}

test "the on-demand pressure pass's pages: the memory pass's figures over the bar that rule (a) does not clear, and only those" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const j: u64 = @as(u64, i) * 4096;
        // blob.slice: a real 5% on peak, one level - over, and (a) cannot clear it.
        try records.append(a, try testRecordOn(a, .crane, "tip1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 63 * mib + j, 20 * mib + j));
        try records.append(a, try testRecordOn(a, .crane_base, "base1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib + j, 20 * mib + j));
        // events.custom-event: the tip high more often on two shared levels - over, cleared by (a).
        const tip_level: u64 = if (i < 2) 17 else 19;
        const base_level: u64 = if (i < 6) 17 else 19;
        try records.append(a, try testRecordOn(a, .crane, "tip1", "workloads/events.html", "events.custom-event", run, tip_level * mib + j, 40 * mib, 14 * mib + j));
        try records.append(a, try testRecordOn(a, .crane_base, "base1", "workloads/events.html", "events.custom-event", run, base_level * mib + j, 40 * mib, 14 * mib + j));
        // timers.message-channel: clean.
        try records.append(a, try testRecordOn(a, .crane, "tip1", "workloads/timers.html", "timers.message-channel", run, 20 * mib + j, 50 * mib + j, 14 * mib + j));
        try records.append(a, try testRecordOn(a, .crane_base, "base1", "workloads/timers.html", "timers.message-channel", run, 20 * mib + j, 50 * mib + j, 14 * mib + j));
    }
    const memory = try passOf(a, records.items);
    const triggers = try pressureTriggers(a, &memory, default_bar);
    try testing.expectEqual(@as(usize, 1), triggers.len);
    try testing.expectEqualStrings("workloads/blob.html", triggers[0].page);
    try testing.expectEqualStrings("blob.slice", triggers[0].workload);
    try testing.expectEqual(Measure.peak, triggers[0].measure);
    try testing.expect(triggers[0].ratio > 1.04 and triggers[0].ratio < 1.06);
    const pages = try triggerPages(a, triggers);
    try testing.expectEqual(@as(usize, 1), pages.len);
    try testing.expectEqualStrings("workloads/blob.html", pages[0]);
    // A clean pass asks for none.
    var clean: std.ArrayList(journal.Record) = .empty;
    for (records.items) |r| if (std.mem.eql(u8, r.workload, "timers.message-channel")) try clean.append(a, r);
    const clean_pass = try passOf(a, clean.items);
    try testing.expectEqual(@as(usize, 0), (try pressureTriggers(a, &clean_pass, default_bar)).len);
}

test "rule (b) reads the pressure pass's collected figure; where its two sides were read differently, the memory pass's own; steady and peak stay the memory pass's" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var default_records: std.ArrayList(journal.Record) = .empty;
    var memory_records: std.ArrayList(journal.Record) = .empty;
    var pressure_records: std.ArrayList(journal.Record) = .empty;
    var differ_records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run: u32 = @intCast(i);
        const j: u64 = @as(u64, i) * 4096;
        try default_records.append(a, try testRecordOn(a, .crane, "tip1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, null));
        try default_records.append(a, try testRecordOn(a, .crane_base, "base1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, null));
        // The memory pass: steady 5% over, one level; its own collected reads 5% over too
        // (500 ms after the forced collection).
        try memory_records.append(a, try testRecordOn(a, .crane, "tip1", "workloads/blob.html", "blob.slice", run, 315 * mib / 10 + j, 60 * mib, 21 * mib + j));
        try memory_records.append(a, try testRecordOn(a, .crane_base, "base1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, 20 * mib + j));
        // The pressure pass: after the critical notice the two hold the same. Its steady and
        // peak are wild, and must never be read.
        try pressure_records.append(a, try withNotice(a, try testRecordOn(a, .crane, "tip1", "workloads/blob.html", "blob.slice", run, 90 * mib + j, 200 * mib, 16 * mib + j), 1));
        try pressure_records.append(a, try withNotice(a, try testRecordOn(a, .crane_base, "base1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, 16 * mib + j), 1));
        // A pressure pass against a base from before the notice: the base could not answer it.
        try differ_records.append(a, try withNotice(a, try testRecordOn(a, .crane, "tip1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, 16 * mib + j), 1));
        try differ_records.append(a, try withNotice(a, try testRecordOn(a, .crane_base, "base1", "workloads/blob.html", "blob.slice", run, 30 * mib + j, 60 * mib, 16 * mib + j), 0));
    }
    const default = try passOf(a, default_records.items);
    const memory = try passOf(a, memory_records.items);
    const pressure = try passOf(a, pressure_records.items);
    const differ = try passOf(a, differ_records.items);
    // Without a pressure pass: the memory pass's own collected figure, as before - over.
    {
        var out: Io.Writer.Allocating = .init(a);
        const summary = try write(&out.writer, a, &default, &memory, .{});
        try testing.expectEqual(@as(usize, 1), summary.memory_over);
        try testing.expectEqual(@as(usize, 1), summary.memory_not_cleared);
    }
    // With it: (b) reads its collected figure (1.000) and clears; steady stays the memory pass's 1.05.
    {
        var out: Io.Writer.Allocating = .init(a);
        const summary = try write(&out.writer, a, &default, &memory, .{ .pressure = &pressure, .pressure_name = "/w/pressure" });
        const text = out.written();
        try testing.expectEqual(@as(usize, 1), summary.memory_over);
        try testing.expectEqual(@as(usize, 1), summary.memory_cleared_collected);
        try testing.expect(std.mem.indexOf(u8, text, "blob.slice  memory pass, steady: 1.050") != null);
        try testing.expect(std.mem.indexOf(u8, text, "collected (the pressure pass: after a full collection and the critical memory-pressure notice): 1.000") != null);
        // The header names the pressure pass's pages and why they were run.
        try testing.expect(std.mem.indexOf(u8, text, "pressure pass /w/pressure: 1 page (workloads/blob.html)") != null);
        try testing.expect(std.mem.indexOf(u8, text, "blob.slice steady 1.050") != null);
    }
    // Its two sides read differently: the memory pass's own collected figure, said so - over.
    {
        var out: Io.Writer.Allocating = .init(a);
        const summary = try write(&out.writer, a, &default, &memory, .{ .pressure = &differ, .pressure_name = "/w/pressure" });
        const text = out.written();
        try testing.expectEqual(@as(usize, 1), summary.memory_not_cleared);
        try testing.expect(std.mem.indexOf(u8, text, "the pressure pass read the two sides differently (tip: after the notice in 9 of 9 launches; base: in 0 of 9): the memory pass's own collected figure") != null);
    }
}

/// A default pass of one row, `workload`, from each side's instruction
/// counts (millions) and sample times (ms), one launch per value.
fn levelPass(a: Allocator, workload: []const u8, tip_instr_m: []const f64, base_instr_m: []const f64, tip_ms: []const f64, base_ms: []const f64) !Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    for (tip_instr_m, tip_ms, 0..) |m, t, i| try records.append(a, try testRecord(a, .crane, "tip1", workload, @intCast(i), t, @intFromFloat(m * 1e6), 100 * mib, 110 * mib, null));
    for (base_instr_m, base_ms, 0..) |m, t, i| try records.append(a, try testRecord(a, .crane_base, "base1", workload, @intCast(i), t, @intFromFloat(m * 1e6), 100 * mib, 110 * mib, null));
    return passOf(a, records.items);
}

fn tableLine(text: []const u8, workload: []const u8) []const u8 {
    const table = text[std.mem.indexOf(u8, text, "ALL ROWS").?..];
    const at = std.mem.indexOf(u8, table, workload).?;
    return table[at .. at + std.mem.indexOfScalar(u8, table[at..], '\n').?];
}

test "time and instructions level against level ([ruling tools2-6]): chat3's smalls3 pair, blob.slice high in 4 tip launches of 7 and no base launch - the level both sides reached reads within the bar, so the row is cleared, not '!'" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // wpt-results/lanes/chat3cal1/evidence/pair-smalls3-dac9d6f90: smalls3
    // dac9d6f90 against main d186db350, chat3, blob.slice instructions (M).
    const tip = [_]f64{ 2751.8, 2981.4, 2980.7, 2758.1, 2750.9, 2979.6, 2981.4 };
    const base = [_]f64{ 2753.3, 2751.4, 2752.3, 2753.0, 2752.2, 2753.4, 2753.2 };
    const ms: [7]f64 = @splat(10);
    const pass = try levelPass(a, "blob.slice", &tip, &base, &ms, &ms);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &pass, null, .{});
    const text = out.written();
    // The medians read 1.082; the launches overlap, so the plain rule never
    // put it over - but the table marked it '!' by chance.
    try testing.expect(std.mem.indexOf(u8, tableLine(text, "blob.slice"), " 1.082c ") != null);
    try testing.expect(std.mem.endsWith(u8, tableLine(text, "blob.slice"), " L"));
    try testing.expect(std.mem.indexOf(u8, text, "TIME AND INSTRUCTIONS ABOVE THE BAR, CLEARED BY (a) LEVEL AGAINST LEVEL") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  blob.slice  instructions: 1.082 (tip 2979.6 M | base 2753.0 M)") != null);
    try testing.expect(std.mem.indexOf(u8, text, " M; tip 3 low / 4 high, base 7 low / 0 high; level against level: low 1.000;") != null);
    try testing.expect(std.mem.indexOf(u8, text, "VERDICT: CLEARED (a) - both sides reached a common level, and each level they share reads within the bar") != null);
    try testing.expect(!summary.failed());
}

test "time and instructions level against level: the tip's low launches a hair above every base launch - over by the plain rule (the sides apart), cleared level against level" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const tip = [_]f64{ 2760, 2761, 2762, 3120, 3121, 3122, 3123 };
    const base = [_]f64{ 2750, 2751, 2752, 2753, 2754, 2755, 2756 };
    const ms: [7]f64 = @splat(10);
    const pass = try levelPass(a, "blob.slice", &tip, &base, &ms, &ms);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &pass, null, .{});
    const text = out.written();
    try testing.expectEqual(@as(usize, 0), summary.instructions_over);
    try testing.expect(std.mem.indexOf(u8, tableLine(text, "blob.slice"), " 1.133c*") != null);
    try testing.expect(std.mem.indexOf(u8, text, "TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: within the bar on time and instructions; MEMORY NOT JUDGED (no memory pass)\n"));
}

test "time and instructions level against level: a real 5% regression on both levels is over, never cleared - and where it widens the groups past the levels' test, the plain rule reads it as before" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const ms: [7]f64 = @splat(10);
    // Two levels far apart (2750 and 4000 M): every launch of the tip 5%
    // above the base's on the same level, both sides on both levels. The
    // medians read 1.050 with the sides' launches overlapping, so the plain
    // rule alone let this through; level against level, both shared levels
    // read 1.050 with that level's launches apart: OVER.
    const base = [_]f64{ 2750, 2751, 2752, 2753, 4000, 4001, 4002 };
    var tip: [7]f64 = undefined;
    for (base, &tip) |b, *t| t.* = b * 1.05;
    const pass = try levelPass(a, "blob.slice", &tip, &base, &ms, &ms);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &pass, null, .{});
    const text = out.written();
    try testing.expectEqual(@as(usize, 1), summary.instructions_over);
    try testing.expect(summary.failed());
    try testing.expect(std.mem.indexOf(u8, text, "  blob.slice  instructions: 1.050") != null);
    try testing.expect(std.mem.indexOf(u8, text, "level against level: low 1.050 high 1.050") != null);
    try testing.expect(std.mem.indexOf(u8, text, "CLEARED BY (a) LEVEL AGAINST LEVEL\n  none\n") != null);
    try testing.expect(std.mem.indexOf(u8, tableLine(text, "blob.slice"), " 1.050! ") != null);

    // blob.slice's own levels (2763 and 3120 M, 13% apart) moved 5%: the
    // tip's and the base's groups no longer sit within half the gap, so
    // both sides together form no two levels, nothing is cleared, and the
    // plain rule decides as it always did (the launches overlap: within).
    const base2 = [_]f64{ 2763, 2771, 2773, 2777, 3119, 3121, 3124 };
    var tip2: [7]f64 = undefined;
    for (base2, &tip2) |b, *t| t.* = b * 1.05;
    const pass2 = try levelPass(a, "blob.slice", &tip2, &base2, &ms, &ms);
    var out2: Io.Writer.Allocating = .init(a);
    _ = try write(&out2.writer, a, &pass2, null, .{});
    const text2 = out2.written();
    try testing.expect(std.mem.indexOf(u8, text2, "CLEARED BY (a) LEVEL AGAINST LEVEL\n  none\n") != null);
    try testing.expect(std.mem.indexOf(u8, tableLine(text2, "blob.slice"), " 1.050! ") != null);
}

test "time level against level: this lane's A/A of one console, blob.slice's sample medians on two levels, read the other way round" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // wpt-results/lanes/tools2/item2/aa-3047b4ab2 (chat.local, 2026-12-02):
    // each launch's median sample, ms - the base side as the tip here, so the
    // medians read 1.195 above the bar.
    const tip_ms = [_]f64{ 11.875, 11.625, 11.5, 9.125, 9.75, 11.5, 11.25, 11.5, 9.25 };
    const base_ms = [_]f64{ 11.375, 9.625, 9.5, 11.375, 9.125, 9.25, 11.375, 11.5, 9.5 };
    const instr: [9]f64 = @splat(2770);
    const pass = try levelPass(a, "blob.slice", &instr, &instr, &tip_ms, &base_ms);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &pass, null, .{});
    const text = out.written();
    try testing.expect(!summary.failed());
    try testing.expect(std.mem.indexOf(u8, tableLine(text, "blob.slice"), " 1.195c ") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  blob.slice  time: 1.195 (tip 11.500 ms | base 9.625 ms)") != null);
    try testing.expect(std.mem.indexOf(u8, text, "levels of both sides together: 9.375 and 11.500 ms; tip 3 low / 6 high, base 5 low / 4 high; level against level: low 0.974 high 1.011;") != null);
}

// ---------------------------------------------------------------------------
// Adaptive launches (lane costfast1).

const AdaptiveRow = struct {
    page: []const u8 = "workloads/a.html",
    workload: []const u8,
    tip_ms: []const f64 = &.{ 10, 10, 10 },
    base_ms: []const f64 = &.{ 10, 10, 10 },
    tip_mb: []const f64 = &.{ 100, 100, 100 },
    base_mb: []const f64 = &.{ 100, 100, 100 },
};

fn adaptivePass(a: Allocator, rows: []const AdaptiveRow) !Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    for (rows) |row| {
        for (row.tip_ms, row.tip_mb, 0..) |ms, size_mb, i| {
            const b: u64 = @intFromFloat(size_mb * 1024 * 1024);
            var r = try testRecord(a, .crane, "t", row.workload, @intCast(i), ms, 1000, b, b, null);
            r.page = row.page;
            try records.append(a, r);
        }
        for (row.base_ms, row.base_mb, 0..) |ms, size_mb, i| {
            const b: u64 = @intFromFloat(size_mb * 1024 * 1024);
            var r = try testRecord(a, .crane_base, "b", row.workload, @intCast(i), ms, 1000, b, b, null);
            r.page = row.page;
            try records.append(a, r);
        }
    }
    return passOf(a, records.items);
}

test "adaptive: time is clear at 3 launches when within, on one level, at most half the bar and within 5%" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pass = try adaptivePass(a, &.{
        .{ .workload = "clear", .tip_ms = &.{ 10.0, 10.1, 10.05 }, .base_ms = &.{ 10.0, 10.02, 10.08 } },
        // 1.02: within the bar, above half of it.
        .{ .workload = "near", .tip_ms = &.{ 10.2, 10.25, 10.2 }, .base_ms = &.{ 10.0, 10.0, 10.05 } },
        .{ .workload = "over", .tip_ms = &.{ 11, 11, 11 }, .base_ms = &.{ 10, 10, 10 } },
        // 0.99, but the six launches span 6%.
        .{ .workload = "wide", .tip_ms = &.{ 10.0, 10.6, 10.2 }, .base_ms = &.{ 10.1, 10.4, 10.3 } },
        // Two levels both sides reached; the medians read 0.833.
        .{ .workload = "levels", .tip_ms = &.{ 10, 10, 12 }, .base_ms = &.{ 10, 12, 12 } },
        // Faster by 1%, tight: clear. (A row 10% faster reads as two levels
        // the sides do not share, and goes on, as the replayed rule did.)
        .{ .workload = "faster", .tip_ms = &.{ 9.9, 9.9, 9.92 }, .base_ms = &.{ 10, 10, 10.02 } },
    });
    const bar = default_bar;
    try testing.expectEqual(@as(?Unclear, null), try rowUnclear(a, pass.row("clear").?, .time, bar));
    try testing.expectEqual(@as(?Unclear, .near_bar), try rowUnclear(a, pass.row("near").?, .time, bar));
    try testing.expectEqual(@as(?Unclear, .not_within), try rowUnclear(a, pass.row("over").?, .time, bar));
    try testing.expectEqual(@as(?Unclear, .wide), try rowUnclear(a, pass.row("wide").?, .time, bar));
    try testing.expectEqual(@as(?Unclear, .two_levels), try rowUnclear(a, pass.row("levels").?, .time, bar));
    try testing.expectEqual(@as(?Unclear, null), try rowUnclear(a, pass.row("faster").?, .time, bar));
    // Instructions equal on both sides: clear.
    try testing.expectEqual(@as(?Unclear, null), try rowUnclear(a, pass.row("near").?, .instructions, bar));
}

test "adaptive: memory is clear at 3 launches at most half the bar on one level; a lower figure is clear" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pass = try adaptivePass(a, &.{
        .{ .workload = "same", .tip_mb = &.{ 100, 100.5, 100.2 }, .base_mb = &.{ 100.1, 100.3, 100.0 } },
        .{ .workload = "near", .tip_mb = &.{ 102, 102, 102 }, .base_mb = &.{ 100, 100, 100 } },
        .{ .workload = "lower", .tip_mb = &.{ 97, 97, 97.2 }, .base_mb = &.{ 100, 100, 100.1 } },
        .{ .workload = "over", .tip_mb = &.{ 110, 110, 110 }, .base_mb = &.{ 100, 100, 100 } },
        .{ .workload = "levels", .tip_mb = &.{ 100, 100, 110 }, .base_mb = &.{ 100, 110, 110 } },
    });
    const bar = default_bar;
    try testing.expectEqual(@as(?Unclear, null), try rowUnclear(a, pass.row("same").?, .steady, bar));
    try testing.expectEqual(@as(?Unclear, .near_bar), try rowUnclear(a, pass.row("near").?, .steady, bar));
    try testing.expectEqual(@as(?Unclear, null), try rowUnclear(a, pass.row("lower").?, .peak, bar));
    try testing.expectEqual(@as(?Unclear, .not_within), try rowUnclear(a, pass.row("over").?, .peak, bar));
    try testing.expectEqual(@as(?Unclear, .two_levels), try rowUnclear(a, pass.row("levels").?, .steady, bar));
}

test "adaptive: the pages to extend - one entry a page, its first unclear row - and none when every row is clear" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pass = try adaptivePass(a, &.{
        .{ .page = "workloads/a.html", .workload = "a.clear" },
        .{ .page = "workloads/a.html", .workload = "a.near", .tip_ms = &.{ 10.2, 10.25, 10.2 }, .base_ms = &.{ 10.0, 10.0, 10.05 } },
        .{ .page = "workloads/a.html", .workload = "a.over", .tip_ms = &.{ 11, 11, 11 } },
        .{ .page = "workloads/b.html", .workload = "b.clear" },
        .{ .page = "workloads/c.html", .workload = "c.memory", .tip_mb = &.{ 102, 102, 102 } },
    });
    const d = try pagesToExtend(a, &pass, false, default_bar);
    try testing.expectEqual(@as(usize, 1), d.len);
    try testing.expectEqualStrings("workloads/a.html", d[0].page);
    try testing.expectEqualStrings("a.near", d[0].workload);
    try testing.expectEqual(Measure.time, d[0].measure);
    try testing.expectEqual(Unclear.near_bar, d[0].why);
    const m = try pagesToExtend(a, &pass, true, default_bar);
    try testing.expectEqual(@as(usize, 1), m.len);
    try testing.expectEqualStrings("workloads/c.html", m[0].page);
    try testing.expectEqual(Measure.steady, m[0].measure);
}

// ---------------------------------------------------------------------------
// The near-bar second read (lane nearbar1, [ruling nearbar1-1]).

/// A default pass of one row, `workload`: every tip launch about `tip_ms`,
/// every base launch about `base_ms` (each launch a step of .001 above the
/// last, so the figures are not one value), `n` launches a side, instructions
/// equal.
fn flatPass(a: Allocator, workload: []const u8, tip_ms: f64, base_ms: f64, n: usize) !Pass {
    const tip = try a.alloc(f64, n);
    const base = try a.alloc(f64, n);
    const instr = try a.alloc(f64, n);
    @memset(instr, 2000);
    for (tip, base, 0..) |*t, *b, i| {
        t.* = tip_ms + @as(f64, @floatFromInt(i)) * 0.001;
        b.* = base_ms + @as(f64, @floatFromInt(i)) * 0.001;
    }
    return levelPass(a, workload, instr, instr, tip, base);
}

fn timeOf(a: Allocator, pass: *const Pass) !Reading {
    return (try reading(a, pass.row("blob.slice").?, .time)).?;
}

test "near bar: the qualification boundary - 1.065 is read again, 1.066 goes to a ruling" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    try testing.expectEqual(@as(f64, 1.065), nearBarLimit(default_bar));
    const inside = try flatPass(a, "blob.slice", 10.62, 10, 7);
    const r_in = try timeOf(a, &inside);
    try testing.expectEqual(Verdict.over, speedVerdictOf(r_in, default_bar));
    try testing.expect(nearBar(r_in, default_bar));
    // The boundary is on the medians: exactly 1.065 in, 1.066 out - with the
    // levels as they are (this pass's sides share no level) and without.
    var exact = r_in;
    try testing.expect(exact.levels != null and !exact.levels.?.shared());
    exact.ratio = 1.065;
    try testing.expect(nearBar(exact, default_bar));
    exact.ratio = 1.066;
    try testing.expect(!nearBar(exact, default_bar));
    exact.levels = null;
    exact.ratio = 1.065;
    try testing.expect(nearBar(exact, default_bar));
    exact.ratio = 1.066;
    try testing.expect(!nearBar(exact, default_bar));
    // Tight launches 7% above the base's read as two levels the sides do not
    // share, which the plain rule reads at any ratio - and the rule gives them
    // no second read past 1.065 ([ruling nearbar1-4]).
    const beyond = try flatPass(a, "blob.slice", 10.7, 10, 7);
    try testing.expectEqual(Verdict.over, speedVerdictOf(try timeOf(a, &beyond), default_bar));
    try testing.expect(!nearBar(try timeOf(a, &beyond), default_bar));
    try testing.expectEqual(@as(usize, 0), (try nearBarRows(a, &beyond, default_bar)).len);
    // A row within the bar is not read again; nor is one the launches
    // overlap on (the plain rule reads it within).
    const within = try flatPass(a, "blob.slice", 10.2, 10, 7);
    try testing.expect(!nearBar(try timeOf(a, &within), default_bar));
    var overlap = r_in;
    overlap.apart = false;
    try testing.expect(!nearBar(overlap, default_bar));
    // The plan: this row, its page, once.
    const rows = try nearBarRows(a, &inside, default_bar);
    try testing.expectEqual(@as(usize, 1), rows.len);
    try testing.expectEqualStrings("blob.slice", rows[0].workload);
    try testing.expectEqual(Measure.time, rows[0].measure);
    const pages = try nearBarPages(a, rows);
    try testing.expectEqual(@as(usize, 1), pages.len);
    try testing.expectEqualStrings("workloads/streams.html", pages[0]);
}

test "near bar: sides that share no level are read again within 1.065 only; so are sides that share one" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const ms: [7]f64 = @splat(10);
    // The tip's launches all on the high level, the base's all on the low:
    // 13% apart, no common level (parser.dom-parser of lane snap1, instructions
    // 1.096): over by the plain rule, and over by more than 1.065 - a ruling.
    const base = [_]f64{ 2750, 2751, 2752, 2753, 2754, 2755, 2756 };
    const tip = [_]f64{ 3120, 3121, 3122, 3123, 3124, 3125, 3126 };
    const apart = try levelPass(a, "blob.slice", &tip, &base, &ms, &ms);
    const r = (try reading(a, apart.row("blob.slice").?, .instructions)).?;
    try testing.expect(r.ratio > nearBarLimit(default_bar));
    try testing.expect(r.levels != null and !r.levels.?.shared());
    try testing.expectEqual(Verdict.over, speedVerdictOf(r, default_bar));
    try testing.expect(!nearBar(r, default_bar));
    // The same sides 4% apart: no common level, within 1.065: read again.
    var tip4: [7]f64 = undefined;
    for (base, &tip4) |b, *t| t.* = b * 1.04;
    const near = try levelPass(a, "blob.slice", &tip4, &base, &ms, &ms);
    const r4 = (try reading(a, near.row("blob.slice").?, .instructions)).?;
    try testing.expect(r4.levels != null and !r4.levels.?.shared());
    try testing.expect(nearBar(r4, default_bar));
    // Two shared levels and the tip 8% above the base on both: over level
    // against level, 1.08: not read again.
    const base2 = [_]f64{ 2750, 2751, 2752, 2753, 4000, 4001, 4002 };
    var tip2: [7]f64 = undefined;
    for (base2, &tip2) |b, *t| t.* = b * 1.08;
    const shared = try levelPass(a, "blob.slice", &tip2, &base2, &ms, &ms);
    const r2 = (try reading(a, shared.row("blob.slice").?, .instructions)).?;
    try testing.expect(r2.levels != null and r2.levels.?.shared());
    try testing.expectEqual(Verdict.over, speedVerdictOf(r2, default_bar));
    try testing.expect(!nearBar(r2, default_bar));
    // The same at 5%: within 1.065, read again.
    var tip3: [7]f64 = undefined;
    for (base2, &tip3) |b, *t| t.* = b * 1.05;
    const shared5 = try levelPass(a, "blob.slice", &tip3, &base2, &ms, &ms);
    try testing.expect(nearBar((try reading(a, shared5.row("blob.slice").?, .instructions)).?, default_bar));
}

fn costText(a: Allocator, first: *const Pass, second: ?*const Pass) !struct { text: []const u8, summary: Summary } {
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, first, null, .{ .second = second, .second_name = "second" });
    return .{ .text = out.written(), .summary = summary };
}

test "near bar: over in the first read and not in the second is cleared; over in both stays over; the report prints both readings and every launch" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const first = try flatPass(a, "blob.slice", 10.62, 10, 7);
    // Cleared: the second read within the bar.
    const calm = try flatPass(a, "blob.slice", 10.1, 10, 7);
    const cleared = try costText(a, &first, &calm);
    try testing.expect(!cleared.summary.failed());
    try testing.expectEqual(@as(usize, 0), cleared.summary.time_over);
    try testing.expectEqual(@as(usize, 1), cleared.summary.time_cleared_second);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "TIME AND INSTRUCTIONS NEAR THE BAR, READ A SECOND TIME") != null);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "  blob.slice  time: first read 1.062, second read 1.010: CLEARED BY SECOND READ") != null);
    // Every launch of both reads (seven a side each, twice).
    try testing.expect(std.mem.indexOf(u8, cleared.text, "    first read:\n  blob.slice  time: 1.062") != null);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "    second read:\n  blob.slice  time: 1.010") != null);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "10.620 10.621 10.622 10.623 10.624 10.625 10.626") != null);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "10.100 10.101 10.102 10.103 10.104 10.105 10.106") != null);
    try testing.expect(std.mem.indexOf(u8, cleared.text, "TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart; a row on two levels both sides reached is read level against level, rule (a) - [ruling tools2-6])\n  none\n") != null);
    try testing.expect(std.mem.endsWith(u8, cleared.text, "VERDICT: within the bar on time and instructions; MEMORY NOT JUDGED (no memory pass)\n"));
    try testing.expect(std.mem.indexOf(u8, tableLine(cleared.text, "blob.slice"), " 1.062s*") != null);

    // Over in both reads: the row stays in the over section, the verdict
    // is over.
    const again = try flatPass(a, "blob.slice", 10.55, 10, 7);
    const over = try costText(a, &first, &again);
    try testing.expect(over.summary.failed());
    try testing.expectEqual(@as(usize, 1), over.summary.time_over);
    try testing.expectEqual(@as(usize, 0), over.summary.time_cleared_second);
    try testing.expect(std.mem.indexOf(u8, over.text, "  blob.slice  time: first read 1.062, second read 1.055: OVER IN BOTH READS") != null);
    try testing.expect(std.mem.indexOf(u8, over.text, "level against level, rule (a) - [ruling tools2-6])\n  blob.slice  time: 1.062 (tip") != null);
    try testing.expect(std.mem.endsWith(u8, over.text, "VERDICT: OVER THE BAR on time and instructions; MEMORY NOT JUDGED (no memory pass)\n"));

    // A second pass with no reading of the row: the first read stands.
    const other = try flatPass(a, "blob.other", 10, 10, 7);
    const none = try costText(a, &first, &other);
    try testing.expect(none.summary.failed());
    try testing.expect(std.mem.indexOf(u8, none.text, "second read none: OVER, NO SECOND READ OF THIS ROW") != null);

    // No second pass at all: the report of an older window - no section, no
    // second-read line, the row over.
    var plain: Io.Writer.Allocating = .init(a);
    const s = try write(&plain.writer, a, &first, null, .{});
    try testing.expect(s.failed());
    try testing.expect(std.mem.indexOf(u8, plain.written(), "READ A SECOND TIME") == null);
    try testing.expect(std.mem.indexOf(u8, plain.written(), "SECOND READ:") == null);
    try testing.expect(std.mem.indexOf(u8, plain.written(), ", s = a time") == null);
}

test "near bar: a row over by more than 1.065 is not given a second read, whatever the second pass says; memory rows are never read twice" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const ms: [7]f64 = @splat(10);
    const base2 = [_]f64{ 2750, 2751, 2752, 2753, 4000, 4001, 4002 };
    var tip2: [7]f64 = undefined;
    for (base2, &tip2) |b, *t| t.* = b * 1.08;
    // Two shared levels, 1.08 on both: over level against level.
    const first = try levelPass(a, "blob.slice", &tip2, &base2, &ms, &ms);
    const calm = try levelPass(a, "blob.slice", &base2, &base2, &ms, &ms);
    const r = try costText(a, &first, &calm);
    try testing.expect(r.summary.failed());
    try testing.expectEqual(@as(usize, 1), r.summary.instructions_over);
    try testing.expectEqual(@as(usize, 0), r.summary.time_cleared_second + r.summary.instructions_cleared_second);
    try testing.expect(std.mem.indexOf(u8, r.text, "first read 1.08") == null);

    // A memory figure over the bar (110 MB against 100 MB) stays NOT
    // CLEARED with a second pass beside it.
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..3) |i| {
        try records.append(a, try testRecord(a, .crane, "t", "blob.slice", @intCast(i), 10, 1000, 110 * mib, 120 * mib, null));
        try records.append(a, try testRecord(a, .crane_base, "b", "blob.slice", @intCast(i), 10, 1000, 100 * mib, 110 * mib, null));
    }
    const memory = try passOf(a, records.items);
    var out: Io.Writer.Allocating = .init(a);
    const summary = try write(&out.writer, a, &calm, &memory, .{ .second = &calm, .second_name = "second" });
    try testing.expect(summary.failed());
    try testing.expectEqual(@as(usize, 2), summary.memory_not_cleared); // steady and peak
    try testing.expectEqual(@as(usize, 0), summary.time_cleared_second + summary.instructions_cleared_second);
}

// ---------------------------------------------------------------------------
// The instruction verdict (lane linperf1).

/// Two rows: dom.time-only (time 20% up with the sides apart, instructions
/// even) and dom.instr-only (instructions 10% up with the sides apart, time
/// even), seven launches a side.
fn instructionVerdictPass(a: Allocator, with_time_row: bool, with_instr_row: bool) !Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..7) |i| {
        const run: u32 = @intCast(i);
        const jitter = @as(f64, @floatFromInt(i)) * 0.01;
        if (with_time_row) {
            try records.append(a, try testRecord(a, .crane, "tip1", "dom.time-only", run, 12.0, 1_000_000 + i, 100 * mib, 110 * mib, null));
            try records.append(a, try testRecord(a, .crane_base, "base1", "dom.time-only", run, 10.0, 1_000_000 + i, 100 * mib, 110 * mib, null));
        }
        if (with_instr_row) {
            try records.append(a, try testRecord(a, .crane, "tip1", "dom.instr-only", run, 10.0 + jitter, 1_100_000 + i, 100 * mib, 110 * mib, null));
            try records.append(a, try testRecord(a, .crane_base, "base1", "dom.instr-only", run, 10.0 + jitter, 1_000_000 + i, 100 * mib, 110 * mib, null));
        }
    }
    return passOf(a, records.items);
}

test "an instruction verdict: a time row over the bar is reported in a section of its own and never fails the verdict; an instruction row over the bar does" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const time_only = try instructionVerdictPass(a, true, false);
    var out: Io.Writer.Allocating = .init(a);
    const s1 = try write(&out.writer, a, &time_only, null, .{ .judge_time = false });
    const text = out.written();
    try testing.expect(!s1.failed());
    try testing.expectEqual(@as(usize, 0), s1.time_over);
    try testing.expectEqual(@as(usize, 1), s1.time_reported);
    try testing.expect(std.mem.indexOf(u8, text, "  judged: instructions; time is reported, never judged (an instruction verdict)\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "TIME AND INSTRUCTIONS OVER THE BAR (default pass") != null);
    try testing.expect(std.mem.indexOf(u8, text, "TIME ABOVE THE BAR, REPORTED - NOT JUDGED (an instruction verdict: a job's time on a shared host)\n  dom.time-only  time: 1.200") != null);
    // merge_gate reads the over section's rows: the time row is not one.
    const over_section = text[std.mem.indexOf(u8, text, "TIME AND INSTRUCTIONS OVER THE BAR").?..];
    try testing.expect(std.mem.startsWith(u8, over_section[std.mem.indexOfScalar(u8, over_section, '\n').? + 1 ..], "  none\n"));
    try testing.expect(std.mem.indexOf(u8, tableLine(text, "dom.time-only"), " 1.200i") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: within the bar on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)\n"));
    // Judged in full, the same pass is over on time.
    var full: Io.Writer.Allocating = .init(a);
    const s2 = try write(&full.writer, a, &time_only, null, .{});
    try testing.expect(s2.failed());
    try testing.expectEqual(@as(usize, 1), s2.time_over);
    // An instruction row over the bar fails an instruction verdict.
    const instr_only = try instructionVerdictPass(a, false, true);
    var out3: Io.Writer.Allocating = .init(a);
    const s3 = try write(&out3.writer, a, &instr_only, null, .{ .judge_time = false });
    try testing.expect(s3.failed());
    try testing.expectEqual(@as(usize, 1), s3.instructions_over);
    try testing.expect(std.mem.indexOf(u8, out3.written(), "  dom.instr-only  instructions: 1.100") != null);
    try testing.expect(std.mem.endsWith(u8, out3.written(), "VERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)\n"));
}

test "an instruction verdict's near-bar rows are its instruction rows alone; a full verdict's are both" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..7) |i| {
        const run: u32 = @intCast(i);
        const jitter = @as(f64, @floatFromInt(i)) * 0.001;
        // Time 1.04 and instructions 1.04, each with the sides apart.
        try records.append(a, try testRecord(a, .crane, "tip1", "dom.a", run, 10.4 + jitter, 1_040_000 + i, 100 * mib, 110 * mib, null));
        try records.append(a, try testRecord(a, .crane_base, "base1", "dom.a", run, 10.0 + jitter, 1_000_000 + i, 100 * mib, 110 * mib, null));
    }
    const pass = try passOf(a, records.items);
    const both = try nearBarRowsFor(a, &pass, default_bar, true);
    try testing.expectEqual(@as(usize, 2), both.len);
    const instr = try nearBarRowsFor(a, &pass, default_bar, false);
    try testing.expectEqual(@as(usize, 1), instr.len);
    try testing.expectEqual(Measure.instructions, instr[0].measure);
}

test "the spread: the mean and median of |tip / base - 1| over the headline's rows, an A/A's reading, printed by cost" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    // Three rows: instructions 1.00, 1.01 and 0.97 tip / base.
    const tips = [_]u64{ 1_000_000, 1_010_000, 970_000 };
    const names = [_][]const u8{ "dom.a", "dom.b", "dom.c" };
    for (names, tips) |name, t| for (0..3) |i| {
        try records.append(a, try testRecord(a, .crane, "tip1", name, @intCast(i), 10, t, 100 * mib, 110 * mib, null));
        try records.append(a, try testRecord(a, .crane_base, "base1", name, @intCast(i), 10, 1_000_000, 100 * mib, 110 * mib, null));
    };
    const pass = try passOf(a, records.items);
    const sp = try spreadOf(a, &pass, .instructions);
    try testing.expectEqual(@as(usize, 3), sp.n);
    try testing.expectApproxEqAbs(@as(f64, 0.04 / 3.0), sp.mean.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.01), sp.median.?, 1e-9);
    var out: Io.Writer.Allocating = .init(a);
    _ = try write(&out.writer, a, &pass, null, .{});
    try testing.expect(std.mem.indexOf(u8, out.written(), "SPREAD (mean / median |tip / base - 1| over the headline's rows): default pass time 0.0000 / 0.0000 (n=3), instructions 0.0133 / 0.0100 (n=3)") != null);
    // A memory pass alone: its figures, with no default pass's before them.
    var memory_only: Io.Writer.Allocating = .init(a);
    _ = try write(&memory_only.writer, a, &pass, &pass, .{ .memory_only = true });
    try testing.expect(std.mem.indexOf(u8, memory_only.written(), "SPREAD (mean / median |tip / base - 1| over the headline's rows): memory pass steady 0.0000 / 0.0000 (n=3), peak 0.0000 / 0.0000 (n=3), collected not measured\n") != null);
}

// ---------------------------------------------------------------------------
// GitHub #443 (lane build443, [rulings build443-3, -4]): a two-level
// instruction row whose sides land on separate levels. Evidence only: the row
// stays OVER, labelled by where its levels' gap was spent.

fn passFromJournal(a: Allocator, text: []const u8) !Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.trim(u8, line, " \r\n").len == 0) continue;
        try records.append(a, try journal.parseLine(a, line));
    }
    return passOf(a, records.items);
}

test "separate levels with the GC placement signature: build435's W_old (one console against itself) stays OVER, labelled with the off-main share, the counts and the one-coin chance" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const pass = try passFromJournal(a, @embedFile("testdata/gc-placement-wold-adopted-array-construct.jsonl"));
    const row = pass.row("style.adopted-array-construct").?;
    const r = (try reading(a, row, .instructions)).?;
    // The sides share no level: 7 high against 7 low.
    try testing.expect(!r.levels.?.shared());
    const sig = (try gcPlacement(a, row, r.levels.?)).?;
    try testing.expect(sig.signature);
    // About 850 M of the ~1070 M gap is off the main thread.
    try testing.expect(sig.off_main_share > 0.7 and sig.off_main_share < 0.95);
    var out: Io.Writer.Allocating = .init(a);
    const s = try write(&out.writer, a, &pass, null, .{ .judge_time = false });
    const text = out.written();
    // Evidence only: still over, still failing the verdict.
    try testing.expect(s.failed());
    try testing.expectEqual(@as(usize, 1), s.instructions_over);
    try testing.expect(std.mem.indexOf(u8, text, "  style.adopted-array-construct  instructions: 1.466") != null);
    try testing.expect(std.mem.indexOf(u8, text, "      OVER - SEPARATE LEVELS WITH THE GC PLACEMENT SIGNATURE: ") != null);
    try testing.expect(std.mem.indexOf(u8, text, "of the levels' gap is off the main thread") != null);
    try testing.expect(std.mem.indexOf(u8, text, "tip 0 low / 7 high, base 7 low / 0 high") != null);
    try testing.expect(std.mem.indexOf(u8, text, "the chance of these shares from one coin 0.001") != null);
    try testing.expect(std.mem.indexOf(u8, text, "testing-a-bimodal-instruction-row-is-a-gc-landing-in-the-timed-loop.md") != null);
    try testing.expect(std.mem.endsWith(u8, text, "VERDICT: OVER THE BAR on instructions; TIME REPORTED, NOT JUDGED; MEMORY NOT JUDGED (no memory pass)\n"));
}

test "separate levels WITHOUT the signature: a main-thread gap (load119's atomic-insert launches, the tip's high against the base's low) stays plain OVER - SEPARATE LEVELS" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const pass = try passFromJournal(a, @embedFile("testdata/split-main-thread-atomic-insert.jsonl"));
    const row = pass.row("style.geometry-read-atomic-insert").?;
    const r = (try reading(a, row, .instructions)).?;
    try testing.expect(!r.levels.?.shared());
    const sig = (try gcPlacement(a, row, r.levels.?)).?;
    try testing.expect(!sig.signature);
    try testing.expect(sig.off_main_share < 0.05);
    var out: Io.Writer.Allocating = .init(a);
    const s = try write(&out.writer, a, &pass, null, .{ .judge_time = false });
    const text = out.written();
    try testing.expect(s.failed());
    try testing.expect(std.mem.indexOf(u8, text, "      OVER - SEPARATE LEVELS: ") != null);
    try testing.expect(std.mem.indexOf(u8, text, "GC PLACEMENT SIGNATURE") == null);
    try testing.expect(std.mem.indexOf(u8, text, "tip 0 low / 4 high, base 4 low / 0 high") != null);
}

test "separate levels: no main-thread counter (a Mac record, an older journal) says nothing of placement, and a shared-level row is never labelled" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // The W_old records with their counters dropped.
    const text = @embedFile("testdata/gc-placement-wold-adopted-array-construct.jsonl");
    var records: std.ArrayList(journal.Record) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.trim(u8, line, " \r\n").len == 0) continue;
        var rec = try journal.parseLine(a, line);
        rec.counters = &.{};
        try records.append(a, rec);
    }
    const pass = try passOf(a, records.items);
    const row = pass.row("style.adopted-array-construct").?;
    const r = (try reading(a, row, .instructions)).?;
    try testing.expectEqual(@as(?GcPlacement, null), try gcPlacement(a, row, r.levels.?));
    var out: Io.Writer.Allocating = .init(a);
    _ = try write(&out.writer, a, &pass, null, .{ .judge_time = false });
    try testing.expect(std.mem.indexOf(u8, out.written(), "SEPARATE LEVELS") == null);
}
