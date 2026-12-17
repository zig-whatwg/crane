//! `perf_bench shadow`: one lane pair read both ways in the shadow week
//! (lane linperf1; the user's approval of 2026-12-10 8:26 PM ET of lane
//! icount1's proposal). Every lane pair runs on macos-2 as before AND as a
//! Linux instruction job (`perf_bench window --verdict=instructions`); this
//! compares the two verdicts row by row and writes the one line held-files.md
//! gets per pair. main switches lane cost checks to Linux when ten pairs or
//! more show no disagreement that a macOS-only cause or a two-level row does
//! not explain.
//!
//!   perf_bench shadow --mac=<pair out> --linux=<pair out> [--bar=1.03]
//!
//! What is compared, and how:
//!   - instructions, like for like: a row over the bar (its default pass by
//!     the verdict rule, levels and the near-bar second read included) on one
//!     side only is a DISAGREEMENT - unless either side read it on two levels
//!     (rule (a)'s rows: the engine's own nondeterminism, which a median of
//!     seven reads by chance on either host), which EXPLAINS it;
//!   - time: Linux judges none. A Mac time row over the bar whose
//!     instructions the Mac reads within it is a METHOD GAP - listed, every
//!     one, for main and the user, never counted as a disagreement (the
//!     integrator, [ruling linperf1-1] point 5); the daily full run on macos-2
//!     stays the net under it;
//!   - memory: not compared - memory verdicts stay on the Macs until the
//!     Linux memory pass is calibrated.
//! Exit 0: no disagreement; 1: a disagreement; 2: an input is missing.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const journal = @import("journal.zig");
const cost = @import("cost.zig");

const Measure = cost.Measure;

/// How one side read a row.
pub const Side = struct {
    ratio: f64,
    over: bool,
    two_level: bool,
};

pub const Kind = enum {
    /// Both sides read the row over the bar.
    agree_over,
    /// Over on one side only, and a two-level row on either side.
    explained_two_level,
    /// Over on one side only, unexplained.
    disagree,
    /// A Mac time row over the bar with the Mac's instructions within it.
    method_gap,
};

/// A row worth a line: every row over the bar on either side.
pub const Finding = struct {
    workload: []const u8,
    measure: Measure,
    kind: Kind,
    mac: ?Side,
    linux: ?Side,
};

pub const Result = struct {
    /// Instruction rows both sides read.
    compared: usize = 0,
    findings: []const Finding = &.{},

    pub fn count(r: Result, k: Kind) usize {
        var n: usize = 0;
        for (r.findings) |f| if (f.kind == k) {
            n += 1;
        };
        return n;
    }

    pub fn agrees(r: Result) bool {
        return r.count(.disagree) == 0;
    }
};

/// The pair read both ways: each side's default pass and its near-bar second
/// read, where one ran.
pub const Pair = struct {
    default: *const cost.Pass,
    second: ?*const cost.Pass = null,
};

/// Whether a reading's row is two-level in itself: a side with launches on
/// both levels (rule (a)'s rows - the engine's own nondeterminism).
fn bimodal(r: cost.Reading) bool {
    const l = r.levels orelse return false;
    return (l.tip_low > 0 and l.tip_high > 0) or (l.base_low > 0 and l.base_high > 0);
}

/// How `pair` reads `row`'s `m`: over by the verdict rule and not cleared by
/// its own second read.
fn sideOf(arena: Allocator, pair: Pair, row: *const cost.Row, m: Measure, r: cost.Reading, bar: f64) !Side {
    var over = cost.speedVerdictOf(r, bar) == .over;
    if (over) if (try cost.secondOf(arena, .{ .bar = bar, .second = pair.second }, row, m, r)) |outcome| switch (outcome) {
        .cleared => over = false,
        .confirmed, .no_read => {},
    };
    return .{ .ratio = r.ratio, .over = over, .two_level = bimodal(r) };
}

pub fn compare(arena: Allocator, mac: Pair, linux: Pair, bar: f64) !Result {
    var findings: std.ArrayList(Finding) = .empty;
    var compared: usize = 0;
    for (mac.default.rows) |*mrow| {
        const lrow = linux.default.row(mrow.workload) orelse continue;
        var mac_instr: ?Side = null;
        var linux_instr: ?Side = null;
        if (try cost.reading(arena, mrow, .instructions)) |mr| if (try cost.reading(arena, lrow, .instructions)) |lr| {
            compared += 1;
            const ms = try sideOf(arena, mac, mrow, .instructions, mr, bar);
            const ls = try sideOf(arena, linux, lrow, .instructions, lr, bar);
            mac_instr = ms;
            linux_instr = ls;
            if (ms.over or ls.over) try findings.append(arena, .{
                .workload = mrow.workload,
                .measure = .instructions,
                .kind = if (ms.over and ls.over) .agree_over else if (ms.two_level or ls.two_level) .explained_two_level else .disagree,
                .mac = ms,
                .linux = ls,
            });
        };
        // Time: the Mac's alone (Linux judges none).
        if (try cost.reading(arena, mrow, .time)) |mt| {
            const ms = try sideOf(arena, mac, mrow, .time, mt, bar);
            const instr_over = if (mac_instr) |x| x.over else false;
            if (ms.over and !instr_over) try findings.append(arena, .{ .workload = mrow.workload, .measure = .time, .kind = .method_gap, .mac = ms, .linux = linux_instr });
        }
    }
    return .{ .compared = compared, .findings = findings.items };
}

fn writeSide(w: *Io.Writer, label: []const u8, side: ?Side) !void {
    const s = side orelse return w.print("{s} none", .{label});
    try w.print("{s} {d:.3} {s}", .{ label, s.ratio, if (s.over) "OVER" else "within" });
    if (s.two_level) try w.writeAll(" (two levels)");
}

/// The pair's report, its last line the one held-files.md gets
/// ("SHADOW: ...").
pub fn write(w: *Io.Writer, r: Result, tip: []const u8, base: []const u8) !void {
    try w.print("perf_bench shadow: tip {s} against base {s}, read on a Mac (time and instructions) and on Linux (instructions)\n", .{ tip, base });
    for (r.findings) |f| {
        switch (f.kind) {
            .agree_over => try w.print("  AGREE {s} {t}: ", .{ f.workload, f.measure }),
            .disagree => try w.print("  DISAGREE {s} {t}: ", .{ f.workload, f.measure }),
            .explained_two_level => try w.print("  EXPLAINED {s} {t} (a two-level row): ", .{ f.workload, f.measure }),
            .method_gap => {
                try w.print("  METHOD GAP {s} time: Mac {d:.3} OVER (instructions ", .{ f.workload, f.mac.?.ratio });
                const lin_over = if (f.linux) |l| l.over else false;
                try w.writeAll(if (lin_over) "within on the Mac, OVER on Linux)\n" else "within on both sides)\n");
                continue;
            },
        }
        try writeSide(w, "Mac", f.mac);
        try w.writeAll(", ");
        try writeSide(w, "Linux", f.linux);
        try w.writeByte('\n');
    }
    const d = r.count(.disagree);
    const g = r.count(.method_gap);
    try w.print("SHADOW: tip {s} base {s}: {s} - {d} instruction rows compared, {d} over on both sides, {d} disagreement{s}, {d} explained by two levels; {d} method-gap time row{s}\n", .{
        tip,                     base,                          if (r.agrees()) "agree" else "DISAGREE",
        r.compared,              r.count(.agree_over),          d,
        if (d == 1) "" else "s", r.count(.explained_two_level), g,
        if (g == 1) "" else "s",
    });
}

// ---------------------------------------------------------------------------

const testing = std.testing;
const mib = 1024 * 1024;

fn record(a: Allocator, name: journal.EngineName, version: []const u8, workload: []const u8, run: u32, ms: f64, instructions: u64) !journal.Record {
    return .{
        .format = journal.format_name,
        .round = 0,
        .time = "2026-12-11T10:00:00Z",
        .host = .{ .name = "h", .os = "x", .arch = "x", .cpu = "c", .cores = 8, .memory_bytes = 1 },
        .engine = .{ .name = name, .version = version, .build = "release", .commit = version, .optimize = "o", .v8 = "v8", .binary = "/b/crane", .binary_sha256 = "abababababababababababababababababababababababababababababababab", .flags = &.{} },
        .page = "workloads/a.html",
        .workload = workload,
        .kind = .timed,
        .run = run,
        .status = .ok,
        .ops = 100,
        .wall_ms = try a.dupe(f64, &.{ ms, ms, ms }),
        .cpu_ms = ms * 3,
        .instructions = instructions,
        .memory = .{ .footprint_start = 100 * mib, .footprint_end = 100 * mib, .footprint_peak = 110 * mib, .resident_end = 100 * mib, .processes = 1, .footprint_settled = 100 * mib },
    };
}

/// One row of a pass: the tip's and the base's seven launches, each a time
/// and an instruction count (M); `tip_high` of the tip's launches and
/// `base_high` of the base's read 15% higher (a two-level row).
const RowSpec = struct {
    workload: []const u8,
    tip_ms: f64 = 10,
    base_ms: f64 = 10,
    tip_m: f64 = 100,
    base_m: f64 = 100,
    tip_high: usize = 0,
    base_high: usize = 0,
};

fn passOf(a: Allocator, rows: []const RowSpec) !cost.Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    for (rows) |row| for (0..7) |i| {
        const run: u32 = @intCast(i);
        const j = @as(f64, @floatFromInt(i)) * 0.0001;
        const tip_lift: f64 = if (i < row.tip_high) 1.15 else 1.0;
        const base_lift: f64 = if (i < row.base_high) 1.15 else 1.0;
        try records.append(a, try record(a, .crane, "tip1", row.workload, run, row.tip_ms * (1 + j), @intFromFloat(row.tip_m * 1e6 * tip_lift * (1 + j))));
        try records.append(a, try record(a, .crane_base, "base1", row.workload, run, row.base_ms * (1 + j), @intFromFloat(row.base_m * 1e6 * base_lift * (1 + j))));
    };
    return cost.passOf(a, records.items);
}

test "the shadow pair: an instruction row over on both sides agrees; over on one side only disagrees; a two-level row explains it; a Mac time row is a method gap" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const mac = try passOf(a, &.{
        .{ .workload = "dom.both", .tip_m = 110 },
        .{ .workload = "dom.mac-only", .tip_m = 108 },
        .{ .workload = "dom.even" },
        .{ .workload = "dom.slow", .tip_ms = 12 },
        .{ .workload = "dom.levels", .tip_m = 115 },
    });
    const linux = try passOf(a, &.{
        .{ .workload = "dom.both", .tip_m = 111 },
        .{ .workload = "dom.mac-only" },
        .{ .workload = "dom.even" },
        .{ .workload = "dom.slow", .tip_ms = 15 },
        .{ .workload = "dom.levels", .tip_high = 4, .base_high = 3 },
    });
    const r = try compare(a, .{ .default = &mac }, .{ .default = &linux }, cost.default_bar);
    try testing.expectEqual(@as(usize, 5), r.compared);
    try testing.expectEqual(@as(usize, 1), r.count(.agree_over));
    try testing.expectEqual(@as(usize, 1), r.count(.disagree));
    try testing.expectEqual(@as(usize, 1), r.count(.explained_two_level));
    try testing.expectEqual(@as(usize, 1), r.count(.method_gap));
    try testing.expect(!r.agrees());
    for (r.findings) |f| switch (f.kind) {
        .disagree => {
            try testing.expectEqualStrings("dom.mac-only", f.workload);
            try testing.expect(f.mac.?.over);
            try testing.expect(!f.linux.?.over);
        },
        .method_gap => {
            try testing.expectEqualStrings("dom.slow", f.workload);
            try testing.expectEqual(Measure.time, f.measure);
        },
        .explained_two_level => try testing.expectEqualStrings("dom.levels", f.workload),
        .agree_over => try testing.expectEqualStrings("dom.both", f.workload),
    };
    var out: Io.Writer.Allocating = .init(a);
    try write(&out.writer, r, "aaaaaaaaaa", "bbbbbbbbbb");
    const text = out.written();
    try testing.expect(std.mem.indexOf(u8, text, "  DISAGREE dom.mac-only instructions: Mac 1.080 OVER, Linux 1.000 within\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  METHOD GAP dom.slow time: Mac 1.200 OVER (instructions within on both sides)\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  EXPLAINED dom.levels instructions") != null);
    try testing.expect(std.mem.endsWith(u8, text, "SHADOW: tip aaaaaaaaaa base bbbbbbbbbb: DISAGREE - 5 instruction rows compared, 1 over on both sides, 1 disagreement, 1 explained by two levels; 1 method-gap time row\n"));
}

test "the shadow pair: no row over anywhere agrees; a row cleared by the Mac's second read is not over there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const mac = try passOf(a, &.{ .{ .workload = "dom.a", .tip_m = 104 }, .{ .workload = "dom.b" } });
    const mac_second = try passOf(a, &.{.{ .workload = "dom.a" }});
    const linux = try passOf(a, &.{ .{ .workload = "dom.a" }, .{ .workload = "dom.b" } });
    const r = try compare(a, .{ .default = &mac, .second = &mac_second }, .{ .default = &linux }, cost.default_bar);
    try testing.expect(r.agrees());
    try testing.expectEqual(@as(usize, 2), r.compared);
    try testing.expectEqual(@as(usize, 0), r.findings.len);
    var out: Io.Writer.Allocating = .init(a);
    try write(&out.writer, r, "aaaaaaaaaa", "bbbbbbbbbb");
    try testing.expect(std.mem.endsWith(u8, out.written(), "SHADOW: tip aaaaaaaaaa base bbbbbbbbbb: agree - 2 instruction rows compared, 0 over on both sides, 0 disagreements, 0 explained by two levels; 0 method-gap time rows\n"));
}

/// One row of a pass from the launches' instruction counts as read (tip's, base's).
fn passOfLaunches(a: Allocator, workload: []const u8, tip: []const u64, base: []const u64) !cost.Pass {
    var records: std.ArrayList(journal.Record) = .empty;
    for (tip, 0..) |m, i| try records.append(a, try record(a, .crane, "tip1", workload, @intCast(i), 10, m));
    for (base, 0..) |m, i| try records.append(a, try record(a, .crane_base, "base1", workload, @intCast(i), 10, m));
    return cost.passOf(a, records.items);
}

// Lane oom418's pair 891c06e99 against 83955295f6 (2026-12-13), style.computed-read-form: the Mac's adaptive pass
// ran it three launches, read it unclear and ran four more (default/more/journal.jsonl); its launches then fall on
// three levels (tip ~1.65 and ~1.69 G, base ~1.57, ~1.65 and ~1.69 G) and overlap. shadow-pair.sh copied only
// default/journal.jsonl, so this tool saw the first three launches (every tip launch above every base launch: OVER)
// and reported a disagreement against Linux's flat 1.000 that the Mac's own verdict did not share.
const oom418_mac_tip = [_]u64{ 1649729987, 1686769553, 1687989548, 1636773339, 1687296537, 1653020001, 1684788435 };
const oom418_mac_base = [_]u64{ 1570435446, 1573142849, 1573269689, 1653073930, 1686295238, 1569733485, 1649477313 };
const oom418_linux_tip = [_]u64{ 1615032706, 1614657120, 1618571115, 1614889789, 1673222116, 1624291252, 1748860948 };
const oom418_linux_base = [_]u64{ 1616202087, 1614179307, 1614911115, 1619426696, 1614782862, 1697024879, 1620656623 };

test "the shadow pair: a Mac row on three levels reads within on all its launches; only its first three launches disagree" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const w = "style.computed-read-form";
    const linux = try passOfLaunches(a, w, &oom418_linux_tip, &oom418_linux_base);
    // Every launch: the Mac pair's own reading - ratio 1.071 by the medians, the launches overlap: within.
    const all = try passOfLaunches(a, w, &oom418_mac_tip, &oom418_mac_base);
    const r = try compare(a, .{ .default = &all }, .{ .default = &linux }, cost.default_bar);
    try testing.expectEqual(@as(usize, 1), r.compared);
    try testing.expectEqual(@as(usize, 0), r.findings.len);
    try testing.expect(r.agrees());
    // The first three launches alone (a journal without its more/ extension): over on the Mac, flat on Linux.
    const first3 = try passOfLaunches(a, w, oom418_mac_tip[0..3], oom418_mac_base[0..3]);
    const cut = try compare(a, .{ .default = &first3 }, .{ .default = &linux }, cost.default_bar);
    try testing.expectEqual(@as(usize, 1), cut.count(.disagree));
    try testing.expect(!cut.agrees());
}
