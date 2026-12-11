//! /performance/ on Linux: the published series from round 14L on
//! (docs/performance.md, "The Linux series"; the user's approval of
//! 2026-12-10 8:26 PM ET of lane icount1's proposal). Every engine is timed
//! on one Linux server, and the page reads:
//!
//!   - instructions first, for every engine: the user-space instructions the
//!     engine's whole process set retired between a workload's marks (each
//!     launch counted from before its fork, perf_event_linux.zig), which carry
//!     between hosts and under load where time does not (lesson
//!     testing-instruction-counts-carry-between-hosts-time-does-not.md);
//!   - time, the Linux wall clock, beside them;
//!   - memory, the steady footprint and the peak, read the same way for every
//!     engine (RssAnon + VmSwap of each process of its set);
//!   - each browser's geometric means as the headline, every per-row ratio
//!     with the browser's own run range, and a row whose browser runs spread
//!     over 10% marked noisy - a browser's tail is its own engine's;
//!   - a fairness line (what each count includes, each engine's processes)
//!     and a host line;
//!   - the progress: Crane over time, rounds 0-14 of the archived macOS
//!     series (wall time) chained at round 14L into the Linux series
//!     (instructions), with the change of method marked; the Linux points on a
//!     date scale; the tables over the last seven days and every Sunday
//!     before them;
//!   - the run's own Crane A/A where a round has one (round 14L: a byte copy of
//!     the measured console), or the day before's console where a daily round
//!     times it as its control;
//!   - Safari's weekly section: measured on a Mac beside Crane's macOS console,
//!     its ratios only, never set beside the Linux rows.
//!
//! The archived macOS series keeps its own page (`renderArchive`: the page
//! report.zig writes, under macos/).

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const html = @import("site_html");
const journal = @import("journal.zig");
const stats = @import("stats.zig");
const report = @import("report.zig");
const chart = @import("chart.zig");
const card = @import("card.zig");

const W = *Io.Writer;
const EngineName = journal.EngineName;
const Model = report.Model;
const Cell = report.Cell;

/// The browsers of the Linux series: Safari runs on macOS only, in its own
/// weekly section.
pub const linux_browsers = [_]EngineName{ .chrome, .firefox, .lightpanda, .ladybird };

/// A Linux round's label: "14L".
pub fn label(arena: Allocator, round: u32) ![]const u8 {
    return std.fmt.allocPrint(arena, "{d}L", .{round});
}

/// A round's note: written by hand for round 14L (`linux_round_notes`), by
/// the daily job for each daily round (the first-parent merges between its
/// main and the one before: its NOTE.txt beside the journal).
pub const Note = struct { round: u32, note: []const u8 };

pub const linux_round_notes = [_]Note{
    .{ .round = 14, .note = "" },
};

/// The note of `round`: a hand-written one first, else the daily job's.
pub fn noteOf(round: u32, generated: []const Note) ?[]const u8 {
    _ = round;
    _ = generated;
    return null;
}

pub const Inputs = struct {
    /// The Linux series: round 14L on.
    linux: *const Model,
    /// The archived macOS series (rounds 0-14), for the chained progress.
    archive: ?*const Model = null,
    /// Safari's weekly windows.
    safari: ?*const Model = null,
    /// The daily rounds' generated notes.
    notes: []const Note = &.{},
    /// Where the archive's page is, from this page.
    archive_href: []const u8 = "macos/",
};

/// The headline for one browser: Crane's instructions, time, steady memory
/// and peak as geometric means over the workloads every browser ran.
pub fn headline(arena: Allocator, m: *const Model, round: u32, browser: EngineName) !report.Versus {
    _ = arena;
    _ = m;
    _ = round;
    return .{ .browser = browser };
}

/// One point of the chained progress.
pub const ChainPoint = struct {
    /// "Round 3" or "Round 14L".
    label: []const u8,
    short: []const u8,
    round: u32,
    linux: bool,
    date: []const u8,
    commit: []const u8,
    /// Crane's work as a share of round 0's: wall time through round 14,
    /// then round 14's value carried by the Linux rounds' instructions over
    /// round 14L's.
    work: ?f64,
    /// The same for the steady footprint.
    memory: ?f64,
};

/// The archive's rounds, then the Linux rounds chained at the first of them.
pub fn chained(arena: Allocator, archive: *const Model, linux: *const Model) ![]const ChainPoint {
    _ = arena;
    _ = archive;
    _ = linux;
    return &.{};
}

/// A Linux point on the tables: its round and its date.
pub const Dated = struct { round: u32, date: []const u8 };

/// Whether an ISO date is a Sunday.
pub fn isSunday(date: []const u8) bool {
    _ = date;
    return false;
}

/// The rounds the tables show (the integrator, 2026-12-10, [ruling
/// linperf1-1]): the first (the series' start), every round of the last
/// seven days up to the latest, and every Sunday's before them. In order.
pub fn tableRounds(arena: Allocator, points: []const Dated) ![]const u32 {
    _ = arena;
    _ = points;
    return &.{};
}

/// A round's own Crane against Crane: `crane_control` beside `crane` in one
/// window - a byte copy of the measured console (the run's own A/A, round
/// 14L) or the console of the day before (a daily round's control).
pub const SelfCheck = struct {
    /// True when the control is the same bytes as Crane (an A/A).
    same_binary: bool,
    control_version: []const u8,
    /// The control over Crane, geometric means over the headline's workloads.
    versus: report.Versus,
    /// The headline workloads whose instruction ratio is furthest from 1, and it.
    worst_workload: []const u8 = "",
    worst_instr: ?f64 = null,
};

pub fn selfCheck(arena: Allocator, m: *const Model, round: u32) !?SelfCheck {
    _ = arena;
    _ = m;
    _ = round;
    return null;
}

/// Safari's weekly window: Crane's macOS console against Safari on a Mac.
pub const SafariWeek = struct {
    date: []const u8,
    os: []const u8,
    cpu: []const u8,
    cores: u32,
    safari: []const u8,
    crane: []const u8,
    versus: report.Versus,
};

/// The latest Safari window of `m`; null when it has none.
pub fn safariWeek(arena: Allocator, m: *const Model) !?SafariWeek {
    _ = arena;
    _ = m;
    return null;
}

/// The Linux page and its card.
pub fn render(arena: Allocator, in: Inputs, o: report.Options) !report.Output {
    _ = arena;
    _ = in;
    _ = o;
    return .{ .index_html = "", .card_png = "" };
}

/// The archived macOS series' page (macos/index.html): report.zig's page of
/// rounds 0-14, under a banner that names it the archive and links back.
pub fn renderArchive(arena: Allocator, archive: *const Model, o: report.Options) !report.Output {
    _ = arena;
    _ = archive;
    _ = o;
    return .{ .index_html = "", .card_png = "" };
}

// ---------------------------------------------------------------------------

const testing = std.testing;

const linux_host: journal.Host = .{ .name = "srvq", .os = "Ubuntu 26.04.1 LTS (Linux 7.0.0-44-generic)", .arch = "x86_64", .cpu = "AMD RYZEN AI MAX+ 395 w/ Radeon 8060S", .cores = 32, .memory_bytes = 131736465408 };
const mac_host: journal.Host = .{ .name = "mac", .os = "macOS 26.1 (25B78)", .arch = "aarch64", .cpu = "Apple M4 Pro", .cores = 14, .memory_bytes = 68719476736 };
const sha_a = "abababababababababababababababababababababababababababababababab";
const sha_b = "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd";

fn engine(name: EngineName, version: []const u8, sha: []const u8) journal.Engine {
    const crane = name.isCrane();
    return .{
        .name = name,
        .version = version,
        .build = if (crane) "release: -Dwpt-runner-release -Dcpu=baseline" else "stable",
        .commit = if (crane) version else null,
        .optimize = if (crane) "root ReleaseSafe" else null,
        .target_cpu = if (crane) "x86_64" else null,
        .v8 = if (crane) "15.7.112.43 static" else null,
        .binary = "/b/x",
        .binary_sha256 = sha,
        .flags = if (name == .chrome) &.{ "--headless=new", "--no-sandbox" } else &.{},
    };
}

const Row = struct {
    round: u32,
    name: EngineName,
    version: []const u8 = "v",
    sha: []const u8 = sha_a,
    workload: []const u8 = "dom.a",
    run: u32 = 0,
    ms: f64 = 10,
    instr: ?u64 = 1_000_000,
    steady: u64 = 100,
    peak: u64 = 120,
    processes: u32 = 1,
    time: []const u8 = "2026-12-10T18:00:00Z",
    host: journal.Host = linux_host,
};

fn rec(a: Allocator, r: Row) !journal.Record {
    return .{
        .format = journal.format_name,
        .round = r.round,
        .time = r.time,
        .host = r.host,
        .engine = engine(r.name, r.version, r.sha),
        .page = "workloads/x.html",
        .workload = r.workload,
        .kind = .timed,
        .run = r.run,
        .status = .ok,
        .ops = 1000,
        .wall_ms = try a.dupe(f64, &.{ r.ms, r.ms }),
        .cpu_ms = r.ms,
        .instructions = r.instr,
        .memory = .{ .footprint_start = r.steady, .footprint_end = r.steady, .footprint_peak = r.peak, .resident_end = 0, .processes = r.processes, .footprint_settled = r.steady },
    };
}

/// Round 14L: Crane 9e612343f15, its byte copy as the control, Chrome and
/// Firefox; two workloads, three runs each.
fn round14L(a: Allocator) ![]journal.Record {
    var out: std.ArrayList(journal.Record) = .empty;
    for ([_][]const u8{ "dom.a", "dom.b" }) |w| for (0..3) |i| {
        const run: u32 = @intCast(i);
        try out.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .workload = w, .run = run, .ms = 20, .instr = 4_000_000, .steady = 50, .peak = 60 }));
        try out.append(a, try rec(a, .{ .round = 14, .name = .crane_control, .version = "9e612343f15", .workload = w, .run = run, .ms = 20, .instr = 4_040_000, .steady = 50, .peak = 60 }));
        // Chrome's instructions spread 20% on dom.b: noisy there.
        const chrome_instr: u64 = if (std.mem.eql(u8, w, "dom.b")) 1_800_000 + 200_000 * @as(u64, run) else 2_000_000;
        try out.append(a, try rec(a, .{ .round = 14, .name = .chrome, .version = "160.0.8195.19", .workload = w, .run = run, .ms = 10, .instr = chrome_instr, .steady = 500, .peak = 700, .processes = 9 }));
        try out.append(a, try rec(a, .{ .round = 14, .name = .firefox, .version = "162.0", .workload = w, .run = run, .ms = 8, .instr = 1_000_000, .steady = 1000, .peak = 1200, .processes = 7 }));
    };
    return out.items;
}

test "a Linux round's label" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqualStrings("14L", try label(arena.allocator(), 14));
}

test "the Linux headline: Crane's instructions first, then time, steady memory and peak, each a geometric mean over the workloads every browser ran" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try report.build(a, try round14L(a));
    const chrome = try headline(a, &m, 14, .chrome);
    // dom.a 4.0/2.0 = 2, dom.b 4.0/2.0 (Chrome's median run) = 2.
    try testing.expectApproxEqAbs(@as(f64, 2.0), chrome.instr_ratio.?, 1e-9);
    try testing.expectEqual(@as(usize, 2), chrome.instr_n);
    try testing.expectApproxEqAbs(@as(f64, 2.0), chrome.time_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.1), chrome.memory_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 60.0 / 700.0), chrome.peak_ratio.?, 1e-9);
    try testing.expectEqualStrings("160.0.8195.19", chrome.version.?);
    const firefox = try headline(a, &m, 14, .firefox);
    try testing.expectApproxEqAbs(@as(f64, 4.0), firefox.instr_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 2.5), firefox.time_ratio.?, 1e-9);
    // No Safari on Linux.
    const safari = try headline(a, &m, 14, .safari);
    try testing.expectEqual(@as(?f64, null), safari.instr_ratio);
    try testing.expectEqual(@as(usize, 0), safari.instr_n);
}

test "a Linux round's note: round 14L's is written by hand; a daily round's is the daily job's" {
    const generated = [_]Note{.{ .round = 15, .note = "Merges: a, b." }};
    const n14 = noteOf(14, &generated).?;
    try testing.expect(std.mem.indexOf(u8, n14, "9e612343f") != null);
    try testing.expectEqualStrings("Merges: a, b.", noteOf(15, &generated).?);
    try testing.expectEqual(@as(?[]const u8, null), noteOf(16, &generated));
}

test "the tables' rounds: the series' first, the last seven days, and every Sunday before them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expect(isSunday("2026-12-13"));
    try testing.expect(isSunday("2026-12-20"));
    try testing.expect(!isSunday("2026-12-10"));
    try testing.expect(!isSunday("not a date"));
    // 14L on Thursday 2026-12-10, then one round a day to 35L on Thursday 2026-12-31.
    var points: std.ArrayList(Dated) = .empty;
    for (14..36) |r| try points.append(a, .{ .round = @intCast(r), .date = try std.fmt.allocPrint(a, "2026-12-{d:0>2}", .{r - 4}) });
    const shown = try tableRounds(a, points.items);
    try testing.expectEqualSlices(u32, &.{ 14, 17, 24, 29, 30, 31, 32, 33, 34, 35 }, shown);
    // A short series: everything.
    const short = try tableRounds(a, points.items[0..3]);
    try testing.expectEqualSlices(u32, &.{ 14, 15, 16 }, short);
}

test "the chained progress: the archive's rounds against round 0 in time, then the Linux rounds carried from round 14's value by their instructions over round 14L's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var mac: std.ArrayList(journal.Record) = .empty;
    // Round 0: 100 ms, 400 B; round 14: 40 ms, 200 B (one workload).
    try mac.append(a, try rec(a, .{ .round = 0, .name = .crane, .version = "9b0f1b1f382", .ms = 100, .steady = 400, .host = mac_host, .time = "2026-11-05T18:00:00Z" }));
    try mac.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .ms = 40, .steady = 200, .host = mac_host, .time = "2026-12-10T17:00:00Z" }));
    var lin: std.ArrayList(journal.Record) = .empty;
    // 14L: 4 M instructions, 50 B; 15L: 3 M (0.75), 55 B (1.1).
    try lin.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .instr = 4_000_000, .steady = 50 }));
    try lin.append(a, try rec(a, .{ .round = 15, .name = .crane, .version = "aaaaaaaaaaa", .instr = 3_000_000, .steady = 55, .time = "2026-12-11T09:00:00Z" }));
    const archive = try report.build(a, mac.items);
    const linux = try report.build(a, lin.items);
    const pts = try chained(a, &archive, &linux);
    try testing.expectEqual(@as(usize, 4), pts.len);
    try testing.expectEqualStrings("Round 0", pts[0].label);
    try testing.expect(!pts[0].linux);
    try testing.expectApproxEqAbs(@as(f64, 1.0), pts[0].work.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.4), pts[1].work.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.5), pts[1].memory.?, 1e-9);
    try testing.expectEqualStrings("Round 14L", pts[2].label);
    try testing.expectEqualStrings("14L", pts[2].short);
    try testing.expect(pts[2].linux);
    try testing.expectApproxEqAbs(@as(f64, 0.4), pts[2].work.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.5), pts[2].memory.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.3), pts[3].work.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.55), pts[3].memory.?, 1e-9);
    try testing.expectEqualStrings("2026-12-11", pts[3].date);
    try testing.expectEqualStrings("aaaaaaaaaaa", pts[3].commit);
}

test "the run's own Crane A/A: a byte copy of the measured console, its ratios to Crane and its furthest row" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const m = try report.build(a, try round14L(a));
    const sc = (try selfCheck(a, &m, 14)).?;
    try testing.expect(sc.same_binary);
    try testing.expectEqualStrings("9e612343f15", sc.control_version);
    try testing.expectApproxEqAbs(@as(f64, 1.01), sc.versus.instr_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1.0), sc.versus.time_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1.01), sc.worst_instr.?, 1e-9);
    // A daily round's control: another binary.
    var day: std.ArrayList(journal.Record) = .empty;
    try day.append(a, try rec(a, .{ .round = 15, .name = .crane, .version = "aaaaaaaaaaa", .instr = 3_000_000 }));
    try day.append(a, try rec(a, .{ .round = 15, .name = .crane_control, .version = "9e612343f15", .sha = sha_b, .instr = 4_000_000 }));
    const dm = try report.build(a, day.items);
    const ds = (try selfCheck(a, &dm, 15)).?;
    try testing.expect(!ds.same_binary);
    try testing.expectApproxEqAbs(@as(f64, 4.0 / 3.0), ds.versus.instr_ratio.?, 1e-9);
    // No control: none.
    var none: std.ArrayList(journal.Record) = .empty;
    try none.append(a, try rec(a, .{ .round = 15, .name = .crane }));
    const nm = try report.build(a, none.items);
    try testing.expectEqual(@as(?SelfCheck, null), try selfCheck(a, &nm, 15));
}

test "Safari's week: its date, the Mac, Safari's version, Crane's commit and Crane's ratios to Safari" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var recs: std.ArrayList(journal.Record) = .empty;
    for (0..3) |i| {
        const run: u32 = @intCast(i);
        try recs.append(a, try rec(a, .{ .round = 1, .name = .crane, .version = "bbbbbbbbbbb", .run = run, .ms = 30, .instr = 6_000_000, .steady = 60, .host = mac_host, .time = "2026-12-13T10:00:00Z" }));
        try recs.append(a, try rec(a, .{ .round = 1, .name = .safari, .version = "27.2", .run = run, .ms = 10, .instr = 2_000_000, .steady = 600, .host = mac_host, .time = "2026-12-13T10:00:00Z" }));
    }
    const m = try report.build(a, recs.items);
    const wk = (try safariWeek(a, &m)).?;
    try testing.expectEqualStrings("2026-12-13", wk.date);
    try testing.expectEqualStrings("macOS 26.1 (25B78)", wk.os);
    try testing.expectEqualStrings("Apple M4 Pro", wk.cpu);
    try testing.expectEqualStrings("27.2", wk.safari);
    try testing.expectEqualStrings("bbbbbbbbbbb", wk.crane);
    try testing.expectApproxEqAbs(@as(f64, 3.0), wk.versus.time_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 3.0), wk.versus.instr_ratio.?, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0.1), wk.versus.memory_ratio.?, 1e-9);
    const empty = try report.build(a, &.{});
    try testing.expectEqual(@as(?SafariWeek, null), try safariWeek(a, &empty));
}

fn has(page: []const u8, text: []const u8) bool {
    return std.mem.indexOf(u8, page, text) != null;
}

test "the Linux page: the headline in instructions, the method change and the archive, the fairness and host lines, ranges and noisy rows, the A/A, Safari's week apart" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const linux = try report.build(a, try round14L(a));
    var mac: std.ArrayList(journal.Record) = .empty;
    try mac.append(a, try rec(a, .{ .round = 0, .name = .crane, .version = "9b0f1b1f382", .ms = 100, .host = mac_host, .time = "2026-11-05T18:00:00Z" }));
    try mac.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .ms = 40, .host = mac_host, .time = "2026-12-10T17:00:00Z" }));
    const archive = try report.build(a, mac.items);
    var srecs: std.ArrayList(journal.Record) = .empty;
    try srecs.append(a, try rec(a, .{ .round = 1, .name = .crane, .version = "bbbbbbbbbbb", .ms = 30, .host = mac_host, .time = "2026-12-13T10:00:00Z" }));
    try srecs.append(a, try rec(a, .{ .round = 1, .name = .safari, .version = "27.2", .ms = 10, .host = mac_host, .time = "2026-12-13T10:00:00Z" }));
    const safari = try report.build(a, srecs.items);
    const out = try render(a, .{ .linux = &linux, .archive = &archive, .safari = &safari }, .{});
    const page = out.index_html;
    try testing.expect(std.mem.startsWith(u8, page, "<!doctype html>"));
    try testing.expect(has(page, "<title>Crane performance: round 14L</title>"));
    // The headline: instructions first, every Linux browser, no Safari column.
    try testing.expect(has(page, "id=\"headline\""));
    try testing.expect(has(page, "Instructions"));
    try testing.expect(std.mem.indexOf(u8, page, "Instructions").? < std.mem.indexOf(u8, page, "Wall time").?);
    try testing.expect(has(page, "Chrome 160.0.8195.19"));
    try testing.expect(has(page, "Firefox 162.0"));
    // The method change, and the archive's link.
    try testing.expect(has(page, "method change: macOS wall time -&gt; Linux instructions"));
    try testing.expect(has(page, "href=\"macos/\""));
    // The fairness line: what is counted, each engine's processes; the host line: the CPU, never the host's name.
    try testing.expect(has(page, "id=\"fairness\""));
    try testing.expect(has(page, "user space"));
    try testing.expect(has(page, "Chrome: 9 processes"));
    try testing.expect(has(page, "Firefox: 7 processes"));
    try testing.expect(has(page, "Crane: 1 process"));
    try testing.expect(has(page, "--no-sandbox"));
    try testing.expect(has(page, "AMD RYZEN AI MAX+ 395 w/ Radeon 8060S, 32 cores, Ubuntu 26.04.1 LTS (Linux 7.0.0-44-generic)"));
    try testing.expect(!has(page, "srvq"));
    // The round's rows: a ratio with the browser's run range; Chrome's dom.b noisy, dom.a not.
    try testing.expect(has(page, "id=\"round\""));
    try testing.expect(has(page, "class=\"noisy\""));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, page, "class=\"noisy\""));
    // The run's own A/A, labelled.
    try testing.expect(has(page, "id=\"self-check\""));
    try testing.expect(has(page, "a byte copy of the measured console"));
    // Safari's week, under its banner, apart from the Linux rows.
    try testing.expect(has(page, "id=\"safari\""));
    try testing.expect(has(page, "not comparable to the Linux rows except as ratios"));
    try testing.expect(has(page, "Safari 27.2"));
    try testing.expect(std.mem.indexOf(u8, page, "id=\"safari\"").? > std.mem.indexOf(u8, page, "id=\"round\"").?);
    // The progress: both series, chained, the marker.
    try testing.expect(has(page, "id=\"progress\""));
    try testing.expect(has(page, "class=\"break\""));
    try testing.expect(has(page, "Round 14L"));
    try testing.expect(out.card_png.len > 0);
}

test "the archive's page: the macOS series under its banner, the site's assets two levels up" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var mac: std.ArrayList(journal.Record) = .empty;
    try mac.append(a, try rec(a, .{ .round = 0, .name = .crane, .version = "9b0f1b1f382", .ms = 100, .host = mac_host, .time = "2026-11-05T18:00:00Z" }));
    try mac.append(a, try rec(a, .{ .round = 0, .name = .chrome, .version = "157", .ms = 10, .host = mac_host, .time = "2026-11-05T18:00:00Z" }));
    const archive = try report.build(a, mac.items);
    const out = try renderArchive(a, &archive, .{});
    const page = out.index_html;
    try testing.expect(has(page, "id=\"archive\""));
    try testing.expect(has(page, "the macOS wall-time series"));
    try testing.expect(has(page, "href=\"../\""));
    try testing.expect(has(page, "href=\"../../site.css\""));
    try testing.expect(out.card_png.len > 0);
}
