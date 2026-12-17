//! /performance/: the report of every perf round, written as finished HTML
//! from the journals (the results-site rules: the content is in the HTML;
//! no script is needed to read it). Published beside the WPT site on
//! gh-pages, under performance/, with the WPT site's stylesheet.
//!
//! What the page shows, from the journals alone:
//!   - the headline: this round's Crane against each browser, time and
//!     memory, as the geometric mean over the workloads both ran of Crane's
//!     figure as a percentage of the browser's (lower is better for Crane).
//!     Crane is its release build, ReleaseSafe (journal `crane`);
//!   - Crane ReleaseFast (journal `crane_fast`), where a round has it: the
//!     same comparison of the ReleaseFast build against the ReleaseSafe one
//!     and each browser, below the headline, and its own column in the
//!     round's tables (the user, 2026-11-05: an extra column, the headline
//!     stays ReleaseSafe);
//!   - a Crane-only window's comparison (`crane` against `crane_base`, lane
//!     perf2), where a round has a base: per workload, time and memory,
//!     with noise bands and two geometric means;
//!   - a Crane-only round (the user, 2026-11-06: re-measuring runs only
//!     Crane): each browser's rows are its latest earlier round's
//!     (`Model.standing`), and the drift control (`crane_control`, the binary
//!     that round measured as Crane) shows the host did not move; where the
//!     round has a base of the control's commit for the fixed CPU target,
//!     what the target alone did (`targetAlone`);
//!   - the progress (from the second round on): Crane over time - its own
//!     time and memory per measurement round as a share of its first round's,
//!     one line each - and the gap to the browsers, a table of Crane's figure
//!     as a multiple of each browser's per round (the user, 2026-11-07);
//!   - Crane round by round: each workload's figures per measurement round,
//!     its change since the first and its trend;
//!   - the engines: each one's version, build and launch flags;
//!   - this round, workload by workload: each engine's median time and
//!     memory, and Crane's ratio to each browser;
//!   - the history: each workload's figures round by round, a browser's by
//!     version (an updated browser is a new data point);
//!   - the Crane-only rows (gc_bench), round by round;
//!   - memory per element (the user, 2026-11-07: "can we get our nodes
//!     even smaller?", and "yes" to a fair comparison with the browsers):
//!     what one kept node costs each engine - the retained pages' rows
//!     (`retained`, tests/perf/elements.json), kept out of every other
//!     section, so the headline, the round tables and the progress are the
//!     suite's alone (`elementTable`);
//!   - Open Graph and Twitter summary_large_image metadata with the
//!     headline, and the 1200x630 card (card.zig).
//!
//! Medians, not means (a page's samples and a run's launches both have
//! outliers): a run's figure is the median of its samples; a cell's, the
//! median of its runs' figures, with the runs' spread (relative MAD).
//!
//! A memory row whose runs read in two levels (`Levels`: two tight groups of
//! launches, as macOS's allocator makes of a workload that frees about one
//! reclaim ring's worth) keeps the median of all its runs as its figure and
//! shows both levels with their counts beside it; two Crane builds are
//! compared on such a row level against level (`steadyRatio`, `peakRatio`)
//! where one is checked against the other - a tip against its base, a drift
//! control against the round it repeats - so a median that changed level
//! reads no change. Every published ratio stays the medians'.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const html = @import("site_html");
const journal = @import("journal.zig");
const stats = @import("stats.zig");
const card = @import("card.zig");
const chart = @import("chart.zig");

const W = *Io.Writer;
const Error = Io.Writer.Error;
const EngineName = journal.EngineName;

pub const browsers = [_]EngineName{ .chrome, .firefox, .safari, .lightpanda, .ladybird };

/// One (round, engine, version, workload): every run's records, summarised.
pub const Cell = struct {
    round: u32,
    engine: EngineName,
    version: []const u8,
    workload: []const u8,
    page: []const u8,
    kind: journal.Kind,
    runs: u32 = 0,
    ok: u32 = 0,
    /// A failure's status and message (the last one seen), for a cell with
    /// no ok run.
    failure: ?journal.Status = null,
    message: ?[]const u8 = null,
    ops: u64 = 0,
    /// Median over runs of each run's median sample, ms.
    time_ms: ?f64 = null,
    /// Relative MAD of the runs' medians.
    spread: ?f64 = null,
    cpu_ms: ?f64 = null,
    instructions: ?u64 = null,
    /// The clock the workload ran at, GHz: the median over runs of each
    /// run's cycles over its CPU time between the marks, where the host
    /// counts cycles (journal `cycles`; none on Linux) - a time that moved
    /// with the clock, not with the code, shows here (GitHub #76).
    clock_ghz: ?f64 = null,
    /// The warm-up floor its runs were held to (journal `Warmup`): at least
    /// `warmup_min_runs` runs for at least `warmup_min_ms`; null for rows
    /// written before the floor was recorded.
    warmup_min_runs: ?u32 = null,
    warmup_min_ms: ?f64 = null,
    /// Median over runs of the footprint at the end (bytes).
    footprint: ?u64 = null,
    /// ... once the workload was over and the page idle (steady), when read.
    settled: ?u64 = null,
    peak: ?u64 = null,
    /// chain and instances: bytes per step or per instance (median slope).
    growth: ?f64 = null,
    /// chain: the footprint the chain levels off at - each run's median
    /// over the second half of its steps, the median over runs (bytes) -
    /// and the slope over that second half, bytes per page: what is still
    /// kept for each page once collections keep up (median over runs). Null
    /// for a record without its series.
    plateau: ?u64 = null,
    late_growth: ?f64 = null,
    /// gc_bench rows: their counters (median over runs), by name.
    counters: []const journal.Counter = &.{},
    /// retained rows: each ok run's footprint after its objects less its
    /// footprint before them (bytes; it can be negative), and the same for
    /// the JS heap where the engine reports it.
    run_deltas: []const f64 = &.{},
    run_js_deltas: []const f64 = &.{},
    /// retained rows: how many ok runs read both footprints after a
    /// collection the page asked for (`forced_gc`), and their idle time.
    forced_gc_runs: u32 = 0,
    settle_ms: ?f64 = null,
    /// The two levels the runs' steady footprints read in, where they form
    /// two tight groups (`levelsOf`); null for a row with one level, and for
    /// a row whose memory figure is not a footprint (`readsFootprint`).
    levels: ?Levels = null,
    /// The same for the runs' peaks.
    peak_levels: ?Levels = null,
    /// The newest record's time: which version of an engine is current.
    latest_time: []const u8 = "",
    engine_info: journal.Engine,
    host: journal.Host,
    /// Each ok run's own figure, in its order: the median sample (ms), the
    /// instructions per operation (`instructionFigure`'s unit), the steady
    /// footprint (the end's where no steady one was read) and the peak - what
    /// a ratio's range and a noisy row are read from (`rangeOf`; the Linux
    /// series, docs/performance.md).
    run_time_ms: []const f64 = &.{},
    run_instr: []const f64 = &.{},
    run_steady: []const u64 = &.{},
    run_peak: []const u64 = &.{},
    /// The median over runs of the instructions per operation: a timed row's
    /// instructions between its marks over its samples' operations; a
    /// chain's, a start-up's or a gc_bench row's whole count.
    instr_per_op: ?f64 = null,
    /// The median over runs of the processes the engine's set held at the
    /// workload's last mark.
    processes: ?u32 = null,

    /// Time per operation, microseconds (timed rows).
    pub fn perOpUs(c: Cell) ?f64 {
        const t = c.time_ms orelse return null;
        if (c.kind != .timed or c.ops == 0) return t * 1000.0;
        return t * 1000.0 / @as(f64, @floatFromInt(c.ops));
    }

    /// The figure compared for time: per op for a timed row, per sample
    /// otherwise.
    pub fn timeFigure(c: Cell) ?f64 {
        if (c.ok == 0) return null;
        return switch (c.kind) {
            .timed => c.perOpUs(),
            .chain, .startup, .gc_bench => c.time_ms,
            .idle, .instances, .retained => null,
        };
    }

    /// The figure compared for memory: growth per instance for the
    /// instances row, the level a page chain's footprint reaches for
    /// memory.page-growth, the footprint otherwise.
    ///
    /// memory.page-growth compared the slope over all 30 steps until lane
    /// perf2 batch 7: a footprint that rises while nothing is collected and
    /// then levels off reads a LATER knee as more growth, so a tip below its
    /// base at every step read 1.175 of it (b6's pair). Every round is read
    /// this way, from its journals' series.
    pub fn memoryFigure(c: Cell) ?f64 {
        if (c.ok == 0) return null;
        if (std.mem.eql(u8, c.workload, "memory.page-growth")) {
            const level = c.plateau orelse return null;
            return @floatFromInt(level);
        }
        if (c.kind == .instances) {
            const g = c.growth orelse return null;
            return if (g > 0) g else null;
        }
        if (c.kind == .startup) return null;
        // Steady where it was read (after the workload and the settle time),
        // else at the workload's end.
        const f = c.settled orelse c.footprint orelse return null;
        return @floatFromInt(f);
    }

    /// The most the process set used during the workload.
    pub fn peakFigure(c: Cell) ?f64 {
        if (c.ok == 0 or c.kind == .startup) return null;
        const p = c.peak orelse return null;
        return @floatFromInt(p);
    }

    /// The figure compared for instructions (the Linux series' first
    /// measure): per operation for a timed row, the whole count for a chain,
    /// a start-up or a gc_bench row; null where the host counted none.
    pub fn instructionFigure(c: Cell) ?f64 {
        if (c.ok == 0) return null;
        return switch (c.kind) {
            .timed, .chain, .startup, .gc_bench => c.instr_per_op,
            .idle, .instances, .retained => null,
        };
    }
};

/// A Cell's four figures the Linux series reads per row.
pub const Figure = enum { instructions, time, steady, peak };

/// A figure of `c` (`Cell.instructionFigure`, `timeFigure`, `memoryFigure`, `peakFigure`).
pub fn figureOf4(c: *const Cell, f: Figure) ?f64 {
    return switch (f) {
        .instructions => c.instructionFigure(),
        .time => c.timeFigure(),
        .steady => c.memoryFigure(),
        .peak => c.peakFigure(),
    };
}

/// A row is noisy when its runs' range is more than this share of its
/// median (the Linux series: a browser's tail is its own engine's - lesson
/// testing-instruction-counts-carry-between-hosts-time-does-not.md).
pub const noisy_spread = 0.10;

/// The range of a figure over a cell's runs, in the figure's own unit.
pub const Range = struct {
    lo: f64,
    hi: f64,
    median: f64,

    pub fn spread(r: Range) f64 {
        return if (r.median > 0) (r.hi - r.lo) / r.median else 0;
    }

    pub fn noisy(r: Range) bool {
        return r.spread() > noisy_spread;
    }
};

/// The range of `f` over `c`'s runs; null where the figure is not a run's
/// own (a page chain's level, an instances row's slope) or there is none.
pub fn rangeOf(c: *const Cell, f: Figure) ?Range {
    const median = figureOf4(c, f) orelse return null;
    var lo: f64 = std.math.inf(f64);
    var hi: f64 = -std.math.inf(f64);
    var any = false;
    switch (f) {
        .instructions => for (c.run_instr) |v| {
            lo = @min(lo, v);
            hi = @max(hi, v);
            any = true;
        },
        .time => {
            // The figure's own unit (`Cell.timeFigure`): a timed row's per
            // operation, in us (`Cell.perOpUs`); the sample's, in ms, otherwise.
            for (c.run_time_ms) |ms| {
                const v = if (c.kind != .timed) ms else if (c.ops == 0) ms * 1000.0 else ms * 1000.0 / @as(f64, @floatFromInt(c.ops));
                lo = @min(lo, v);
                hi = @max(hi, v);
                any = true;
            }
        },
        .steady, .peak => {
            // A page chain's level and an instances row's slope are no run's own figure.
            if (std.mem.eql(u8, c.workload, "memory.page-growth") or c.kind == .instances) return null;
            for (if (f == .steady) c.run_steady else c.run_peak) |b| {
                const v: f64 = @floatFromInt(b);
                lo = @min(lo, v);
                hi = @max(hi, v);
                any = true;
            }
        },
    }
    if (!any) return null;
    return .{ .lo = lo, .hi = hi, .median = median };
}

/// A row whose launches read in two levels (lane mem1, 2026-11-15; the
/// user: print both levels with their counts, and compare two sides level
/// against level). On macOS the system allocator gives freed pages back only
/// when its deferred-reclamation ring fills, so a workload whose frees end
/// near the ring's size reads in one of two footprints, launch by launch,
/// with the same bytes allocated (dom.event-ctor and the four rows after it:
/// 143.5 MB in 3 launches of 10, 162.5 MB in 7; docs/lessons/
/// debugging-two-memory-modes-with-equal-allocations-are-a-reclaim-ring-at-its-threshold.md).
/// The median of such runs is one level or the other by the launches'
/// luck, and a ratio of two such medians reads +-13% for no change.
pub const Levels = struct {
    /// Each level: the median of its group's runs (bytes), and how many.
    low: u64,
    low_runs: u32,
    high: u64,
    high_runs: u32,
};

/// Two groups are two levels only when the gap between them is at least
/// this share of the lower one: 3%, the cost bar a flipping median would
/// otherwise break. Closer groups are one level with its spread.
pub const level_gap = 0.03;
/// ... and when each group is tight: its own range at most a quarter of the
/// gap between the groups.
pub const level_tightness = 4;
/// ... and when each group has at least two runs: one run apart is an
/// outlier, which the median already ignores.
pub const level_min_runs = 2;

/// The two levels of `values` (a row's steady footprint in each of its ok
/// runs), or null when they are one level: split at the widest gap between
/// neighbours of the sorted values, then held to `level_gap`,
/// `level_tightness` and `level_min_runs`. Three or more groups are not two
/// levels (the group that holds two of them is not tight).
pub fn levelsOf(gpa: Allocator, values: []const u64) Allocator.Error!?Levels {
    if (values.len < 2 * level_min_runs) return null;
    const sorted = try gpa.dupe(u64, values);
    defer gpa.free(sorted);
    std.mem.sort(u64, sorted, {}, std.sort.asc(u64));
    if (sorted[0] == 0) return null;
    // The widest gap between neighbours; the first of equals.
    var split: usize = 1;
    for (1..sorted.len) |i| {
        if (sorted[i] - sorted[i - 1] > sorted[split] - sorted[split - 1]) split = i;
    }
    const low = sorted[0..split];
    const high = sorted[split..];
    if (low.len < level_min_runs or high.len < level_min_runs) return null;
    const gap = high[0] - low[low.len - 1];
    const low_level = (try stats.medianU64(gpa, low)).?;
    if (@as(f64, @floatFromInt(gap)) < level_gap * @as(f64, @floatFromInt(low_level))) return null;
    const widest = @max(low[low.len - 1] - low[0], high[high.len - 1] - high[0]);
    if (widest * level_tightness > gap) return null;
    return .{
        .low = low_level,
        .low_runs = @intCast(low.len),
        .high = (try stats.medianU64(gpa, high)).?,
        .high_runs = @intCast(high.len),
    };
}

pub const Model = struct {
    cells: []Cell,
    rounds: []u32,
    latest_round: u32,
    /// The retained pages' cells (memory per element), apart from `cells`:
    /// no headline, table, progress or drift reads them (`elementTable`).
    retained: []Cell = &.{},

    /// The cell of `engine` for `workload` in `round`, at the engine's newest
    /// version there.
    pub fn current(m: *const Model, round: u32, engine: EngineName, workload: []const u8) ?*const Cell {
        var best: ?*const Cell = null;
        for (m.cells) |*c| {
            if (c.round != round or c.engine != engine or !std.mem.eql(u8, c.workload, workload)) continue;
            if (best == null or std.mem.order(u8, c.latest_time, best.?.latest_time) == .gt) best = c;
        }
        return best;
    }

    /// The round whose rows of `engine` stand for `round`: `round` itself
    /// when the engine ran in it; for a browser that did not, the latest
    /// earlier round it ran in (the user, 2026-11-06: re-measuring runs ONLY
    /// Crane, and a browser keeps its last rows until it updates). A Crane
    /// build's rows never stand for a later round: each is measured in its
    /// own, or is absent from it.
    pub fn standing(m: *const Model, round: u32, engine: EngineName) ?u32 {
        var best: ?u32 = null;
        for (m.cells) |c| {
            if (c.engine != engine or c.round > round) continue;
            if (c.round == round) return round;
            if (engine.isCrane()) continue;
            if (best == null or c.round > best.?) best = c.round;
        }
        return best;
    }

    /// `engine`'s cell for `workload` as it stands in `round` (`standing`).
    pub fn rowsFor(m: *const Model, round: u32, engine: EngineName, workload: []const u8) ?*const Cell {
        return m.current(m.standing(round, engine) orelse return null, engine, workload);
    }

    /// The workloads of `round`, in their first appearance's order.
    pub fn workloads(m: *const Model, arena: Allocator, round: u32) ![]const []const u8 {
        var out: std.ArrayList([]const u8) = .empty;
        for (m.cells) |c| {
            if (c.round != round) continue;
            const seen = for (out.items) |w| {
                if (std.mem.eql(u8, w, c.workload)) break true;
            } else false;
            if (!seen) try out.append(arena, c.workload);
        }
        return out.items;
    }
};

fn eqlCellKey(c: Cell, r: journal.Record) bool {
    return c.round == r.round and c.engine == r.engine.name and std.mem.eql(u8, c.version, r.engine.version) and std.mem.eql(u8, c.workload, r.workload);
}

/// The model of `records` (all rounds). A retained row (memory per element)
/// goes to `Model.retained`, never to `cells`: its figure is not a
/// workload's, and its rows never make or move a round of the suite.
pub fn build(arena: Allocator, records: []const journal.Record) !Model {
    var suite_records: std.ArrayList(journal.Record) = .empty;
    var retained_records: std.ArrayList(journal.Record) = .empty;
    for (records) |r| try (if (r.kind == .retained) &retained_records else &suite_records).append(arena, r);
    const cells = try cellsOf(arena, suite_records.items);
    var rounds: std.ArrayList(u32) = .empty;
    for (cells) |c| if (std.mem.indexOfScalar(u32, rounds.items, c.round) == null) try rounds.append(arena, c.round);
    std.mem.sort(u32, rounds.items, {}, std.sort.asc(u32));
    return .{
        .cells = cells,
        .rounds = rounds.items,
        .latest_round = if (rounds.items.len > 0) rounds.items[rounds.items.len - 1] else 0,
        .retained = try cellsOf(arena, retained_records.items),
    };
}

/// `records` grouped into cells - one per (round, engine, version,
/// workload) - each summarised.
fn cellsOf(arena: Allocator, records: []const journal.Record) ![]Cell {
    var cells: std.ArrayList(Cell) = .empty;
    var groups: std.ArrayList(std.ArrayList(journal.Record)) = .empty;
    for (records) |r| {
        const i = for (cells.items, 0..) |c, i| {
            if (eqlCellKey(c, r)) break i;
        } else blk: {
            try cells.append(arena, .{
                .round = r.round,
                .engine = r.engine.name,
                .version = r.engine.version,
                .workload = r.workload,
                .page = r.page,
                .kind = r.kind,
                .engine_info = r.engine,
                .host = r.host,
            });
            try groups.append(arena, .empty);
            break :blk cells.items.len - 1;
        };
        try groups.items[i].append(arena, r);
    }
    for (cells.items, groups.items) |*c, g| try summarise(arena, c, g.items);
    return cells.items;
}

fn summarise(arena: Allocator, c: *Cell, runs: []const journal.Record) !void {
    var times: std.ArrayList(f64) = .empty;
    var cpus: std.ArrayList(f64) = .empty;
    var ins: std.ArrayList(u64) = .empty;
    var clocks: std.ArrayList(f64) = .empty;
    var foot: std.ArrayList(u64) = .empty;
    var settled: std.ArrayList(u64) = .empty;
    var peak: std.ArrayList(u64) = .empty;
    var growth: std.ArrayList(f64) = .empty;
    var plateaus: std.ArrayList(u64) = .empty;
    var late_growth: std.ArrayList(f64) = .empty;
    var counter_names: std.ArrayList([]const u8) = .empty;
    var deltas: std.ArrayList(f64) = .empty;
    var js_deltas: std.ArrayList(f64) = .empty;
    var run_time: std.ArrayList(f64) = .empty;
    var run_instr: std.ArrayList(f64) = .empty;
    var run_steady: std.ArrayList(u64) = .empty;
    var run_peak: std.ArrayList(u64) = .empty;
    var procs: std.ArrayList(u64) = .empty;
    for (runs) |r| {
        c.runs += 1;
        if (std.mem.order(u8, r.time, c.latest_time) == .gt) {
            c.latest_time = r.time;
            c.engine_info = r.engine;
            c.host = r.host;
        }
        if (r.status != .ok) {
            c.failure = r.status;
            c.message = r.message;
            continue;
        }
        c.ok += 1;
        c.ops = r.ops;
        if (try stats.median(arena, r.wall_ms)) |m| {
            try times.append(arena, m);
            try run_time.append(arena, m);
        }
        if (r.cpu_ms) |v| try cpus.append(arena, v);
        if (r.instructions) |v| {
            try ins.append(arena, v);
            // Per operation for a timed row: its marks hold every sample.
            const per: f64 = if (r.kind == .timed and r.ops > 0 and r.wall_ms.len > 0)
                @as(f64, @floatFromInt(v)) / (@as(f64, @floatFromInt(r.ops)) * @as(f64, @floatFromInt(r.wall_ms.len)))
            else
                @floatFromInt(v);
            try run_instr.append(arena, per);
        }
        // The clock: cycles over CPU time, where the host counts cycles.
        if (r.cycles) |cyc| if (r.cpu_ms) |cpu| if (cpu > 0) try clocks.append(arena, @as(f64, @floatFromInt(cyc)) / (cpu * 1e6));
        if (r.warmup) |wu| {
            c.warmup_min_runs = wu.min_runs;
            c.warmup_min_ms = wu.min_ms;
        }
        if (r.memory) |m| {
            try foot.append(arena, m.footprint_end);
            if (m.footprint_settled) |v| try settled.append(arena, v);
            try peak.append(arena, m.footprint_peak);
            try run_steady.append(arena, m.footprint_settled orelse m.footprint_end);
            try run_peak.append(arena, m.footprint_peak);
            try procs.append(arena, m.processes);
        }
        if (stats.slope(r.series)) |s| try growth.append(arena, s);
        if (r.kind == .chain and r.series.len >= 4) {
            const second_half = r.series[r.series.len / 2 ..];
            if (try stats.medianU64(arena, second_half)) |level| try plateaus.append(arena, level);
            if (stats.slope(second_half)) |s| try late_growth.append(arena, s);
        }
        for (r.counters) |k| if (!containsStr(counter_names.items, k.name)) try counter_names.append(arena, k.name);
        if (r.kind == .retained) if (r.memory) |m| {
            try deltas.append(arena, @as(f64, @floatFromInt(m.footprint_end)) - @as(f64, @floatFromInt(m.footprint_start)));
            if (counterOf(r.counters, "js_heap_before")) |b| if (counterOf(r.counters, "js_heap_after")) |a| try js_deltas.append(arena, a - b);
            if ((counterOf(r.counters, "forced_gc") orelse 0) == 1) c.forced_gc_runs += 1;
            if (counterOf(r.counters, "settle_ms")) |v| c.settle_ms = v;
        };
    }
    c.run_deltas = deltas.items;
    c.run_js_deltas = js_deltas.items;
    c.run_time_ms = run_time.items;
    c.run_instr = run_instr.items;
    c.run_steady = run_steady.items;
    c.run_peak = run_peak.items;
    c.instr_per_op = try stats.median(arena, run_instr.items);
    if (try stats.medianU64(arena, procs.items)) |p| c.processes = @intCast(p);
    c.time_ms = try stats.median(arena, times.items);
    c.spread = try stats.relativeMad(arena, times.items);
    c.cpu_ms = try stats.median(arena, cpus.items);
    c.instructions = try stats.medianU64(arena, ins.items);
    c.clock_ghz = try stats.median(arena, clocks.items);
    c.footprint = try stats.medianU64(arena, foot.items);
    c.settled = try stats.medianU64(arena, settled.items);
    // The levels of the values the memory figure is the median of.
    if (readsFootprint(c)) c.levels = try levelsOf(arena, if (settled.items.len > 0) settled.items else foot.items);
    if (c.kind != .startup) c.peak_levels = try levelsOf(arena, peak.items);
    c.peak = try stats.medianU64(arena, peak.items);
    c.growth = try stats.median(arena, growth.items);
    c.plateau = try stats.medianU64(arena, plateaus.items);
    c.late_growth = try stats.median(arena, late_growth.items);
    var counters: std.ArrayList(journal.Counter) = .empty;
    for (counter_names.items) |name| {
        var vals: std.ArrayList(f64) = .empty;
        for (runs) |r| {
            if (r.status != .ok) continue;
            for (r.counters) |k| if (std.mem.eql(u8, k.name, name)) try vals.append(arena, k.value);
        }
        if (try stats.median(arena, vals.items)) |m| try counters.append(arena, .{ .name = name, .value = m });
    }
    c.counters = counters.items;
}

/// Whether `c`'s memory figure is a footprint - the steady one where it was
/// read, else the one at the workload's end (`Cell.memoryFigure`'s last
/// case) - and not a chain's plateau, an instances row's slope or nothing.
fn readsFootprint(c: *const Cell) bool {
    if (std.mem.eql(u8, c.workload, "memory.page-growth")) return false;
    return switch (c.kind) {
        .timed, .chain, .idle => true,
        .instances, .startup, .retained, .gc_bench => false,
    };
}

fn counterOf(counters: []const journal.Counter, name: []const u8) ?f64 {
    for (counters) |k| if (std.mem.eql(u8, k.name, name)) return k.value;
    return null;
}

fn containsStr(list: []const []const u8, s: []const u8) bool {
    for (list) |x| if (std.mem.eql(u8, x, s)) return true;
    return false;
}

/// Crane against one browser in one round: the geometric mean over the
/// workloads both ran of Crane's figure over the browser's.
pub const Versus = struct {
    browser: EngineName,
    version: ?[]const u8 = null,
    /// The round `browser`'s rows come from (`Model.standing`).
    round: ?u32 = null,
    time_ratio: ?f64 = null,
    time_n: usize = 0,
    memory_ratio: ?f64 = null,
    memory_n: usize = 0,
    /// Instructions and the peak (the Linux series reads both; a macOS
    /// round's page prints neither in its headline).
    instr_ratio: ?f64 = null,
    instr_n: usize = 0,
    peak_ratio: ?f64 = null,
    peak_n: usize = 0,
};

/// Whether a workload counts in the headline: start-up and the harness's own
/// floor are rows of their own, so the headline compares engine work, not
/// launchers or the harness (the integrator, 2026-11-05); a page's own
/// memory row sums its workloads' rows, which count already.
pub fn inHeadline(workload: []const u8) bool {
    for ([_][]const u8{ "startup.", "overhead.", "page." }) |group| if (std.mem.startsWith(u8, workload, group)) return false;
    return true;
}

/// The headline's comparison: Crane's release build (ReleaseSafe) against
/// `browser`.
pub fn versus(arena: Allocator, m: *const Model, round: u32, browser: EngineName) !Versus {
    return compare(arena, m, round, .crane, browser);
}

/// The headline workloads every browser with rows in `round` (`Model.standing`)
/// ran, and Crane too: one set for every browser's figures, so that a browser
/// that ran more workloads (or an engine's table that differs) cannot move its
/// percentage by set alone (audit I M3, 2026-11-28).
pub fn commonWorkloads(arena: Allocator, m: *const Model, round: u32) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (try m.workloads(arena, round)) |w| {
        if (!inHeadline(w)) continue;
        const c = m.rowsFor(round, .crane, w) orelse continue;
        if (c.kind == .gc_bench) continue;
        const all = for (browsers) |b| {
            if (m.standing(round, b) == null) continue; // not run in this report
            const r = m.rowsFor(round, b, w) orelse break false;
            if (r.kind == .gc_bench) break false;
        } else true;
        if (all) try out.append(arena, w);
    }
    return out.items;
}

/// `subject` against `other` in `round`: the geometric mean, over the
/// headline's workloads both ran, of `subject`'s figure over `other`'s
/// (`browser` and `version` name `other`).
pub fn compare(arena: Allocator, m: *const Model, round: u32, subject: EngineName, other: EngineName) !Versus {
    return compareOver(arena, m, round, subject, other, null);
}

/// `compare` restricted to `only` (workload names) when given.
pub fn compareOver(arena: Allocator, m: *const Model, round: u32, subject: EngineName, other: EngineName, only: ?[]const []const u8) !Versus {
    var v: Versus = .{ .browser = other, .round = m.standing(round, other) };
    var t: std.ArrayList(f64) = .empty;
    var mem: std.ArrayList(f64) = .empty;
    var ins: std.ArrayList(f64) = .empty;
    var pk: std.ArrayList(f64) = .empty;
    for (try m.workloads(arena, round)) |w| {
        if (!inHeadline(w)) continue;
        if (only) |set| if (!containsStr(set, w)) continue;
        const b = m.rowsFor(round, other, w) orelse continue;
        // gc_bench's rows are Crane-only, with a history of their own.
        if (b.kind == .gc_bench) continue;
        v.version = b.version;
        const c = m.rowsFor(round, subject, w) orelse continue;
        if (c.timeFigure()) |ct| if (b.timeFigure()) |bt| if (bt > 0) try t.append(arena, ct / bt);
        // The published figures' ratio, also between two Crane builds
        // (ReleaseFast, the progress since the first round): never by level.
        if (ratioOf(c.memoryFigure(), b.memoryFigure())) |r| try mem.append(arena, r);
        if (ratioOf(c.instructionFigure(), b.instructionFigure())) |r| try ins.append(arena, r);
        if (ratioOf(c.peakFigure(), b.peakFigure())) |r| try pk.append(arena, r);
    }
    v.time_ratio = stats.geometricMean(t.items);
    v.time_n = t.items.len;
    v.memory_ratio = stats.geometricMean(mem.items);
    v.memory_n = mem.items.len;
    v.instr_ratio = stats.geometricMean(ins.items);
    v.instr_n = ins.items.len;
    v.peak_ratio = stats.geometricMean(pk.items);
    v.peak_n = pk.items.len;
    return v;
}

/// Whether `round` has any row of `engine`.
pub fn hasEngine(m: *const Model, round: u32, engine: EngineName) bool {
    for (m.cells) |c| if (c.round == round and c.engine == engine) return true;
    return false;
}

/// A ratio as a whole percentage ("54"), for the card and the headline.
pub fn percent(ratio: f64) u64 {
    return @intFromFloat(@round(ratio * 100.0));
}

// ============================================================================
// Writing
// ============================================================================

/// The published site's URL, ending in '/' (the WPT site's, which this page
/// joins): `--site-url` replaces it.
pub const default_site_url = "https://crane-casa.github.io/crane/";

pub const Options = struct {
    /// The site's URL, ending in '/': og:url and og:image are absolute.
    site_url: []const u8 = default_site_url,
    /// How the page reaches the WPT site's stylesheet and fonts.
    assets: []const u8 = "../",
    /// The page's own path below `site_url` (canonical, og:url, og:image):
    /// the live page's, or the archived macOS series' (`performance/macos/`).
    page_path: []const u8 = "performance/",
    /// A re-measurement (`perf_bench report --control=<dir>`), when the
    /// round's rows of some engines come from a second window.
    remeasured: ?Remeasured = null,
};

/// Some engines' rows of a round come from a second window: the engines,
/// and the control - the second window's rows of an engine the round
/// already has (Crane ReleaseSafe), run alternating with them so that a
/// drift of the host between the windows shows (the integrator,
/// 2026-11-06). The control's rows never enter the round's cells.
pub const Remeasured = struct {
    engines: []const EngineName,
    control: *const Model,
    /// The engine both windows ran.
    engine: EngineName = .crane,
};

/// The control against the round, for one engine: per workload the
/// control's figure over the round's, and their geometric means.
pub const Drift = struct {
    engine: EngineName,
    time_ratio: ?f64 = null,
    time_n: usize = 0,
    memory_ratio: ?f64 = null,
    memory_n: usize = 0,
    /// Workloads whose time or memory ratio is outside its noise band
    /// (`noiseBand`).
    outside: usize = 0,
    /// Both geometric means within `drift_limit` of 1.
    within: bool = false,
};

/// How far the control's geometric means may stray from 1 and still be
/// within noise: 5%.
pub const drift_limit = 0.05;

/// A workload's noise band: 10%, or three times the runs' spread (the
/// larger of the two cells' relative MAD) where that is wider.
pub fn noiseBand(a: *const Cell, b: *const Cell) f64 {
    const s = @max(a.spread orelse 0, b.spread orelse 0);
    return @max(0.10, 3.0 * s);
}

pub fn drift(arena: Allocator, m: *const Model, control: *const Model, round: u32, engine: EngineName) !Drift {
    return driftBetween(arena, m, round, engine, control, round, engine);
}

/// `drift` between differently named rows: `control`'s `control_engine`
/// in `control_round` over `m`'s `engine` in `round`. A Crane-only
/// window's base (`crane_base` in the new round) against the same build's
/// rows in the round it came from (`crane` there): the drift control the
/// user's rule asks for before the tip's rows are published (lane perf2).
pub fn driftBetween(arena: Allocator, m: *const Model, round: u32, engine: EngineName, control: *const Model, control_round: u32, control_engine: EngineName) !Drift {
    var d: Drift = .{ .engine = control_engine };
    var t: std.ArrayList(f64) = .empty;
    var mem: std.ArrayList(f64) = .empty;
    for (try control.workloads(arena, control_round)) |w| {
        if (!inHeadline(w)) continue;
        const c = control.current(control_round, control_engine, w) orelse continue;
        const r = m.current(round, engine, w) orelse continue;
        // The rows a drift is checked for are the pages', which are set
        // beside the browsers'; gc_bench's Crane-only rows have their own
        // history.
        if (c.kind == .gc_bench) continue;
        const band = noiseBand(c, r);
        var out = false;
        if (c.timeFigure()) |ct| if (r.timeFigure()) |rt| if (rt > 0) {
            try t.append(arena, ct / rt);
            if (@abs(ct / rt - 1.0) > band) out = true;
        };
        if (steadyRatio(c, r)) |sr| {
            try mem.append(arena, sr.ratio);
            if (@abs(sr.ratio - 1.0) > @max(0.10, band)) out = true;
        }
        if (out) d.outside += 1;
    }
    d.time_ratio = stats.geometricMean(t.items);
    d.time_n = t.items.len;
    d.memory_ratio = stats.geometricMean(mem.items);
    d.memory_n = mem.items.len;
    const ok = struct {
        fn f(x: ?f64) bool {
            const v = x orelse return false;
            return @abs(v - 1.0) <= drift_limit;
        }
    }.f;
    d.within = ok(d.time_ratio) and ok(d.memory_ratio);
    return d;
}

/// A Crane-only window (the user, 2026-11-06: a re-measurement runs only
/// Crane; lane perf2): the new Crane (`crane`, the tip) alternating with a
/// frozen earlier one (`crane_base`) in one round. Per workload both ran,
/// the tip's figure over the base's for time, steady memory and peak
/// memory, against drift()'s noise band (`noiseBand`: 10%, or three times
/// the runs' spread; memory never under 10%), and the two geometric means
/// - time and steady memory - over the headline's workloads.
pub const BaseTipRow = struct {
    workload: []const u8,
    base: *const Cell,
    tip: *const Cell,
    time: ?f64 = null,
    /// Steady and peak memory, level against level where either side reads
    /// in two levels (`steadyRatio`, `peakRatio`): the ratio judged against
    /// the band, and its levels for the page.
    steady: ?f64 = null,
    peak: ?f64 = null,
    steady_levels: ?LevelRatio = null,
    peak_levels: ?LevelRatio = null,
    band: f64,
    /// Any of the three ratios outside its band.
    outside: bool = false,
};

pub const BaseTip = struct {
    base_version: []const u8,
    tip_version: []const u8,
    rows: []const BaseTipRow,
    time_ratio: ?f64 = null,
    time_n: usize = 0,
    memory_ratio: ?f64 = null,
    memory_n: usize = 0,
    /// The workloads outside their bands, in the round's order.
    outside: []const []const u8,
};

/// The tip against its base in `round`; null when the round has no base.
pub fn baseTip(arena: Allocator, m: *const Model, round: u32) !?BaseTip {
    if (!hasEngine(m, round, .crane_base)) return null;
    var rows: std.ArrayList(BaseTipRow) = .empty;
    var outside: std.ArrayList([]const u8) = .empty;
    var t: std.ArrayList(f64) = .empty;
    var mem: std.ArrayList(f64) = .empty;
    var base_version: []const u8 = "";
    var tip_version: []const u8 = "";
    for (try m.workloads(arena, round)) |w| {
        const b = m.current(round, .crane_base, w) orelse continue;
        const c = m.current(round, .crane, w) orelse continue;
        if (b.kind == .gc_bench) continue;
        base_version = b.version;
        tip_version = c.version;
        const band = noiseBand(b, c);
        var row: BaseTipRow = .{ .workload = w, .base = b, .tip = c, .band = band };
        row.time = ratioOf(c.timeFigure(), b.timeFigure());
        row.steady_levels = steadyRatio(c, b);
        row.peak_levels = peakRatio(c, b);
        if (row.steady_levels) |r| row.steady = r.ratio;
        if (row.peak_levels) |r| row.peak = r.ratio;
        const memory_band = @max(0.10, band);
        if (row.time) |r| if (@abs(r - 1.0) > band) {
            row.outside = true;
        };
        if (row.steady) |r| if (@abs(r - 1.0) > memory_band) {
            row.outside = true;
        };
        if (row.peak) |r| if (@abs(r - 1.0) > memory_band) {
            row.outside = true;
        };
        if (row.outside) try outside.append(arena, w);
        if (inHeadline(w)) {
            if (row.time) |r| try t.append(arena, r);
            if (row.steady) |r| try mem.append(arena, r);
        }
        try rows.append(arena, row);
    }
    return .{
        .base_version = base_version,
        .tip_version = tip_version,
        .rows = rows.items,
        .time_ratio = stats.geometricMean(t.items),
        .time_n = t.items.len,
        .memory_ratio = stats.geometricMean(mem.items),
        .memory_n = mem.items.len,
        .outside = outside.items,
    };
}

/// A round's drift control (`crane_control`): the frozen binary an earlier
/// round measured as `crane`, run again in this round's window, against
/// that round's rows (`driftBetween`). The user's rule (2026-11-06): the
/// control must be within noise before a Crane-only round's rows are set
/// beside the browsers' rows from an earlier round.
pub const ControlDrift = struct {
    /// The control's version (its commit) and the CPU its build is for, as
    /// its pin names it (none for a build from before it was recorded).
    version: []const u8,
    target_cpu: ?[]const u8 = null,
    sha256: []const u8,
    /// The latest earlier round whose Crane rows this binary made - found by
    /// its SHA-256, so a control that is not the same bytes is no control:
    /// null, and `drift` is empty.
    earlier_round: ?u32 = null,
    drift: Drift,
};

/// The drift control of `round`; null when the round has none.
pub fn controlDrift(arena: Allocator, m: *const Model, round: u32) !?ControlDrift {
    const ctl = for (m.cells) |*c| {
        if (c.round == round and c.engine == .crane_control and c.kind != .gc_bench) break c;
    } else return null;
    var out: ControlDrift = .{
        .version = ctl.version,
        .target_cpu = ctl.engine_info.target_cpu,
        .sha256 = ctl.engine_info.binary_sha256,
        .drift = .{ .engine = .crane_control },
    };
    for (m.cells) |c| {
        // A gc_bench row's binary is gc_bench, not the console.
        if (c.round >= round or c.engine != .crane or c.kind == .gc_bench) continue;
        if (!std.mem.eql(u8, c.engine_info.binary_sha256, out.sha256)) continue;
        if (out.earlier_round == null or c.round > out.earlier_round.?) out.earlier_round = c.round;
    }
    const earlier = out.earlier_round orelse return out;
    out.drift = try driftBetween(arena, m, earlier, .crane, m, round, .crane_control);
    return out;
}

/// Whether a round's Crane rows may stand beside its browsers': measured in
/// the same window, or a Crane-only round whose browsers' rows are an earlier
/// round's (`Model.standing`) with a drift control within noise. The other
/// two are not published (the user, 2026-11-06; `perf_bench report` refuses).
pub const Standing = enum { measured_together, carried_within_noise, carried_without_control, carried_drifted };

pub fn standingOf(arena: Allocator, m: *const Model, round: u32) !Standing {
    const carried = for (browsers) |b| {
        if (m.standing(round, b)) |r| if (r != round) break true;
    } else false;
    if (!carried) return .measured_together;
    const cd = (try controlDrift(arena, m, round)) orelse return .carried_without_control;
    if (cd.earlier_round == null) return .carried_without_control;
    return if (cd.drift.within) .carried_within_noise else .carried_drifted;
}

/// What the CPU target alone did: a round's base (`crane_base`) built from
/// the control's own commit for another CPU target, against the control -
/// the same source, two targets (round 1: round 0's source for apple_m1
/// against round 0's native build). Null unless the round has both, of one
/// commit and two named targets.
pub const TargetAlone = struct {
    /// The base's figures over the control's (`compare`).
    versus: Versus,
    base_target: []const u8,
    control_target: []const u8,
};

pub fn targetAlone(arena: Allocator, m: *const Model, round: u32) !?TargetAlone {
    var base: ?*const Cell = null;
    var control: ?*const Cell = null;
    for (m.cells) |*c| {
        if (c.round != round or c.kind == .gc_bench) continue;
        if (c.engine == .crane_base and base == null) base = c;
        if (c.engine == .crane_control and control == null) control = c;
    }
    const b = base orelse return null;
    const c = control orelse return null;
    if (!std.mem.eql(u8, b.version, c.version)) return null;
    const bt = b.engine_info.target_cpu orelse return null;
    const ct = c.engine_info.target_cpu orelse return null;
    if (std.mem.eql(u8, bt, ct)) return null;
    return .{ .versus = try compare(arena, m, round, .crane_base, .crane_control), .base_target = bt, .control_target = ct };
}

/// `subject` in `round` over `other` in `earlier`: the geometric mean over the headline's page
/// workloads both ran (`browser` names `other`, `round` its round). Crane against an earlier Crane
/// (the progress since round 0).
pub fn compareRounds(arena: Allocator, m: *const Model, round: u32, subject: EngineName, earlier: u32, other: EngineName) !Versus {
    var v: Versus = .{ .browser = other, .round = earlier };
    var t: std.ArrayList(f64) = .empty;
    var mem: std.ArrayList(f64) = .empty;
    var ins: std.ArrayList(f64) = .empty;
    var pk: std.ArrayList(f64) = .empty;
    for (try m.workloads(arena, round)) |w| {
        if (!inHeadline(w)) continue;
        const c = m.current(round, subject, w) orelse continue;
        const b = m.current(earlier, other, w) orelse continue;
        if (c.kind == .gc_bench) continue;
        v.version = b.version;
        if (c.timeFigure()) |ct| if (b.timeFigure()) |bt| if (bt > 0) try t.append(arena, ct / bt);
        // The published figures' ratio, also between two Crane builds
        // (ReleaseFast, the progress since the first round): never by level.
        if (ratioOf(c.memoryFigure(), b.memoryFigure())) |r| try mem.append(arena, r);
        if (ratioOf(c.instructionFigure(), b.instructionFigure())) |r| try ins.append(arena, r);
        if (ratioOf(c.peakFigure(), b.peakFigure())) |r| try pk.append(arena, r);
    }
    v.time_ratio = stats.geometricMean(t.items);
    v.time_n = t.items.len;
    v.memory_ratio = stats.geometricMean(mem.items);
    v.memory_n = mem.items.len;
    v.instr_ratio = stats.geometricMean(ins.items);
    v.instr_n = ins.items.len;
    v.peak_ratio = stats.geometricMean(pk.items);
    v.peak_n = pk.items.len;
    return v;
}

/// What each round changed, for its line in the progress section: one line written when the
/// round is published (the WPT site's chart events are the same pattern, tools/wpt_site/chart.zig);
/// every figure beside it is the journals'. A round with no line shows none. A change of CPU
/// target is the journals' too (`targetChanges`), so no note repeats it.
pub const RoundNote = struct { round: u32, note: []const u8 };

pub const round_notes = [_]RoundNote{
    .{ .round = 0, .note = "The baseline: the suite's first measurement, of main 9b0f1b1f382, built for its build host's CPU." },
    .{ .round = 1, .note = "Lane perf1: DOM memory reported to V8, and a garbage tree's deferred teardown weighed by its nodes. Lane perf2: getElementsBy* return one live list per document, and querySelector, matches and closest parse through a per-document selector cache with Blink's ID path." },
    .{ .round = 2, .note = "Lane perf2: each node type's state in its own generated State, read with no hash lookup; a generated State that holds only its internal pointers (a kept div 4,683 -> 2,782 B); NodeBase 472 -> 208 B, and every block a node holds reported to V8. Lane perf3: a DOM call's values are V8 Locals - no Global per getter, setter or method call - and a Global's dispose takes no lock. Lane anim1: CSS transitions and animations from style." },
    .{ .round = 3, .note = "Lane perf2: one block per node (a div's five arena requests become one) in exact size classes; NodeBase 208 -> 88 B (the sibling links are the child list, and the per-node allocator copies are gone); Document rare data. Lane perf3: an element's attributes out of line in an exact-size list, ElementRareData made on first use, and the custom element registry association as two bits (Element state 848 -> 136 B). By this page's own measure a kept div 2,259 -> 782 B." },
    .{ .round = 4, .note = "No size phase, and flat against round 3 as expected: the wrapper redesign's groundwork (lane wr1: a node's wrapper slot as an engine-protocol type, with its identity tests; lane wr2: a cppgc heap per agent, used by nothing yet) and lane perf2's byte-by-byte breakdown of a kept node." },
    .{ .round = 5, .note = "Lane wr1, the wrapper redesign's second phase: a node's wrapper leaves the wrapper cache - a weak handle constructed in the node's own slot, and an 8-B cell in a per-agent registry. A kept div 778 -> 546 B, a text node 637 -> 401 B." },
    .{ .round = 6, .note = "The node-data lanes. nd1: a CharacterData node's data 48 -> 16 B. nd2: an element's name is one pointer to a shared record, its attributes one block of 8-B entries whose values are interned, counted records, and a class value's token list is made once per value. rare1: one sparse rare block per element. lis1: a target's listeners and handlers in one lazily made block. cg1: [SameObject] caches in the rare block, and a generated State keeps only the slots its impl uses. style1: a per-document matched-properties cache. h1: the per-Browser address-space reservation. A kept div 546 -> 368 B." },
    .{ .round = 7, .note = "Lane v8up: V8 13.1.203 -> 15.7.112.43, the V8 Chrome 157 ships, with wrapper finalizers run at binding exits and inside callbacks; Crane's builds take the V8 adapter's default build options, a 24 MB young generation (8 MB semispaces) and a collection after a main frame's navigation once V8's heap holds 16 MB. Lane nd2: equal attribute lists share one block at parse and clone, through a cache their Document owns. Lane style1: a style's own blocks keyed by content in the matched-properties cache. Against round 6's build run again in this round's window (the drift control), time fell by more than 5% on 31 of 45 workloads and rose on none, and the pages that navigate hold 0.61-0.82x the memory. Memory rose by more than 5% on 18 workloads, 2.8% over the suite: V8 15.7 allocates a cppgc object per wrapper (the attribute and Event-dictionary rows 1.17x; a kept div 368 -> 386 B), a detached tree waits one collection longer (cloneNode 1.39x, document.write 1.25x), and 15.7 collects later than 13.1 did (fetch over loopback 1.31-1.47x, streams.reader 1.41x, each further instance 1.12x). Accepted for this round by the user's ruling of 2026-11-12, each row queued with an owner (lanes wrap1, wr1 and v8up)." },
    .{ .round = 8, .note = "Lane wr1, the rest of the wrapper redesign (phases P4-P8): a node's wrapper has no internal field - it reaches its node through an anchor on V8's C++ heap (v8::Object::Wrap) - and the node holds it by a reference V8 may drop in a young collection once script holds no reference to the wrapper and has added nothing to it; what a kept wrapper's tree keeps alive is found by a walk in the collector's pause; a collected wrapper's hold on its node is released right after the collection that found it dead; and V8 is told 8 B for each dropped wrapper, so its own limit paces full collections under churn. V8 starts with --no-handle-weak-ref-weakly-in-minor-gc, so a FinalizationRegistry callback does not fire for a node still in its document. Against round 7's build run again in this round's window (the drift control): time 0.975x, instructions 0.985x, memory 0.937x; memory fell by more than 5% on 12 of 47 workloads and rose by that much on none (querySelectorAll, matches and getElementsByClassName 0.65x; cloneNode 0.75x, which takes back round 7's 1.39x; the tree page's other rows 0.82-0.83x; createElement and the getter, setter and method loops 0.91-0.92x), and time fell by more than 5% on 8 of 45 and rose on none (insert-remove 0.74x, build-tree 0.82x). A kept div 386 -> 336 B; a div in the document, whose wrapper script let go, 397 -> 294 B; a div with two attributes 437 -> 385 B; a text node 374 -> 306 B; a parsed span, which never had a wrapper, stays at 489 B. Stated as they are, not as noise: cloneNode retires 1.046x the instructions between its marks (a dropped clone's frees now run inside them; lane wr1 measured 0.885x through the settle mark); load.news holds 1.049x at its last reading and load.app peaks at 1.16x, because the collection after a navigation lands a page earlier or later than it did - one reading after page 10 of a sawtooth (owner: lane v8up); the Event and attribute rows read one of two levels from run to run, 0.84-0.86x in 3 runs of 7 and 0.96-0.98x in 4, and the median shown is the higher: each of the 650,000 Events a workload drops leaves 32 B until the next full collection, and the level is whether one lands inside the page (owner: lane wrap1, the non-node wrappers); and the rows where V8 15.7 keeps memory for 8-30 s after the work, as Chrome does (fetch over loopback, streams.reader, each further instance), are unchanged." },
    .{ .round = 9, .note = "A memory round. Lane nm1, the node's layout: NodeBase's fields at pinned offsets, Node's duplicate fields gone, an element's five flag bytes as bits and the node document as one tagged word (a div's block 192 -> 144 B, a Text's 160 -> 128 B). Lane ev1: an Event's path is built at dispatch as a local of the dispatch, and the block that keeps its relatedTarget is made only for an event that has one (by the lane's measure a kept Event 1,508 -> 579 B). Lane wrap1, the non-node wrappers: V8 is told each one's real size, its own state block included, so a page that makes and drops Events is collected in time; the wrapper cache's record pool gives chunks back; and a legacy platform object's proxy shares one frozen handler per realm. Lane dm2: the DOM memory figure V8 sets its limit from no longer counts the trees already decided dead. Lane rep2: a dedicated worker fetches its script on its own thread, and the window's event loop waits on its task sink instead of sleeping 1 ms at a time. Lane quick1: Fetch decodes content codings itself (gzip, deflate, br, zstd). Lane v8up: ReadableStream values() compiles no script per call. Lanes tl1 and mem1: leaks removed. The suite gains five rows, which rounds 0 to 8 have no value for: three worker rows, and fetch over loopback with a gzip and a Brotli body. Against round 8's build run again in this round's window (the drift control), over the workloads both rounds have: time 0.990x, instructions 1.007x, memory 0.878x, peak 0.867x. Memory fell by more than 5% on 26 of 47 workloads: the attribute and Event-dictionary rows 0.49x, the Event constructor 0.56x, the events page 0.56-0.63x, MessageChannel 0.69x, DOMParser 0.78x, document.write 0.80x, innerHTML of a large document 0.88x, load.app 0.91x, the node rows (createElement, the getter, setter and method loops, the tree and innerHTML pages) and load.docs 0.92-0.93x, fetch 0.92-0.95x. It rose by that much on 4: the four stream rows after streams.reader hold 1.11x (424 against 381 MB), pages the workload freed that macOS's allocator has not given back yet - lane wrap1 measured the same rows 4% under its base with the allocator's deferred reclamation off - accepted by the user's ruling of 2026-11-15. Time fell by more than 5% on 5 of 45 (fetch over loopback 0.83-0.92x with the same instructions: less waiting, not less work) and on each new row (the worker rows 0.83-0.93x, the gzip body 0.89x, the Brotli body 0.91x). A kept div 336 -> 292 B; a div in the document 294 -> 224 B; a div with two attributes 385 -> 342 B; a text node 306 -> 274 B; a parsed span 489 -> 418 B. Over the suite Crane holds less memory than Lightpanda for the first time (0.94x; round 8: 1.08x). Stated as they are, not as noise: telling V8 an object's real size costs instructions where a workload makes and drops many - the Event constructor retires 1.07x (its time is 0.975x: lane ev1's gain paid for it), streams.reader 1.07x with 1.08x the time - and DOMParser retires 1.06x for lane dm2's accounting at a collection, each accepted by the user's rulings of 2026-11-15; cloneNode retires 1.075x between its marks (1.05x measured in a dropped clone's teardown at lane nm1's merge). getElementsByClassName reads 1.09x the time with 0.98x the instructions: in both builds a launch reads 2.6 or 3.1 ms, and the two medians fell on different sides - no change. The Event and attribute rows, which read one of two levels in round 8, read one here (73 MB in 6 launches of 7); round 8's build still reads two (130 and 150 MB)." },
    .{ .round = 10, .note = "A memory round, and a correction of one reading. Lanes nm2 and nm3, the node's layout: one rare block per node (NodeBase's and Element's together, which also holds Node's childNodes cache and the node's listener list), no first-child link on a leaf node, and a node's State no longer nests EventTarget's (a div's block 144 -> 112 B, a Text's 128 -> 96 B); lane wb1: every node lives in a block the runtime made (no change of size). Lane wrap2: a weak wrapper's cache record arms its handle with the wrapper's anchor as the parameter - no 48-byte callback record and no map node, 88 B less each - and the wrapper cache gives its slots back after a burst. Lane dm3: the DOM memory figure V8 sets its limit from counts what live non-node wrappers' objects hold, and a wrapper a young collection drops stays counted until the next full collection, as its object stays on Blink's heap (the user's ruling of 2026-11-15). Lane flk2: the window and worker event loops wait to a timer's exact deadline instead of turning without a wait through its last sub-millisecond. Lane idle1: a page idle for 200 ms gives the allocator's free memory back - on Linux; macOS 26 and later ignore the one public call, so this round, measured on macOS, shows none of it. Lane ab1, a correction of the reading, not new memory: V8's default in-sandbox allocator reused the pages of freed ArrayBuffers without recommitting them, and macOS left such pages out of the footprint though they were written again; Crane now gives V8 its own in-sandbox allocator, which recommits a page before it is used again, as Chrome's does, so these rows count what the process held all along. The fetch rows read after many ArrayBuffers were freed rose because what was under-counted is now counted, not because Crane holds more: fetch over loopback with a gzip body 103 -> 142 MB (round 9's build, run again in this window, reads 101 MB in 5 launches of 7 and 142 MB in 2 - the same bytes, counted or not; level against level 1.003x), the Brotli body's peak 130 -> 157 MB and the stream body's peak 101 -> 140 MB. Rounds 0 to 9 are low on these rows by what was reused, up to about 42 MB. Against round 9's build run again in this round's window (the drift control), over all 50 and 52 workloads, memory level against level: time 0.978x, instructions 0.979x, memory 0.956x, peak 0.962x. Memory fell by more than 5% on 21 of 52 workloads and rose by that much on none (the two peaks that rose are ab1's correction above): document.write 0.83x, DOMParser 0.84x, the five stream rows 0.85-0.87x, cloneNode and the Event constructor 0.89x, innerHTML of a large document 0.90x, the node rows (createElement, the getter, setter and method loops, the tree and innerHTML pages, textContent) 0.92-0.94x, load.docs 0.94x. Time fell by more than 5% on 9 of 50: the Event constructor 0.77x with 0.87x the instructions, the Event-dictionary constructor 0.90x, streams.reader, pipe-through-decoder and blob-stream 0.89-0.93x, Response.text 0.91x, CustomEvent 0.95x, and two that are not changes (below); instructions fell by that much on 7 of 46 (enqueue-read 0.86x, cloneNode 0.86x, the Event constructor 0.87x). A kept div 292 -> 256 B; a div in the document 224 -> 192 B; a div with two attributes 342 -> 306 B; a text node 274 -> 243 B; a parsed span 418 -> 386 B. Over the suite Crane holds 0.89x Lightpanda's memory (round 9: 0.94x). Stated as they are, not as noise: createElement reads 1.07x the time with 1.006x the instructions - 6 launches of 7 at 0.89-0.91 us against the control's 0.83-0.87 - a finding inside the 10% band, not yet explained; DOMParser retires 1.08x the instructions, lane nm2's cost accepted by the user's ruling of 2026-11-15, while it holds 0.84x the memory; setTimeout's batch reads 0.89x the control only because the control read 1.125x its own round-9 figure here, the one drift-control row outside its band (0.5625 against 0.5 us, a figure that moves in steps); getElementsByClassName's 0.91x is launch spread (both builds' launches read 1.25 to 1.59 us, with the same instructions); and the attribute and Event-dictionary rows read one of two levels again, 64.8 MB in 3 launches of 7 and 73.6 MB in 4, where the control read 73.0 MB in every launch." },
    .{ .round = 11, .note = "Lanes vm1 and gcp1, how a platform object is wrapped. Lane vm1: one call into the V8 adapter, with no Global made for the interface's template or prototype, and V8's Get and HasProperty borrow their operand (a stream reader makes 41 Globals where it made 52); the DOM memory figure V8 sets its limit from now counts text, attribute values, class names and attribute lists. Lane gcp1: an object made without NewTarget takes its realm's interface prototype from V8's own per-context copy of the template (Web IDL's \"internally create\", step 2.1), so wrapping runs no script and leaves no garbage of its own: young collections fall from 65 to 1 per 2 million divs, and a wrapper script let go of waits for a full collection, as in Chrome. Lane rc7b, refcount step 7b: a realm that ends frees only what the counts let go - a page navigated away from is freed when V8 collects its wrappers, not at the page's end. Lane ev2: the idle memory release waits 20 times as long as the last one took, at least 5 s, and the V8 adapter's own event loop waits to the next timer's exact deadline. Lanes mp1 and mp2: the operating system's memory pressure reaches Crane, and a critical level runs a full collection in the window and in every worker (no page of the suite reaches it). The others - impls8, impls9, build5, cfg1, nav4b2, locks1, bugs1 and the 0.1-blocker lanes blk1, blk2, blk3, gate1, net1, csp1, css1, dom1, net2 and css2 - are not about size or speed. Against round 10's build run again in this round's window (the drift control), over all 50 and 52 workloads, memory level against level: time 0.976x, instructions 0.983x, memory 1.047x, peak 1.044x. Time fell by more than 5% on 10 of 50 workloads and rose on none: createElement 0.67x with 0.76x the instructions and building a tree 0.77x with 0.83x (lane gcp1), streams.reader 0.89x and pipe-through-decoder 0.94x (lane vm1's Globals), MessageChannel 0.89x, a data: URL's text 0.93x, Response.text 0.94x, load.docs 0.88x, load.app 0.94x and fetch over loopback with a stream body 0.89x. Memory rose by more than 5% on 14 of 52 workloads and fell by that much on none, and each of the 14 is a cost the user accepted, read here as its lane read it: lane gcp1's GC pacing (the user's ruling of 2026-11-17) - a page that makes and drops wrappers holds what young collections used to free until a full collection comes: the getter, setter and method loops 1.31x (61.9 -> 81.3 MB), createElement 1.25x, the Event constructor 1.17x, the attribute and Event-dictionary rows 1.16x, the tree page's rows 1.16-1.17x and cloneNode 1.05x, each within 1% of lane gcp1's own reading; and lane vm1's DOMParser 1.07x and document.write 1.06x (peak 1.28x), which lane vm1 read the same with the allocator's deferred reclamation on and at 1.01x with it off. Stated as they are, not as noise: document.write retires 1.058x the instructions, work that moved there from DOMParser (0.92x) on the same page, accepted by the user's ruling of 2026-11-17; the getter loop retires 1.051x, where lane gcp1 measured 1.041x (accepted the same day); lane rc7b's load.app, accepted by the user's ruling of 2026-11-17 at 1.049x at the chain's last mark (1.006x after a forced collection), reads 0.97x here and peaks at 0.87x. The streams rows, fetch over loopback with a JSON body and the fetch page's own row land on one of two levels that depend on the build, not on its code - lane csp1 read two builds of the same main at 81 and 91 MB on the streams page after a collection - and the user accepted lanes csp1's and css2's readings of them as build-layout level shifts (2026-11-18 and 2026-11-19): read these rows level against level, never as a change; here both builds read one level (the streams rows 0.99-1.00x, the fetch page 1.00x, the JSON body 1.02x). Fetch over loopback with a stream body reads in two levels in both builds, about 98 and 141 MB, and its instructions go with them (about 700 and 640 million): its 1.09x the instructions is 4 launches of 7 on the low level against the control's 3, and its memory is 1.006x level against level - no change. A kept div 256 -> 251 B; a div with two attributes 306 -> 303 B; a text node 243 -> 236 B; a parsed span 386 -> 393 B. A div in the document, whose wrapper script let go, 192 -> 251 B, the same as a kept div: a consequence of lane gcp1's GC pacing, the trade the user accepted on 2026-11-17 - V8 may drop such a wrapper only in a young collection, and with young collections now rare the wrapper lives as long as its node, as in Chrome (850 B on this row). Measured in one window after this round's, five launches each, after a forced collection: main before lane gcp1 (d29206edf1d) 191 B, lane gcp1's merge (4f5a938c820) 252 B, this round's build 250 B. Over the suite Crane holds 0.94x Lightpanda's memory (round 10: 0.89x) and takes 3.00x Chrome's time (round 10: 3.11x)." },
    .{ .round = 12, .note = "Crane 0.1 (369e0c50b): Allocator Hardening Batches A, B1, B2 and C (lanes hard1-b, hard1-b2, hard1-c), selective style invalidation (lane stylevol1), and the first published round including official Ladybird Alpha 2026.47.8 (lane lad1, standing from its verified round 11 window, drift control 1.017 time / 1.000 memory). Crane now routes per-Browser allocations through four isolated partitions (.node, cage .satellite, .objects with lock-free per-agent caches and 512 KiB quarantine, and .bytes for string/codec buffers) with 200 ms idle bitmap decommit, moving V8 adapter records, satellites, ElementStyle, and Brotli/zlib buffers off system libc malloc. Lane stylevol1 tracks Blink-style AffectedByFocus/Hover/Active/Target singleton dependencies so cached styles invalidate only when their depended state flips. Against round 11's build run again in this window (drift control: time 1.018x, memory 1.000x, 0 outside band - within noise), Crane's steady memory fell from 30.8% to 19.7% of round 0's (a 36% drop): memory.idle-page fell from 25.2 to 14.0 MB (-44%), a parsed span fell from 393 to 148 B (-62%; 0.1x Chrome's 1,653 B, 0.2x Firefox's 633 B, 0.06x Ladybird's 2,316 B), while a kept div is 255 B, a div in the document 251 B, a div with two attributes 309 B, and a text node 239 B. On the suite's 20 pages / 61 workloads (gaining style.* and observers.* since round 11), style.focus-loop is 18.9x faster (0.053x), style.inner-text 12.3x faster (0.081x), style.computed-read-form 8.0x faster (0.125x), workers.start-stop 3.8x faster (0.260x), observers.intersection-construct 3.5x faster (0.288x), memory.page-growth 1.7x faster (0.575x), events.add-remove-listener 1.7x faster (0.579x), load.news 0.71x, startup.idle-page 0.79x, and load.app 0.80x. Over the headline workloads Crane uses 11% of Chrome's memory (round 11: 16%), 6% of Firefox's (10%), 22% of Safari's (34%), 60% of Lightpanda's (94%), and 19% of Ladybird's (29%), at 304% of Chrome's time, 262% Firefox's, 300% Safari's, 282% Lightpanda's, and 188% Ladybird's (ReleaseFast: 91% of ReleaseSafe's time at 102% memory)." },
    .{ .round = 13, .note = "A round of method as well as of Crane, measured in one window on 2026-12-03 with every engine in it: main 1020309005 (106 merges since round 12, among them the allocator hardening's cost fixes (hardfix3), paced finalizers (finpace1), a wrapper map that shrinks (retain1), a real memory-pressure response (mempress1), a Document freed after its detached trees (docfree1) and fetch's network on its own thread (netthread1)), round 12's build again as the drift control, and every browser measured again: Chrome 158.0.8127.107, Firefox 161.0.1, Lightpanda's 2026-12-03 nightly and Ladybird Alpha 2026.49.0 had updated, and Safari 27.2 ran again too, because the method changed. The method: each timed workload now warms up for at least 200 ms as well as its 3 runs (GitHub #76), each engine runs 5 times, not 7, and the suite has 25 pages and 70 workloads, not 20 and 61. Two cells have no result: Safari's blob.html and Lightpanda's observers.mutation-deliver each hang to the 600 s limit in every launch, so this round leaves them out for that browser alone. The method alone moved Crane's figures: round 12's build, run again here, reads 0.977x its own round-12 time and 0.950x its memory (22 of 60 workloads outside their band), so this round's Crane-over-time points (time 41.4% -> 35.4%, memory 19.7% -> 16.7% of round 0's) carry that step; against round 12's build in this same window, with one method on both sides, Crane's own change is time 0.862x and memory 0.928x (over 67 and 69 workloads). Time fell most on fetch over loopback (0.07-0.25x: the small, JSON, stream, gzip and Brotli bodies), adopted style sheets (0.37-0.77x), load.news 0.85x, memory.page-growth 0.82x and start-up 0.89x; memory fell most on cloneNode (0.27x), querySelectorAll (0.32x), innerHTML of a large document (0.40x), document.write (0.52x), the observer construction pages (0.60-0.71x) and DOMParser (0.69x). Stated as they are, not as noise: setTimeout's batch reads 1.20x the time (a figure that moves in 62.5 ns steps) and MessageChannel 1.11x; Blob's text read takes 1.35x the time, and Blob's slice and structured clone hold 1.70x and 1.44x after the workload; IntersectionObserver construction holds 1.14x and peaks at 1.82x, its steady figure in two levels (46.1 and 61.9 MB in the ReleaseFast build); and a stream's enqueue-read peaks at 1.55x. A kept div 255 -> 257 B, a div in the document 251 -> 254 B, a div with two attributes 309 B, a text node 239 -> 240 B and a parsed span 148 B: flat. Over the 63 workloads every browser ran, Crane takes 288% of Chrome's time, 257% of Firefox's, 216% of Safari's, 350% of Lightpanda's and 196% of Ladybird's, and holds 8% of Chrome's memory, 5% of Firefox's, 12% of Safari's, 28% of Lightpanda's and 15% of Ladybird's; the browsers' own new versions and the new method move these against round 12 as much as Crane does." },
    .{ .round = 14, .note = "A short round: main 9e612343f1, 124 merges after round 13's build (among them selective style recalculation (stylerecalc1: most whole-document style walks removed), Canvas 2D, a Profile's shared Blob and network state (conc1), idbrealm1, restore1 and cookiecost1's cheaper document.cookie sort), measured in one window on 2026-12-10 beside round 13's build again as the drift control (time 0.997x, memory 1.005x of round 13's, over 67 and 69 workloads: within noise). Chrome 160.0.8195.19, Firefox 162.0, Lightpanda's 2026-12-10 nightly and Ladybird Alpha 2026.50.0 had updated and ran again; Safari 27.2 had not, so its rows are round 13's. Crane over time: time 35.4% -> 35.6% and memory 16.7% -> 16.9% of round 0's, flat within the control's noise; the change is in the style rows: round 13's build, run again here, times out in every launch of six style.geometry-read workloads (ancestor-toggle-100 and -3000, same-class-3000, svg-attr-3000, insert-button-3000, has-subject-3000) and in two launches of style.geometry-read-has-toggle-3000 and of style.computed-read-toggle, and this round's build finishes every one of them. The two memory rows dom.query-selector-all and dom.matches read 59.8 and 59.9 MB after the workload against round 13's 19.4 MB (round 12: 54.7 MB; this round's runs read 48 and 63 MB, the control's 20.6 MB in all five): not a regression but the collector's phase - per call both builds allocate about 16 B on V8's heap and 340 B on the C++ heap, and whether one scavenge lands in the 500 ms settle moves the figure between about 20 and 62 MB (GitHub #319); page.streams-pipe and parser.dom-parser read in two levels as before. Over the 63 workloads every browser ran, Crane takes 299% of Chrome's time, 258% of Firefox's, 217% of Safari's, 363% of Lightpanda's and 224% of Ladybird's, and holds 8% of Chrome's memory, 4% of Firefox's, 12% of Safari's, 27% of Lightpanda's and 17% of Ladybird's; the browsers' new versions move these against round 13 as much as Crane does." },
};

pub fn roundNote(round: u32) ?[]const u8 {
    for (round_notes) |n| if (n.round == round) return n.note;
    return null;
}

/// One point of Crane's progress: a measurement round of Crane's release build (`crane`), never a
/// methodology control (a round's base or drift control is not a point: the user, 2026-11-07, on
/// the chart that drew round 0's source rebuilt for round 1's CPU target as a point of its own -
/// "this graph is confusing for tracking Crane's progress"). Its geometric means against the
/// first round's (`since`), and against each browser's rows as they stood (`vs`,
/// `Model.standing`).
pub const ProgressPoint = struct {
    round: u32,
    commit: []const u8,
    /// The window's date, "2026-11-06" (its rows' latest time).
    date: []const u8,
    target: ?[]const u8,
    /// Crane's time and memory over the first round's (`compareRounds`): 1 at the first round.
    since: Versus,
    vs: [browsers.len]Versus,
};

/// The CPU target of `round`'s Crane rows; for a round from before it was recorded, the target a
/// later round's drift control - the same binary - names.
pub fn targetOf(arena: Allocator, m: *const Model, round: u32) !?[]const u8 {
    if (craneTarget(m, round)) |t| return t;
    for (m.rounds) |r| {
        if (r <= round) continue;
        const cd = (try controlDrift(arena, m, r)) orelse continue;
        if (cd.earlier_round == round) return cd.target_cpu;
    }
    return null;
}

pub fn dateOf(m: *const Model, round: u32, engine: EngineName) []const u8 {
    var latest: []const u8 = "";
    for (m.cells) |c| if (c.round == round and c.engine == engine and std.mem.order(u8, c.latest_time, latest) == .gt) {
        latest = c.latest_time;
    };
    return latest[0..@min(latest.len, 10)];
}

/// Crane's progress, oldest first: every round that has Crane's release build.
pub fn progress(arena: Allocator, m: *const Model) ![]const ProgressPoint {
    var out: std.ArrayList(ProgressPoint) = .empty;
    var first: ?u32 = null;
    for (m.rounds) |r| {
        if (!hasEngine(m, r, .crane)) continue;
        if (first == null) first = r;
        var p: ProgressPoint = .{
            .round = r,
            .commit = "",
            .date = dateOf(m, r, .crane),
            .target = try targetOf(arena, m, r),
            .since = try compareRounds(arena, m, r, .crane, first.?, .crane),
            .vs = undefined,
        };
        for (m.cells) |c| if (c.round == r and c.engine == .crane and c.kind != .gc_bench) {
            p.commit = c.version;
            break;
        };
        const common = try commonWorkloads(arena, m, r);
        for (browsers, 0..) |b, i| p.vs[i] = try compareOver(arena, m, r, .crane, b, common);
        try out.append(arena, p);
    }
    return out.items;
}

/// Where a round changed Crane's CPU target and also rebuilt an earlier round's source for the new
/// one (`targetAlone`): what the target alone did, said once beside the progress charts instead of
/// a point on them.
pub const TargetChange = struct {
    round: u32,
    /// The round whose source was rebuilt (the drift control's round).
    source_round: u32,
    target: []const u8,
    /// The rebuilt source over the control (`compare` of `crane_base` against `crane_control`).
    versus: Versus,
};

pub fn targetChanges(arena: Allocator, m: *const Model) ![]const TargetChange {
    var out: std.ArrayList(TargetChange) = .empty;
    for (m.rounds) |r| {
        const t = (try targetAlone(arena, m, r)) orelse continue;
        const cd = (try controlDrift(arena, m, r)) orelse continue;
        try out.append(arena, .{ .round = r, .source_round = cd.earlier_round orelse r, .target = t.base_target, .versus = t.versus });
    }
    return out.items;
}

/// A gap's change from the round before: lower (better, for Crane), higher, or within the noise
/// limit the drift control itself is held to (`drift_limit`) - a move that small is not shown as
/// one.
pub const Change = enum { none, better, worse, steady };

pub fn changeOf(prev: ?f64, cur: ?f64) Change {
    const p = prev orelse return .none;
    const c = cur orelse return .none;
    if (p <= 0) return .none;
    const r = c / p;
    if (@abs(r - 1.0) <= drift_limit) return .steady;
    return if (r < 1.0) .better else .worse;
}

/// Crane's latest round over its first (`compareRounds`): the progress the card names. Null with
/// fewer than two rounds of Crane.
pub fn sinceFirst(arena: Allocator, m: *const Model) !?Versus {
    var first: ?u32 = null;
    var last: ?u32 = null;
    for (m.rounds) |r| if (hasEngine(m, r, .crane)) {
        if (first == null) first = r;
        last = r;
    };
    const f = first orelse return null;
    const l = last.?;
    if (f == l) return null;
    return try compareRounds(arena, m, l, .crane, f, .crane);
}

fn ratioOf(subject: ?f64, other: ?f64) ?f64 {
    const s = subject orelse return null;
    const o = other orelse return null;
    if (o <= 0) return null;
    return s / o;
}

/// One Crane build's memory over another's (a tip over its base, a control
/// over the round it repeats), level against level where either side reads
/// in two levels (`Levels`).
pub const LevelRatio = struct {
    /// What is judged against the noise band and enters a geometric mean:
    /// the figures' ratio for two one-level rows; else the geometric mean of
    /// the level ratios there are.
    ratio: f64,
    /// The subject's low level over the other's, and the high ones. A side
    /// with one level stands for the level of the other side it is at
    /// (within `level_gap`), and the other level has no ratio. Both null:
    /// no levels, or a one-level side at neither level of the other.
    low: ?f64 = null,
    high: ?f64 = null,

    pub fn leveled(r: LevelRatio) bool {
        return r.low != null or r.high != null;
    }
};

/// `subject`'s steady memory over `other`'s; null where either has no
/// memory figure. Level against level only between two Crane builds, and
/// only where the question is "did this build move against that one":
/// a tip against its base in one window (`baseTip`) and a control against
/// the round it repeats (`driftBetween`). Every published comparison -
/// Crane against a browser, ReleaseFast against ReleaseSafe, a round
/// against the first (`compare`, `compareRounds`) - stays the ratio of the
/// published figures, the medians of all runs: across builds that differ
/// by design a side's one level has no "same level" on the other side.
pub fn steadyRatio(subject: *const Cell, other: *const Cell) ?LevelRatio {
    const both_crane = subject.engine.isCrane() and other.engine.isCrane();
    return levelRatio(subject.memoryFigure(), if (both_crane) subject.levels else null, other.memoryFigure(), if (both_crane) other.levels else null);
}

/// The same for the peak (`Cell.peakFigure`, `Cell.peak_levels`).
pub fn peakRatio(subject: *const Cell, other: *const Cell) ?LevelRatio {
    const both_crane = subject.engine.isCrane() and other.engine.isCrane();
    return levelRatio(subject.peakFigure(), if (both_crane) subject.peak_levels else null, other.peakFigure(), if (both_crane) other.peak_levels else null);
}

/// A figure `s` with its levels over a figure `o` with its own.
///
/// A side with one level is set against the nearer level of the other side
/// (in ratio) when it is within `level_gap` of it: its launches all landed
/// in that level. Further from both levels it is no level of the other
/// side's, and the ratio is the figures' (a tip 8% over its base's low
/// level is not 10% under the high one). What this cannot tell apart is a
/// side that truly moved by the whole gap between the levels: the counts
/// beside each figure say which side had which launches, and a cost pair's
/// memory bar is read with the allocator's ring off (AGENTS.md, "The 3%
/// memory bar reads what Crane holds").
fn levelRatio(s: ?f64, s_levels: ?Levels, o: ?f64, o_levels: ?Levels) ?LevelRatio {
    const plain = ratioOf(s, o) orelse return null;
    const f = struct {
        fn f(x: u64) f64 {
            return @floatFromInt(x);
        }
    }.f;
    if (s_levels) |sl| {
        if (o_levels) |ol| {
            const low = f(sl.low) / f(ol.low);
            const high = f(sl.high) / f(ol.high);
            return .{ .ratio = @sqrt(low * high), .low = low, .high = high };
        }
        const at_low = nearerLow(sl, o.?);
        const r = f(if (at_low) sl.low else sl.high) / o.?;
        if (@abs(r - 1.0) > level_gap) return .{ .ratio = plain };
        return .{ .ratio = r, .low = if (at_low) r else null, .high = if (at_low) null else r };
    }
    if (o_levels) |ol| {
        const at_low = nearerLow(ol, s.?);
        const r = s.? / f(if (at_low) ol.low else ol.high);
        if (@abs(r - 1.0) > level_gap) return .{ .ratio = plain };
        return .{ .ratio = r, .low = if (at_low) r else null, .high = if (at_low) null else r };
    }
    return .{ .ratio = plain };
}

/// Whether `v` is nearer `l`'s low level than its high one, in ratio.
fn nearerLow(l: Levels, v: f64) bool {
    const low: f64 = @floatFromInt(l.low);
    const high: f64 = @floatFromInt(l.high);
    return @abs(@log(v / low)) <= @abs(@log(v / high));
}

/// Every file of /performance/ for `m`: name -> bytes.
/// The retained page that makes nothing (tests/perf/memory/elements-control.html): the
/// same steps as every case, so its difference between the readings is the footprint's
/// own drift over those steps, which each case's figure has subtracted (the integrator,
/// 2026-11-07: bytes per element = (case - control) / N).
pub const element_control = "elements.control";

/// One engine's figure for one case of memory per element.
pub const ElementFigure = struct {
    /// Bytes per object: each run's (case difference - the control's median difference) / N,
    /// the median over the runs.
    bytes: ?f64 = null,
    /// The runs' median absolute deviation of that figure, bytes per object.
    mad: ?f64 = null,
    /// The same for the JS heap, where the engine tells a page (Chrome's performance.memory).
    js_bytes: ?f64 = null,
    runs: u32 = 0,
    ok: u32 = 0,
    failure: ?journal.Status = null,
    message: ?[]const u8 = null,
};

/// One engine's row of memory per element.
pub const ElementRow = struct {
    engine: EngineName,
    version: []const u8,
    /// The round its rows come from: a browser keeps its last rows, a Crane build's are its
    /// round's own (`Model.standing`'s rule).
    round: u32,
    /// Every ok run of the control and the cases read both footprints after a collection the
    /// page asked for (`forced_gc`); false when the engine let the page ask for none.
    forced_gc: bool,
    settle_ms: ?f64,
    /// The control's median difference, bytes: what each figure has subtracted.
    control_delta: ?f64,
    /// One per `ElementTable.cases`.
    figures: []const ElementFigure,
};

pub const ElementTable = struct {
    round: u32,
    /// N: the objects each case made and kept.
    count: u64,
    /// The cases, in the order they ran, without the control.
    cases: []const []const u8,
    rows: []const ElementRow,
};

/// The order of the rows: Crane's builds first, then the browsers.
const element_engines = [_]EngineName{ .crane, .crane_fast, .crane_base, .chrome, .firefox, .safari, .lightpanda, .ladybird };

/// `engine`'s retained cell for `workload` in `round`, at the engine's newest version there.
fn retainedCell(m: *const Model, round: u32, engine: EngineName, workload: []const u8) ?*const Cell {
    var best: ?*const Cell = null;
    for (m.retained) |*c| {
        if (c.round != round or c.engine != engine or !std.mem.eql(u8, c.workload, workload)) continue;
        if (best == null or std.mem.order(u8, c.latest_time, best.?.latest_time) == .gt) best = c;
    }
    return best;
}

/// Memory per element, from the retained rows of the latest round that has any: for each
/// engine and case, bytes per object - each run's (case difference - the control's median
/// difference) / N, the median over the runs. A browser without rows in that round keeps
/// its latest earlier round's; a Crane build's rows are its round's own.
pub fn elementTable(arena: Allocator, m: *const Model) !?ElementTable {
    var round: ?u32 = null;
    for (m.retained) |c| {
        if (round == null or c.round > round.?) round = c.round;
    }
    const r = round orelse return null;
    var cases: std.ArrayList([]const u8) = .empty;
    for (m.retained) |c| {
        if (c.round > r or std.mem.eql(u8, c.workload, element_control) or containsStr(cases.items, c.workload)) continue;
        try cases.append(arena, c.workload);
    }
    var count: u64 = 0;
    var rows: std.ArrayList(ElementRow) = .empty;
    for (element_engines) |e| {
        // The round this engine's rows stand from.
        var from: ?u32 = null;
        for (m.retained) |c| {
            if (c.engine != e or c.round > r) continue;
            if (e.isCrane() and c.round != r) continue;
            if (from == null or c.round > from.?) from = c.round;
        }
        const er = from orelse continue;
        const control = retainedCell(m, er, e, element_control);
        const control_delta: ?f64 = if (control) |cc| try stats.median(arena, cc.run_deltas) else null;
        const control_js: ?f64 = if (control) |cc| try stats.median(arena, cc.run_js_deltas) else null;
        var figures: std.ArrayList(ElementFigure) = .empty;
        var version: []const u8 = "";
        var forced = true;
        var any_ok = false;
        var settle: ?f64 = null;
        if (control) |cc| {
            version = cc.version;
            settle = cc.settle_ms;
            if (cc.ok > 0) any_ok = true;
            if (cc.forced_gc_runs < cc.ok) forced = false;
        }
        for (cases.items) |w| {
            var f: ElementFigure = .{};
            const cell = retainedCell(m, er, e, w) orelse {
                try figures.append(arena, f);
                continue;
            };
            version = cell.version;
            f.runs = cell.runs;
            f.ok = cell.ok;
            f.failure = cell.failure;
            f.message = cell.message;
            if (cell.settle_ms) |v| settle = v;
            if (cell.ok > 0) {
                any_ok = true;
                if (cell.forced_gc_runs < cell.ok) forced = false;
                if (count == 0) count = cell.ops;
            }
            if (cell.ops > 0) if (control_delta) |cd| {
                const n: f64 = @floatFromInt(cell.ops);
                var per: std.ArrayList(f64) = .empty;
                for (cell.run_deltas) |d| try per.append(arena, (d - cd) / n);
                if (try stats.median(arena, per.items)) |med| {
                    f.bytes = med;
                    var dev: std.ArrayList(f64) = .empty;
                    for (per.items) |v| try dev.append(arena, @abs(v - med));
                    f.mad = try stats.median(arena, dev.items);
                }
                if (control_js) |cj| if (try stats.median(arena, cell.run_js_deltas)) |jd| {
                    f.js_bytes = (jd - cj) / n;
                };
            };
            try figures.append(arena, f);
        }
        try rows.append(arena, .{
            .engine = e,
            .version = version,
            .round = er,
            .forced_gc = forced and any_ok,
            .settle_ms = settle,
            .control_delta = control_delta,
            .figures = figures.items,
        });
    }
    return .{ .round = r, .count = count, .cases = cases.items, .rows = rows.items };
}

/// A case's column heading.
fn caseLabel(workload: []const u8) []const u8 {
    const labels = [_][2][]const u8{
        .{ "elements.detached-div", "Div, kept in an array" },
        .{ "elements.attached-div", "Div, in the document" },
        .{ "elements.div-two-attributes", "Div, 2 attributes" },
        .{ "elements.text-node", "Text node" },
        .{ "elements.parser-span", "Span, parsed (innerHTML)" },
    };
    for (labels) |l| if (std.mem.eql(u8, l[0], workload)) return l[1];
    return workload;
}

/// Bytes per object: whole bytes, grouped ("2,740 B"), one decimal under 10.
fn writePerElement(w: W, b: f64) !void {
    if (@abs(b) >= 10) {
        if (b < 0) try w.writeAll("&minus;");
        try html.num(w, @intFromFloat(@round(@abs(b))));
    } else try w.print("{d:.1}", .{b});
    try w.writeAll(" B");
}

/// "Memory per element": Crane's row first, then each browser, bytes per object per case;
/// under each browser's figure, Crane's as a multiple of it; the JS heap's share where the
/// engine tells a page; the method under the table, from the rows themselves.
fn writeElementMemory(w: W, arena: Allocator, m: *const Model) !void {
    const t = (try elementTable(arena, m)) orelse return;
    if (t.rows.len == 0 or t.cases.len == 0) return;
    const crane_row: ?ElementRow = for (t.rows) |row| {
        if (row.engine == .crane) break row;
    } else null;
    try w.writeAll("<section id=\"memory-per-element\"><h2>Memory per element</h2>\n<p>What one kept node costs each engine, in bytes: the footprint of the engine&rsquo;s processes after ");
    try html.num(w, t.count);
    try w.writeAll(" nodes were made and kept, less the footprint before, less the same difference for a page that made none, divided by ");
    try html.num(w, t.count);
    try w.writeAll(". Lower is better. Under each browser&rsquo;s figure is Crane&rsquo;s as a multiple of it.</p>\n");
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing elements\"><thead><tr><th scope=\"col\">Engine</th><th scope=\"col\">Version</th>");
    for (t.cases) |c| {
        try w.writeAll("<th scope=\"col\" class=\"n\">");
        try html.text(w, caseLabel(c));
        try w.writeAll("</th>");
    }
    try w.writeAll("</tr></thead><tbody>\n");
    for (t.rows) |row| {
        try w.print("<tr><th scope=\"row\">{s}</th><td><code>", .{row.engine.label()});
        try html.text(w, row.version);
        try w.writeAll("</code>");
        if (row.round != t.round) try w.print(" (round {d})", .{row.round});
        try w.writeAll("</td>");
        for (row.figures, 0..) |f, i| {
            if (f.ok == 0 and f.runs > 0) {
                try w.writeAll("<td class=\"n fail\" title=\"");
                if (f.message) |msg| try html.text(w, msg[0..@min(msg.len, 300)]);
                try w.writeAll("\">");
                try w.writeAll(if (f.failure) |st| @tagName(st) else "failed");
                try w.writeAll("</td>");
                continue;
            }
            const b = f.bytes orelse {
                try w.writeAll("<td class=\"n\">&ndash;</td>");
                continue;
            };
            try w.writeAll("<td class=\"n\">");
            try writePerElement(w, b);
            if (f.mad) |d| if (@abs(b) > 0 and d / @abs(b) >= 0.05) {
                try w.writeAll(" <span class=\"quiet\" title=\"the runs' median absolute deviation\">&plusmn;");
                try writePerElement(w, d);
                try w.writeAll("</span>");
            };
            if (f.js_bytes) |j| {
                try w.writeAll("<br><span class=\"quiet\">JS heap ");
                try writePerElement(w, j);
                try w.writeAll("</span>");
            }
            if (!row.engine.isCrane()) if (crane_row) |cr| if (cr.figures[i].bytes) |cb| if (b > 0) {
                try w.print("<br><span class=\"quiet\">Crane {d:.1}&times;</span>", .{cb / b});
            };
            try w.writeAll("</td>");
        }
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div>\n");
    try writeElementMethod(w, arena, t);
    try w.writeAll("</section>\n");
}

/// The method, as the rows say it was measured: which engines collected before each
/// reading and how, the idle time, the runs.
/// "a", "a and b", "a, b and c".
fn writeList(w: W, items: []const []const u8) !void {
    for (items, 0..) |item, i| {
        if (i > 0) try w.writeAll(if (i + 1 == items.len) " and " else ", ");
        try w.writeAll(item);
    }
}

fn writeElementMethod(w: W, arena: Allocator, t: ElementTable) !void {
    try w.writeAll("<p class=\"chart-note\">How: one case per page (<code>tests/perf/elements.json</code>), each page in a fresh launch, so memory one case freed cannot make another&rsquo;s read smaller. A page first makes everything but the nodes - a slot for each in an array, a host element, the markup to parse - so both readings hold it. The runner reads the footprint (phys_footprint, summed over the engine&rsquo;s processes, as everywhere on this page) when the page reports, and the page reports after ");
    // Who collected and how: Crane's builds by TestUtils.gc(), Chrome by gc(); the others none.
    var crane_builds: std.ArrayList([]const u8) = .empty;
    var chrome_forced = false;
    var none: std.ArrayList([]const u8) = .empty;
    for (t.rows) |row| {
        if (!row.forced_gc) {
            try none.append(arena, row.engine.label());
            continue;
        }
        switch (row.engine) {
            .crane, .crane_fast, .crane_base, .crane_control => try crane_builds.append(arena, row.engine.label()),
            .chrome => chrome_forced = true,
            .firefox, .safari, .lightpanda, .ladybird => try none.append(arena, row.engine.label()),
        }
    }
    const any_forced = crane_builds.items.len > 0 or chrome_forced;
    if (any_forced) {
        try w.writeAll("a full collection it asks for (");
        if (crane_builds.items.len > 0) {
            try w.writeAll("<code>TestUtils.gc()</code> twice in ");
            try writeList(w, crane_builds.items);
        }
        if (chrome_forced) {
            if (crane_builds.items.len > 0) try w.writeAll("; ");
            try w.writeAll("<code>gc()</code> twice in Chrome, launched with <code>--js-flags=--expose-gc</code>");
        }
        try w.writeAll(") and then ");
    }
    var settle: ?f64 = null;
    for (t.rows) |row| {
        if (row.settle_ms) |v| settle = v;
    }
    if (settle) |v| try w.print("{d:.1} s idle", .{v / 1000.0}) else try w.writeAll("an idle time");
    if (none.items.len > 0) {
        try w.writeAll("; ");
        try writeList(w, none.items);
        try w.writeAll(" let no page ask for a collection, so their readings come after the idle time alone");
    }
    try w.writeAll(". Each figure is the median over the runs");
    var min_runs: ?u32 = null;
    var max_runs: u32 = 0;
    for (t.rows) |row| for (row.figures) |f| {
        if (f.ok == 0) continue;
        if (min_runs == null or f.ok < min_runs.?) min_runs = f.ok;
        max_runs = @max(max_runs, f.ok);
    };
    if (min_runs) |lo| {
        if (lo == max_runs) try w.print(" ({d} each)", .{lo}) else try w.print(" ({d} to {d})", .{ lo, max_runs });
    }
    try w.writeAll(", with the runs&rsquo; median absolute deviation beside it where that is 5% or more. The JS heap is Chrome&rsquo;s <code>performance.memory.usedJSHeapSize</code> (launched with <code>--enable-precise-memory-info</code>), the only engine here that tells a page its heap.");
    // The engines that render give a node in the document a layout object and a computed
    // style; Crane and Lightpanda draw nothing. Said wherever one of them has a row.
    var rendering: std.ArrayList([]const u8) = .empty;
    for (t.rows) |row| switch (row.engine) {
        .chrome, .firefox, .safari, .ladybird => try rendering.append(arena, row.engine.label()),
        else => {},
    };
    if (rendering.items.len > 0) {
        try w.writeAll(" In the engines that render - ");
        try writeList(w, rendering.items);
        try w.writeAll(" - a node in the document also gets a layout object and a computed style, so their figures for the nodes in the document and the parsed ones include rendering, which Crane and Lightpanda do not do; the nodes kept in an array, outside the document, are the DOM alone in every engine.");
    }
    // An engine whose own footprint moved a lot over the control's steps: its figures carry
    // that drift's spread (Firefox frees memory while a fresh page idles).
    for (t.rows) |row| {
        const cd = row.control_delta orelse continue;
        if (t.count == 0 or @abs(cd) / @as(f64, @floatFromInt(t.count)) < 50) continue;
        try w.print(" {s}&rsquo;s footprint moved by {d:.1} MB between the two readings of the page that made nothing (the median over its runs), which its figures have subtracted, so they carry that drift&rsquo;s spread.", .{ row.engine.label(), cd / (1024.0 * 1024.0) });
    }
    try w.writeAll("</p>\n");
}

pub const Output = struct {
    index_html: []const u8,
    card_png: []const u8,
};

pub fn render(arena: Allocator, m: *const Model, o: Options) !Output {
    var vs: [browsers.len]Versus = undefined;
    const common = try commonWorkloads(arena, m, m.latest_round);
    for (browsers, 0..) |b, i| vs[i] = try compareOver(arena, m, m.latest_round, .crane, b, common);
    var figures: card.Figures = .{ .round = m.latest_round, .common = common.len };
    for (vs, 0..) |v, i| {
        figures.time[i] = if (v.time_ratio) |r| percent(r) else null;
        figures.memory[i] = if (v.memory_ratio) |r| percent(r) else null;
    }
    // The progress: Crane's time and memory against its first round's.
    if (try sinceFirst(arena, m)) |since| {
        figures.since_time = if (since.time_ratio) |r| percent(r) else null;
        figures.since_memory = if (since.memory_ratio) |r| percent(r) else null;
    }
    const png = try card.render(arena, figures);
    const card_ref = try std.fmt.allocPrint(arena, "card.png?v={x:0>8}", .{@as(u32, @truncate(std.hash.Wyhash.hash(0, png)))});

    var out: Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    try writePage(w, arena, m, &vs, o, card_ref);
    return .{ .index_html = out.written(), .card_png = png };
}

fn writePage(w: W, arena: Allocator, m: *const Model, vs: []const Versus, o: Options, card_ref: []const u8) !void {
    const since = try sinceFirst(arena, m);
    try w.writeAll(
        \\<!doctype html>
        \\<html lang="en">
        \\<head>
        \\<meta charset="utf-8">
        \\<meta name="viewport" content="width=device-width, initial-scale=1">
        \\
    );
    try w.print("<title>Crane performance: round {d}</title>\n<meta name=\"description\" content=\"", .{m.latest_round});
    try writeDescription(w, m, vs, since);
    try w.writeAll("\">\n<meta name=\"color-scheme\" content=\"light dark\">\n");
    try w.print("<link rel=\"stylesheet\" href=\"{s}site.css\">\n<link rel=\"icon\" href=\"data:,\">\n", .{o.assets});
    try writeSocial(w, m, vs, since, o, card_ref);
    try w.writeAll(style);
    try w.writeAll("</head>\n<body>\n<main class=\"doc perf\" id=\"main\">\n<header class=\"head\">\n<h1>Crane <span class=\"h1-rest\">Performance</span></h1>\n");
    try w.print("<p class=\"subtitle\">Round {d}: Crane beside Chrome, Firefox, Safari, Lightpanda and Ladybird, the same pages in every engine, CPU and memory.", .{m.latest_round});
    if (hasEngine(m, m.latest_round, .crane_fast)) try w.writeAll(" Crane is its release build, ReleaseSafe; a ReleaseFast build runs beside it as a column of its own.");
    try writeCarried(w, m, m.latest_round, true);
    if (craneTarget(m, m.latest_round)) |t| {
        try w.writeAll(" Crane is built for one fixed CPU, <code>");
        try html.text(w, t);
        try w.writeAll("</code>, never its build host&rsquo;s.");
    }
    if (hostOf(m)) |h| {
        try w.writeAll(" Measured on ");
        try html.text(w, h.cpu);
        try w.print(", {d} cores, ", .{h.cores});
        try html.text(w, h.os);
        try w.writeAll(".");
    }
    try w.print(" <a href=\"{s}\">WPT results</a>.</p>\n</header>\n", .{o.assets});

    try writeHeadline(w, arena, m, vs, m.latest_round);
    try writeProgress(w, arena, m);
    try writeElementMemory(w, arena, m);
    try writeDrift(w, arena, m);
    try writeBaseTip(w, arena, m);
    if (o.remeasured) |rm| try writeRemeasured(w, arena, m, rm);
    try writeReleaseFast(w, arena, m);
    try writeEngines(w, arena, m);
    try writeRound(w, arena, m);
    try writeCraneHistory(w, arena, m);
    try writeHistory(w, arena, m);
    try writeCraneOnly(w, arena, m);
    try writeMethod(w, hasEngine(m, m.latest_round, .crane_fast), craneTarget(m, m.latest_round));
    try w.writeAll("<footer class=\"foot\"><p>Written as HTML by <code>tools/perf_bench</code> from the benchmark journals (docs/performance.md).</p></footer>\n</main>\n</body>\n</html>\n");
}

pub const style =
    \\<style>
    \\.perf { margin: 0 auto; }
    \\.perf h2 { margin-top: 2.2rem; }
    \\.perf .ratio-good { color: var(--pass, #2e7d32); }
    \\.perf .ratio-bad { color: var(--fail, #b3261e); }
    \\.perf .fail { color: var(--fail, #b3261e); }
    \\.perf td.flags code { font-size: 0.78rem; overflow-wrap: anywhere; }
    \\.perf .listing tbody th { width: auto; }
    \\.perf .listing thead th { padding: 0.32rem 0.75rem; }
    \\.perf { --trend: #2a78d6; }
    \\@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) .perf { --trend: #3987e5; } }
    \\:root[data-theme="dark"] .perf { --trend: #3987e5; }
    \\.perf .trend-pair { display: grid; grid-template-columns: repeat(auto-fit, minmax(16rem, 1fr)); gap: 0 2.5rem; max-width: 52rem; }
    \\.perf .trend { margin: 1rem 0 0; }
    \\.perf .trend-title { margin: 0 0 0.35rem; font: 400 0.9rem/1.35 var(--sans); color: var(--ink-2); }
    \\.perf .trend-title strong { color: var(--ink); font-weight: 600; }
    \\.trend-svg .trend-line { fill: none; stroke: var(--trend); stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
    \\.trend-svg .trend-dot { fill: var(--trend); stroke: var(--paper); stroke-width: 2; }
    \\.trend-svg .ref { stroke: var(--ink-2); stroke-width: 1; }
    \\.trend-svg .trend-value { font-size: 12px; font-weight: 600; fill: var(--ink); }
    \\.trend-svg .x-round { fill: var(--ink); font-weight: 600; }
    \\.trend-svg .x-title { font-size: 10px; }
    \\.trend-svg .x-date { font-size: 10px; }
    \\.trend-svg .x-commit { font-family: var(--mono); font-size: 9.5px; }
    \\.perf .chart-note, .perf .gap-legend { max-width: var(--measure); font: 400 0.88rem/1.45 var(--sans); color: var(--ink-2); }
    \\.perf .gap td.n { color: var(--ink); }
    \\.perf .gap td.ratio-good { color: var(--pass, #2e7d32); } .perf .gap td.ratio-bad { color: var(--fail, #b3261e); }
    \\.perf .gap thead th[scope="colgroup"] { text-align: center; }
    \\.perf .gap-wrap { display: inline-block; max-width: 100%; max-height: none; vertical-align: top; }
    \\.perf .listing.gap { width: auto; }
    \\.perf .listing.gap tbody th { padding-right: 2rem; }
    \\@media (max-width: 52rem) {
    \\  .perf .gap-wrap { display: block; }
    \\  .perf .listing.gap { width: 100%; }
    \\  .perf .listing.gap tbody tr { display: block; padding: 0.5rem 0.6rem; }
    \\  .perf .listing.gap tbody th { display: block; margin-bottom: 0.3rem; padding: 0; }
    \\  .perf .listing.gap tbody td { display: flex; align-items: baseline; gap: 0.45rem; padding: 0.12rem 0; }
    \\  .perf .listing.gap tbody td::before { content: attr(data-label); margin-right: auto; color: var(--ink-2); }
    \\  .perf .versus-wrap { max-height: none; }
    \\  .perf .listing.versus tbody tr { display: block; padding: 0.5rem 0.6rem; }
    \\  .perf .listing.versus tbody th { display: block; margin-bottom: 0.3rem; padding: 0; }
    \\  .perf .listing.versus tbody td { display: flex; align-items: baseline; gap: 0.45rem; padding: 0.12rem 0; text-align: right; }
    \\  .perf .listing.versus tbody td::before { content: attr(data-label); margin-right: auto; color: var(--ink-2); }
    \\}
    \\.spark { width: 96px; height: 26px; }
    \\.spark .spark-line { stroke: var(--ink-2); stroke-width: 1.5; }
    \\.spark .spark-dot { fill: var(--ink); }
    \\.perf .round-notes { font: 400 0.92rem/1.45 var(--sans); }
    \\</style>
    \\
;

/// The earliest round some browser's rows in `round` come from, when any
/// come from an earlier round (`Model.standing`).
fn carriedFrom(m: *const Model, round: u32) ?u32 {
    var out: ?u32 = null;
    for (browsers) |b| {
        const r = m.standing(round, b) orelse continue;
        if (r != round and (out == null or r < out.?)) out = r;
    }
    return out;
}

/// The sentence naming the browsers whose rows in `round` are an earlier round's. When every
/// browser's are, only Crane ran; when some browsers ran again (they had updated) and others
/// did not, it names the ones that did not (round 14: Safari alone).
fn writeCarried(w: W, m: *const Model, round: u32, lead: bool) !void {
    var carried: usize = 0;
    var ran: usize = 0;
    for (browsers) |b| {
        const r = m.standing(round, b) orelse continue;
        if (r != round) carried += 1 else ran += 1;
    }
    if (carried == 0) return;
    const from = carriedFrom(m, round).?;
    if (ran == 0) {
        if (lead) {
            try w.print(" Only Crane ran in this round; the browsers&rsquo; rows are round {d}&rsquo;s (a browser runs again when it updates).", .{from});
        } else try w.print(" The browsers&rsquo; figures are round {d}&rsquo;s.", .{from});
        return;
    }
    try w.writeAll(if (lead) " The browsers that had updated ran again in this round; " else " ");
    var first = true;
    for (browsers) |b| {
        const r = m.standing(round, b) orelse continue;
        if (r == round) continue;
        if (!first) try w.writeAll(", ");
        first = false;
        try w.writeAll(b.label());
    }
    try w.print("&rsquo;s rows are round {d}&rsquo;s (a browser runs again when it updates).", .{from});
}

/// The CPU target `round`'s Crane rows name (`Engine.target_cpu`), if any.
fn craneTarget(m: *const Model, round: u32) ?[]const u8 {
    for (m.cells) |c| if (c.round == round and c.engine == .crane) if (c.engine_info.target_cpu) |t| return t;
    return null;
}

fn hostOf(m: *const Model) ?journal.Host {
    for (m.cells) |c| if (c.round == m.latest_round) return c.host;
    return null;
}

fn writeDescription(w: W, m: *const Model, vs: []const Versus, since: ?Versus) !void {
    try w.print("Crane performance, round {d}: ", .{m.latest_round});
    var any = false;
    for (vs) |v| {
        const t = v.time_ratio orelse continue;
        if (any) try w.writeAll("; ");
        any = true;
        try w.print("{d}% of {s}'s time", .{ percent(t), v.browser.label() });
        if (v.memory_ratio) |mr| try w.print(" and {d}% of its memory", .{percent(mr)});
    }
    if (!any) try w.writeAll("no browser comparison yet");
    try w.writeAll(" (geometric means over the workloads both ran; lower is better for Crane).");
    if (since) |sv| if (sv.time_ratio) |t| {
        try w.print(" Since round {d}: {d}% of its time", .{ sv.round.?, percent(t) });
        if (sv.memory_ratio) |mr| try w.print(" and {d}% of its memory", .{percent(mr)});
        try w.writeAll(".");
    };
    try w.writeAll(" Crane is a headless web platform engine in Zig.");
}

fn writeSocial(w: W, m: *const Model, vs: []const Versus, since: ?Versus, o: Options, card_ref: []const u8) !void {
    try w.writeAll("<link rel=\"canonical\" href=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try w.writeAll("\">\n<meta property=\"og:type\" content=\"website\">\n<meta property=\"og:site_name\" content=\"Crane\">\n");
    try w.print("<meta property=\"og:title\" content=\"Crane performance: round {d}\">\n<meta property=\"og:description\" content=\"", .{m.latest_round});
    try writeDescription(w, m, vs, since);
    try w.writeAll("\">\n<meta property=\"og:url\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try w.writeAll("\">\n<meta property=\"og:image\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try html.text(w, card_ref);
    try w.writeAll("\">\n<meta property=\"og:image:type\" content=\"image/png\">\n<meta property=\"og:image:width\" content=\"1200\">\n<meta property=\"og:image:height\" content=\"630\">\n");
    try w.writeAll("<meta property=\"og:image:alt\" content=\"Crane's time and memory as a percentage of Chrome's, Firefox's, Safari's, Lightpanda's and Ladybird's.\">\n");
    try w.print("<meta name=\"twitter:card\" content=\"summary_large_image\">\n<meta name=\"twitter:title\" content=\"Crane performance: round {d}\">\n<meta name=\"twitter:description\" content=\"", .{m.latest_round});
    try writeDescription(w, m, vs, since);
    try w.writeAll("\">\n<meta name=\"twitter:image\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try html.text(w, card_ref);
    try w.writeAll("\">\n");
}

fn ratioClass(r: f64) []const u8 {
    return if (r <= 1.0) "ratio-good" else "ratio-bad";
}

fn writeHeadline(w: W, arena: Allocator, m: *const Model, vs: []const Versus, round: u32) !void {
    const common = try commonWorkloads(arena, m, round);
    try w.print("<section id=\"headline\"><h2>Crane against each browser</h2>\n<p>Crane&rsquo;s time and memory as a percentage of the browser&rsquo;s: the geometric mean of Crane&rsquo;s figure divided by the browser&rsquo;s, over the {d} workloads every browser ran, the same set for every row (a browser that ran fewer workloads sets the set; the counts below are those that also have the figure). Below 100% Crane uses less. Crane is the release build, ReleaseSafe, the production build; any other build of Crane has a section of its own and is never in these figures. Start-up and the harness&rsquo;s own floor are rows of their own below, not in these figures.</p>\n", .{common.len});
    try w.writeAll("<div class=\"table-wrap versus-wrap\"><table class=\"listing versus\"><thead><tr><th scope=\"col\">Browser</th><th scope=\"col\">Version</th><th scope=\"col\" class=\"n\">Time</th><th scope=\"col\" class=\"n\">Workloads</th><th scope=\"col\" class=\"n\">Memory</th><th scope=\"col\" class=\"n\">Workloads</th></tr></thead><tbody>\n");
    for (vs) |v| {
        // Each cell names its figure (data-label): at phone width the table's head is hidden and
        // each figure is a line of its own with its label (the page's style, `.listing.versus`).
        try w.print("<tr><th scope=\"row\">{s}</th><td data-label=\"Version\">", .{v.browser.label()});
        if (v.version) |ver| try html.text(w, ver) else try w.writeAll("not run");
        // A browser's rows from an earlier round (a Crane-only round).
        if (v.version != null) if (v.round) |r| if (r != round) try w.print(" (round {d})", .{r});
        try w.writeAll("</td>");
        if (v.time_ratio) |r| try w.print("<td class=\"n {s}\" data-label=\"Time\">{d}%</td>", .{ ratioClass(r), percent(r) }) else try w.writeAll("<td class=\"n\" data-label=\"Time\">&ndash;</td>");
        try w.print("<td class=\"n\" data-label=\"Time, workloads\">{d}</td>", .{v.time_n});
        if (v.memory_ratio) |r| try w.print("<td class=\"n {s}\" data-label=\"Memory\">{d}%</td>", .{ ratioClass(r), percent(r) }) else try w.writeAll("<td class=\"n\" data-label=\"Memory\">&ndash;</td>");
        try w.print("<td class=\"n\" data-label=\"Memory, workloads\">{d}</td></tr>\n", .{v.memory_n});
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

/// Crane's progress (`progress`), from the second round on, in two parts (the user, 2026-11-07:
/// the chart of one line per browser with a CPU-target point "is confusing for tracking Crane's
/// progress"):
/// - "Crane over time", first: two small charts, time and memory, ONE line each - Crane's
///   geometric mean as a share of its first round's, a point per measurement round labelled with
///   its value (`chart.trendChart`); a footnote, never a point, for a round that changed the CPU
///   target (`targetChanges`); and what each round changed, with its figures (`round_notes`);
/// - "The gap to the browsers": a table of Crane's time and memory as a multiple of each
///   browser's, round by round, against each browser's rows as they stood (`Model.standing`, the
///   headline's rows), coloured by the change from the round before (`changeOf`).
fn writeProgress(w: W, arena: Allocator, m: *const Model) !void {
    const pts = try progress(arena, m);
    if (pts.len < 2) return;
    const first = pts[0].round;
    try w.print("<section id=\"progress\"><h2>Progress</h2>\n<h3>Crane over time</h3>\n<p>Crane&rsquo;s own time and memory in each measurement round as a share of round {d}&rsquo;s: the geometric mean, over the workloads both rounds ran, of each workload&rsquo;s figure over its round-{d} figure (memory is the steady footprint). Round {d} is 100%; lower is better.</p>\n<div class=\"trend-pair\">\n", .{ first, first, first });
    var cpoints: std.ArrayList(chart.Point) = .empty;
    for (pts) |p| try cpoints.append(arena, .{ .label = try std.fmt.allocPrint(arena, "Round {d}", .{p.round}), .short = try std.fmt.allocPrint(arena, "{d}", .{p.round}), .date = p.date, .commit = p.commit });
    // Each change of the program Crane is timed as (GitHub #549) breaks the line where it lands.
    const changes = try programChanges(arena, m);
    var breaks: std.ArrayList(chart.Break) = .empty;
    for (changes) |c| for (pts, 0..) |p, i| if (p.round == c.round and i > 0) {
        try breaks.append(arena, .{ .before = i, .label = try programBreakLabel(arena, c) });
    };
    for ([_]Measure{ .time, .steady }) |measure| {
        const what = if (measure == .time) "time" else "memory";
        var values: std.ArrayList(?f64) = .empty;
        var titles: std.ArrayList([]const u8) = .empty;
        for (pts) |p| {
            const r = if (measure == .time) p.since.time_ratio else p.since.memory_ratio;
            const n = if (measure == .time) p.since.time_n else p.since.memory_n;
            try values.append(arena, r);
            try titles.append(arena, if (r) |x| try std.fmt.allocPrint(arena, "Round {d}, {s}, Crane {s}: {d:.1}% of round {d}'s {s} (over {d} workloads)", .{ p.round, p.date, p.commit, x * 100, first, what, n }) else "");
        }
        try w.print("<figure class=\"chart trend\"><figcaption class=\"trend-title\"><strong>{s}</strong> as a share of round {d}&rsquo;s &middot; lower is better</figcaption>", .{ if (measure == .time) "Time" else "Memory", first });
        const aria = try std.fmt.allocPrint(arena, "Crane's {s} as a share of round {d}'s over {d} rounds, from round {d} to round {d}; lower is better. The figures are in the list below.", .{ what, first, pts.len, first, pts[pts.len - 1].round });
        try chart.trendChart(w, cpoints.items, .{ .aria = aria, .values = values.items, .titles = titles.items, .x_title = "Round", .breaks = breaks.items });
        try w.writeAll("</figure>\n");
    }
    try w.writeAll("</div>\n");
    try writeTargetNotes(w, try targetChanges(arena, m));
    try writeWarmupNotes(w, try warmupChanges(arena, m));
    try writeProgramNotes(w, changes, "", &instrument_steps);
    try w.writeAll("<ul class=\"round-notes\">\n");
    for (pts, 0..) |p, i| {
        try w.print("<li><strong>Round {d}</strong>, ", .{p.round});
        try html.text(w, p.date);
        try w.writeAll(", Crane <code>");
        try html.text(w, p.commit);
        try w.writeAll("</code> for <code>");
        try html.text(w, p.target orelse "a CPU not recorded");
        try w.writeAll("</code>");
        if (i == 0) try w.writeAll(", the reference (100%)") else {
            try w.writeAll(", time ");
            try writePercent1(w, p.since.time_ratio);
            try w.writeAll(" and memory ");
            try writePercent1(w, p.since.memory_ratio);
            try w.print(" of round {d}&rsquo;s (over {d} and {d} workloads)", .{ first, p.since.time_n, p.since.memory_n });
        }
        if (roundNote(p.round)) |note| {
            try w.writeAll(": ");
            try html.text(w, note);
        } else try w.writeAll(".");
        try w.writeAll("</li>\n");
    }
    try w.writeAll("</ul>\n");
    try writeGap(w, arena, pts);
    try w.writeAll("</section>\n");
}

/// Whether a geometric mean of one build over another is within the noise limit (`drift_limit`).
fn withinNoise(ratio: ?f64) bool {
    const r = ratio orelse return false;
    return @abs(r - 1.0) <= drift_limit;
}

/// The footnote beside the progress charts for each round that changed the CPU target
/// (`targetChanges`): a methodology control, said in a sentence, never drawn as a point.
fn writeTargetNotes(w: W, changes: []const TargetChange) !void {
    for (changes) |c| {
        try w.print("<p class=\"chart-note\">From round {d} Crane is built for one fixed CPU target, <code>", .{c.round});
        try html.text(w, c.target);
        try w.print("</code>; re-measuring round {d}&rsquo;s source for it changed time by ", .{c.source_round});
        try writeTimes3(w, c.versus.time_ratio);
        try w.writeAll(" and memory by ");
        try writeTimes3(w, c.versus.memory_ratio);
        if (withinNoise(c.versus.time_ratio) and withinNoise(c.versus.memory_ratio))
            try w.print(", within noise (both within {d:.0}%).</p>\n", .{drift_limit * 100})
        else
            try w.print(", beyond the {d:.0}% noise limit.</p>\n", .{drift_limit * 100});
    }
}

/// A round from which Crane's timed workloads warm up for a different least time
/// (`warmupFloor`), and the floor before it (0: a count of runs alone).
pub const WarmupChange = struct { round: u32, min_runs: u32, min_ms: f64, before_ms: f64 };

/// The warm-up floor in time of Crane's (`crane`) timed rows in `round`: the
/// floor any of them carries, null where none carries one.
pub fn warmupFloor(m: *const Model, round: u32) ?WarmupChange {
    for (m.cells) |c| {
        if (c.round != round or c.engine != .crane or c.kind != .timed) continue;
        const ms = c.warmup_min_ms orelse continue;
        return .{ .round = round, .min_runs = c.warmup_min_runs orelse 0, .min_ms = ms, .before_ms = 0 };
    }
    return null;
}

/// Each round whose warm-up floor differs from the round before it: a change of
/// method the report marks where it lands (`writeWarmupNotes`).
pub fn warmupChanges(arena: Allocator, m: *const Model) ![]const WarmupChange {
    var out: std.ArrayList(WarmupChange) = .empty;
    // A round with no Crane rows (none of `crane`) neither changes the floor
    // nor resets it; a round of rows from before the floor was recorded is 0.
    var before: ?f64 = null;
    for (m.rounds) |r| {
        if (!hasEngine(m, r, .crane)) continue;
        const floor = warmupFloor(m, r);
        const ms = if (floor) |f| f.min_ms else 0;
        if (before) |b| if (ms != b and ms > 0) {
            var change = floor.?;
            change.before_ms = b;
            try out.append(arena, change);
        };
        before = ms;
    }
    return out.items;
}

/// The footnote for each change of the warm-up floor (`warmupChanges`): a method
/// change, said in a sentence where it lands, never drawn as a point.
fn writeWarmupNotes(w: W, changes: []const WarmupChange) !void {
    for (changes) |c| {
        try w.print("<p class=\"chart-note\">From round {d} each timed workload warms up for at least {d:.0} ms", .{ c.round, c.min_ms });
        if (c.before_ms > 0) try w.print(" ({d:.0} ms before)", .{c.before_ms});
        try w.print(" as well as its {d} runs before it is timed: after the idle time before a workload the CPU&rsquo;s clock is still rising, and a workload whose runs are short was timed on the rise (GitHub #76). From round {d} on, time, instructions and the round&rsquo;s memory figures read differently - a change of method, not of Crane: a row whose runs are short reads faster; a row that leaves garbage retires more instructions between its marks, as V8&rsquo;s background collector now runs during the samples and the count is the whole process&rsquo;s, while the main thread&rsquo;s time is not; and the memory figures follow what the longer warm-up left. Every engine in a round runs the same harness, so its engines still compare with one another; a lane&rsquo;s cost pair reads memory on a pass that keeps the runs alone, so its memory verdicts are unchanged.</p>\n", .{ c.min_runs, c.round });
    }
}

/// A round from which Crane (`crane`) is timed as another program: its rows'
/// binary has another file name than the round's before (GitHub #549: the
/// crane, the browser that ships, in place of the retired console, repl). A
/// change of instrument, marked where it lands (`writeProgramNotes`) and, on
/// a chart, as a break in the line.
pub const ProgramChange = struct { round: u32, from: []const u8, to: []const u8 };

/// The instrument step of a change of program, measured at one commit: the
/// earlier program as the base and the later one as the tip, one window
/// ([ruling norepl1-1] Q8), its figures the tip over the base.
pub const InstrumentStep = struct {
    from: []const u8,
    to: []const u8,
    /// The one commit both were built from, and the window's date.
    commit: []const u8,
    date: []const u8,
    /// Geometric means over `n` workloads, the later program over the earlier.
    instr_ratio: f64,
    time_ratio: ?f64 = null,
    /// The workloads the instruction mean is over, and the time mean's where
    /// it differs (0: the same).
    n: u32,
    time_n: u32 = 0,
};

/// The measured instrument steps, each written beside its change.
pub const instrument_steps = [_]InstrumentStep{
    // Lane norepl1's batch 3b ([ruling norepl1-1] Q8): b8c825f5e's release
    // repl as the base, its release crane as the tip (-Dcpu=baseline, both
    // built in one mirror on linux-2), the base's perf_bench window
    // --verdict=instructions --same-commit --steps=D,C, seven launches a
    // side, the whole suite, on linux-2 beside the builds, 1:46-2:53 AM ET
    // 2026-12-17: within the bar on instructions, no row over; SPREAD
    // instructions 0.0031 / 0.0001 (wpt-results/lanes/norepl1/evidence/step/).
    .{ .from = "repl", .to = "crane", .commit = "b8c825f5e", .date = "2026-12-17", .instr_ratio = 1.0009, .time_ratio = 1.0059, .n = 197, .time_n = 200 },
};

/// The file name of the binary Crane's (`crane`) rows of `round` were timed
/// as; null where the round has none. A gc_bench row's binary is gc_bench.
pub fn craneProgram(m: *const Model, round: u32) ?[]const u8 {
    for (m.cells) |c| {
        if (c.round != round or c.engine != .crane or c.kind == .gc_bench) continue;
        return std.fs.path.basename(c.engine_info.binary);
    }
    return null;
}

/// Each round whose Crane rows were timed as another program than the round
/// before's (`craneProgram`).
pub fn programChanges(arena: Allocator, m: *const Model) ![]const ProgramChange {
    var out: std.ArrayList(ProgramChange) = .empty;
    // A round with no Crane rows neither changes the program nor resets it.
    var before: ?[]const u8 = null;
    for (m.rounds) |r| {
        const program = craneProgram(m, r) orelse continue;
        if (before) |b| if (!std.mem.eql(u8, b, program)) try out.append(arena, .{ .round = r, .from = b, .to = program });
        before = program;
    }
    return out.items;
}

/// The label of a change of program's break on a progress chart:
/// "instrument change: repl -> crane".
pub fn programBreakLabel(arena: Allocator, change: ProgramChange) ![]const u8 {
    return std.fmt.allocPrint(arena, "instrument change: {s} -> {s}", .{ change.from, change.to });
}

/// The footnote for each change of program (`programChanges`), its round
/// written with `suffix` ("L" on the Linux page), and the step's figures
/// where `steps` has them: a change of instrument, said where it lands.
pub fn writeProgramNotes(w: W, changes: []const ProgramChange, suffix: []const u8, steps: []const InstrumentStep) !void {
    for (changes) |c| {
        try w.print("<p class=\"chart-note\" id=\"program-change-{d}\">From round {d}{s} Crane is timed as <code>", .{ c.round, c.round, suffix });
        try html.text(w, c.to);
        try w.writeAll("</code>, where the rounds before it timed <code>");
        try html.text(w, c.from);
        try w.writeAll("</code>");
        const retired = std.mem.eql(u8, c.from, "repl") and std.mem.eql(u8, c.to, "crane");
        if (retired) try w.writeAll(" - its own binary, the browser that ships, in place of the retired console (GitHub #549). The two are built from one source over one build graph; the crane links its DevTools and MCP servers and starts neither");
        try w.writeAll(": a change of instrument, not of Crane, and the progress line breaks there.");
        for (steps) |st| {
            if (!std.mem.eql(u8, st.from, c.from) or !std.mem.eql(u8, st.to, c.to)) continue;
            try w.writeAll(" At one commit, <code>");
            try html.text(w, st.commit);
            try w.writeAll("</code> (");
            try html.text(w, st.date);
            try w.writeAll("), the ");
            try html.text(w, if (retired) "crane" else st.to);
            try w.print(" retired {d:.3}&times; the {s}&rsquo;s instructions", .{ st.instr_ratio, if (retired) "console" else st.from });
            if (st.time_ratio) |t| try w.print(" and took {d:.3}&times; its wall time", .{t});
            if (st.time_n != 0 and st.time_n != st.n and st.time_ratio != null)
                try w.print(" (geometric means over {d} workloads for the instructions and {d} for the time, one Linux window).", .{ st.n, st.time_n })
            else
                try w.print(" (geometric means over {d} workloads, one Linux window).", .{st.n});
            break;
        }
        try w.writeAll("</p>\n");
    }
}

fn writeTimes3(w: W, ratio: ?f64) !void {
    if (ratio) |r| try w.print("{d:.3}&times;", .{r}) else try w.writeAll("&ndash;");
}

/// "The gap to the browsers": per browser with any figure, Crane's time and memory as a multiple
/// of the browser's in each round (the headline's `compare`, against the rows standing then).
fn writeGap(w: W, arena: Allocator, pts: []const ProgressPoint) !void {
    try w.writeAll("<h3>The gap to the browsers</h3>\n<p>Crane&rsquo;s time and memory as a multiple of each browser&rsquo;s, round by round: the headline&rsquo;s geometric means, each round against the browsers&rsquo; rows as they stood then (each browser&rsquo;s last-measured rows).</p>\n");
    try w.print("<p class=\"gap-legend\">1.00&times; = the browser&rsquo;s own time (or memory); lower is better. Green: lower than the round before; red: higher; a change within {d:.0}%, the drift control&rsquo;s noise limit, is not coloured.</p>\n", .{drift_limit * 100});
    const n = pts.len;
    try w.print("<div class=\"table-wrap gap-wrap\"><table class=\"listing gap\"><thead><tr><th scope=\"col\" rowspan=\"2\">Browser</th><th scope=\"colgroup\" colspan=\"{d}\" class=\"n\">Time</th><th scope=\"colgroup\" colspan=\"{d}\" class=\"n\">Memory</th></tr>\n<tr>", .{ n, n });
    for (0..2) |_| for (pts) |p| try w.print("<th scope=\"col\" class=\"n\">Round {d}</th>", .{p.round});
    try w.writeAll("</tr></thead><tbody>\n");
    for (browsers, 0..) |b, bi| {
        const any = for (pts) |p| {
            if (p.vs[bi].time_ratio != null or p.vs[bi].memory_ratio != null) break true;
        } else false;
        if (!any) continue;
        // The row names the browser as it stands in the latest round; a cell whose rows were
        // another version says so in its tooltip.
        const latest_version = pts[n - 1].vs[bi].version;
        try w.print("<tr><th scope=\"row\">{s}", .{b.label()});
        if (latest_version) |v| {
            try w.writeAll(" <span class=\"quiet\">");
            try html.text(w, v);
            try w.writeAll("</span>");
        }
        try w.writeAll("</th>");
        for ([_]Measure{ .time, .steady }) |measure| {
            for (pts, 0..) |p, i| {
                const v = p.vs[bi];
                const pick = struct {
                    fn f(x: Versus, ms: Measure) ?f64 {
                        return if (ms == .time) x.time_ratio else x.memory_ratio;
                    }
                }.f;
                const label = try std.fmt.allocPrint(arena, "{s}, round {d}", .{ if (measure == .time) "Time" else "Memory", p.round });
                var title: []const u8 = "";
                if (v.version) |ver| if (latest_version == null or !std.mem.eql(u8, ver, latest_version.?)) {
                    title = try std.fmt.allocPrint(arena, "against {s} {s}, round {d}'s rows", .{ b.label(), ver, v.round orelse p.round });
                };
                try writeGapCell(w, label, title, pick(v, measure), if (i == 0) null else pick(pts[i - 1].vs[bi], measure));
            }
        }
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div>\n");
}

/// One cell of the gap: "5.97x", from the second round on green when lower than the round before,
/// red when higher, uncoloured within the noise limit (`changeOf`). What it was is the column beside
/// it, never repeated in the cell (the integrator, 2026-11-07).
fn writeGapCell(w: W, label: []const u8, title: []const u8, cur: ?f64, prev: ?f64) !void {
    const c = cur orelse {
        try w.writeAll("<td class=\"n\" data-label=\"");
        try html.text(w, label);
        try w.writeAll("\">&ndash;</td>");
        return;
    };
    const class = switch (changeOf(prev, c)) {
        .better => "n ratio-good",
        .worse => "n ratio-bad",
        .none, .steady => "n",
    };
    try w.print("<td class=\"{s}\" data-label=\"", .{class});
    try html.text(w, label);
    try w.writeAll("\"");
    if (title.len > 0) {
        try w.writeAll(" title=\"");
        try html.text(w, title);
        try w.writeAll("\"");
    }
    try w.print(">{d:.2}&times;</td>", .{c});
}

fn writePercent1(w: W, ratio: ?f64) !void {
    if (ratio) |r| try w.print("{d:.1}%", .{r * 100}) else try w.writeAll("&ndash;");
}

/// A Crane-only round's drift control (`controlDrift`): the binary an
/// earlier round measured, run again in this round's window, against that
/// round's rows - within noise, or this round's rows are not comparable with
/// the browsers' from that round. And where the round has a base of the
/// control's commit for another CPU target, what that target alone did
/// (`targetAlone`).
fn writeDrift(w: W, arena: Allocator, m: *const Model) !void {
    const round = m.latest_round;
    const cd = (try controlDrift(arena, m, round)) orelse return;
    try w.writeAll("<section id=\"drift\"><h2>Drift control</h2>\n<p>Crane control is the binary <code>");
    try html.text(w, cd.version);
    try w.writeAll("</code>");
    if (cd.target_cpu) |t| {
        try w.writeAll(", built for <code>");
        try html.text(w, t);
        try w.writeAll("</code>,");
    }
    const earlier = cd.earlier_round orelse {
        try w.writeAll(" run in this round&rsquo;s window, but no earlier round measured these bytes (SHA-256 <code>");
        try html.text(w, cd.sha256[0..@min(cd.sha256.len, 12)]);
        try w.writeAll("</code>): <strong class=\"fail\">no drift control</strong>.</p>\n</section>\n");
        return;
    };
    const d = cd.drift;
    try w.print(" which round {d} measured as Crane, run again alternating with this round&rsquo;s Crane builds. Its time was ", .{earlier});
    try writePercent1(w, d.time_ratio);
    try w.writeAll(" and its memory ");
    try writePercent1(w, d.memory_ratio);
    try w.print(" of round {d}&rsquo;s (geometric means over {d} and {d} workloads): ", .{ earlier, d.time_n, d.memory_n });
    try w.writeAll(if (d.within) "<strong>within noise</strong>" else "<strong class=\"fail\">not within noise</strong>");
    try w.print(" (both means within {d:.0}% of 100%; {d} workload{s} outside {s} own band of 10% or three times the runs&rsquo; spread). ", .{ drift_limit * 100, d.outside, if (d.outside == 1) "" else "s", if (d.outside == 1) "its" else "their" });
    // What the control decides depends on whether the browsers' rows are carried (`standingOf`):
    // carried, it decides whether this round's Crane rows may stand beside them; measured in this
    // window too (round 13), nothing is carried, and it measures how far the host and the method
    // moved Crane's figures.
    if (try standingOf(arena, m, round) == .measured_together) {
        try w.print("Every browser ran in this round&rsquo;s own window, so no earlier round&rsquo;s rows stand beside this round&rsquo;s: the control shows how far the host and the method moved Crane&rsquo;s figures since round {d}, not whether these rows may stand.</p>\n", .{earlier});
    } else {
        try w.print("Only a control within noise lets this round&rsquo;s rows stand beside the browsers&rsquo; round-{d} rows.</p>\n", .{earlier});
    }
    const ta = try targetAlone(arena, m, round);
    if (ta) |t| {
        try w.writeAll("<p>Crane base is the same source built for <code>");
        try html.text(w, t.base_target);
        try w.writeAll("</code>, the control for <code>");
        try html.text(w, t.control_target);
        try w.writeAll("</code>: its time was ");
        try writePercent1(w, t.versus.time_ratio);
        try w.writeAll(" and its memory ");
        try writePercent1(w, t.versus.memory_ratio);
        try w.print(" of the control&rsquo;s (over {d} and {d} workloads) - what the CPU target alone did. Round {d}&rsquo;s Crane rows were the control&rsquo;s build.</p>\n", .{ t.versus.time_n, t.versus.memory_n, earlier });
    }
    try w.print("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\" class=\"n\">Time, round {d}</th><th scope=\"col\" class=\"n\">Time, control</th><th scope=\"col\" class=\"n\">Control / round {d}</th><th scope=\"col\" class=\"n\">Memory, round {d}</th><th scope=\"col\" class=\"n\">Memory, control</th><th scope=\"col\" class=\"n\">Control / round {d}</th>", .{ earlier, earlier, earlier, earlier });
    if (ta != null) try w.writeAll("<th scope=\"col\" class=\"n\">Time, base</th><th scope=\"col\" class=\"n\">Base / control</th><th scope=\"col\" class=\"n\">Memory, base</th><th scope=\"col\" class=\"n\">Base / control</th>");
    try w.writeAll("</tr></thead><tbody>\n");
    for (try m.workloads(arena, round)) |wl| {
        if (!inHeadline(wl)) continue;
        const c = m.current(round, .crane_control, wl) orelse continue;
        if (c.kind == .gc_bench) continue;
        const r = m.current(earlier, .crane, wl);
        try w.writeAll("<tr><th scope=\"row\"><code>");
        try html.text(w, wl);
        try w.writeAll("</code></th>");
        try writeTimeCell(w, r);
        try writeTimeCell(w, c);
        try writeRatio(w, c.timeFigure(), if (r) |x| x.timeFigure() else null);
        try writeMemoryCell(w, r);
        try writeMemoryCell(w, c);
        try writeMeasureRatio(w, c, r, .steady);
        if (ta != null) {
            const b = m.current(round, .crane_base, wl);
            try writeTimeCell(w, b);
            try writeRatio(w, if (b) |x| x.timeFigure() else null, c.timeFigure());
            try writeMemoryCell(w, b);
            try writeRatio(w, if (b) |x| x.memoryFigure() else null, c.memoryFigure());
        }
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

/// An engine as its build: Crane's release build is "Crane ReleaseSafe"
/// where another Crane build could be meant; the rest are their labels.
fn buildName(e: EngineName) []const u8 {
    return switch (e) {
        .crane => "Crane ReleaseSafe",
        else => e.label(),
    };
}

/// Which engines a re-measurement covers, and how the control compares:
/// the page says so, with each workload's ratio.
fn writeRemeasured(w: W, arena: Allocator, m: *const Model, rm: Remeasured) !void {
    const round = m.latest_round;
    const d = try drift(arena, m, rm.control, round, rm.engine);
    try w.writeAll("<section id=\"remeasured\"><h2>Re-measured</h2>\n<p>");
    for (rm.engines, 0..) |e, i| {
        if (i > 0) try w.writeAll(if (i + 1 == rm.engines.len) " and " else ", ");
        try w.writeAll(e.label());
    }
    const control_name = buildName(rm.engine);
    try w.print(" ran again in a second window, alternating with {s} as a drift control; this round&rsquo;s rows of ", .{control_name});
    for (rm.engines, 0..) |e, i| {
        if (i > 0) try w.writeAll(if (i + 1 == rm.engines.len) " and " else ", ");
        try w.writeAll(e.label());
    }
    try w.print(" are that window&rsquo;s, and {s}&rsquo;s are the first window&rsquo;s. In the second window {s}&rsquo;s time was ", .{ control_name, control_name });
    if (d.time_ratio) |r| try w.print("{d:.1}%", .{r * 100}) else try w.writeAll("&ndash;");
    try w.print(" and its memory ", .{});
    if (d.memory_ratio) |r| try w.print("{d:.1}%", .{r * 100}) else try w.writeAll("&ndash;");
    try w.print(" of the first window&rsquo;s (geometric means over {d} and {d} workloads): ", .{ d.time_n, d.memory_n });
    try w.writeAll(if (d.within) "<strong>within noise</strong>" else "<strong class=\"fail\">not within noise</strong>");
    try w.print(" (both means within {d:.0}% of 100%; {d} workload{s} outside {s} own band of 10% or three times the runs&rsquo; spread).</p>\n", .{ drift_limit * 100, d.outside, if (d.outside == 1) "" else "s", if (d.outside == 1) "its" else "their" });
    try w.print("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\" class=\"n\">Time, first window</th><th scope=\"col\" class=\"n\">Time, control</th><th scope=\"col\" class=\"n\">Control / first</th><th scope=\"col\" class=\"n\">Memory, first window</th><th scope=\"col\" class=\"n\">Memory, control</th><th scope=\"col\" class=\"n\">Control / first</th></tr></thead><tbody>\n", .{});
    for (try rm.control.workloads(arena, round)) |wl| {
        if (!inHeadline(wl)) continue;
        const c = rm.control.current(round, rm.engine, wl) orelse continue;
        const r = m.current(round, rm.engine, wl);
        try w.writeAll("<tr><th scope=\"row\"><code>");
        try html.text(w, wl);
        try w.writeAll("</code></th>");
        try writeTimeCell(w, r);
        try writeTimeCell(w, c);
        try writeRatio(w, c.timeFigure(), if (r) |x| x.timeFigure() else null);
        try writeMemoryCell(w, r);
        try writeMemoryCell(w, c);
        try writeMeasureRatio(w, c, r, .steady);
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

/// perf_bench's stderr line for a row of `baseTip` in which the runs of
/// exactly one side read in two levels for `measure` (steady or peak
/// memory): both sides' levels and counts, and what the one-level side was
/// compared with. Null for every other row. Such a row is the one the
/// comparison cannot settle by itself (`levelRatio`): a one-level side at
/// the other's high level in every run is launch luck or a real change of
/// the whole gap, and whoever reads the summary must see the counts.
pub fn oneSidedLine(arena: Allocator, row: BaseTipRow, measure: Measure) !?[]const u8 {
    if (measure == .time) return null;
    const steady = measure == .steady;
    const base_levels = if (steady) row.base.levels else row.base.peak_levels;
    const tip_levels = if (steady) row.tip.levels else row.tip.peak_levels;
    const base_figure = if (steady) row.base.memoryFigure() else row.base.peakFigure();
    const tip_figure = if (steady) row.tip.memoryFigure() else row.tip.peakFigure();
    const ratio = if (steady) row.steady_levels else row.peak_levels;
    if ((base_levels == null) == (tip_levels == null)) return null;
    const r = ratio orelse return null;
    var out: Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    try w.print("one-sided {s} ({s}): base ", .{ row.workload, @tagName(measure) });
    try writeSideText(w, base_levels, base_figure, row.base.ok);
    try w.writeAll(", tip ");
    try writeSideText(w, tip_levels, tip_figure, row.tip.ok);
    if (r.low != null) {
        try w.print(", at the low level {d:.3}", .{r.ratio});
    } else if (r.high != null) {
        try w.print(", at the high level {d:.3}", .{r.ratio});
    } else try w.print(", at neither level: the medians' ratio {d:.3}", .{r.ratio});
    return out.written();
}

/// One side of `oneSidedLine`: "137.9 MB x5 / 154.4 MB x2", or "138.0 MB x7".
fn writeSideText(w: W, levels: ?Levels, figure: ?f64, runs: u32) !void {
    const mb = 1024.0 * 1024.0;
    if (levels) |l| return w.print("{d:.1} MB x{d} / {d:.1} MB x{d}", .{ @as(f64, @floatFromInt(l.low)) / mb, l.low_runs, @as(f64, @floatFromInt(l.high)) / mb, l.high_runs });
    try w.print("{d:.1} MB x{d}", .{ (figure orelse 0) / mb, runs });
}

/// A Crane-only window's comparison (`baseTip`), where the round has a
/// base: each workload's tip / base ratio for time, steady and peak memory,
/// its noise band, and the two geometric means.
fn writeBaseTip(w: W, arena: Allocator, m: *const Model) !void {
    const bt = (try baseTip(arena, m, m.latest_round)) orelse return;
    try w.writeAll("<section id=\"base-tip\"><h2>Crane against its base</h2>\n<p>A Crane-only window: Crane at <code>");
    try html.text(w, bt.tip_version);
    try w.writeAll("</code> alternating with the earlier Crane at <code>");
    try html.text(w, bt.base_version);
    try w.writeAll("</code>, the same release build (ReleaseSafe), in the same runs");
    if (bt.rows.len > 0) {
        const tt = bt.rows[0].tip.engine_info.target_cpu;
        const bt_t = bt.rows[0].base.engine_info.target_cpu;
        if (tt != null and bt_t != null and std.mem.eql(u8, tt.?, bt_t.?)) {
            try w.writeAll(", both built for <code>");
            try html.text(w, tt.?);
            try w.writeAll("</code>: the comparison is the code&rsquo;s");
        }
    }
    try w.writeAll(". Its time was ");
    if (bt.time_ratio) |r| try w.print("{d:.1}%", .{r * 100}) else try w.writeAll("&ndash;");
    try w.writeAll(" and its memory ");
    if (bt.memory_ratio) |r| try w.print("{d:.1}%", .{r * 100}) else try w.writeAll("&ndash;");
    try w.print(" of the base&rsquo;s (geometric means over {d} and {d} workloads); {d} workload{s} outside {s} band of 10% or three times the runs&rsquo; spread.</p>\n", .{ bt.time_n, bt.memory_n, bt.outside.len, if (bt.outside.len == 1) "" else "s", if (bt.outside.len == 1) "its" else "their" });
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\" class=\"n\">Time, base</th><th scope=\"col\" class=\"n\">Time, tip</th><th scope=\"col\" class=\"n\">Tip / base</th><th scope=\"col\" class=\"n\">Steady, base</th><th scope=\"col\" class=\"n\">Steady, tip</th><th scope=\"col\" class=\"n\">Tip / base</th><th scope=\"col\" class=\"n\">Peak, base</th><th scope=\"col\" class=\"n\">Peak, tip</th><th scope=\"col\" class=\"n\">Tip / base</th><th scope=\"col\" class=\"n\">Band</th></tr></thead><tbody>\n");
    for (bt.rows) |row| {
        try w.writeAll("<tr><th scope=\"row\"><code>");
        try html.text(w, row.workload);
        try w.writeAll("</code>");
        if (row.outside) try w.writeAll(" <span class=\"fail\" title=\"outside its noise band\">moved</span>");
        try w.writeAll("</th>");
        for ([_]Measure{ .time, .steady, .peak }) |measure| {
            try writeMeasureCell(w, row.base, measure);
            try writeMeasureCell(w, row.tip, measure);
            try writeMeasureRatio(w, row.tip, row.base, measure);
        }
        try w.print("<td class=\"n\">&plusmn;{d:.0}%</td></tr>\n", .{row.band * 100});
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

/// Crane ReleaseFast against the release build (ReleaseSafe) and each
/// browser, where the round has it: what the ReleaseFast build buys. Never
/// the headline, which stays the ReleaseSafe build's.
fn writeReleaseFast(w: W, arena: Allocator, m: *const Model) !void {
    const round = m.latest_round;
    if (!hasEngine(m, round, .crane_fast)) return;
    try w.writeAll("<section id=\"release-fast\"><h2>Crane ReleaseFast</h2>\n<p>The same release build with only the optimize mode changed: Crane&rsquo;s Zig code and its C libraries ReleaseFast, no runtime safety checks and no C sanitizer, the same V8 and snapshot. Its time and memory as a percentage of the release build&rsquo;s (ReleaseSafe) and of each browser&rsquo;s, the same geometric means as above. The comparison above stays the release build&rsquo;s.</p>\n");
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Against</th><th scope=\"col\">Version</th><th scope=\"col\" class=\"n\">Time</th><th scope=\"col\" class=\"n\">Workloads</th><th scope=\"col\" class=\"n\">Memory</th><th scope=\"col\" class=\"n\">Workloads</th></tr></thead><tbody>\n");
    const others = [_]EngineName{.crane} ++ browsers;
    const common = try commonWorkloads(arena, m, round);
    for (others) |o| {
        const v = try compareOver(arena, m, round, .crane_fast, o, if (o == .crane) null else common);
        try w.print("<tr><th scope=\"row\">{s}</th><td>", .{if (o == .crane) "Crane ReleaseSafe" else o.label()});
        if (v.version) |ver| try html.text(w, ver) else try w.writeAll("not run");
        try w.writeAll("</td>");
        if (v.time_ratio) |r| try w.print("<td class=\"n {s}\">{d}%</td>", .{ ratioClass(r), percent(r) }) else try w.writeAll("<td class=\"n\">&ndash;</td>");
        try w.print("<td class=\"n\">{d}</td>", .{v.time_n});
        if (v.memory_ratio) |r| try w.print("<td class=\"n {s}\">{d}%</td>", .{ ratioClass(r), percent(r) }) else try w.writeAll("<td class=\"n\">&ndash;</td>");
        try w.print("<td class=\"n\">{d}</td></tr>\n", .{v.memory_n});
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

pub fn writeEngines(w: W, arena: Allocator, m: *const Model) !void {
    try w.writeAll("<section id=\"engines\"><h2>The engines</h2>\n<p>Every engine is pinned: its version and binary hash are in every journal row, and it is launched with exactly these flags (the page&rsquo;s URL and a fresh profile directory added).</p>\n");
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Engine</th><th scope=\"col\">Version</th><th scope=\"col\">Build</th><th scope=\"col\">Launch flags</th></tr></thead><tbody>\n");
    var seen: std.ArrayList([]const u8) = .empty;
    for (m.cells) |c| {
        // A gc_bench row's engine is gc_bench, its flags gc_bench's: the
        // engines here are the ones the pages ran in. A browser's rows from
        // an earlier round stand for this one (`Model.standing`): listed,
        // with that round.
        if (c.kind == .gc_bench) continue;
        if (c.round != m.latest_round and m.standing(m.latest_round, c.engine) != c.round) continue;
        const key = try std.fmt.allocPrint(arena, "{s}/{s}", .{ @tagName(c.engine), c.version });
        if (containsStr(seen.items, key)) continue;
        try seen.append(arena, key);
        const e = c.engine_info;
        try w.print("<tr><th scope=\"row\">{s}</th><td><code>", .{e.name.label()});
        try html.text(w, e.version);
        try w.writeAll("</code>");
        if (c.round != m.latest_round) try w.print(" (round {d}&rsquo;s rows)", .{c.round});
        try w.writeAll("</td><td>");
        try html.text(w, e.build);
        if (e.v8) |v8| {
            try w.writeAll("; V8 ");
            try html.text(w, v8);
        }
        if (e.optimize) |opt| {
            try w.writeAll("; ");
            try html.text(w, opt);
        }
        if (e.target_cpu) |t| {
            try w.writeAll("; for <code>");
            try html.text(w, t);
            try w.writeAll("</code>");
        }
        try w.writeAll("</td><td class=\"flags\"><code>");
        for (e.flags, 0..) |f, i| {
            if (i > 0) try w.writeByte(' ');
            try html.text(w, f);
        }
        try w.writeAll("</code></td></tr>\n");
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

/// A time in the unit that reads best: ns, us, ms or s.
pub fn writeTime(w: W, us: f64) !void {
    if (us < 1.0) return w.print("{d:.0} ns", .{us * 1000.0});
    if (us < 10.0) return w.print("{d:.2} &micro;s", .{us});
    if (us < 1000.0) return w.print("{d:.1} &micro;s", .{us});
    if (us < 1_000_000.0) return w.print("{d:.1} ms", .{us / 1000.0});
    return w.print("{d:.2} s", .{us / 1_000_000.0});
}

pub fn writeBytes(w: W, b: f64) !void {
    const mb = b / (1024.0 * 1024.0);
    if (@abs(mb) >= 100) return w.print("{d:.0} MB", .{mb});
    if (@abs(mb) >= 1) return w.print("{d:.1} MB", .{mb});
    return w.print("{d:.0} KB", .{b / 1024.0});
}

fn writeTimeCell(w: W, c: ?*const Cell) !void {
    const cell = c orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
    if (cell.ok == 0) return writeFailure(w, cell);
    const t = cell.timeFigure() orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
    // The clock a timed row ran at, where the host counts cycles (none on
    // Linux): a time that moved with the clock and not the code shows it.
    const clock: ?f64 = if (cell.kind == .timed) cell.clock_ghz else null;
    if (clock) |ghz|
        try w.print("<td class=\"n\" title=\"ran at {d:.2} GHz: cycles over CPU time between the workload&rsquo;s marks\">", .{ghz})
    else
        try w.writeAll("<td class=\"n\">");
    // Per op for a timed row; ms per load (chain, startup) otherwise.
    try writeTime(w, if (cell.kind == .timed) t else t * 1000.0);
    if (cell.spread) |s| if (s >= 0.05) try w.print(" <span class=\"quiet\" title=\"spread of the runs (relative MAD)\">&plusmn;{d:.0}%</span>", .{s * 100});
    try w.writeAll("</td>");
}

fn writeMemoryCell(w: W, c: ?*const Cell) !void {
    const cell = c orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
    if (cell.ok == 0) return writeFailure(w, cell);
    const v = cell.memoryFigure() orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
    try w.writeAll("<td class=\"n\">");
    try writeBytes(w, v);
    if (cell.kind == .instances) try w.writeAll(" each");
    if (std.mem.eql(u8, cell.workload, "memory.page-growth")) {
        // The level; beside it, what each further page still keeps.
        if (cell.late_growth) |late| {
            try w.writeAll(" <span class=\"quiet\" title=\"the footprint's slope over the chain's second half: what each further page keeps\">");
            if (late >= 0) try w.writeAll("+");
            try writeBytes(w, late);
            try w.writeAll(" a page</span>");
        }
    }
    try writeLevels(w, cell, cell.levels);
    try w.writeAll("</td>");
}

/// Beside a memory figure whose runs read in two levels: both, with how
/// many runs read each ("two levels: 143.5 MB x3 / 162.5 MB x7"). The
/// figure itself stays the median of all the runs. The note says what the
/// runs read, never why: the allocator's ring is the measured cause on the
/// attributes page's rows only, and another row's two levels are a finding.
///
/// On a Crane build's rows only, in every table (the user, 2026-11-15): a
/// browser's runs read in two tight groups too (16 of Chrome's rows, 6 of
/// Safari's and 1 of Firefox's in the journals up to round 8), but no
/// comparison uses a browser's levels and nobody here has measured why.
fn writeLevels(w: W, cell: *const Cell, levels: ?Levels) !void {
    if (!cell.engine.isCrane()) return;
    const l = levels orelse return;
    const mb = struct {
        fn f(x: u64) f64 {
            return @as(f64, @floatFromInt(x)) / (1024.0 * 1024.0);
        }
    }.f;
    try w.print("<br><span class=\"quiet\" title=\"the figure is the median of all the runs; each level is the median of the runs that read it\">two levels: {d:.1} MB &times;{d} / {d:.1} MB &times;{d}</span>", .{ mb(l.low), l.low_runs, mb(l.high), l.high_runs });
}

/// `subject` over `other` for `measure`, as a percentage: for two Crane
/// builds' memory, level against level where either reads in two levels
/// (`steadyRatio`, `peakRatio`), and the cell says so.
fn writeMeasureRatio(w: W, subject: ?*const Cell, other: ?*const Cell, measure: Measure) !void {
    const s = subject orelse return w.writeAll("<td class=\"n\"></td>");
    const o = other orelse return w.writeAll("<td class=\"n\"></td>");
    const r = switch (measure) {
        .time => return writeRatio(w, s.timeFigure(), o.timeFigure()),
        .steady => steadyRatio(s, o),
        .peak => peakRatio(s, o),
    } orelse return w.writeAll("<td class=\"n\"></td>");
    try w.print("<td class=\"n {s}\">{d}%", .{ ratioClass(r.ratio), percent(r.ratio) });
    if (r.leveled()) {
        try w.writeAll("<br><span class=\"quiet\" title=\"a side with one level is set against the nearer level of the other\">level against level:");
        if (r.low) |x| try w.print(" low {d:.1}%", .{x * 100});
        if (r.low != null and r.high != null) try w.writeAll(",");
        if (r.high) |x| try w.print(" high {d:.1}%", .{x * 100});
        try w.writeAll("</span>");
    }
    try w.writeAll("</td>");
}

fn writeFailure(w: W, cell: *const Cell) !void {
    try w.writeAll("<td class=\"n fail\" title=\"");
    if (cell.message) |msg| try html.text(w, msg[0..@min(msg.len, 300)]);
    try w.writeAll("\">");
    try w.writeAll(if (cell.failure) |f| @tagName(f) else "failed");
    try w.writeAll("</td>");
}

fn writeRatio(w: W, crane: ?f64, other: ?f64) !void {
    const c = crane orelse return w.writeAll("<td class=\"n\"></td>");
    const o = other orelse return w.writeAll("<td class=\"n\"></td>");
    if (o <= 0) return w.writeAll("<td class=\"n\"></td>");
    const r = c / o;
    try w.print("<td class=\"n {s}\">{d}%</td>", .{ ratioClass(r), percent(r) });
}

pub const Measure = enum { time, steady, peak };

fn figureOf(c: *const Cell, measure: Measure) ?f64 {
    return switch (measure) {
        .time => c.timeFigure(),
        .steady => c.memoryFigure(),
        .peak => c.peakFigure(),
    };
}

fn writeMeasureCell(w: W, c: ?*const Cell, measure: Measure) !void {
    switch (measure) {
        .time => try writeTimeCell(w, c),
        .steady => try writeMemoryCell(w, c),
        .peak => {
            const cell = c orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
            if (cell.ok == 0) return writeFailure(w, cell);
            const v = cell.peakFigure() orelse return w.writeAll("<td class=\"n\">&ndash;</td>");
            try w.writeAll("<td class=\"n\">");
            try writeBytes(w, v);
            try writeLevels(w, cell, cell.peak_levels);
            try w.writeAll("</td>");
        },
    }
}

fn writeRound(w: W, arena: Allocator, m: *const Model) !void {
    const round = m.latest_round;
    const ws = try m.workloads(arena, round);
    const with_fast = hasEngine(m, round, .crane_fast);
    const with_base = hasEngine(m, round, .crane_base);
    try w.print("<section id=\"round\"><h2>Round {d}, workload by workload</h2>\n", .{round});
    try w.writeAll("<p>Time is per operation for a timed workload (the median sample divided by its operations) and per load for a page load; memory is the engine&rsquo;s whole process set (phys_footprint, summed) when the workload ended, or what each page or instance adds. The percentage beside a browser is Crane&rsquo;s figure as a share of it.");
    try writeCarried(w, m, round, false);
    try w.writeAll("</p>\n");
    // The round where the warm-up's floor changed says so here too.
    for (try warmupChanges(arena, m)) |c| if (c.round == round) try writeWarmupNotes(w, &.{c});
    for ([_]Measure{ .time, .steady, .peak }) |measure| {
        const is_time = measure == .time;
        try w.print("<h3>{s}</h3>\n<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\" class=\"n\">Crane</th>", .{switch (measure) {
            .time => "Time",
            .steady => "Memory, steady (after the workload, the page idle)",
            .peak => "Memory, peak (the most during the workload)",
        }});
        if (with_base) try w.writeAll("<th scope=\"col\" class=\"n\">Crane base</th><th scope=\"col\" class=\"n\">Crane / base</th>");
        if (with_fast) try w.writeAll("<th scope=\"col\" class=\"n\">Crane ReleaseFast</th><th scope=\"col\" class=\"n\">ReleaseFast / ReleaseSafe</th>");
        for (browsers) |b| try w.print("<th scope=\"col\" class=\"n\">{s}</th><th scope=\"col\" class=\"n\">Crane / {s}</th>", .{ b.label(), b.label() });
        try w.writeAll("</tr></thead><tbody>\n");
        for (ws) |wl| {
            const c = m.current(round, .crane, wl);
            const kind = if (c) |cc| cc.kind else blk: {
                for (browsers) |b| if (m.rowsFor(round, b, wl)) |bc| break :blk bc.kind;
                break :blk journal.Kind.timed;
            };
            if (kind == .gc_bench) continue;
            if (is_time and (kind == .idle or kind == .instances)) continue;
            if (!is_time and kind == .startup) continue;
            try w.writeAll("<tr><th scope=\"row\"><code>");
            try html.text(w, wl);
            try w.writeAll("</code></th>");
            try writeMeasureCell(w, c, measure);
            const cf: ?f64 = if (c) |cc| figureOf(cc, measure) else null;
            if (with_base) {
                const bc = m.current(round, .crane_base, wl);
                try writeMeasureCell(w, bc, measure);
                try writeMeasureRatio(w, c, bc, measure);
            }
            if (with_fast) {
                const fc = m.current(round, .crane_fast, wl);
                try writeMeasureCell(w, fc, measure);
                try writeRatio(w, if (fc) |x| figureOf(x, measure) else null, cf);
            }
            for (browsers) |b| {
                const bc = m.rowsFor(round, b, wl);
                try writeMeasureCell(w, bc, measure);
                const bf: ?f64 = if (bc) |x| figureOf(x, measure) else null;
                try writeRatio(w, cf, bf);
            }
            try w.writeAll("</tr>\n");
        }
        try w.writeAll("</tbody></table></div>\n");
    }
    try w.writeAll("</section>\n");
}

/// Crane (its release build, `crane`) round by round: each workload's time and steady memory in
/// every measurement round (`progress`), the latest round's over the first's, and its trend -
/// Crane's own rounds only, as in the progress charts (the user, 2026-11-07). What a round's CPU
/// target alone did to each workload is the drift control's table (`writeDrift`), not a step here.
fn writeCraneHistory(w: W, arena: Allocator, m: *const Model) !void {
    const pts = try progress(arena, m);
    if (pts.len < 2) return;
    const first = pts[0].round;
    const latest = pts[pts.len - 1].round;
    try w.print("<section id=\"crane-history\"><h2>Crane, round by round</h2>\n<p>Each workload&rsquo;s time per operation and steady memory for Crane&rsquo;s release build (ReleaseSafe) in every measurement round, round {d}&rsquo;s figure as a share of round {d}&rsquo;s, and its trend.", .{ latest, first });
    for (pts) |p| {
        try w.print(" Round {d}: <code>", .{p.round});
        try html.text(w, p.target orelse "target not recorded");
        try w.writeAll("</code>.");
    }
    if ((try targetAlone(arena, m, latest)) != null) try w.print(" What round {d}&rsquo;s CPU target alone did to each workload is in the <a href=\"#drift\">drift control</a>&rsquo;s table.", .{latest});
    try w.writeAll("</p>\n<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th>");
    for ([_][]const u8{ "Time", "Memory" }) |what| {
        for (pts) |p| try w.print("<th scope=\"col\" class=\"n\">{s}, Round {d}</th>", .{ what, p.round });
        try w.print("<th scope=\"col\" class=\"n\">Since round {d}</th><th scope=\"col\">Trend</th>", .{first});
    }
    try w.writeAll("</tr></thead><tbody>\n");
    for (try m.workloads(arena, latest)) |wl| {
        const c = m.current(latest, .crane, wl) orelse continue;
        if (c.kind == .gc_bench) continue;
        const f = m.current(first, .crane, wl);
        try w.writeAll("<tr><th scope=\"row\"><code>");
        try html.text(w, wl);
        try w.writeAll("</code></th>");
        for ([_]Measure{ .time, .steady }) |measure| {
            var values: std.ArrayList(?f64) = .empty;
            for (pts) |p| {
                const cell = m.current(p.round, .crane, wl);
                try writeMeasureCell(w, cell, measure);
                try values.append(arena, if (cell) |x| figureOf(x, measure) else null);
            }
            try writeRatio(w, figureOf(c, measure), if (f) |x| figureOf(x, measure) else null);
            try w.writeAll("<td>");
            try chart.sparkline(w, try std.fmt.allocPrint(arena, "{s} {s} over the rounds", .{ wl, if (measure == .time) "time" else "memory" }), values.items);
            try w.writeAll("</td>");
        }
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

fn writeHistory(w: W, arena: Allocator, m: *const Model) !void {
    try w.writeAll("<section id=\"history\"><h2>History</h2>\n<p>Each workload&rsquo;s figures round by round. A browser updated between rounds is a new version: each version keeps its own row.</p>\n");
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\">Engine</th><th scope=\"col\">Version</th><th scope=\"col\" class=\"n\">Round</th><th scope=\"col\" class=\"n\">Time</th><th scope=\"col\" class=\"n\">CPU</th><th scope=\"col\" class=\"n\">Memory</th><th scope=\"col\" class=\"n\">Runs ok</th></tr></thead><tbody>\n");
    var all: std.ArrayList([]const u8) = .empty;
    for (m.rounds) |r| for (try m.workloads(arena, r)) |wl| if (!containsStr(all.items, wl)) try all.append(arena, wl);
    for (all.items) |wl| {
        for ([_]EngineName{ .crane, .crane_base, .crane_control, .crane_fast, .chrome, .firefox, .safari, .lightpanda, .ladybird }) |e| {
            for (m.cells) |*c| {
                if (c.engine != e or !std.mem.eql(u8, c.workload, wl) or c.kind == .gc_bench) continue;
                try w.writeAll("<tr><th scope=\"row\"><code>");
                try html.text(w, wl);
                try w.print("</code></th><td>{s}</td><td><code>", .{e.label()});
                try html.text(w, c.version);
                try w.print("</code></td><td class=\"n\">{d}</td>", .{c.round});
                try writeTimeCell(w, c);
                if (c.cpu_ms) |cpu| try w.print("<td class=\"n\">{d:.1} ms</td>", .{cpu}) else try w.writeAll("<td class=\"n\">&ndash;</td>");
                try writeMemoryCell(w, c);
                try w.print("<td class=\"n\">{d} / {d}</td></tr>\n", .{ c.ok, c.runs });
            }
        }
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

fn writeCraneOnly(w: W, arena: Allocator, m: *const Model) !void {
    _ = arena;
    var any = false;
    for (m.cells) |c| if (c.kind == .gc_bench) {
        any = true;
    };
    if (!any) return;
    try w.writeAll("<section id=\"crane-only\"><h2>Crane-only rows</h2>\n<p>gc_bench&rsquo;s rows: the statements the workloads above run in every engine, measured as no browser can be - one process each, instructions retired, a full collection forced between batches (what is retained, not how fast), and the engine adapter&rsquo;s own counters.</p>\n");
    try w.writeAll("<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Row</th><th scope=\"col\" class=\"n\">Round</th><th scope=\"col\">Build</th><th scope=\"col\">Version</th><th scope=\"col\" class=\"n\">Instructions</th><th scope=\"col\" class=\"n\">Wall</th><th scope=\"col\" class=\"n\">Peak footprint</th><th scope=\"col\">Counters</th></tr></thead><tbody>\n");
    for (m.cells) |*c| {
        if (c.kind != .gc_bench) continue;
        try w.writeAll("<tr><th scope=\"row\"><code>");
        try html.text(w, c.workload);
        try w.print("</code></th><td class=\"n\">{d}</td><td>{s}</td><td><code>", .{ c.round, switch (c.engine) {
            .crane_fast => "ReleaseFast",
            .crane_base => "ReleaseSafe (base)",
            .crane_control => "ReleaseSafe (control)",
            else => "ReleaseSafe",
        } });
        try html.text(w, c.version);
        try w.writeAll("</code></td>");
        if (c.ok == 0) {
            try writeFailure(w, c);
            try w.writeAll("<td></td><td></td><td></td></tr>\n");
            continue;
        }
        if (c.instructions) |n| {
            try w.writeAll("<td class=\"n\">");
            try html.num(w, n);
            try w.writeAll("</td>");
        } else try w.writeAll("<td class=\"n\">&ndash;</td>");
        if (c.time_ms) |t| try w.print("<td class=\"n\">{d:.2} s</td>", .{t / 1000.0}) else try w.writeAll("<td class=\"n\">&ndash;</td>");
        try w.writeAll("<td class=\"n\">");
        if (c.peak) |p| try writeBytes(w, @floatFromInt(p)) else try w.writeAll("&ndash;");
        try w.writeAll("</td><td>");
        for (c.counters, 0..) |k, i| {
            if (i > 0) try w.writeAll(", ");
            try html.text(w, k.name);
            try w.print(" {d}", .{k.value});
        }
        try w.writeAll("</td></tr>\n");
    }
    try w.writeAll("</tbody></table></div></section>\n");
}

fn writeMethod(w: W, with_fast: bool, target: ?[]const u8) !void {
    try w.writeAll(
        \\<section id="method"><h2>How it is measured</h2>
        \\<p>Every engine opens the same pages from <code>tests/perf/</code>, served from loopback with cross-origin isolation (so every engine&rsquo;s clock is at its finest), each launch a fresh process with a fresh profile, the engines in alternating order on one quiet host. A page times each workload itself (<code>performance.now()</code> around a fixed number of operations, after warm-up runs) and reports through the benchmark server, which reads the engine&rsquo;s whole process set when each mark arrives: CPU time and instructions between a workload&rsquo;s first and last mark, phys_footprint (Activity Monitor&rsquo;s Memory) at each, and the peak a 50 ms sampler saw between them. Start-up - from launch to the first page&rsquo;s load - is its own row, so no other row includes it. Crane is its release build: ReleaseSafe throughout, libc malloc, V8 linked statically; rendering and layout are not Crane&rsquo;s, so no workload measures them. The full method is in <code>docs/performance.md</code>.</p>
        \\
    );
    if (with_fast) try w.writeAll("<p>Crane ReleaseFast is that build with only the optimize mode changed (<code>-Dwpt-runner-release-fast</code>: ReleaseFast throughout, no C sanitizer, the same V8 and snapshot), launched the same way and alternating with the other engines in the same runs.</p>\n");
    if (target) |t| {
        try w.writeAll("<p>Every Crane build is compiled for one fixed CPU, <code>");
        try html.text(w, t);
        try w.writeAll("</code> (<code>-Dcpu</code>), never its build host&rsquo;s: two builds of one source for two CPUs are two code layouts, and a sub-microsecond row can move about 15% between them. The browsers ship one build for every Apple Silicon Mac. The build records its target, every row carries it, and the runner refuses to compare Crane builds made for different CPUs.</p>\n");
    }
    try w.writeAll("</section>\n");
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

const host: journal.Host = .{ .name = "chat", .os = "macOS 26.1", .arch = "aarch64", .cpu = "Apple M4 Pro", .cores = 14, .memory_bytes = 1 };

fn engineOf(name: EngineName, version: []const u8) journal.Engine {
    return .{
        .name = name,
        .version = version,
        .build = if (name.isCrane()) "release" else "stable",
        .commit = if (name.isCrane()) version else null,
        .optimize = if (name.isCrane()) "ReleaseSafe" else null,
        .v8 = if (name.isCrane()) "13.1.203 static" else null,
        .binary = "b",
        .binary_sha256 = "abababababababababababababababababababababababababababababababab",
        .flags = &.{"--headless=new"},
    };
}

/// A timed record; its samples live in `arena` (a record's slices must
/// outlive this call).
fn timed(arena: Allocator, round: u32, name: EngineName, version: []const u8, workload: []const u8, run: u32, sample: f64, footprint: u64) !journal.Record {
    return .{
        .format = journal.format_name,
        .round = round,
        .time = "2026-11-05T18:00:00Z",
        .host = host,
        .engine = engineOf(name, version),
        .page = "workloads/x.html",
        .workload = workload,
        .kind = .timed,
        .run = run,
        .status = .ok,
        .ops = 1000,
        .wall_ms = try arena.dupe(f64, &.{ sample, sample }),
        .cpu_ms = sample,
        .memory = .{ .footprint_start = footprint, .footprint_end = footprint, .footprint_peak = footprint, .resident_end = 0, .processes = 1 },
    };
}

test "the model: medians of runs, and Crane against a browser as a geometric mean" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const records = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 0, .crane, "abc", "dom.a", 1, 22, 100),
        try timed(a, 0, .crane, "abc", "dom.a", 2, 21, 100),
        try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 5, 100),
        try timed(a, 0, .chrome, "157", "dom.b", 0, 10, 400),
    };
    const m = try build(a, &records);
    try testing.expectEqual(@as(u32, 0), m.latest_round);
    const c = m.current(0, .crane, "dom.a").?;
    try testing.expectEqual(@as(u32, 3), c.runs);
    try testing.expectEqual(@as(?f64, 21), c.time_ms);
    try testing.expectApproxEqAbs(@as(f64, 21.0), c.perOpUs().?, 1e-9);
    const v = try versus(a, &m, 0, .chrome);
    // time: 21/10 and 5/10 -> sqrt(2.1 * 0.5) = 1.0247
    try testing.expectApproxEqAbs(@as(f64, 1.0247), v.time_ratio.?, 1e-4);
    try testing.expectEqual(@as(usize, 2), v.time_n);
    try testing.expectApproxEqAbs(@as(f64, 0.25), v.memory_ratio.?, 1e-12);
    try testing.expectEqual(@as(u64, 25), percent(v.memory_ratio.?));
    const none = try versus(a, &m, 0, .safari);
    try testing.expectEqual(@as(?f64, null), none.time_ratio);
}

test "start-up and the harness's floor are their own rows, never in the headline" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var crane_start = try timed(a, 0, .crane, "abc", "startup.idle-page", 0, 70, 100);
    crane_start.kind = .startup;
    crane_start.wall_ms = try a.dupe(f64, &.{70});
    var chrome_start = try timed(a, 0, .chrome, "157", "startup.idle-page", 0, 700, 400);
    chrome_start.kind = .startup;
    chrome_start.wall_ms = try a.dupe(f64, &.{700});
    const records = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400),
        crane_start,
        chrome_start,
        try timed(a, 0, .crane, "abc", "overhead.empty", 0, 1, 100),
        try timed(a, 0, .chrome, "157", "overhead.empty", 0, 4, 400),
    };
    const m = try build(a, &records);
    const v = try versus(a, &m, 0, .chrome);
    try testing.expectEqual(@as(usize, 1), v.time_n);
    try testing.expectApproxEqAbs(@as(f64, 2.0), v.time_ratio.?, 1e-12);
}

test "memory compares the steady footprint where it was read, and the peak beside it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var r = try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 1000);
    r.memory.?.footprint_settled = 600;
    r.memory.?.footprint_peak = 1500;
    const m = try build(a, &.{r});
    const c = m.current(0, .crane, "dom.a").?;
    try testing.expectEqual(@as(?f64, 600), c.memoryFigure());
    try testing.expectEqual(@as(?f64, 1500), c.peakFigure());
    const page = try render(a, &m, .{});
    try testing.expect(std.mem.indexOf(u8, page.index_html, "Memory, peak") != null);
}

test "page growth compares the footprint the chain levels off at, not a slope over its whole length" {
    // A chain's footprint rises while no collection runs, then levels off
    // once collections keep up. The slope over all its steps reads a later
    // knee as more growth: lane perf2 batch 7's tip was lower than its base
    // at every one of 30 steps, levelled off 1.2 MB lower and two pages
    // later - and its all-steps slope read 1.175 of the base's.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var early: [30]u64 = @splat(0);
    var late: [30]u64 = @splat(0);
    for (0..30) |i| {
        // Base: +10 MB a page for 5 pages, then level at 50 MB. Tip: +8 MB a
        // page for 6 pages, then level at 48 MB - lower everywhere.
        const step: u64 = i;
        early[i] = (if (step < 5) step * 10 else 50) * 1_000_000;
        late[i] = (if (step < 6) step * 8 else 48) * 1_000_000;
    }
    var base = try timed(a, 2, .crane_base, "base", "memory.page-growth", 0, 10, 0);
    base.kind = .chain;
    base.series = &early;
    var tip = try timed(a, 2, .crane, "tip", "memory.page-growth", 0, 10, 0);
    tip.kind = .chain;
    tip.series = &late;
    const m = try build(a, &.{ base, tip });
    const b = m.current(2, .crane_base, "memory.page-growth").?;
    const t = m.current(2, .crane, "memory.page-growth").?;
    // The all-steps slope reads the tip as growing faster ...
    try testing.expect(t.growth.? > b.growth.?);
    // ... but the compared figure is the level, the median of the second
    // half of the steps: 48 MB against 50 MB.
    try testing.expectEqual(@as(?f64, 48_000_000), t.memoryFigure());
    try testing.expectEqual(@as(?f64, 50_000_000), b.memoryFigure());
    // What is still kept per page once levelled off: the second half's slope.
    try testing.expectApproxEqAbs(@as(f64, 0), t.late_growth.?, 1e-6);
    // A record without its series has no level: not measured.
    var bare = try timed(a, 2, .crane, "old", "memory.page-growth", 0, 10, 0);
    bare.kind = .chain;
    const mb = try build(a, &.{bare});
    try testing.expectEqual(@as(?f64, null), mb.current(2, .crane, "memory.page-growth").?.memoryFigure());
}

test "a browser updated within a round: its newest version is the one compared" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var newer = try timed(a, 0, .chrome, "158", "dom.a", 0, 5, 400);
    newer.time = "2026-11-06T18:00:00Z";
    const records = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 10, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400), newer };
    const m = try build(a, &records);
    try testing.expectEqualStrings("158", m.current(0, .chrome, "dom.a").?.version);
    const v = try versus(a, &m, 0, .chrome);
    try testing.expectApproxEqAbs(@as(f64, 2.0), v.time_ratio.?, 1e-12);
}

test "Crane ReleaseFast: its own column and its own comparison; the headline stays Crane ReleaseSafe" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const records = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 0, .crane_fast, "abc", "dom.a", 0, 10, 80),
        try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 8, 100),
        try timed(a, 0, .crane_fast, "abc", "dom.b", 0, 2, 50),
        try timed(a, 0, .chrome, "157", "dom.b", 0, 8, 400),
    };
    const m = try build(a, &records);
    // Same commit, two builds: two cells, never one.
    try testing.expectEqual(@as(?f64, 20), m.current(0, .crane, "dom.a").?.time_ms);
    try testing.expectEqual(@as(?f64, 10), m.current(0, .crane_fast, "dom.a").?.time_ms);
    // The headline is Crane ReleaseSafe against the browser: 20/10 and 8/8.
    const v = try versus(a, &m, 0, .chrome);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(2.0)), v.time_ratio.?, 1e-12);
    // What ReleaseFast buys: its figure over ReleaseSafe's, 10/20 and 2/8;
    // memory 80/100 and 50/100.
    const fast = try compare(a, &m, 0, .crane_fast, .crane);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(0.5 * 0.25)), fast.time_ratio.?, 1e-12);
    try testing.expectEqual(@as(usize, 2), fast.time_n);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(0.8 * 0.5)), fast.memory_ratio.?, 1e-12);
    try testing.expectEqualStrings("abc", fast.version.?);
    // And against a browser, beside the headline.
    const fast_chrome = try compare(a, &m, 0, .crane_fast, .chrome);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(1.0 * 0.25)), fast_chrome.time_ratio.?, 1e-12);

    const out = try render(a, &m, .{});
    const page = out.index_html;
    // Its own labelled column in the round's tables, with its ratio to the release build.
    try testing.expect(std.mem.indexOf(u8, page, "<th scope=\"col\" class=\"n\">Crane ReleaseFast</th>") != null);
    try testing.expect(std.mem.indexOf(u8, page, "ReleaseFast / ReleaseSafe") != null);
    try testing.expect(std.mem.indexOf(u8, page, "id=\"release-fast\"") != null);
    // The headline table and the description stay ReleaseSafe's: 141% of Chrome's time.
    try testing.expect(std.mem.indexOf(u8, page, "141% of Chrome's time") != null);
    const headline = page[std.mem.indexOf(u8, page, "id=\"headline\"").?..std.mem.indexOf(u8, page, "id=\"release-fast\"").?];
    try testing.expect(std.mem.indexOf(u8, headline, "ReleaseFast") == null);
    // History names it too.
    const history = page[std.mem.indexOf(u8, page, "id=\"history\"").?..];
    try testing.expect(std.mem.indexOf(u8, history, "<td>Crane ReleaseFast</td>") != null);
}

test "a round without Crane ReleaseFast has no column for it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const records = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    const m = try build(a, &records);
    const page = (try render(a, &m, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, page, "Crane ReleaseFast</th>") == null);
    try testing.expect(std.mem.indexOf(u8, page, "ReleaseFast / ReleaseSafe") == null);
    try testing.expect(std.mem.indexOf(u8, page, "id=\"release-fast\"") == null);
}

test "the macOS page carries the change of program too: a break on each progress chart and the note under them ([ruling norepl1-5])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    for ([_]u32{ 0, 1, 2 }) |round| {
        var r = try timed(a, round, .crane, if (round == 0) "aaa" else if (round == 1) "bbb" else "ccc", "dom.a", 0, 20, 100);
        r.engine.binary = if (round < 2) "/bins/x/repl" else "/bins/x/crane";
        try records.append(a, r);
        try records.append(a, try timed(a, round, .chrome, "157", "dom.a", 0, 10, 400));
    }
    const m = try build(a, records.items);
    const page = (try render(a, &m, .{})).index_html;
    const at = std.mem.indexOf(u8, page, "id=\"progress\"").?;
    const progress_html = page[at..std.mem.indexOfPos(u8, page, at, "</section>").?];
    // Two charts (time, memory), each broken once, before round 2.
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, progress_html, "<line class=\"break\""));
    try testing.expect(std.mem.indexOf(u8, progress_html, "instrument change: repl -&gt; crane</text>") != null);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, progress_html, "From round 2 Crane is timed as <code>crane</code>"));
    // One program throughout: no break.
    const before = try build(a, records.items[0..4]);
    const plain = (try render(a, &before, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, plain, "<line class=\"break\"") == null);
}

test "a re-measured engine: Crane's drift control against the first window, within noise or not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The round as published: Crane from the first window, Safari from the second.
    const records = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 8, 200),
        try timed(a, 0, .safari, "27.2", "dom.a", 0, 10, 50),
        try timed(a, 0, .safari, "27.2", "dom.b", 0, 8, 50),
    };
    const m = try build(a, &records);
    // The second window's Crane rows: the drift control, never the round's.
    const steady = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 21, 102),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 8, 200),
    };
    const control = try build(a, &steady);
    const d = try drift(a, &m, &control, 0, .crane);
    // time sqrt(21/20 * 8/8); memory sqrt(1.02 * 1)
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(1.05)), d.time_ratio.?, 1e-12);
    try testing.expectEqual(@as(usize, 2), d.time_n);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(1.02)), d.memory_ratio.?, 1e-12);
    try testing.expect(d.within);
    try testing.expectEqual(@as(usize, 0), d.outside);
    // The control's rows change nothing in the round: Crane's cell is the first window's.
    try testing.expectEqual(@as(?f64, 20), m.current(0, .crane, "dom.a").?.time_ms);

    const page = (try render(a, &m, .{ .remeasured = .{ .engines = &.{.safari}, .control = &control } })).index_html;
    const i = std.mem.indexOf(u8, page, "id=\"remeasured\"").?;
    const section = page[i .. i + std.mem.indexOf(u8, page[i..], "</section>").?];
    try testing.expect(std.mem.indexOf(u8, section, "Safari") != null);
    // The control is named as the build it is, never a bare "Crane".
    try testing.expect(std.mem.indexOf(u8, section, "alternating with Crane ReleaseSafe as a drift control") != null);
    try testing.expect(std.mem.indexOf(u8, section, "Crane&rsquo;s") == null);
    try testing.expect(std.mem.indexOf(u8, section, "0 workloads outside") != null);
    try testing.expect(std.mem.indexOf(u8, section, "within noise") != null);
    try testing.expect(std.mem.indexOf(u8, section, "not within noise") == null);
    try testing.expect(std.mem.indexOf(u8, section, "<code>dom.a</code>") != null);
    // Without a re-measurement, no such section.
    try testing.expect(std.mem.indexOf(u8, (try render(a, &m, .{})).index_html, "id=\"remeasured\"") == null);

    // A control that drifted: Crane 50% slower in the second window.
    const drifted = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 30, 100),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 12, 200),
    };
    const bad = try build(a, &drifted);
    const dd = try drift(a, &m, &bad, 0, .crane);
    try testing.expect(!dd.within);
    try testing.expectEqual(@as(usize, 2), dd.outside);
    const bad_page = (try render(a, &m, .{ .remeasured = .{ .engines = &.{.safari}, .control = &bad } })).index_html;
    try testing.expect(std.mem.indexOf(u8, bad_page, "not within noise") != null);
    try testing.expect(std.mem.indexOf(u8, bad_page, "2 workloads outside") != null);

    // One workload outside its band: "1 workload", singular.
    const one_off = [_]journal.Record{
        try timed(a, 0, .crane, "abc", "dom.a", 0, 30, 100),
        try timed(a, 0, .crane, "abc", "dom.b", 0, 8, 200),
    };
    const one = try build(a, &one_off);
    try testing.expectEqual(@as(usize, 1), (try drift(a, &m, &one, 0, .crane)).outside);
    const one_page = (try render(a, &m, .{ .remeasured = .{ .engines = &.{.safari}, .control = &one } })).index_html;
    try testing.expect(std.mem.indexOf(u8, one_page, "1 workload outside") != null);
    try testing.expect(std.mem.indexOf(u8, one_page, "1 workloads") == null);
}

test "a Crane-only window: the tip against its base per workload, time, steady and peak, with noise bands" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // dom.a: the tip 4x faster, memory the same; dom.b: unchanged (within
    // noise); dom.c: memory 30% lower, peak lower; startup: its own row.
    var records: std.ArrayList(journal.Record) = .empty;
    for ([_]u32{ 0, 1, 2 }) |run| {
        try records.append(a, try timed(a, 1, .crane_base, "9b0f1b1f382", "dom.a", run, 40, 100));
        try records.append(a, try timed(a, 1, .crane, "d0d8be54612", "dom.a", run, 10, 100));
        try records.append(a, try timed(a, 1, .crane_base, "9b0f1b1f382", "dom.b", run, 10, 100));
        try records.append(a, try timed(a, 1, .crane, "d0d8be54612", "dom.b", run, 10.5, 101));
        var cb = try timed(a, 1, .crane_base, "9b0f1b1f382", "dom.c", run, 10, 1000);
        cb.memory.?.footprint_peak = 2000;
        var ct = try timed(a, 1, .crane, "d0d8be54612", "dom.c", run, 10, 700);
        ct.memory.?.footprint_peak = 1000;
        try records.append(a, cb);
        try records.append(a, ct);
    }
    var sb = try timed(a, 1, .crane_base, "9b0f1b1f382", "startup.idle-page", 0, 100, 100);
    sb.kind = .startup;
    sb.wall_ms = try a.dupe(f64, &.{100});
    var st = try timed(a, 1, .crane, "d0d8be54612", "startup.idle-page", 0, 200, 100);
    st.kind = .startup;
    st.wall_ms = try a.dupe(f64, &.{200});
    try records.append(a, sb);
    try records.append(a, st);
    const m = try build(a, records.items);
    const bt = (try baseTip(a, &m, 1)).?;
    try testing.expectEqualStrings("9b0f1b1f382", bt.base_version);
    try testing.expectEqualStrings("d0d8be54612", bt.tip_version);
    try testing.expectEqual(@as(usize, 4), bt.rows.len);
    const ra = bt.rows[0];
    try testing.expectEqualStrings("dom.a", ra.workload);
    try testing.expectApproxEqAbs(@as(f64, 0.25), ra.time.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1.0), ra.steady.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0.10), ra.band, 1e-12);
    try testing.expect(ra.outside);
    try testing.expect(!bt.rows[1].outside);
    const rc = bt.rows[2];
    try testing.expectApproxEqAbs(@as(f64, 0.7), rc.steady.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0.5), rc.peak.?, 1e-12);
    try testing.expect(rc.outside);
    // Start-up is a row, outside its band, but in neither geometric mean.
    try testing.expectEqualStrings("startup.idle-page", bt.rows[3].workload);
    try testing.expect(bt.rows[3].outside);
    // The two geometric means over the headline's workloads: time
    // (0.25 * 1.05 * 1)^(1/3), memory (1 * 1.01 * 0.7)^(1/3).
    try testing.expectApproxEqAbs(std.math.pow(f64, 0.25 * 1.05, 1.0 / 3.0), bt.time_ratio.?, 1e-12);
    try testing.expectEqual(@as(usize, 3), bt.time_n);
    try testing.expectApproxEqAbs(std.math.pow(f64, 1.01 * 0.7, 1.0 / 3.0), bt.memory_ratio.?, 1e-12);
    try testing.expectEqual(@as(usize, 3), bt.memory_n);
    try testing.expectEqual(@as(usize, 3), bt.outside.len);
    try testing.expectEqualStrings("dom.a", bt.outside[0]);

    const page = (try render(a, &m, .{})).index_html;
    const i = std.mem.indexOf(u8, page, "id=\"base-tip\"").?;
    const section = page[i .. i + std.mem.indexOf(u8, page[i..], "</section>").?];
    try testing.expect(std.mem.indexOf(u8, section, "<code>9b0f1b1f382</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "<code>d0d8be54612</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "3 workloads outside") != null);
    try testing.expect(std.mem.indexOf(u8, section, "<code>dom.a</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "Peak") != null);
    // Its own column in the round's tables, beside Crane's.
    try testing.expect(std.mem.indexOf(u8, page, "<th scope=\"col\" class=\"n\">Crane base</th>") != null);
    try testing.expect(std.mem.indexOf(u8, page, "Crane / base") != null);
    // The base against its own earlier rows (round 0, named `crane` there):
    // within noise when both means are within 5%.
    const earlier_rows = [_]journal.Record{
        try timed(a, 0, .crane, "9b0f1b1f382", "dom.a", 0, 41, 100),
        try timed(a, 0, .crane, "9b0f1b1f382", "dom.b", 0, 10, 100),
        try timed(a, 0, .crane, "9b0f1b1f382", "dom.c", 0, 10, 1000),
    };
    const earlier = try build(a, &earlier_rows);
    const bd = try driftBetween(a, &earlier, 0, .crane, &m, 1, .crane_base);
    try testing.expectEqual(@as(usize, 3), bd.time_n);
    try testing.expectApproxEqAbs(std.math.pow(f64, 40.0 / 41.0, 1.0 / 3.0), bd.time_ratio.?, 1e-12);
    try testing.expect(bd.within);
    try testing.expectEqual(@as(usize, 0), bd.outside);

    // A round without a base has no such section.
    const plain = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    const pm = try build(a, &plain);
    try testing.expect((try baseTip(a, &pm, 0)) == null);
    try testing.expect(std.mem.indexOf(u8, (try render(a, &pm, .{})).index_html, "id=\"base-tip\"") == null);
}

test "the page: headline in the HTML, social metadata, the card, every engine named" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var failed = try timed(a, 0, .lightpanda, "nightly", "dom.a", 0, 1, 1);
    failed.status = .unsupported;
    failed.message = "no TextDecoderStream";
    // A Crane-only row, read first: the engines table still shows the
    // flags the pages ran with, not gc_bench's.
    var gc = try timed(a, 0, .crane, "abc", "gc-bench.getter-loop", 0, 160, 100);
    gc.kind = .gc_bench;
    gc.wall_ms = try a.dupe(f64, &.{160});
    gc.engine.flags = &.{ "100000", "100000", "--gc" };
    const records = [_]journal.Record{
        gc,
        try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400),
        failed,
    };
    const m = try build(a, &records);
    const out = try render(a, &m, .{});
    const page = out.index_html;
    try testing.expect(std.mem.indexOf(u8, page, "<title>Crane performance: round 0</title>") != null);
    try testing.expect(std.mem.indexOf(u8, page, "<meta name=\"twitter:card\" content=\"summary_large_image\">") != null);
    try testing.expect(std.mem.indexOf(u8, page, "<meta property=\"og:image\" content=\"https://crane-casa.github.io/crane/performance/card.png?v=") != null);
    try testing.expect(std.mem.indexOf(u8, page, "200% of Chrome's time and 25% of its memory") != null);
    try testing.expect(std.mem.indexOf(u8, page, "unsupported") != null);
    try testing.expect(std.mem.indexOf(u8, page, "no TextDecoderStream") != null);
    try testing.expect(std.mem.indexOf(u8, page, "13.1.203 static") != null);
    try testing.expect(std.mem.indexOf(u8, page, "--gc") == null);
    try testing.expect(std.mem.indexOf(u8, page, "<script") == null);
    // The social metadata is in the head, before the body.
    try testing.expect(std.mem.indexOf(u8, page, "og:image").? < std.mem.indexOf(u8, page, "</head>").?);
    try testing.expect(std.mem.startsWith(u8, out.card_png, "\x89PNG\r\n\x1a\n"));
    // Same journals, same bytes.
    const again = try render(a, &m, .{});
    try testing.expectEqualStrings(page, again.index_html);
    try testing.expectEqualSlices(u8, out.card_png, again.card_png);
}

/// `r` as made by the build with SHA-256 `sha` for `target` (null: none recorded, as round 0's).
fn built(r: journal.Record, sha: []const u8, target: ?[]const u8) journal.Record {
    var out = r;
    out.engine.binary_sha256 = sha;
    out.engine.target_cpu = target;
    return out;
}

const sha_round0 = "0000000000000000000000000000000000000000000000000000000000000000";
const sha_tip = "1111111111111111111111111111111111111111111111111111111111111111";
const sha_base = "2222222222222222222222222222222222222222222222222222222222222222";
const sha_fast = "3333333333333333333333333333333333333333333333333333333333333333";

/// Round 0 (Crane native, ReleaseFast, Chrome) and a Crane-only round 1:
/// the tip and ReleaseFast for apple_m1, round 0's source for apple_m1 (the
/// base), and round 0's binary again (the control). `control_time` and
/// `control_mem` scale the control's dom.a and dom.b against round 0's.
fn roundOneRecords(a: Allocator, control_time: f64, control_mem: f64) ![]const journal.Record {
    var rs: std.ArrayList(journal.Record) = .empty;
    for ([_]u32{ 0, 1, 2 }) |run| {
        // Round 0.
        try rs.append(a, built(try timed(a, 0, .crane, "9b0f1b1f382", "dom.a", run, 40, 1000), sha_round0, null));
        try rs.append(a, built(try timed(a, 0, .crane, "9b0f1b1f382", "dom.b", run, 10, 1000), sha_round0, null));
        try rs.append(a, built(try timed(a, 0, .crane_fast, "9b0f1b1f382", "dom.a", run, 36, 1000), sha_fast, null));
        try rs.append(a, try timed(a, 0, .chrome, "157", "dom.a", run, 10, 500));
        try rs.append(a, try timed(a, 0, .chrome, "157", "dom.b", run, 5, 500));
        // Round 1: Crane only.
        try rs.append(a, built(try timed(a, 1, .crane, "aaaaaaaaaaa", "dom.a", run, 20, 400), sha_tip, "apple_m1"));
        try rs.append(a, built(try timed(a, 1, .crane, "aaaaaaaaaaa", "dom.b", run, 10, 1000), sha_tip, "apple_m1"));
        try rs.append(a, built(try timed(a, 1, .crane_base, "9b0f1b1f382", "dom.a", run, 44, 1000), sha_base, "apple_m1"));
        try rs.append(a, built(try timed(a, 1, .crane_base, "9b0f1b1f382", "dom.b", run, 11, 1000), sha_base, "apple_m1"));
        try rs.append(a, built(try timed(a, 1, .crane_control, "9b0f1b1f382", "dom.a", run, 40 * control_time, @intFromFloat(1000 * control_mem)), sha_round0, "apple_m4 (native)"));
        try rs.append(a, built(try timed(a, 1, .crane_control, "9b0f1b1f382", "dom.b", run, 10 * control_time, @intFromFloat(1000 * control_mem)), sha_round0, "apple_m4 (native)"));
    }
    return rs.items;
}

test "a Crane-only round: the browsers keep their last rows, and the new Crane is set beside them" {
    // The user, 2026-11-06: re-measuring runs ONLY Crane; the browsers keep
    // their round-0 rows (a browser runs again only when it updates).
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.0, 1.0));
    try testing.expectEqual(@as(u32, 1), m.latest_round);
    // A browser's rows stand for a later round it did not run in...
    try testing.expectEqual(@as(?u32, 0), m.standing(1, .chrome));
    try testing.expectEqual(@as(?u32, 0), m.standing(0, .chrome));
    try testing.expectEqualStrings("157", m.rowsFor(1, .chrome, "dom.a").?.version);
    // ...a Crane build's never: each is measured in its round, or absent.
    try testing.expectEqual(@as(?u32, null), m.standing(1, .crane_fast));
    try testing.expect(m.rowsFor(1, .crane_fast, "dom.a") == null);
    try testing.expectEqual(@as(?u32, 1), m.standing(1, .crane));
    try testing.expectEqual(@as(?u32, null), m.standing(1, .safari));
    // The headline: round 1's Crane against Chrome's round-0 rows: 20/10, 10/5.
    const v = try versus(a, &m, 1, .chrome);
    try testing.expectApproxEqAbs(@as(f64, 2.0), v.time_ratio.?, 1e-12);
    try testing.expectEqual(@as(?u32, 0), v.round);
    try testing.expectEqualStrings("157", v.version.?);
    const page = (try render(a, &m, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, page, "<title>Crane performance: round 1</title>") != null);
    try testing.expect(std.mem.indexOf(u8, page, "200% of Chrome's time") != null);
    // The page says whose rows are whose.
    const headline = page[std.mem.indexOf(u8, page, "id=\"headline\"").?..];
    try testing.expect(std.mem.indexOf(u8, headline[0..std.mem.indexOf(u8, headline, "</section>").?], "157 (round 0)") != null);
    try testing.expect(std.mem.indexOf(u8, page, "the browsers&rsquo; rows are round 0&rsquo;s") != null);
    // The round's tables carry Chrome's round-0 figures beside Crane's.
    const round = page[std.mem.indexOf(u8, page, "id=\"round\"").?..];
    try testing.expect(std.mem.indexOf(u8, round[0..std.mem.indexOf(u8, round, "</section>").?], ">200%<") != null);
    // Crane's CPU target is named: one fixed target, never the host's.
    try testing.expect(std.mem.indexOf(u8, page, "<code>apple_m1</code>") != null);
    // The engines table lists the browsers whose rows stand, with their round.
    const engines_s = page[std.mem.indexOf(u8, page, "id=\"engines\"").?..];
    const engines_t = engines_s[0..std.mem.indexOf(u8, engines_s, "</section>").?];
    try testing.expect(std.mem.indexOf(u8, engines_t, "<th scope=\"row\">Chrome</th>") != null);
    try testing.expect(std.mem.indexOf(u8, engines_t, "round 0") != null);
    try testing.expect(std.mem.indexOf(u8, engines_t, "apple_m1") != null);
}

test "the drift control: the binary an earlier round measured, against that round's rows" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.02, 0.99));
    const cd = (try controlDrift(a, &m, 1)).?;
    // Found by its binary: round 0 measured these bytes as Crane.
    try testing.expectEqual(@as(?u32, 0), cd.earlier_round);
    try testing.expectEqualStrings("9b0f1b1f382", cd.version);
    try testing.expectEqualStrings("apple_m4 (native)", cd.target_cpu.?);
    try testing.expectApproxEqAbs(@as(f64, 1.02), cd.drift.time_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.99), cd.drift.memory_ratio.?, 1e-9);
    try testing.expect(cd.drift.within);
    try testing.expectEqual(Standing.carried_within_noise, try standingOf(a, &m, 1));
    const page = (try render(a, &m, .{})).index_html;
    const i = std.mem.indexOf(u8, page, "id=\"drift\"").?;
    const section = page[i .. i + std.mem.indexOf(u8, page[i..], "</section>").?];
    try testing.expect(std.mem.indexOf(u8, section, "<strong>within noise</strong>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "102.0%") != null);
    try testing.expect(std.mem.indexOf(u8, section, "<code>apple_m4 (native)</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "<code>dom.a</code>") != null);

    // A host that moved between the rounds: the control 20% slower.
    const moved = try build(a, try roundOneRecords(a, 1.2, 1.0));
    const md = (try controlDrift(a, &moved, 1)).?;
    try testing.expect(!md.drift.within);
    try testing.expectEqual(Standing.carried_drifted, try standingOf(a, &moved, 1));
    try testing.expect(std.mem.indexOf(u8, (try render(a, &moved, .{})).index_html, "<strong class=\"fail\">not within noise</strong>") != null);

    // No control at all, the browsers' rows carried: not publishable.
    var no_control: std.ArrayList(journal.Record) = .empty;
    for (try roundOneRecords(a, 1.0, 1.0)) |r| if (r.engine.name != .crane_control) try no_control.append(a, r);
    const nc = try build(a, no_control.items);
    try testing.expect((try controlDrift(a, &nc, 1)) == null);
    try testing.expectEqual(Standing.carried_without_control, try standingOf(a, &nc, 1));
    // A control whose binary no earlier round measured is no drift control.
    var stranger: std.ArrayList(journal.Record) = .empty;
    for (try roundOneRecords(a, 1.0, 1.0)) |r| try stranger.append(a, if (r.engine.name == .crane_control) built(r, sha_fast, null) else r);
    const st = try build(a, stranger.items);
    try testing.expectEqual(@as(?u32, null), (try controlDrift(a, &st, 1)).?.earlier_round);
    try testing.expectEqual(Standing.carried_without_control, try standingOf(a, &st, 1));
    // Every engine measured in its round: nothing carried.
    const r0 = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    try testing.expectEqual(Standing.measured_together, try standingOf(a, &(try build(a, &r0)), 0));
}

test "the drift control's last sentence follows the round's standing: carried rows, or every browser measured with Crane" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const carried_rule = "Only a control within noise lets this round&rsquo;s rows stand beside the browsers&rsquo; round-0 rows.";
    // A Crane-only round: the browsers' round-0 rows stand, so the control decides.
    const carried = try build(a, try roundOneRecords(a, 1.2, 1.0));
    try testing.expectEqual(Standing.carried_drifted, try standingOf(a, &carried, 1));
    const cp = (try render(a, &carried, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, cp, carried_rule) != null);
    // Round 13's shape: every browser ran in the round's own window, so no earlier round's rows
    // stand beside it, and the control says how far the host and the method moved instead.
    var together: std.ArrayList(journal.Record) = .empty;
    try together.appendSlice(a, try roundOneRecords(a, 1.2, 1.0));
    for ([_]u32{ 0, 1, 2 }) |run| {
        try together.append(a, try timed(a, 1, .chrome, "158", "dom.a", run, 10, 500));
        try together.append(a, try timed(a, 1, .chrome, "158", "dom.b", run, 5, 500));
    }
    const tm = try build(a, together.items);
    try testing.expectEqual(Standing.measured_together, try standingOf(a, &tm, 1));
    const tp = (try render(a, &tm, .{})).index_html;
    const i = std.mem.indexOf(u8, tp, "id=\"drift\"").?;
    const section = tp[i .. i + std.mem.indexOf(u8, tp[i..], "</section>").?];
    try testing.expect(std.mem.indexOf(u8, section, "<strong class=\"fail\">not within noise</strong>") != null);
    try testing.expect(std.mem.indexOf(u8, section, carried_rule) == null);
    try testing.expect(std.mem.indexOf(u8, section, "Every browser ran in this round&rsquo;s own window, so no earlier round&rsquo;s rows stand beside this round&rsquo;s: the control shows how far the host and the method moved Crane&rsquo;s figures since round 0, not whether these rows may stand.") != null);
}

test "the headline table labels each figure, so a phone that hides the table's head still reads Time and Memory" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const records = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    const page = (try render(a, &(try build(a, &records)), .{})).index_html;
    // The whole table shows at once, as the gap table does: no 32rem scroll box at phone width.
    try testing.expect(std.mem.indexOf(u8, page, "<div class=\"table-wrap versus-wrap\"><table class=\"listing versus\">") != null);
    try testing.expect(std.mem.indexOf(u8, page, ".perf .versus-wrap { max-height: none; }") != null);
    try testing.expect(std.mem.indexOf(u8, page, "<tr><th scope=\"row\">Chrome</th><td data-label=\"Version\">157</td><td class=\"n ratio-bad\" data-label=\"Time\">200%</td><td class=\"n\" data-label=\"Time, workloads\">1</td><td class=\"n ratio-good\" data-label=\"Memory\">25%</td><td class=\"n\" data-label=\"Memory, workloads\">1</td></tr>") != null);
    // At phone width each figure is a line of its own with its label (the page's own style).
    try testing.expect(std.mem.indexOf(u8, page, ".perf .listing.versus tbody td::before { content: attr(data-label);") != null);
}

test "the CPU target alone: round 0's source built for the fixed target, against round 0's binary" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.0, 1.0));
    const t = (try targetAlone(a, &m, 1)).?;
    // The base (apple_m1) over the control (native): 44/40 and 11/10.
    try testing.expectApproxEqAbs(@as(f64, 1.1), t.versus.time_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1.0), t.versus.memory_ratio.?, 1e-12);
    try testing.expectEqualStrings("apple_m1", t.base_target);
    try testing.expectEqualStrings("apple_m4 (native)", t.control_target);
    const page = (try render(a, &m, .{})).index_html;
    const i = std.mem.indexOf(u8, page, "id=\"drift\"").?;
    const section = page[i .. i + std.mem.indexOf(u8, page[i..], "</section>").?];
    try testing.expect(std.mem.indexOf(u8, section, "what the CPU target alone did") != null);
    try testing.expect(std.mem.indexOf(u8, section, "110.0%") != null);
    // The base and the tip are one target: the comparison is the code's.
    const bt_i = std.mem.indexOf(u8, page, "id=\"base-tip\"").?;
    try testing.expect(std.mem.indexOf(u8, page[bt_i .. bt_i + std.mem.indexOf(u8, page[bt_i..], "</section>").?], "both built for <code>apple_m1</code>") != null);
    // Without a base of the control's commit, no such comparison.
    const r0 = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    try testing.expect((try targetAlone(a, &(try build(a, &r0)), 0)) == null);
}

/// The section `id` of `page`, up to its end.
fn sectionOf(page: []const u8, id: []const u8) ![]const u8 {
    var buf: [64]u8 = undefined;
    const open = try std.fmt.bufPrint(&buf, "<section id=\"{s}\">", .{id});
    const i = std.mem.indexOf(u8, page, open) orelse return error.TestUnexpectedResult;
    return page[i .. i + std.mem.indexOf(u8, page[i..], "</section>").?];
}

test "Crane round by round: each workload's figures in every measurement round, its trend, no target step" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.0, 1.0));
    const page = (try render(a, &m, .{})).index_html;
    const section = try sectionOf(page, "crane-history");
    // A column per round, and the change since round 0 - nothing for round 0's source rebuilt
    // for round 1's CPU target (a control, not a round).
    try testing.expect(std.mem.indexOf(u8, section, "Time, Round 0</th>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "Time, Round 1</th>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "Memory, Round 1</th>") != null);
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, section, "Since round 0</th>"));
    try testing.expect(std.mem.indexOf(u8, section, "source</th>") == null);
    try testing.expect(std.mem.indexOf(u8, section, ">Code</th>") == null);
    try testing.expect(std.mem.indexOf(u8, section, ">Target</th>") == null);
    // dom.a: 40 -> 20 us per op (50%), memory 1000 -> 400 bytes (40%).
    try testing.expect(std.mem.indexOf(u8, section, "<code>dom.a</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, ">50%<") != null);
    try testing.expect(std.mem.indexOf(u8, section, ">40%<") != null);
    // A trend per workload and measure: two rounds each, never a dashed step.
    try testing.expectEqual(@as(usize, 4), std.mem.count(u8, section, "<svg class=\"chart-svg spark\""));
    try testing.expectEqual(@as(usize, 4), std.mem.count(u8, section, "<line class=\"spark-line\""));
    // Where the target's effect per workload is.
    try testing.expect(std.mem.indexOf(u8, section, "href=\"#drift\"") != null);
    // The control's and the base's rows are in the full history, named.
    const history = page[std.mem.indexOf(u8, page, "id=\"history\"").?..];
    try testing.expect(std.mem.indexOf(u8, history, "<td>Crane control</td>") != null);
    try testing.expect(std.mem.indexOf(u8, history, "<td>Crane base</td>") != null);
    // A single round has no round-by-round table.
    const r0 = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    try testing.expect(std.mem.indexOf(u8, (try render(a, &(try build(a, &r0)), .{})).index_html, "id=\"crane-history\"") == null);
}

test "progress: measurement rounds only, Crane against its own round 0, the browsers' rows as they stood" {
    // The user, 2026-11-07, on the chart with a CPU-target point: "this graph is confusing for
    // tracking Crane's progress".
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.0, 1.0));
    const pts = try progress(a, &m);
    // Rounds only: round 1's base (round 0's source for apple_m1) is a control, not a point.
    try testing.expectEqual(@as(usize, 2), pts.len);
    try testing.expectEqual(@as(u32, 0), pts[0].round);
    try testing.expectEqual(@as(u32, 1), pts[1].round);
    // Round 0: native, its target named by round 1's control (the same binary).
    try testing.expectEqualStrings("9b0f1b1f382", pts[0].commit);
    try testing.expectEqualStrings("apple_m4 (native)", pts[0].target.?);
    try testing.expectEqualStrings("2026-11-05", pts[0].date);
    try testing.expectEqualStrings("aaaaaaaaaaa", pts[1].commit);
    try testing.expectEqualStrings("apple_m1", pts[1].target.?);
    // Crane against its own round 0: 1 there; round 1's time 20/40 and 10/10, memory
    // 400/1000 and 1000/1000.
    try testing.expectApproxEqAbs(@as(f64, 1.0), pts[0].since.time_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1.0), pts[0].since.memory_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(0.5)), pts[1].since.time_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(0.4)), pts[1].since.memory_ratio.?, 1e-12);
    try testing.expectEqual(@as(usize, 2), pts[1].since.time_n);
    // Against each browser's rows as they stood: Chrome's round-0 rows in both rounds,
    // time 40/10 and 10/5, then 20/10 and 10/5.
    try testing.expectApproxEqAbs(@as(f64, std.math.sqrt(8.0)), pts[0].vs[0].time_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 2.0), pts[1].vs[0].time_ratio.?, 1e-12);
    try testing.expectEqual(@as(?u32, 0), pts[1].vs[0].round);
    // The card's figure is the last point's.
    const since = (try sinceFirst(a, &m)).?;
    try testing.expectApproxEqAbs(pts[1].since.time_ratio.?, since.time_ratio.?, 1e-12);
    // What the CPU target alone did: round 1 rebuilt round 0's source for apple_m1 (44/40,
    // 11/10; memory the same).
    const tc = try targetChanges(a, &m);
    try testing.expectEqual(@as(usize, 1), tc.len);
    try testing.expectEqual(@as(u32, 1), tc[0].round);
    try testing.expectEqual(@as(u32, 0), tc[0].source_round);
    try testing.expectEqualStrings("apple_m1", tc[0].target);
    try testing.expectApproxEqAbs(@as(f64, 1.1), tc[0].versus.time_ratio.?, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1.0), tc[0].versus.memory_ratio.?, 1e-12);

    const out = try render(a, &m, .{});
    const page = out.index_html;
    const section = try sectionOf(page, "progress");
    // Right after the headline.
    try testing.expect(std.mem.indexOf(u8, page, "id=\"progress\"").? < std.mem.indexOf(u8, page, "id=\"drift\"").?);
    // First, Crane over time: two small charts, time and memory, ONE line each; lower is better.
    const over = std.mem.indexOf(u8, section, "Crane over time</h3>").?;
    const gap = std.mem.indexOf(u8, section, "The gap to the browsers</h3>").?;
    try testing.expect(over < gap);
    try testing.expect(std.mem.indexOf(u8, section[0..over], "<svg") == null);
    try testing.expect(std.mem.indexOf(u8, section[0..over], "<table") == null);
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, section, "<svg class=\"chart-svg trend-svg\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, section, "class=\"trend-line\""));
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, section, "lower is better</figcaption>"));
    try testing.expect(std.mem.indexOf(u8, section, ">71%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, section, ">63%</text>") != null);
    try testing.expect(std.mem.indexOf(u8, section, ">Round 1</text>") != null);
    try testing.expect(std.mem.indexOf(u8, section, ">aaaaaaaaaaa</text>") != null);
    // No control point, no dashed step, no browser lines: a footnote says what the target did.
    try testing.expect(std.mem.indexOf(u8, section, "source</") == null);
    try testing.expect(std.mem.indexOf(u8, section, "Round 0&#39;s source") == null);
    try testing.expect(std.mem.indexOf(u8, section, "perf-chart") == null);
    try testing.expect(std.mem.indexOf(u8, section, "mark-line") == null);
    try testing.expect(std.mem.indexOf(u8, section, "From round 1 Crane is built for one fixed CPU target, <code>apple_m1</code>; re-measuring round 0&rsquo;s source for it changed time by 1.100&times; and memory by 1.000&times;") != null);
    // Each round says what it changed, with its figures.
    try testing.expect(std.mem.indexOf(u8, section, "Lane perf1") != null);
    try testing.expect(std.mem.indexOf(u8, section, "time 70.7% and memory 63.2% of round 0&rsquo;s") != null);
    // Nothing on the page draws a target step any more.
    try testing.expect(std.mem.indexOf(u8, page, "step-target") == null);
    try testing.expect(std.mem.indexOf(u8, page, "hollow") == null);
    // The description and the card name the progress.
    try testing.expect(std.mem.indexOf(u8, page, "Since round 0: 71% of its time and 63% of its memory.") != null);
    // Still no script: the content is all in the HTML.
    try testing.expect(std.mem.indexOf(u8, page, "<script") == null);
    // A single round has no progress section.
    const r0 = [_]journal.Record{ try timed(a, 0, .crane, "abc", "dom.a", 0, 20, 100), try timed(a, 0, .chrome, "157", "dom.a", 0, 10, 400) };
    const single = try build(a, &r0);
    try testing.expect((try sinceFirst(a, &single)) == null);
    try testing.expect(std.mem.indexOf(u8, (try render(a, &single, .{})).index_html, "id=\"progress\"") == null);
}

test "the gap to the browsers: a table of N.NN times each browser's per round, coloured by the change from the round before" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, try roundOneRecords(a, 1.0, 1.0));
    const page = (try render(a, &m, .{})).index_html;
    const section = try sectionOf(page, "progress");
    const gap = section[std.mem.indexOf(u8, section, "The gap to the browsers</h3>").?..];
    // A table, not a chart; one row per browser with figures (the fixture has only Chrome).
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, gap, "<table"));
    try testing.expect(std.mem.indexOf(u8, gap, "<svg") == null);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, gap, "<th scope=\"row\">"));
    try testing.expect(std.mem.indexOf(u8, gap, "<th scope=\"row\">Chrome") != null);
    try testing.expect(std.mem.indexOf(u8, gap, "Safari") == null);
    // The legend, one line.
    try testing.expect(std.mem.indexOf(u8, gap, "1.00&times; = the browser&rsquo;s own time") != null);
    try testing.expect(std.mem.indexOf(u8, gap, "lower is better") != null);
    // Round 0's time: sqrt(4 * 2) = 2.83x Chrome's, with nothing before it to compare.
    try testing.expect(std.mem.indexOf(u8, gap, "<td class=\"n\" data-label=\"Time, round 0\">2.83&times;</td>") != null);
    // Round 1's: 2.00x, lower than round 0's - green. What it was is the column beside it,
    // never repeated in the cell (the integrator, 2026-11-07).
    try testing.expect(std.mem.indexOf(u8, gap, "<td class=\"n ratio-good\" data-label=\"Time, round 1\">2.00&times;</td>") != null);
    try testing.expect(std.mem.indexOf(u8, gap, "(was") == null);
    // Memory: 2.00x, then sqrt(0.8 * 2) = 1.26x.
    try testing.expect(std.mem.indexOf(u8, gap, "data-label=\"Memory, round 0\">2.00&times;</td>") != null);
    try testing.expect(std.mem.indexOf(u8, gap, "<td class=\"n ratio-good\" data-label=\"Memory, round 1\">1.26&times;</td>") != null);
    // Its header: each measure across the rounds.
    try testing.expect(std.mem.indexOf(u8, gap, "<th scope=\"colgroup\" colspan=\"2\" class=\"n\">Time</th>") != null);
    try testing.expect(std.mem.indexOf(u8, gap, "<th scope=\"col\" class=\"n\">Round 1</th>") != null);
}

test "the gap's change marker: lower is green, higher red, a change within the noise limit uncoloured" {
    try testing.expectEqual(Change.none, changeOf(null, 2.0));
    try testing.expectEqual(Change.none, changeOf(2.0, null));
    try testing.expectEqual(Change.better, changeOf(7.36, 5.97));
    try testing.expectEqual(Change.worse, changeOf(5.97, 7.36));
    // Within 5% (drift_limit, the drift control's own limit): no colour either way.
    try testing.expectEqual(Change.steady, changeOf(2.0, 2.06));
    try testing.expectEqual(Change.steady, changeOf(2.0, 1.92));
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeGapCell(&out.writer, "Time, round 2", "t", 7.36, 5.97);
    try testing.expectEqualStrings("<td class=\"n ratio-bad\" data-label=\"Time, round 2\" title=\"t\">7.36&times;</td>", out.written());
    out.clearRetainingCapacity();
    try writeGapCell(&out.writer, "Memory, round 2", "", 2.06, 2.0);
    try testing.expectEqualStrings("<td class=\"n\" data-label=\"Memory, round 2\">2.06&times;</td>", out.written());
    out.clearRetainingCapacity();
    try writeGapCell(&out.writer, "Time, round 1", "", null, 2.0);
    try testing.expectEqualStrings("<td class=\"n\" data-label=\"Time, round 1\">&ndash;</td>", out.written());
}

test "the CPU target's footnote: what re-measuring a round's source for the new target did, within noise or not" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const within: TargetChange = .{ .round = 1, .source_round = 0, .target = "apple_m1-fuse_aes", .versus = .{ .browser = .crane_control, .time_ratio = 0.991, .memory_ratio = 1.010 } };
    try writeTargetNotes(&out.writer, &.{within});
    try testing.expectEqualStrings("<p class=\"chart-note\">From round 1 Crane is built for one fixed CPU target, <code>apple_m1-fuse_aes</code>; re-measuring round 0&rsquo;s source for it changed time by 0.991&times; and memory by 1.010&times;, within noise (both within 5%).</p>\n", out.written());
    out.clearRetainingCapacity();
    var beyond = within;
    beyond.versus.time_ratio = 1.1;
    try writeTargetNotes(&out.writer, &.{beyond});
    try testing.expect(std.mem.indexOf(u8, out.written(), "changed time by 1.100&times; and memory by 1.010&times;, beyond the 5% noise limit.") != null);
    out.clearRetainingCapacity();
    try writeTargetNotes(&out.writer, &.{});
    try testing.expectEqual(@as(usize, 0), out.written().len);
}

test "a row's clock: cycles over CPU time in its time cell's title where the host counts cycles; no clock on a Linux row" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // macOS: 3.9 GHz in two runs, 4.1 in a third (the median is 3.9).
    var mac0 = try timed(a, 0, .crane, "abc", "fetch.a", 0, 10, 100);
    mac0.instructions = 60_000_000;
    mac0.cycles = 39_000_000;
    var mac1 = try timed(a, 0, .crane, "abc", "fetch.a", 1, 10, 100);
    mac1.cycles = 39_000_000;
    var mac2 = try timed(a, 0, .crane, "abc", "fetch.a", 2, 10, 100);
    mac2.cycles = 41_000_000;
    // Linux: CPU time, and neither instructions nor cycles (proc_linux.zig).
    var linux = try timed(a, 0, .crane, "abc", "fetch.b", 0, 10, 100);
    linux.host.os = "Linux 6.8";
    const m = try build(a, &.{ mac0, mac1, mac2, linux });
    const mac_cell = m.current(0, .crane, "fetch.a").?;
    try testing.expectApproxEqAbs(@as(f64, 3.9), mac_cell.clock_ghz.?, 1e-9);
    const linux_cell = m.current(0, .crane, "fetch.b").?;
    try testing.expectEqual(@as(?f64, null), linux_cell.clock_ghz);
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeTimeCell(&out.writer, mac_cell);
    try testing.expectEqualStrings("<td class=\"n\" title=\"ran at 3.90 GHz: cycles over CPU time between the workload&rsquo;s marks\">10.0 &micro;s</td>", out.written());
    out.clearRetainingCapacity();
    try writeTimeCell(&out.writer, linux_cell);
    try testing.expect(std.mem.indexOf(u8, out.written(), "GHz") == null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "title=") == null);
}

test "the warm-up floor: the round where it changes is marked, in a sentence, and no other round" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const floor: journal.Warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 40, .ms = 201 };
    var r1 = try timed(a, 1, .crane, "def", "fetch.a", 0, 8, 100);
    r1.warmup = floor;
    var r2 = try timed(a, 2, .crane, "ghi", "fetch.a", 0, 8, 100);
    r2.warmup = floor;
    // A browser's rows carry the floor too; the change is Crane's rounds'.
    var chrome1 = try timed(a, 1, .chrome, "157", "fetch.a", 0, 4, 400);
    chrome1.warmup = floor;
    const m = try build(a, &.{ try timed(a, 0, .crane, "abc", "fetch.a", 0, 10, 100), r1, chrome1, r2 });
    try testing.expectEqual(@as(?WarmupChange, null), warmupFloor(&m, 0));
    try testing.expectEqual(@as(f64, 200), warmupFloor(&m, 1).?.min_ms);
    const changes = try warmupChanges(a, &m);
    try testing.expectEqual(@as(usize, 1), changes.len);
    try testing.expectEqual(WarmupChange{ .round = 1, .min_runs = 3, .min_ms = 200, .before_ms = 0 }, changes[0]);
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeWarmupNotes(&out.writer, changes);
    try testing.expectEqualStrings("<p class=\"chart-note\">From round 1 each timed workload warms up for at least 200 ms as well as its 3 runs before it is timed: after the idle time before a workload the CPU&rsquo;s clock is still rising, and a workload whose runs are short was timed on the rise (GitHub #76). From round 1 on, time, instructions and the round&rsquo;s memory figures read differently - a change of method, not of Crane: a row whose runs are short reads faster; a row that leaves garbage retires more instructions between its marks, as V8&rsquo;s background collector now runs during the samples and the count is the whole process&rsquo;s, while the main thread&rsquo;s time is not; and the memory figures follow what the longer warm-up left. Every engine in a round runs the same harness, so its engines still compare with one another; a lane&rsquo;s cost pair reads memory on a pass that keeps the runs alone, so its memory verdicts are unchanged.</p>\n", out.written());
    // A later change of the floor says what it was.
    out.clearRetainingCapacity();
    try writeWarmupNotes(&out.writer, &.{.{ .round = 5, .min_runs = 3, .min_ms = 300, .before_ms = 200 }});
    try testing.expect(std.mem.startsWith(u8, out.written(), "<p class=\"chart-note\">From round 5 each timed workload warms up for at least 300 ms (200 ms before) as well as its 3 runs before it is timed"));
    out.clearRetainingCapacity();
    try writeWarmupNotes(&out.writer, &.{});
    try testing.expectEqual(@as(usize, 0), out.written().len);
}

test "the change of program: the round whose Crane rows were timed as another binary is marked, in a sentence with the step measured at one commit (GitHub #549)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var r1 = try timed(a, 1, .crane, "aaa", "fetch.a", 0, 8, 100);
    r1.engine.binary = "/bins/main-aaa/repl";
    var r2 = try timed(a, 2, .crane, "bbb", "fetch.a", 0, 8, 100);
    r2.engine.binary = "/bins/main-bbb/repl";
    var r3 = try timed(a, 3, .crane, "ccc", "fetch.a", 0, 8, 100);
    r3.engine.binary = "/bins/main-ccc/crane";
    // A gc_bench row's binary is gc_bench, and a browser's is its own: neither is Crane's program.
    var gc = try timed(a, 3, .crane, "ccc", "gc.a", 0, 8, 100);
    gc.kind = .gc_bench;
    gc.engine.binary = "/bins/main-ccc/gc_bench";
    var chrome = try timed(a, 3, .chrome, "157", "fetch.a", 0, 4, 400);
    chrome.engine.binary = "/c/chrome";
    // The day before's console as the drift control: not Crane's own rows.
    var control = try timed(a, 3, .crane_control, "bbb", "fetch.a", 0, 8, 100);
    control.engine.binary = "/bins/main-bbb/repl";
    const m = try build(a, &.{ r1, r2, gc, chrome, control, r3 });
    try testing.expectEqualStrings("repl", craneProgram(&m, 1).?);
    try testing.expectEqualStrings("crane", craneProgram(&m, 3).?);
    const changes = try programChanges(a, &m);
    try testing.expectEqual(@as(usize, 1), changes.len);
    try testing.expectEqual(@as(u32, 3), changes[0].round);
    try testing.expectEqualStrings("repl", changes[0].from);
    try testing.expectEqualStrings("crane", changes[0].to);
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    // Without a measured step: the change, said.
    try writeProgramNotes(&out.writer, changes, "L", &.{});
    const plain = out.written();
    try testing.expect(std.mem.startsWith(u8, plain, "<p class=\"chart-note\" id=\"program-change-3\">From round 3L Crane is timed as <code>crane</code>, where the rounds before it timed <code>repl</code>"));
    try testing.expect(std.mem.indexOf(u8, plain, "GitHub #549") != null);
    try testing.expect(std.mem.indexOf(u8, plain, "a change of instrument, not of Crane") != null);
    try testing.expect(std.mem.indexOf(u8, plain, "At one commit") == null);
    try testing.expect(std.mem.endsWith(u8, plain, "</p>\n"));
    // With it: the step's figures, the later program over the earlier.
    out.clearRetainingCapacity();
    try writeProgramNotes(&out.writer, changes, "L", &.{.{ .from = "repl", .to = "crane", .commit = "b8c825f5e", .date = "2026-12-17", .instr_ratio = 1.0123, .time_ratio = 0.998, .n = 103 }});
    try testing.expect(std.mem.indexOf(u8, out.written(), "At one commit, <code>b8c825f5e</code> (2026-12-17), the crane retired 1.012&times; the console&rsquo;s instructions and took 0.998&times; its wall time (geometric means over 103 workloads, one Linux window).") != null);
    // The two means over different workloads say so.
    out.clearRetainingCapacity();
    try writeProgramNotes(&out.writer, changes, "L", &.{.{ .from = "repl", .to = "crane", .commit = "b8c825f5e", .date = "2026-12-17", .instr_ratio = 1.0009, .time_ratio = 1.0059, .n = 197, .time_n = 200 }});
    try testing.expect(std.mem.indexOf(u8, out.written(), "the crane retired 1.001&times; the console&rsquo;s instructions and took 1.006&times; its wall time (geometric means over 197 workloads for the instructions and 200 for the time, one Linux window).") != null);
    // A step of another change is not this one's.
    out.clearRetainingCapacity();
    try writeProgramNotes(&out.writer, changes, "", &.{.{ .from = "crane", .to = "crane2", .commit = "x", .date = "y", .instr_ratio = 2, .n = 1 }});
    try testing.expect(std.mem.indexOf(u8, out.written(), "From round 3 Crane") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "At one commit") == null);
    // No change, no note; one program throughout, no change.
    out.clearRetainingCapacity();
    try writeProgramNotes(&out.writer, &.{}, "L", &instrument_steps);
    try testing.expectEqual(@as(usize, 0), out.written().len);
    const same = try build(a, &.{ r1, r2 });
    try testing.expectEqual(@as(usize, 0), (try programChanges(a, &same)).len);
}

test "the instrument step of GitHub #549 is recorded: the repl as the base and the crane as the tip, at one commit, in one Linux instruction window ([ruling norepl1-1] Q8)" {
    var found: ?InstrumentStep = null;
    for (instrument_steps) |st| if (std.mem.eql(u8, st.from, "repl") and std.mem.eql(u8, st.to, "crane")) {
        found = st;
    };
    const st = found orelse return error.TestUnexpectedResult;
    // The middle commit of lane norepl1's batch 3b: its perf_bench launches both programs by their names.
    try testing.expectEqualStrings("b8c825f5e", st.commit);
    try testing.expect(chart.dayOf(st.date) != null);
    // The whole suite's headline rows, and a ratio a change of program can make (not a unit slip).
    try testing.expect(st.n >= 100);
    try testing.expect(st.instr_ratio > 0.5 and st.instr_ratio < 2.0);
    if (st.time_ratio) |t| try testing.expect(t > 0.5 and t < 2.0);
}

test "every round has its note, in order" {
    for (round_notes, 0..) |n, i| {
        try testing.expectEqual(@as(u32, @intCast(i)), n.round);
        try testing.expect(n.note.len > 0);
    }
    try testing.expect(roundNote(1) != null);
    try testing.expect(roundNote(2) != null);
    // Every published round, through the latest (round 14): rounds 3-6 went
    // out with no line, which the loop above cannot see - it holds only the
    // lines that exist.
    for (3..15) |round| try testing.expect(roundNote(@intCast(round)) != null);
    try testing.expect(roundNote(99) == null);
}

/// A retained row: `workload`'s objects (1,000) made and kept, the footprint `start` before and
/// `end` after; `forced`: both readings after a collection the page asked for; `js`: the JS
/// heap before and after, where the engine reports it.
fn retainedRow(arena: Allocator, round: u32, name: EngineName, version: []const u8, workload: []const u8, run: u32, start: u64, end: u64, forced: bool, js: ?[2]f64) !journal.Record {
    var counters: std.ArrayList(journal.Counter) = .empty;
    try counters.append(arena, .{ .name = "forced_gc", .value = if (forced) 1 else 0 });
    try counters.append(arena, .{ .name = "settle_ms", .value = 3000 });
    if (js) |j| {
        try counters.append(arena, .{ .name = "js_heap_before", .value = j[0] });
        try counters.append(arena, .{ .name = "js_heap_after", .value = j[1] });
    }
    return .{
        .format = journal.format_name,
        .round = round,
        .time = "2026-11-07T19:00:00Z",
        .host = host,
        .engine = engineOf(name, version),
        .page = "memory/elements-x.html",
        .workload = workload,
        .kind = .retained,
        .run = run,
        .status = .ok,
        .ops = 1000,
        .wall_ms = try arena.dupe(f64, &.{1.5}),
        .memory = .{ .footprint_start = start, .footprint_end = end, .footprint_peak = @max(start, end), .resident_end = 0, .processes = 1 },
        .counters = counters.items,
    };
}

test "memory per element stays out of the headline, the round tables and the progress" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const suite_rows = [_]journal.Record{
        try timed(a, 1, .crane, "abc", "dom.a", 0, 20, 100),
        try timed(a, 1, .chrome, "157", "dom.a", 0, 10, 400),
    };
    const without = try build(a, &suite_rows);
    // The same rows with memory-per-element rows beside them, of a later round.
    var all: std.ArrayList(journal.Record) = .empty;
    try all.appendSlice(a, &suite_rows);
    try all.append(a, try retainedRow(a, 2, .crane, "def", element_control, 0, 50_000_000, 50_100_000, true, null));
    try all.append(a, try retainedRow(a, 2, .crane, "def", "elements.detached-div", 0, 50_000_000, 52_850_000, true, null));
    try all.append(a, try retainedRow(a, 2, .chrome, "157", element_control, 0, 400_000_000, 400_000_000, true, .{ 1e6, 1e6 }));
    try all.append(a, try retainedRow(a, 2, .chrome, "157", "elements.detached-div", 0, 400_000_000, 400_130_000, true, .{ 1e6, 1.08e6 }));
    const with = try build(a, all.items);
    // The suite's model is untouched: its rounds, its cells, its comparisons.
    try testing.expectEqual(without.latest_round, with.latest_round);
    try testing.expectEqualSlices(u32, without.rounds, with.rounds);
    try testing.expectEqual(without.cells.len, with.cells.len);
    try testing.expectEqual(@as(usize, 4), with.retained.len);
    const v0 = try versus(a, &without, 1, .chrome);
    const v1 = try versus(a, &with, 1, .chrome);
    try testing.expectEqual(v0.time_ratio, v1.time_ratio);
    try testing.expectEqual(v0.memory_ratio, v1.memory_ratio);
    // The page is the same page with one section more.
    const p0 = (try render(a, &without, .{})).index_html;
    const p1 = (try render(a, &with, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, p0, "memory-per-element") == null);
    const start = std.mem.indexOf(u8, p1, "<section id=\"memory-per-element\">").?;
    const end = std.mem.indexOfPos(u8, p1, start, "</section>\n").? + "</section>\n".len;
    try testing.expectEqualStrings(p0, try std.mem.concat(a, u8, &.{ p1[0..start], p1[end..] }));
}

test "memory per element: (case - control) / N per run, the median and its deviation, Crane first" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    // Crane: the control drifts 1.0-1.2 MB over its steps (median 1.1 MB); the case's
    // three runs grow 3.80, 3.85 and 3.90 MB: (d - 1.1 MB) / 1,000 = 2,700, 2,750, 2,800 B.
    for ([_]u64{ 1_000_000, 1_200_000, 1_100_000 }, 0..) |d, i| try records.append(a, try retainedRow(a, 2, .crane, "def", element_control, @intCast(i), 50_000_000, 50_000_000 + d, true, null));
    for ([_]u64{ 3_800_000, 3_850_000, 3_900_000 }, 0..) |d, i| try records.append(a, try retainedRow(a, 2, .crane, "def", "elements.detached-div", @intCast(i), 50_000_000, 50_000_000 + d, true, null));
    // Chrome: its control's footprint FELL 10 KB (a page can drift either way), its JS heap
    // stood still; the case's 120, 130, 140 KB, of which the JS heap 80 KB.
    for (0..3) |i| try records.append(a, try retainedRow(a, 2, .chrome, "157", element_control, @intCast(i), 400_010_000, 400_000_000, true, .{ 1e6, 1e6 }));
    for ([_]u64{ 110_000, 120_000, 130_000 }, 0..) |d, i| try records.append(a, try retainedRow(a, 2, .chrome, "157", "elements.detached-div", @intCast(i), 400_000_000, 400_000_000 + d, true, .{ 1e6, 1.08e6 }));
    // Firefox: no collection a page can ask for; a case that timed out in one run.
    try records.append(a, try retainedRow(a, 2, .firefox, "159.0.1", element_control, 0, 300_000_000, 300_000_000, false, null));
    try records.append(a, try retainedRow(a, 2, .firefox, "159.0.1", "elements.detached-div", 0, 300_000_000, 300_150_000, false, null));
    var timeout = try retainedRow(a, 2, .firefox, "159.0.1", "elements.text-node", 0, 0, 0, false, null);
    timeout.status = .timeout;
    timeout.message = "no result in 300 s";
    timeout.memory = null;
    try records.append(a, timeout);
    const m = try build(a, records.items);
    const t = (try elementTable(a, &m)).?;
    try testing.expectEqual(@as(u32, 2), t.round);
    try testing.expectEqual(@as(u64, 1000), t.count);
    try testing.expectEqual(@as(usize, 2), t.cases.len);
    try testing.expectEqualStrings("elements.detached-div", t.cases[0]);
    try testing.expectEqualStrings("elements.text-node", t.cases[1]);
    try testing.expectEqual(@as(usize, 3), t.rows.len);
    try testing.expectEqual(EngineName.crane, t.rows[0].engine);
    try testing.expectEqual(EngineName.chrome, t.rows[1].engine);
    try testing.expectEqual(EngineName.firefox, t.rows[2].engine);
    const crane = t.rows[0];
    try testing.expect(crane.forced_gc);
    try testing.expectApproxEqAbs(@as(f64, 1_100_000), crane.control_delta.?, 1e-6);
    try testing.expectApproxEqAbs(@as(f64, 2750), crane.figures[0].bytes.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 50), crane.figures[0].mad.?, 1e-9);
    try testing.expectEqual(@as(?f64, null), crane.figures[0].js_bytes);
    // Chrome: (120 KB + 10 KB) / 1,000 = 130 B, of which the JS heap 80 B.
    const chrome = t.rows[1];
    try testing.expectApproxEqAbs(@as(f64, 130), chrome.figures[0].bytes.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 80), chrome.figures[0].js_bytes.?, 1e-9);
    const firefox = t.rows[2];
    try testing.expect(!firefox.forced_gc);
    try testing.expectApproxEqAbs(@as(f64, 150), firefox.figures[0].bytes.?, 1e-9);
    try testing.expectEqual(journal.Status.timeout, firefox.figures[1].failure.?);

    const page = (try render(a, &m, .{})).index_html;
    const sec = try sectionOf(page, "memory-per-element");
    try testing.expect(std.mem.indexOf(u8, sec, "<h2>Memory per element</h2>") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "after 1,000 nodes were made and kept") != null);
    // Crane's row before every browser's.
    try testing.expect(std.mem.indexOf(u8, sec, "<th scope=\"row\">Crane</th>").? < std.mem.indexOf(u8, sec, "<th scope=\"row\">Chrome</th>").?);
    try testing.expect(std.mem.indexOf(u8, sec, "2,750 B") != null);
    // Chrome's runs spread 10 B around 130 B (7.7%, shown); Crane's 50 B around 2,750 B (1.8%, not).
    try testing.expect(std.mem.indexOf(u8, sec, "130 B <span class=\"quiet\" title=\"the runs' median absolute deviation\">&plusmn;10 B</span><br><span class=\"quiet\">JS heap 80 B</span><br><span class=\"quiet\">Crane 21.2&times;</span>") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "2,750 B</td>") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "Crane 18.3&times;") != null);
    try testing.expect(std.mem.indexOf(u8, sec, ">timeout</td>") != null);
    // The method, as the rows say: who collected and how, who could not, the idle time, the runs.
    try testing.expect(std.mem.indexOf(u8, sec, "<code>TestUtils.gc()</code> twice in Crane; <code>gc()</code> twice in Chrome, launched with <code>--js-flags=--expose-gc</code>) and then 3.0 s idle; Firefox let no page ask for a collection") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "(1 to 3)") != null);
    // Rendering is named for the engines that render, and a large control drift for its engine
    // (Crane's control moved 1.1 MB over 1,000 nodes here: 1,100 B a node).
    try testing.expect(std.mem.indexOf(u8, sec, "In the engines that render - Chrome and Firefox - a node in the document also gets a layout object") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "Crane&rsquo;s footprint moved by 1.0 MB between the two readings") != null);
    try testing.expect(std.mem.indexOf(u8, sec, "Chrome&rsquo;s footprint moved") == null);
}

test "a list in a sentence: a, a and b, a, b and c" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    for ([_][]const []const u8{ &.{"Firefox"}, &.{ "Firefox", "Safari" }, &.{ "Firefox", "Safari", "Lightpanda" } }) |items| {
        try writeList(&out.writer, items);
        try out.writer.writeAll("|");
    }
    try testing.expectEqualStrings("Firefox|Firefox and Safari|Firefox, Safari and Lightpanda|", out.written());
}

const mib = 1024 * 1024;

/// `lows` runs of `workload` at `low` bytes and `highs` at `high`, each a
/// few KiB off its level as real launches are (the steady footprint, the
/// footprint at the end and the peak alike).
fn twoLevels(arena: Allocator, round: u32, name: EngineName, version: []const u8, workload: []const u8, lows: u32, low: u64, highs: u32, high: u64) ![]journal.Record {
    var out: std.ArrayList(journal.Record) = .empty;
    var run: u32 = 0;
    while (run < lows + highs) : (run += 1) {
        // Interleaved, as launches land: a high one first.
        const is_low = if (run % 2 == 1) run / 2 < lows else run / 2 >= highs;
        const nth: u64 = run / 2;
        var r = try timed(arena, round, name, version, workload, run, 20, (if (is_low) low else high) + nth * 16 * 1024);
        r.memory.?.footprint_settled = r.memory.?.footprint_end;
        try out.append(arena, r);
    }
    return out.items;
}

test "two levels: two tight groups of launches, never a near-tie, a loose group or one launch apart" {
    const a = testing.allocator;
    // dom.class-list's steady footprint in 10 launches of main (chat2.local,
    // 2026-11-15): 3 at 143.5 MB, 7 at 162.5 MB.
    const measured = [_]u64{ 150_575_512, 170_491_288, 170_409_368, 170_491_288, 170_425_752, 170_409_368, 150_477_208, 150_477_208, 170_573_208, 170_442_136 };
    const l = (try levelsOf(a, &measured)).?;
    try testing.expectEqual(@as(u32, 3), l.low_runs);
    try testing.expectEqual(@as(u32, 7), l.high_runs);
    try testing.expectEqual(@as(u64, 150_477_208), l.low);
    try testing.expectEqual(@as(u64, 170_442_136), l.high);

    // One level: ten launches within 0.2 MB.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 150_470_656, 150_503_424, 150_487_040, 150_536_192, 150_470_656, 150_519_808, 150_552_576, 150_487_040, 150_503_424, 150_470_656 }));
    // A near-tie: launches spread evenly over 4%, the widest gap 0.8%.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 102_400 * 1024, 103_219 * 1024, 104_038 * 1024, 104_858 * 1024, 105_677 * 1024, 106_496 * 1024 }));
    // Two tight groups, but 2% apart: under the gap that makes a level.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 100 * mib, 100 * mib + 4096, 102 * mib, 102 * mib + 4096, 100 * mib + 8192, 102 * mib + 8192 }));
    // ... and 4% apart they are two.
    try testing.expect((try levelsOf(a, &.{ 100 * mib, 100 * mib + 4096, 104 * mib, 104 * mib + 4096 })) != null);
    // A wide gap between two loose groups (ranges of 4 and 7 MB around a 16 MB gap).
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 100 * mib, 104 * mib, 120 * mib, 127 * mib }));
    // One launch apart from six: an outlier, not a level.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 143 * mib, 162 * mib, 162 * mib + 4096, 162 * mib, 162 * mib + 8192, 162 * mib, 162 * mib + 4096 }));
    // Three groups are not two levels.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 100 * mib, 100 * mib, 120 * mib, 120 * mib, 150 * mib, 150 * mib }));
    // Too few launches to have two groups of two; none; a row that read nothing.
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 100 * mib, 100 * mib, 120 * mib }));
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{}));
    try testing.expectEqual(@as(?Levels, null), try levelsOf(a, &.{ 0, 0, 5, 5 }));
    // The input is not reordered.
    const kept = [_]u64{ 120 * mib, 100 * mib, 120 * mib, 100 * mib };
    _ = try levelsOf(a, &kept);
    try testing.expectEqualSlices(u64, &.{ 120 * mib, 100 * mib, 120 * mib, 100 * mib }, &kept);
}

test "a two-level row: the published figure stays the median of all runs, with both levels and their counts beside it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const low = 143 * mib + mib / 2;
    const high = 162 * mib + mib / 2;
    var records: std.ArrayList(journal.Record) = .empty;
    try records.appendSlice(a, try twoLevels(a, 0, .crane, "abc", "dom.class-list", 3, low, 7, high));
    try records.append(a, try timed(a, 0, .chrome, "157", "dom.class-list", 0, 10, 50 * mib));
    // A row with one level beside it.
    for (0..7) |i| try records.append(a, try timed(a, 0, .crane, "abc", "dom.getter-loop", @intCast(i), 20, 65 * mib + i * 4096));
    const m = try build(a, records.items);
    const c = m.current(0, .crane, "dom.class-list").?;
    try testing.expectEqual(@as(u32, 10), c.ok);
    // The median of 3 low and 7 high launches: a high one.
    try testing.expectEqual(@as(?f64, @floatFromInt(high + 24 * 1024)), c.memoryFigure());
    const l = c.levels.?;
    try testing.expectEqual(@as(u32, 3), l.low_runs);
    try testing.expectEqual(@as(u32, 7), l.high_runs);
    try testing.expectEqual(@as(u64, low + 16 * 1024), l.low);
    try testing.expectEqual(@as(u64, high + 3 * 16 * 1024), l.high);
    try testing.expectEqual(@as(u32, 3), c.peak_levels.?.low_runs);
    try testing.expectEqual(@as(?Levels, null), m.current(0, .crane, "dom.getter-loop").?.levels);
    try testing.expectEqual(@as(?Levels, null), m.current(0, .chrome, "dom.class-list").?.levels);

    // Against a browser the comparison is the published figures': the medians.
    const v = try versus(a, &m, 0, .chrome);
    try testing.expectEqual(@as(usize, 1), v.memory_n);
    try testing.expectApproxEqAbs(c.memoryFigure().? / (50.0 * mib), v.memory_ratio.?, 1e-12);

    const page = (try render(a, &m, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 143.5 MB &times;3 / 162.5 MB &times;7") != null);
    // Once per table the row is in, never on a one-level row.
    const i = std.mem.indexOf(u8, page, "<code>dom.getter-loop</code>").?;
    const row = page[i .. i + std.mem.indexOf(u8, page[i..], "</tr>").?];
    try testing.expect(std.mem.indexOf(u8, row, "two levels") == null);
}

test "the two-level note is on Crane's rows only, never on a browser's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var records: std.ArrayList(journal.Record) = .empty;
    // Every Crane build, and two browsers, each with two tight groups of runs.
    try records.appendSlice(a, try twoLevels(a, 0, .crane, "abc", "dom.a", 3, 143 * mib + mib / 2, 7, 162 * mib + mib / 2));
    try records.appendSlice(a, try twoLevels(a, 0, .crane_fast, "abc", "dom.a", 3, 133 * mib + mib / 2, 4, 152 * mib + mib / 2));
    try records.appendSlice(a, try twoLevels(a, 0, .crane_base, "old", "dom.a", 4, 123 * mib + mib / 2, 3, 142 * mib + mib / 2));
    try records.appendSlice(a, try twoLevels(a, 0, .chrome, "157", "dom.a", 4, 328 * mib + mib / 2, 3, 547 * mib + mib / 2));
    try records.appendSlice(a, try twoLevels(a, 0, .safari, "26", "dom.a", 3, 105 * mib + mib / 2, 4, 144 * mib + mib / 2));
    const m = try build(a, records.items);
    // The browsers' runs do read in two levels; the page does not say so.
    try testing.expect(m.current(0, .chrome, "dom.a").?.levels != null);
    try testing.expect(m.current(0, .safari, "dom.a").?.peak_levels != null);
    const page = (try render(a, &m, .{})).index_html;
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 143.5 MB &times;3 / 162.5 MB &times;7") != null);
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 133.5 MB &times;3 / 152.5 MB &times;4") != null);
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 123.5 MB &times;4 / 142.5 MB &times;3") != null);
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 328.5 MB") == null);
    try testing.expect(std.mem.indexOf(u8, page, "two levels: 105.5 MB") == null);
    // Every note on the page is one of the three Crane builds'.
    const all = std.mem.count(u8, page, "two levels:");
    const cranes = std.mem.count(u8, page, "two levels: 143.5 MB") + std.mem.count(u8, page, "two levels: 133.5 MB") + std.mem.count(u8, page, "two levels: 123.5 MB");
    try testing.expect(all > 0);
    try testing.expectEqual(all, cranes);
}

test "a tip and its base are compared level against level, so a median that flips reads no change" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const low = 143 * mib + mib / 2;
    const high = 162 * mib + mib / 2;
    var records: std.ArrayList(journal.Record) = .empty;
    // dom.a: the same two levels on both sides; the base's median is a high
    // launch (3 low, 4 high), the tip's a low one (4 low, 3 high).
    try records.appendSlice(a, try twoLevels(a, 1, .crane_base, "base", "dom.a", 3, low, 4, high));
    try records.appendSlice(a, try twoLevels(a, 1, .crane, "tip", "dom.a", 4, low, 3, high));
    // dom.b: the base in two levels, its median the low one; the tip in the
    // high one in every launch (lane dm2's pair read such a row as a gain).
    try records.appendSlice(a, try twoLevels(a, 1, .crane_base, "base", "dom.b", 4, low, 3, high));
    try records.appendSlice(a, try twoLevels(a, 1, .crane, "tip", "dom.b", 0, low, 7, high));
    // dom.c: both in two levels, and the tip 6% higher at each.
    try records.appendSlice(a, try twoLevels(a, 1, .crane_base, "base", "dom.c", 3, 100 * mib, 4, 120 * mib));
    try records.appendSlice(a, try twoLevels(a, 1, .crane, "tip", "dom.c", 5, 106 * mib, 2, 127 * mib + mib / 5));
    // dom.d: one level on both sides, the tip 20% higher.
    for (0..7) |i| {
        try records.append(a, try timed(a, 1, .crane_base, "base", "dom.d", @intCast(i), 20, 100 * mib));
        try records.append(a, try timed(a, 1, .crane, "tip", "dom.d", @intCast(i), 20, 120 * mib));
    }
    // dom.e: the base in two levels (100 and 120 MB, its median the low
    // one), the tip in one, at neither (108 MB in every launch).
    try records.appendSlice(a, try twoLevels(a, 1, .crane_base, "base", "dom.e", 4, 100 * mib, 3, 120 * mib));
    for (0..7) |i| try records.append(a, try timed(a, 1, .crane, "tip", "dom.e", @intCast(i), 20, 108 * mib));
    const m = try build(a, records.items);
    const base_a = m.current(1, .crane_base, "dom.a").?;
    const tip_a = m.current(1, .crane, "dom.a").?;
    // The medians alone: the tip 12% under its base.
    try testing.expect(tip_a.memoryFigure().? / base_a.memoryFigure().? < 0.89);

    const bt = (try baseTip(a, &m, 1)).?;
    try testing.expectEqual(@as(usize, 5), bt.rows.len);
    // dom.a: no change at either level.
    try testing.expectApproxEqAbs(@as(f64, 1.0), bt.rows[0].steady.?, 2e-4);
    try testing.expectApproxEqAbs(@as(f64, 1.0), bt.rows[0].peak.?, 2e-4);
    try testing.expect(!bt.rows[0].outside);
    const by_level = steadyRatio(tip_a, base_a).?;
    try testing.expect(by_level.leveled());
    try testing.expectApproxEqAbs(@as(f64, 1.0), by_level.low.?, 2e-4);
    try testing.expectApproxEqAbs(@as(f64, 1.0), by_level.high.?, 2e-4);
    // dom.b: the tip's one level is the base's high one.
    try testing.expectApproxEqAbs(@as(f64, 1.0), bt.rows[1].steady.?, 2e-4);
    try testing.expect(!bt.rows[1].outside);
    const one_side = steadyRatio(m.current(1, .crane, "dom.b").?, m.current(1, .crane_base, "dom.b").?).?;
    try testing.expectEqual(@as(?f64, null), one_side.low);
    try testing.expectApproxEqAbs(@as(f64, 1.0), one_side.high.?, 2e-4);
    // ... and the other way round: the base's one level against the tip's two.
    const other_side = steadyRatio(m.current(1, .crane_base, "dom.b").?, m.current(1, .crane, "dom.b").?).?;
    try testing.expectApproxEqAbs(@as(f64, 1.0), other_side.high.?, 2e-4);
    try testing.expectEqual(@as(?f64, null), other_side.low);
    // dom.c: a change at both levels is still read, as the level ratios' geometric mean.
    try testing.expectApproxEqAbs(@as(f64, 1.06), bt.rows[2].steady.?, 1e-3);
    // dom.d: one level each: the medians' ratio, as before.
    try testing.expectApproxEqAbs(@as(f64, 1.2), bt.rows[3].steady.?, 1e-12);
    try testing.expect(bt.rows[3].outside);
    try testing.expectEqual(@as(usize, 1), bt.outside.len);
    try testing.expectEqualStrings("dom.d", bt.outside[0]);
    // dom.e: 8% over the base's low level is not 10% under its high one:
    // at neither level, the figures' ratio (the base's median is a low launch).
    const neither = steadyRatio(m.current(1, .crane, "dom.e").?, m.current(1, .crane_base, "dom.e").?).?;
    try testing.expect(!neither.leveled());
    try testing.expectApproxEqAbs(108.0 * mib / m.current(1, .crane_base, "dom.e").?.memoryFigure().?, neither.ratio, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1.08), bt.rows[4].steady.?, 1e-3);
    try testing.expectApproxEqAbs(std.math.pow(f64, 1.06 * 1.2 * 1.08, 0.2), bt.memory_ratio.?, 1e-3);

    // The page: the row is not "moved", its ratio is the levels', and it says so.
    const page = (try render(a, &m, .{})).index_html;
    const s0 = std.mem.indexOf(u8, page, "id=\"base-tip\"").?;
    const section = page[s0 .. s0 + std.mem.indexOf(u8, page[s0..], "</section>").?];
    const r0 = std.mem.indexOf(u8, section, "<code>dom.a</code>").?;
    const row = section[r0 .. r0 + std.mem.indexOf(u8, section[r0..], "</tr>").?];
    try testing.expect(std.mem.indexOf(u8, row, "moved") == null);
    try testing.expect(std.mem.indexOf(u8, row, "two levels: 143.5 MB &times;3 / 162.5 MB &times;4") != null);
    try testing.expect(std.mem.indexOf(u8, row, "two levels: 143.5 MB &times;4 / 162.5 MB &times;3") != null);
    try testing.expect(std.mem.indexOf(u8, row, "level against level") != null);
    try testing.expect(std.mem.indexOf(u8, row, ">88%<") == null);
    try testing.expect(std.mem.indexOf(u8, section, "1 workload outside") != null);

    // perf_bench's stderr summary names each row with two levels on one
    // side only, with both sides' counts: dom.b and dom.e, steady and peak.
    try testing.expectEqual(@as(?[]const u8, null), try oneSidedLine(a, bt.rows[0], .steady));
    try testing.expectEqualStrings("one-sided dom.b (steady): base 143.5 MB x4 / 162.5 MB x3, tip 162.5 MB x7, at the high level 1.000", (try oneSidedLine(a, bt.rows[1], .steady)).?);
    try testing.expectEqualStrings("one-sided dom.b (peak): base 143.5 MB x4 / 162.5 MB x3, tip 162.5 MB x7, at the high level 1.000", (try oneSidedLine(a, bt.rows[1], .peak)).?);
    try testing.expectEqual(@as(?[]const u8, null), try oneSidedLine(a, bt.rows[2], .steady));
    try testing.expectEqual(@as(?[]const u8, null), try oneSidedLine(a, bt.rows[3], .steady));
    try testing.expectEqualStrings("one-sided dom.e (steady): base 100.0 MB x4 / 120.0 MB x3, tip 108.0 MB x7, at neither level: the medians' ratio 1.079", (try oneSidedLine(a, bt.rows[4], .steady)).?);
    try testing.expectEqual(@as(?[]const u8, null), try oneSidedLine(a, bt.rows[1], .time));
    // ... and the other way round: the tip in two levels, the base in one.
    var flipped: std.ArrayList(journal.Record) = .empty;
    try flipped.appendSlice(a, try twoLevels(a, 1, .crane, "tip", "dom.b", 5, low, 2, high));
    try flipped.appendSlice(a, try twoLevels(a, 1, .crane_base, "base", "dom.b", 7, low, 0, high));
    const fm = try build(a, flipped.items);
    const fbt = (try baseTip(a, &fm, 1)).?;
    try testing.expectEqualStrings("one-sided dom.b (steady): base 143.5 MB x7, tip 143.5 MB x5 / 162.5 MB x2, at the low level 1.000", (try oneSidedLine(a, fbt.rows[0], .steady)).?);

    // Two rounds of one build: the drift control reads no drift where the
    // median flipped between the rounds.
    const earlier = try build(a, try twoLevels(a, 0, .crane, "base", "dom.a", 5, low, 2, high));
    const d = try driftBetween(a, &earlier, 0, .crane, &m, 1, .crane_base);
    try testing.expectEqual(@as(usize, 1), d.memory_n);
    try testing.expectApproxEqAbs(@as(f64, 1.0), d.memory_ratio.?, 2e-4);
    try testing.expectEqual(@as(usize, 0), d.outside);
    try testing.expect(d.within);

    // A published ratio is the published figures': Crane's progress since
    // its first round stays the medians' ratio, flipped level and all.
    var rounds: std.ArrayList(journal.Record) = .empty;
    try rounds.appendSlice(a, try twoLevels(a, 0, .crane, "r0", "dom.a", 5, low, 2, high));
    try rounds.appendSlice(a, try twoLevels(a, 1, .crane, "r1", "dom.a", 3, low, 4, high));
    const mr = try build(a, rounds.items);
    const since = try compareRounds(a, &mr, 1, .crane, 0, .crane);
    try testing.expectEqual(@as(usize, 1), since.memory_n);
    try testing.expectApproxEqAbs(mr.current(1, .crane, "dom.a").?.memoryFigure().? / mr.current(0, .crane, "dom.a").?.memoryFigure().?, since.memory_ratio.?, 1e-12);
    try testing.expect(since.memory_ratio.? > 1.12);
}

test "Ladybird joins the headline, round tables, history, memory per element and card" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try build(a, &.{
        try timed(a, 0, .crane, "c0", "dom.a", 0, 10, 50),
        try timed(a, 0, .ladybird, "2026.47.8", "dom.a", 0, 20, 100),
        try retainedRow(a, 0, .crane, "c0", element_control, 0, 1000, 1000, true, null),
        try retainedRow(a, 0, .crane, "c0", "elements.detached-div", 0, 1000, 1000 + 25_000_000, true, null),
        try retainedRow(a, 0, .ladybird, "2026.47.8", element_control, 0, 2000, 2000, false, null),
        try retainedRow(a, 0, .ladybird, "2026.47.8", "elements.detached-div", 0, 2000, 2000 + 50_000_000, false, null),
    });
    const v = try versus(a, &m, 0, .ladybird);
    try testing.expectApproxEqAbs(@as(f64, 0.5), v.time_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.5), v.memory_ratio.?, 1e-9);
    const out = try render(a, &m, .{});
    try testing.expect(std.mem.indexOf(u8, out.index_html, "Chrome, Firefox, Safari, Lightpanda and Ladybird") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "Chrome's, Firefox's, Safari's, Lightpanda's and Ladybird's.") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "<th scope=\"row\">Ladybird</th><td data-label=\"Version\">2026.47.8</td>") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "<th scope=\"col\" class=\"n\">Ladybird</th><th scope=\"col\" class=\"n\">Crane / Ladybird</th>") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "Ladybird let no page ask for a collection") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "In the engines that render - Ladybird - a node in the document also gets a layout object") != null);
    try testing.expect(out.card_png.len > 100);
}

test "headline: every browser's figures run over the one workload set every browser ran" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // Chrome ran dom.a and dom.b; Ladybird only dom.a. Over its own set Crane/Chrome
    // would be sqrt(1*4)=2; over the common set (dom.a) it is 1.
    const m = try build(a, &.{
        try timed(a, 0, .crane, "c0", "dom.a", 0, 10, 50),
        try timed(a, 0, .crane, "c0", "dom.b", 0, 40, 50),
        try timed(a, 0, .chrome, "1", "dom.a", 0, 10, 50),
        try timed(a, 0, .chrome, "1", "dom.b", 0, 10, 50),
        try timed(a, 0, .ladybird, "2026.47.8", "dom.a", 0, 20, 100),
    });
    const set = try commonWorkloads(a, &m, 0);
    try testing.expectEqual(@as(usize, 1), set.len);
    const v = try compareOver(a, &m, 0, .crane, .chrome, set);
    try testing.expectEqual(@as(usize, 1), v.time_n);
    try testing.expectApproxEqAbs(@as(f64, 1.0), v.time_ratio.?, 1e-9);
    const out = try render(a, &m, .{});
    try testing.expect(std.mem.indexOf(u8, out.index_html, "the 1 workloads every browser ran") != null);
    try testing.expect(std.mem.indexOf(u8, out.index_html, "Crane is the release build, ReleaseSafe") != null);
    // The card carries the set's size too (card.zig `common`).
    const common_card = try card.render(a, .{ .round = 0, .common = set.len });
    const other_card = try card.render(a, .{ .round = 0, .common = set.len + 40 });
    try testing.expect(!std.mem.eql(u8, common_card, other_card));
}

/// `timed`, with the instructions its marks counted and its process count.
fn timedCounted(arena: Allocator, round: u32, name: EngineName, version: []const u8, workload: []const u8, run: u32, sample: f64, footprint: u64, instructions: ?u64, processes: u32) !journal.Record {
    var r = try timed(arena, round, name, version, workload, run, sample, footprint);
    r.instructions = instructions;
    r.memory.?.processes = processes;
    return r;
}

test "instructions per operation, and each figure's range over its runs: a row whose runs spread over 10% is noisy" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // `timed` makes two samples of 1,000 operations: 2,000 operations a run.
    var records = [_]journal.Record{
        try timedCounted(a, 0, .chrome, "160", "dom.a", 0, 10, 400, 1_000_000, 9),
        try timedCounted(a, 0, .chrome, "160", "dom.a", 1, 12, 420, 1_100_000, 9),
        try timedCounted(a, 0, .chrome, "160", "dom.a", 2, 11, 410, 1_300_000, 11),
        try timedCounted(a, 0, .crane, "abc", "dom.a", 0, 20, 100, 2_000_000, 1),
        try timedCounted(a, 0, .crane, "abc", "dom.a", 1, 20, 100, 2_000_000, 1),
        try timedCounted(a, 0, .crane, "abc", "dom.a", 2, 20, 101, 2_010_000, 1),
        try timedCounted(a, 0, .crane, "abc", "dom.b", 0, 20, 100, null, 1),
    };
    records[1].memory.?.footprint_peak = 500;
    const m = try build(a, &records);
    const ch = m.current(0, .chrome, "dom.a").?;
    try testing.expectApproxEqAbs(@as(f64, 550), ch.instructionFigure().?, 1e-9);
    try testing.expectEqual(@as(?u32, 9), ch.processes);
    const ri = rangeOf(ch, .instructions).?;
    try testing.expectApproxEqAbs(@as(f64, 500), ri.lo, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 650), ri.hi, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 550), ri.median, 1e-9);
    try testing.expect(ri.noisy());
    // Time per operation (us): 10, 12 and 11 ms over 1,000 operations a sample.
    const rt = rangeOf(ch, .time).?;
    try testing.expectApproxEqAbs(@as(f64, 10), rt.lo, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 12), rt.hi, 1e-9);
    try testing.expect(rt.noisy()); // 2 / 11 = .18
    const rs = rangeOf(ch, .steady).?;
    try testing.expectApproxEqAbs(@as(f64, 400), rs.lo, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 420), rs.hi, 1e-9);
    try testing.expect(!rs.noisy()); // 20 / 410 = .049
    try testing.expectApproxEqAbs(@as(f64, 500), rangeOf(ch, .peak).?.hi, 1e-9);
    const cr = m.current(0, .crane, "dom.a").?;
    try testing.expectApproxEqAbs(@as(f64, 1000), cr.instructionFigure().?, 1e-9);
    try testing.expect(!rangeOf(cr, .instructions).?.noisy());
    try testing.expectEqual(@as(?u32, 1), cr.processes);
    // No instructions counted: no figure and no range.
    const nb = m.current(0, .crane, "dom.b").?;
    try testing.expectEqual(@as(?f64, null), nb.instructionFigure());
    try testing.expectEqual(@as(?Range, null), rangeOf(nb, .instructions));
}

test "round 14's note says what the two query rows' memory was: the collector's phase, not a regression" {
    const note = roundNote(14).?;
    try testing.expect(std.mem.indexOf(u8, note, "under investigation") == null);
    try testing.expect(std.mem.indexOf(u8, note, "A regression") == null);
    try testing.expect(std.mem.indexOf(u8, note, "dom.query-selector-all") != null);
    try testing.expect(std.mem.indexOf(u8, note, "not a regression") != null);
    try testing.expect(std.mem.indexOf(u8, note, "scavenge") != null);
}
