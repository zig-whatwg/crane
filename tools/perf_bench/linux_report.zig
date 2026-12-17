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

/// The change of method the progress marks (the user's approval of
/// 2026-12-10 8:26 PM ET).
pub const break_label = "method change: macOS wall time -> Linux instructions";

/// The label of a change of the program Crane is timed as (GitHub #549).
pub const programBreakLabel = report.programBreakLabel;

/// A Linux round's label: "14L".
pub fn label(arena: Allocator, round: u32) ![]const u8 {
    return std.fmt.allocPrint(arena, "{d}L", .{round});
}

/// A round's note: written by hand for round 14L (`linux_round_notes`), by
/// the daily job for each daily round (the first-parent merges between its
/// main and the one before: its NOTE.txt beside the journal).
pub const Note = struct { round: u32, note: []const u8 };

pub const linux_round_notes = [_]Note{
    .{ .round = 14, .note = "The first Linux round: main 9e612343f1, round 14's own commit, timed on Linux beside the same browser releases as round 14 (Chrome 160.0.8195.19, Firefox 162.0, Lightpanda's 2026-12-10 nightly and Ladybird Alpha 2026.50.0, each its Linux build); Safari runs on macOS only and has its own weekly section. From here on the series reads instructions first: one console's instruction counts agree between two identical servers to about 0.1% at the median and its ratio to another build carries between instruction sets, while its wall time moved 2% between the servers and tens of percent under load. Crane's ratios to the browsers do not carry from macOS to Linux row by row (8-12% at the median), so this round starts a series of its own, chained to round 14's value. A byte copy of Crane's console ran beside it: the run's own A/A." },
};

/// A daily round's note.txt (the daily job writes it beside the round's
/// journal): `round=<n>` on its first line, the note after it.
pub fn parseNote(text: []const u8) ?Note {
    const nl = std.mem.indexOfScalar(u8, text, '\n') orelse text.len;
    const first = std.mem.trim(u8, text[0..nl], " \t\r");
    if (!std.mem.startsWith(u8, first, "round=")) return null;
    const round = std.fmt.parseInt(u32, first["round=".len..], 10) catch return null;
    const rest = std.mem.trim(u8, if (nl < text.len) text[nl + 1 ..] else "", " \t\r\n");
    if (rest.len == 0) return null;
    return .{ .round = round, .note = rest };
}

/// The note of `round`: a hand-written one first, else the daily job's.
pub fn noteOf(round: u32, generated: []const Note) ?[]const u8 {
    for (linux_round_notes) |n| if (n.round == round and n.note.len > 0) return n.note;
    for (generated) |n| if (n.round == round) return n.note;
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
    const common = try report.commonWorkloads(arena, m, round);
    return report.compareOver(arena, m, round, .crane, browser, common);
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

fn craneCommit(m: *const Model, round: u32) []const u8 {
    for (m.cells) |c| if (c.round == round and c.engine == .crane and c.kind != .gc_bench) return c.version;
    return "";
}

/// The archive's rounds, then the Linux rounds chained at the first of them.
pub fn chained(arena: Allocator, archive: ?*const Model, linux: *const Model) ![]const ChainPoint {
    var out: std.ArrayList(ChainPoint) = .empty;
    var anchor_work: ?f64 = 1.0;
    var anchor_memory: ?f64 = 1.0;
    if (archive) |mac| {
        for (try report.progress(arena, mac)) |p| {
            try out.append(arena, .{
                .label = try std.fmt.allocPrint(arena, "Round {d}", .{p.round}),
                .short = try std.fmt.allocPrint(arena, "{d}", .{p.round}),
                .round = p.round,
                .linux = false,
                .date = p.date,
                .commit = p.commit,
                .work = p.since.time_ratio,
                .memory = p.since.memory_ratio,
            });
        }
        if (out.items.len > 0) {
            anchor_work = out.items[out.items.len - 1].work;
            anchor_memory = out.items[out.items.len - 1].memory;
        }
    }
    var first: ?u32 = null;
    for (linux.rounds) |r| {
        if (!report.hasEngine(linux, r, .crane)) continue;
        if (first == null) first = r;
        const v = try report.compareRounds(arena, linux, r, .crane, first.?, .crane);
        const short = try label(arena, r);
        try out.append(arena, .{
            .label = try std.fmt.allocPrint(arena, "Round {s}", .{short}),
            .short = short,
            .round = r,
            .linux = true,
            .date = report.dateOf(linux, r, .crane),
            .commit = craneCommit(linux, r),
            .work = if (anchor_work) |aw| (if (v.instr_ratio) |x| aw * x else null) else null,
            .memory = if (anchor_memory) |am| (if (v.memory_ratio) |x| am * x else null) else null,
        });
    }
    return out.items;
}

/// A Linux point on the tables: its round and its date.
pub const Dated = struct { round: u32, date: []const u8 };

/// Whether an ISO date is a Sunday (1970-01-01, day 0, was a Thursday).
pub fn isSunday(date: []const u8) bool {
    const day = chart.dayOf(date) orelse return false;
    return @mod(day + 4, 7) == 0;
}

/// The rounds the tables show (the integrator, 2026-12-10, [ruling
/// linperf1-1]): the first (the series' start), every round of the last
/// seven days up to the latest, and every Sunday's before them. In order.
pub fn tableRounds(arena: Allocator, points: []const Dated) ![]const u32 {
    var out: std.ArrayList(u32) = .empty;
    var latest: ?i64 = null;
    for (points) |p| if (chart.dayOf(p.date)) |d| {
        latest = if (latest) |l| @max(l, d) else d;
    };
    for (points, 0..) |p, i| {
        const recent = if (chart.dayOf(p.date)) |d| (if (latest) |l| l - d < 7 else false) else false;
        if (i == 0 or recent or isSunday(p.date)) try out.append(arena, p.round);
    }
    return out.items;
}

/// A round's own Crane against Crane: `crane_control` beside `crane` in one
/// window - a byte copy of the measured console (the run's own A/A, round
/// 14L) or the console of the day before (a daily round's control).
pub const SelfCheck = struct {
    /// True when the control is the same bytes as Crane (an A/A).
    same_binary: bool,
    control_version: []const u8,
    /// The file name of each one's binary: the control is the retired
    /// console (`repl`) where Crane is the crane in the first round after
    /// GitHub #549 - the change of instrument, measured with the day's change.
    crane_program: []const u8 = "crane",
    control_program: []const u8 = "crane",
    /// The control over Crane, geometric means over the headline's workloads.
    versus: report.Versus,
    /// The headline workload whose instruction ratio is furthest from 1, and it.
    worst_workload: []const u8 = "",
    worst_instr: ?f64 = null,
};

pub fn selfCheck(arena: Allocator, m: *const Model, round: u32) !?SelfCheck {
    var crane: ?*const Cell = null;
    var control: ?*const Cell = null;
    for (m.cells) |*c| {
        if (c.round != round or c.kind == .gc_bench) continue;
        if (c.engine == .crane and crane == null) crane = c;
        if (c.engine == .crane_control and control == null) control = c;
    }
    const cr = crane orelse return null;
    const ct = control orelse return null;
    var out: SelfCheck = .{
        .same_binary = std.mem.eql(u8, cr.engine_info.binary_sha256, ct.engine_info.binary_sha256),
        .control_version = ct.version,
        .crane_program = std.fs.path.basename(cr.engine_info.binary),
        .control_program = std.fs.path.basename(ct.engine_info.binary),
        .versus = try report.compareRounds(arena, m, round, .crane_control, round, .crane),
    };
    for (try m.workloads(arena, round)) |w| {
        if (!report.inHeadline(w)) continue;
        const a = m.current(round, .crane_control, w) orelse continue;
        const b = m.current(round, .crane, w) orelse continue;
        const x = a.instructionFigure() orelse continue;
        const y = b.instructionFigure() orelse continue;
        if (y <= 0) continue;
        const r = x / y;
        if (out.worst_instr == null or @abs(r - 1) > @abs(out.worst_instr.? - 1)) {
            out.worst_instr = r;
            out.worst_workload = w;
        }
    }
    return out;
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
    var round: ?u32 = null;
    for (m.rounds) |r| if (report.hasEngine(m, r, .safari) and report.hasEngine(m, r, .crane)) {
        round = r;
    };
    const r = round orelse return null;
    const sc = for (m.cells) |c| {
        if (c.round == r and c.engine == .safari) break c;
    } else return null;
    return .{
        .date = report.dateOf(m, r, .safari),
        .os = sc.host.os,
        .cpu = sc.host.cpu,
        .cores = sc.host.cores,
        .safari = sc.version,
        .crane = craneCommit(m, r),
        .versus = try report.compareOver(arena, m, r, .crane, .safari, null),
    };
}

// ---------------------------------------------------------------------------
// Writing

const extra_style =
    \\<style>
    \\.perf .banner { max-width: var(--measure); padding: 0.7rem 0.9rem; border-left: 3px solid var(--trend); background: var(--paper-2, transparent); font: 400 0.95rem/1.45 var(--sans); }
    \\.perf td.na { color: var(--ink-2); }
    \\.perf .left-out { max-width: var(--measure); font: 400 0.88rem/1.45 var(--sans); color: var(--ink-2); }
    \\.perf td.noisy { font-style: italic; }
    \\.perf td.noisy::after { content: " noisy"; font-size: 0.72rem; color: var(--ink-2); }
    \\.perf .range { display: block; font-size: 0.75rem; color: var(--ink-2); }
    \\.perf .fairness, .perf .host-line { max-width: var(--measure); font: 400 0.9rem/1.45 var(--sans); color: var(--ink-2); }
    \\.trend-svg .break { stroke: var(--ink-2); stroke-width: 1; stroke-dasharray: 3 3; }
    \\.trend-svg .break-label { font-size: 10px; fill: var(--ink-2); }
    \\</style>
    \\
;

fn writeRatio(w: W, r: ?f64) !void {
    if (r) |x| try w.print("{d:.2}&times;", .{x}) else try w.writeAll("&ndash;");
}

fn writePct(w: W, r: ?f64) !void {
    if (r) |x| try w.print("{d}%", .{report.percent(x)}) else try w.writeAll("&ndash;");
}

/// A figure in its unit.
fn writeFigure(w: W, f: report.Figure, v: ?f64) !void {
    const x = v orelse return w.writeAll("&ndash;");
    switch (f) {
        .instructions => if (x >= 1e9) try w.print("{d:.2} G", .{x / 1e9}) else if (x >= 1e6) try w.print("{d:.2} M", .{x / 1e6}) else if (x >= 1e3) try w.print("{d:.1} k", .{x / 1e3}) else try w.print("{d:.0}", .{x}),
        .time => try report.writeTime(w, x),
        .steady, .peak => try report.writeBytes(w, x),
    }
}

fn figureTitle(f: report.Figure) []const u8 {
    return switch (f) {
        .instructions => "Instructions",
        .time => "Wall time",
        .steady => "Steady memory",
        .peak => "Peak memory",
    };
}

fn browsersIn(m: *const Model, round: u32, out: *[linux_browsers.len]EngineName) usize {
    var n: usize = 0;
    for (linux_browsers) |b| if (m.standing(round, b) != null) {
        out[n] = b;
        n += 1;
    };
    return n;
}

fn hostLine(m: *const Model, round: u32) ?journal.Host {
    for (m.cells) |c| if (c.round == round and c.engine == .crane) return c.host;
    return null;
}

fn writeHead(w: W, arena: Allocator, title: []const u8, description: []const u8, o: report.Options, card_ref: []const u8) !void {
    _ = arena;
    try w.writeAll("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>");
    try html.text(w, title);
    try w.writeAll("</title>\n<meta name=\"description\" content=\"");
    try html.text(w, description);
    try w.writeAll("\">\n<meta name=\"color-scheme\" content=\"light dark\">\n");
    try w.print("<link rel=\"stylesheet\" href=\"{s}site.css\">\n<link rel=\"icon\" href=\"data:,\">\n", .{o.assets});
    try w.writeAll("<link rel=\"canonical\" href=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try w.writeAll("\">\n<meta property=\"og:type\" content=\"website\">\n<meta property=\"og:site_name\" content=\"Crane\">\n<meta property=\"og:title\" content=\"");
    try html.text(w, title);
    try w.writeAll("\">\n<meta property=\"og:description\" content=\"");
    try html.text(w, description);
    try w.writeAll("\">\n<meta property=\"og:url\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try w.writeAll("\">\n<meta property=\"og:image\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try html.text(w, card_ref);
    try w.writeAll("\">\n<meta property=\"og:image:type\" content=\"image/png\">\n<meta property=\"og:image:width\" content=\"1200\">\n<meta property=\"og:image:height\" content=\"630\">\n<meta property=\"og:image:alt\" content=\"Crane's instructions and memory as a percentage of Chrome's, Firefox's, Lightpanda's and Ladybird's, on Linux.\">\n<meta name=\"twitter:card\" content=\"summary_large_image\">\n<meta name=\"twitter:title\" content=\"");
    try html.text(w, title);
    try w.writeAll("\">\n<meta name=\"twitter:description\" content=\"");
    try html.text(w, description);
    try w.writeAll("\">\n<meta name=\"twitter:image\" content=\"");
    try html.text(w, o.site_url);
    try html.text(w, o.page_path);
    try html.text(w, card_ref);
    try w.writeAll("\">\n");
    try w.writeAll(report.style);
    try w.writeAll(extra_style);
    try w.writeAll("</head>\n<body>\n<main class=\"doc perf\" id=\"main\">\n");
}

fn describe(arena: Allocator, round_label: []const u8, vs: []const report.Versus) ![]const u8 {
    var out: Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    try w.print("Crane performance, round {s}, on Linux: ", .{round_label});
    var any = false;
    for (vs) |v| {
        const r = v.instr_ratio orelse continue;
        if (any) try w.writeAll("; ");
        any = true;
        try w.print("{d}% of {s}'s instructions", .{ report.percent(r), v.browser.label() });
        if (v.memory_ratio) |mr| try w.print(" and {d}% of its memory", .{report.percent(mr)});
    }
    if (!any) try w.writeAll("no browser comparison yet");
    try w.writeAll(" (geometric means over the workloads every browser ran; lower is better for Crane). Crane is a headless web platform engine in Zig.");
    return out.written();
}

fn writeHeadline(w: W, arena: Allocator, m: *const Model, round: u32, vs: []const report.Versus) !void {
    const common = try report.commonWorkloads(arena, m, round);
    try w.print("<section id=\"headline\"><h2>Crane against each browser</h2>\n<p>Crane&rsquo;s figure as a percentage of the browser&rsquo;s: the geometric mean of Crane&rsquo;s figure over the browser&rsquo;s, over the {d} workloads every browser ran (the counts are those with the figure on both sides). Instructions come first: they carry between hosts and under load where time does not. Below 100% Crane uses less.</p>\n", .{common.len});
    try w.writeAll("<div class=\"table-wrap versus-wrap\"><table class=\"listing versus\"><thead><tr><th scope=\"col\">Browser</th>");
    inline for (.{ report.Figure.instructions, report.Figure.time, report.Figure.steady, report.Figure.peak }) |f| try w.print("<th scope=\"col\" class=\"n\">{s}</th>", .{figureTitle(f)});
    try w.writeAll("<th scope=\"col\" class=\"n\">Workloads</th></tr></thead><tbody>\n");
    for (vs) |v| {
        if (v.instr_n == 0 and v.time_n == 0 and v.memory_n == 0) continue;
        try w.print("<tr><th scope=\"row\">{s} ", .{v.browser.label()});
        try html.text(w, v.version orelse "");
        try w.writeAll("</th>");
        const cells = [_]struct { []const u8, ?f64 }{ .{ "Instructions", v.instr_ratio }, .{ "Wall time", v.time_ratio }, .{ "Steady memory", v.memory_ratio }, .{ "Peak memory", v.peak_ratio } };
        for (cells) |c| {
            try w.print("<td class=\"n\" data-label=\"{s}\">", .{c[0]});
            try writePct(w, c[1]);
            try w.writeAll("</td>");
        }
        try w.print("<td class=\"n\" data-label=\"Workloads\">{d}</td></tr>\n", .{v.instr_n});
    }
    try w.writeAll("</tbody></table></div>\n");
    try writeLeftOut(w, arena, m, round);
    try w.writeAll("</section>\n");
}

fn writeFairness(w: W, arena: Allocator, m: *const Model, round: u32) !void {
    try w.writeAll("<section id=\"fairness\"><h2>What each figure counts</h2>\n<p class=\"fairness\">Instructions: those every process and thread of the engine retired in user space between a workload&rsquo;s marks, each launch counted from before its fork, so a process started or ended between the marks is counted whole (the kernel&rsquo;s work for the engine is not counted). Wall time: the Linux clock, the median sample. Memory: the anonymous memory of each of the engine&rsquo;s processes (RssAnon + VmSwap), summed, once the page is idle (steady) and at most (peak). A multi-process browser is counted whole: its browser, GPU, renderer and utility processes are all in its figures. Each engine&rsquo;s processes at a workload&rsquo;s end, the median over its rows: ");
    var first = true;
    for ([_]EngineName{ .crane, .chrome, .firefox, .lightpanda, .ladybird }) |e| {
        var counts: std.ArrayList(u64) = .empty;
        for (m.cells) |c| if (c.round == round and c.engine == e and c.kind != .gc_bench) if (c.processes) |p| try counts.append(arena, p);
        const med = (try stats.medianU64(arena, counts.items)) orelse continue;
        if (!first) try w.writeAll("; ");
        first = false;
        try w.print("{s}: {d} process{s}", .{ e.label(), med, if (med == 1) "" else "es" });
    }
    try w.writeAll(".");
    var no_sandbox = false;
    for (m.cells) |c| if (c.round == round and c.engine == .chrome) for (c.engine_info.flags) |f| if (std.mem.eql(u8, f, "--no-sandbox")) {
        no_sandbox = true;
    };
    if (no_sandbox) try w.writeAll(" Chrome runs with <code>--no-sandbox</code>: the host lets no unprofiled program make the namespaces its sandbox needs; its process model is the same.");
    try w.writeAll("</p>\n");
    if (hostLine(m, round)) |h| {
        try w.writeAll("<p class=\"host-line\">Measured on ");
        try html.text(w, h.cpu);
        try w.print(", {d} cores, ", .{h.cores});
        try html.text(w, h.os);
        try w.print(", {d} GB, every engine on the same host in alternating order.</p>\n", .{h.memory_bytes / (1 << 30)});
    }
    try w.writeAll("</section>\n");
}

fn writeProgress(w: W, arena: Allocator, in: Inputs) !void {
    const pts = try chained(arena, in.archive, in.linux);
    if (pts.len == 0) return;
    // The changes of method: the Linux series' start, then each change of
    // the program Crane is timed as (GitHub #549), where it lands.
    var breaks: std.ArrayList(chart.Break) = .empty;
    for (pts, 0..) |p, i| if (p.linux and i > 0 and !pts[i - 1].linux) {
        try breaks.append(arena, .{ .before = i, .label = break_label });
    };
    const changes = try report.programChanges(arena, in.linux);
    for (changes) |c| for (pts, 0..) |p, i| if (p.linux and p.round == c.round and i > 0) {
        try breaks.append(arena, .{ .before = i, .label = try programBreakLabel(arena, c) });
    };
    var dates: std.ArrayList([]const u8) = .empty;
    var cpoints: std.ArrayList(chart.Point) = .empty;
    for (pts) |p| {
        try dates.append(arena, p.date);
        try cpoints.append(arena, .{ .label = p.label, .short = p.short, .date = p.date, .commit = p.commit });
    }
    const x_at = try chart.dateScale(arena, dates.items);
    try w.writeAll("<section id=\"progress\"><h2>Progress</h2>\n<h3>Crane over time</h3>\n<p>Crane&rsquo;s own work and memory as a share of round 0&rsquo;s. Through round 14 the series is macOS wall time (archived); from round 14L, the same commit timed on Linux, it is read in instructions, and each Linux round carries round 14&rsquo;s value by its geometric mean over round 14L&rsquo;s. Lower is better.</p>\n<div class=\"trend-pair\">\n");
    for ([_]bool{ true, false }) |work| {
        var values: std.ArrayList(?f64) = .empty;
        var titles: std.ArrayList([]const u8) = .empty;
        for (pts) |p| {
            const v = if (work) p.work else p.memory;
            try values.append(arena, v);
            try titles.append(arena, if (v) |x| try std.fmt.allocPrint(arena, "{s}, {s}, Crane {s}: {d:.1}% of round 0's {s}", .{ p.label, p.date, p.commit, x * 100, if (work) (if (p.linux) "work (instructions, chained)" else "time") else "memory" }) else "");
        }
        try w.print("<figure class=\"chart trend\"><figcaption class=\"trend-title\"><strong>{s}</strong> as a share of round 0&rsquo;s &middot; lower is better</figcaption>", .{if (work) "Work" else "Memory"});
        const aria = try std.fmt.allocPrint(arena, "Crane's {s} as a share of round 0's, from {s} to {s}; macOS wall time through round 14, Linux instructions from round 14L; lower is better. The figures are in the list below.", .{ if (work) "work" else "memory", pts[0].label, pts[pts.len - 1].label });
        try chart.trendChart(w, cpoints.items, .{ .aria = aria, .values = values.items, .titles = titles.items, .x_title = "Round", .x_at = x_at, .breaks = breaks.items });
        try w.writeAll("</figure>\n");
    }
    try w.writeAll("</div>\n");
    try report.writeProgramNotes(w, changes, "L", &report.instrument_steps);
    // The Linux rounds' notes: the tables' rounds.
    var dated: std.ArrayList(Dated) = .empty;
    for (pts) |p| if (p.linux) try dated.append(arena, .{ .round = p.round, .date = p.date });
    const shown = try tableRounds(arena, dated.items);
    try w.print("<p class=\"chart-note\">Rounds 0-14 and their notes are on <a href=\"{s}\">the archived macOS series</a>. The Linux rounds of the last seven days, and each Sunday&rsquo;s before them:</p>\n<ul class=\"round-notes\">\n", .{in.archive_href});
    for (pts) |p| {
        if (!p.linux or std.mem.indexOfScalar(u32, shown, p.round) == null) continue;
        try w.writeAll("<li><strong>");
        try html.text(w, p.label);
        try w.writeAll("</strong>, ");
        try html.text(w, p.date);
        try w.writeAll(", Crane <code>");
        try html.text(w, p.commit);
        try w.writeAll("</code>, work ");
        if (p.work) |x| try w.print("{d:.1}%", .{x * 100}) else try w.writeAll("&ndash;");
        try w.writeAll(" and memory ");
        if (p.memory) |x| try w.print("{d:.1}%", .{x * 100}) else try w.writeAll("&ndash;");
        try w.writeAll(" of round 0&rsquo;s");
        if (noteOf(p.round, in.notes)) |note| {
            try w.writeAll(": ");
            try html.text(w, note);
        } else try w.writeAll(".");
        try w.writeAll("</li>\n");
    }
    try w.writeAll("</ul>\n");
    // The gap to the browsers over the same rounds.
    try w.writeAll("<h3>The gap to the browsers</h3>\n<p>Crane&rsquo;s instructions and memory as a multiple of each browser&rsquo;s, round by round (the headline&rsquo;s geometric means).</p>\n<div class=\"table-wrap gap-wrap\"><table class=\"listing gap\"><thead><tr><th scope=\"col\">Browser</th>");
    for (shown) |r| try w.print("<th scope=\"col\" class=\"n\">{d}L</th>", .{r});
    try w.writeAll("</tr></thead><tbody>\n");
    for (linux_browsers) |b| {
        var any = false;
        for (shown) |r| if (in.linux.standing(r, b) != null) {
            any = true;
        };
        if (!any) continue;
        try w.print("<tr><th scope=\"row\">{s}</th>", .{b.label()});
        for (shown) |r| {
            const v = try headline(arena, in.linux, r, b);
            try w.print("<td class=\"n\" data-label=\"{d}L\">", .{r});
            try writeRatio(w, v.instr_ratio);
            try w.writeAll(" / ");
            try writeRatio(w, v.memory_ratio);
            try w.writeAll("</td>");
        }
        try w.writeAll("</tr>\n");
    }
    try w.writeAll("</tbody></table></div>\n<p class=\"gap-legend\">Each cell: instructions / memory; 1.00&times; = the browser&rsquo;s own figure, lower is better.</p>\n</section>\n");
}

fn writeSelfCheck(w: W, arena: Allocator, m: *const Model, round: u32) !void {
    const sc = (try selfCheck(arena, m, round)) orelse return;
    try w.writeAll("<section id=\"self-check\"><h2>Crane against Crane</h2>\n<p>");
    if (sc.same_binary) {
        try w.writeAll("Beside Crane ran a byte copy of the measured console, alternating with it: the run&rsquo;s own A/A, so the figures below are this run&rsquo;s own noise. ");
    } else {
        try w.writeAll("Beside Crane ran the console of the round before, <code>");
        try html.text(w, sc.control_version);
        try w.writeAll("</code>, alternating with it: the change between the two, measured together. ");
        if (!std.mem.eql(u8, sc.crane_program, sc.control_program)) {
            try w.writeAll("The earlier console is the retired console, <code>");
            try html.text(w, sc.control_program);
            try w.writeAll("</code>, and Crane is timed as <code>");
            try html.text(w, sc.crane_program);
            try w.writeAll("</code> from this round (GitHub #549): the figures below hold that change of instrument as well as the day&rsquo;s merges. ");
        }
    }
    try w.print("The {s} over Crane: instructions ", .{if (sc.same_binary) "copy" else "earlier console"});
    try writeRatio(w, sc.versus.instr_ratio);
    try w.writeAll(", wall time ");
    try writeRatio(w, sc.versus.time_ratio);
    try w.writeAll(", steady memory ");
    try writeRatio(w, sc.versus.memory_ratio);
    try w.writeAll(" and peak ");
    try writeRatio(w, sc.versus.peak_ratio);
    try w.print(" (geometric means over {d} workloads)", .{sc.versus.instr_n});
    if (sc.worst_instr) |x| {
        try w.writeAll("; the row furthest from 1.00 in instructions is <code>");
        try html.text(w, sc.worst_workload);
        try w.print("</code>, {d:.3}&times;", .{x});
    }
    try w.writeAll(".</p>\n</section>\n");
}

fn writeRound(w: W, arena: Allocator, m: *const Model, round: u32) !void {
    var bs: [linux_browsers.len]EngineName = undefined;
    const nb = browsersIn(m, round, &bs);
    try w.writeAll("<section id=\"round\"><h2>This round, workload by workload</h2>\n<p>Each engine&rsquo;s median over its runs, and Crane&rsquo;s figure over each browser&rsquo;s with, under it, the range that ratio takes over the browser&rsquo;s runs. A ratio whose browser&rsquo;s runs spread more than 10% of their median is marked noisy: the browser&rsquo;s own variance, which the median of five runs does not settle.</p>\n");
    inline for (.{ report.Figure.instructions, report.Figure.time, report.Figure.steady, report.Figure.peak }) |f| {
        const open = f == .instructions;
        try w.print("<details{s}><summary>{s}</summary>\n<div class=\"table-wrap\"><table class=\"listing\"><thead><tr><th scope=\"col\">Workload</th><th scope=\"col\" class=\"n\">Crane</th>", .{ if (open) " open" else "", figureTitle(f) });
        for (bs[0..nb]) |b| try w.print("<th scope=\"col\" class=\"n\">{s}</th><th scope=\"col\" class=\"n\">Crane / {s}</th>", .{ b.label(), b.label() });
        try w.writeAll("</tr></thead><tbody>\n");
        for (try m.workloads(arena, round)) |wl| {
            const c = m.current(round, .crane, wl) orelse continue;
            if (c.kind == .gc_bench) continue;
            const cf = report.figureOf4(c, f);
            try w.writeAll("<tr><th scope=\"row\"><code>");
            try html.text(w, wl);
            try w.writeAll("</code></th>");
            try writeFigureCell(w, f, c);
            for (bs[0..nb]) |b| {
                const bc = m.rowsFor(round, b, wl);
                const bf = if (bc) |x| report.figureOf4(x, f) else null;
                try writeFigureCell(w, f, bc);
                // The ratio: a grey dash where either side has no figure.
                const x = cf orelse {
                    try w.writeAll("<td class=\"na\">&ndash;</td>");
                    continue;
                };
                const y = bf orelse {
                    try w.writeAll("<td class=\"na\">&ndash;</td>");
                    continue;
                };
                if (y <= 0) {
                    try w.writeAll("<td class=\"na\">&ndash;</td>");
                    continue;
                }
                const range = if (bc) |bcell| report.rangeOf(bcell, f) else null;
                const noisy = if (range) |r| r.noisy() else false;
                if (noisy) try w.print("<td class=\"noisy\" title=\"{s}'s runs spread {d:.0}% of their median\">", .{ b.label(), range.?.spread() * 100 }) else try w.writeAll("<td class=\"n\">");
                try writeRatio(w, x / y);
                if (range) |r| if (r.lo > 0 and r.hi > 0) try w.print("<span class=\"range\">{d:.2}-{d:.2}</span>", .{ x / r.hi, x / r.lo });
                try w.writeAll("</td>");
            }
            try w.writeAll("</tr>\n");
        }
        try w.writeAll("</tbody></table></div></details>\n");
    }
    try w.writeAll("</section>\n");
}

/// A figure's cell (the results-site rules): the figure; a failure red, with its
/// status and the message in its title; a row not run (unsupported, or left out by
/// `perf_bench run --skip`) grey; a grey dash where there is no row or no figure.
fn writeFigureCell(w: W, f: report.Figure, cell: ?*const Cell) !void {
    const c = cell orelse return w.writeAll("<td class=\"na\">&ndash;</td>");
    if (c.ok == 0) {
        const st = c.failure orelse return w.writeAll("<td class=\"na\">&ndash;</td>");
        switch (st) {
            .ok => return w.writeAll("<td class=\"na\">&ndash;</td>"),
            .unsupported => return w.writeAll("<td class=\"na\">not run</td>"),
            else => {
                try w.writeAll("<td class=\"fail\" title=\"");
                try html.text(w, c.message orelse "");
                try w.print("\">{t}</td>", .{st});
                return;
            },
        }
    }
    const v = report.figureOf4(c, f) orelse return w.writeAll("<td class=\"na\">&ndash;</td>");
    try w.writeAll("<td class=\"n\">");
    try writeFigure(w, f, v);
    try w.writeAll("</td>");
}

/// The headline's set, workload by workload: each browser's rows that failed or were
/// not run, which its means leave out rather than count.
fn writeLeftOut(w: W, arena: Allocator, m: *const Model, round: u32) !void {
    const common = try report.commonWorkloads(arena, m, round);
    try w.writeAll("<p class=\"left-out\">A browser&rsquo;s rows that failed or were not run are left out of its means, not counted");
    var any = false;
    for (linux_browsers) |b| {
        var items: std.ArrayList([]const u8) = .empty;
        for (common) |wl| {
            const c = m.rowsFor(round, b, wl) orelse continue;
            if (c.ok > 0) continue;
            const what = if (c.failure) |st| (if (st == .unsupported) "not run" else @tagName(st)) else "no result";
            try items.append(arena, try std.fmt.allocPrint(arena, "{s} {s}", .{ wl, what }));
        }
        if (items.items.len == 0) continue;
        try w.print("{s} {s} {d} (", .{ if (any) ";" else ":", b.label(), items.items.len });
        any = true;
        for (items.items, 0..) |it, i| {
            if (i > 0) try w.writeAll(", ");
            try html.text(w, it);
        }
        try w.writeAll(")");
    }
    try w.writeAll(if (any) ".</p>\n" else ": none in this round.</p>\n");
}

fn writeSafari(w: W, arena: Allocator, safari: ?*const Model) !void {
    const m = safari orelse return;
    const wk = (try safariWeek(arena, m)) orelse return;
    try w.writeAll("<section id=\"safari\"><h2>Safari, weekly on a Mac</h2>\n<p class=\"banner\">Safari runs on macOS only, so it is measured once a week on a Mac, beside Crane&rsquo;s macOS console of that day&rsquo;s main: these are Crane&rsquo;s ratios to Safari on that Mac, not comparable to the Linux rows except as ratios.</p>\n<p>");
    try html.text(w, wk.date);
    try w.writeAll(": Safari ");
    try html.text(w, wk.safari);
    try w.writeAll(" and Crane <code>");
    try html.text(w, wk.crane);
    try w.writeAll("</code> on ");
    try html.text(w, wk.cpu);
    try w.print(", {d} cores, ", .{wk.cores});
    try html.text(w, wk.os);
    try w.writeAll(".</p>\n<div class=\"table-wrap versus-wrap\"><table class=\"listing versus\"><thead><tr><th scope=\"col\">Against</th><th scope=\"col\" class=\"n\">Wall time</th><th scope=\"col\" class=\"n\">Instructions</th><th scope=\"col\" class=\"n\">Steady memory</th><th scope=\"col\" class=\"n\">Peak memory</th><th scope=\"col\" class=\"n\">Workloads</th></tr></thead><tbody>\n<tr><th scope=\"row\">Safari ");
    try html.text(w, wk.safari);
    try w.writeAll("</th>");
    const cells = [_]struct { []const u8, ?f64 }{ .{ "Wall time", wk.versus.time_ratio }, .{ "Instructions", wk.versus.instr_ratio }, .{ "Steady memory", wk.versus.memory_ratio }, .{ "Peak memory", wk.versus.peak_ratio } };
    for (cells) |c| {
        try w.print("<td class=\"n\" data-label=\"{s}\">", .{c[0]});
        try writePct(w, c[1]);
        try w.writeAll("</td>");
    }
    try w.print("<td class=\"n\" data-label=\"Workloads\">{d}</td></tr>\n</tbody></table></div>\n<p>On macOS the instructions are each process&rsquo;s own count, the kernel&rsquo;s work for it included, and Safari&rsquo;s WebKit processes are its set.</p>\n", .{wk.versus.time_n});
    // The Mac's Crane rows change program as the Linux rows do (GitHub #549, [ruling norepl1-5]).
    for (try report.programChanges(arena, m)) |c| {
        try w.writeAll("<p class=\"chart-note\">From the week of ");
        try html.text(w, report.dateOf(m, c.round, .crane));
        try w.writeAll(" Crane is timed on the Mac as <code>");
        try html.text(w, c.to);
        try w.writeAll("</code>, where the weeks before it timed <code>");
        try html.text(w, c.from);
        try w.writeAll("</code> (GitHub #549): a change of instrument, not of Crane - its ratios to Safari read the new program from that week on.</p>\n");
    }
    try w.writeAll("</section>\n");
}

/// How the page's rows are measured; Crane named as the program the latest
/// round timed (GitHub #549: the crane, or the retired console before it).
fn writeMethod(w: W, m: *const Model) !void {
    const crane_is = if (std.mem.eql(u8, report.craneProgram(m, m.latest_round) orelse "repl", "crane")) "its own binary, the release <code>crane</code> (ReleaseSafe)" else "its release console (ReleaseSafe)";
    try w.print("<section id=\"method\"><h2>How it is measured</h2>\n<p>Every engine runs the same pages from <code>tests/perf/</code>, headless, launched fresh with a fresh profile for each run, in alternating order, five runs a round, on one Linux server held for the window. Crane is {s} for the published Linux CPU, <code>-Dcpu=baseline</code>. A row&rsquo;s figure is the median over its runs; the headline&rsquo;s are geometric means. The method: <code>docs/performance.md</code>.</p>\n</section>\n", .{crane_is});
}

/// The Linux page and its card.
pub fn render(arena: Allocator, in: Inputs, o: report.Options) !report.Output {
    const m = in.linux;
    const round = m.latest_round;
    const round_label = try label(arena, round);
    var vs: std.ArrayList(report.Versus) = .empty;
    for (linux_browsers) |b| try vs.append(arena, try headline(arena, m, round, b));
    // The card: the headline's instructions and memory, Linux's four browsers.
    var figures: card.Figures = .{ .round = round, .common = (try report.commonWorkloads(arena, m, round)).len, .linux = true };
    for (vs.items, 0..) |v, slot| {
        figures.time[slot] = if (v.instr_ratio) |r| report.percent(r) else null;
        figures.memory[slot] = if (v.memory_ratio) |r| report.percent(r) else null;
    }
    // The progress line: the chained work and memory since round 0, where the
    // archive gives a round 0.
    if (in.archive != null) {
        const pts = try chained(arena, in.archive, m);
        if (pts.len > 1) {
            const last = pts[pts.len - 1];
            figures.since_time = if (last.work) |x| report.percent(x) else null;
            figures.since_memory = if (last.memory) |x| report.percent(x) else null;
        }
    }
    const png = try card.render(arena, figures);
    const card_ref = try std.fmt.allocPrint(arena, "card.png?v={x:0>8}", .{@as(u32, @truncate(std.hash.Wyhash.hash(0, png)))});

    var out: Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    const title = try std.fmt.allocPrint(arena, "Crane performance: round {s}", .{round_label});
    try writeHead(w, arena, title, try describe(arena, round_label, vs.items), o, card_ref);
    try w.writeAll("<header class=\"head\">\n<h1>Crane <span class=\"h1-rest\">Performance</span></h1>\n");
    try w.print("<p class=\"subtitle\">Round {s}, ", .{round_label});
    try html.text(w, report.dateOf(m, round, .crane));
    try w.print(": Crane beside Chrome, Firefox, Lightpanda and Ladybird on Linux, the same pages in every engine. Instructions are the first measure; wall time, steady memory and the peak are beside them. <a href=\"{s}\">WPT results</a>.</p>\n</header>\n", .{o.assets});
    try w.print("<p class=\"banner\" id=\"method-change\">Since round 14L (2026-12-10) the series is measured on Linux and read in instructions ({s}). Rounds 0-14, the macOS wall-time series, are <a href=\"{s}\">archived</a>; Safari, which runs on macOS only, has a weekly section of its own below.</p>\n", .{ "method change: macOS wall time -&gt; Linux instructions", in.archive_href });
    try writeHeadline(w, arena, m, round, vs.items);
    try writeFairness(w, arena, m, round);
    try writeProgress(w, arena, in);
    try writeSelfCheck(w, arena, m, round);
    try writeRound(w, arena, m, round);
    try writeSafari(w, arena, in.safari);
    try report.writeEngines(w, arena, m);
    try writeMethod(w, m);
    try w.writeAll("<footer class=\"foot\"><p>Written as HTML by <code>tools/perf_bench</code> from the benchmark journals (docs/performance.md).</p></footer>\n</main>\n</body>\n</html>\n");
    return .{ .index_html = out.written(), .card_png = png };
}

/// The archived macOS series' page (macos/index.html): report.zig's page of
/// rounds 0-14, under a banner that names it the archive and links back.
pub fn renderArchive(arena: Allocator, archive: *const Model, o: report.Options) !report.Output {
    var opts = o;
    opts.assets = "../../";
    opts.page_path = "performance/macos/";
    const page = try report.render(arena, archive, opts);
    const banner = "</header>\n<p class=\"banner\" id=\"archive\">Archived: the macOS wall-time series, rounds 0-14, measured on one Mac in wall time. The series goes on from round 14L on Linux, read in instructions: <a href=\"../\">the live page</a>.</p>\n";
    const at = std.mem.indexOf(u8, page.index_html, "</header>\n") orelse return page;
    const html_out = try std.mem.concat(arena, u8, &.{ page.index_html[0..at], banner, page.index_html[at + "</header>\n".len ..] });
    return .{ .index_html = html_out, .card_png = page.card_png };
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
    status: journal.Status = .ok,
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
        .status = r.status,
        .message = if (r.status == .ok) null else "the page gave no result in 600 s",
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

test "a daily round's note.txt: round=<n>, then the note" {
    const n = parseNote("round=15\nMerges since 14L: a; b.\n").?;
    try testing.expectEqual(@as(u32, 15), n.round);
    try testing.expectEqualStrings("Merges since 14L: a; b.", n.note);
    try testing.expectEqual(@as(?Note, null), parseNote("15\nx"));
    try testing.expectEqual(@as(?Note, null), parseNote("round=x\ny"));
    try testing.expectEqual(@as(?Note, null), parseNote("round=15\n"));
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

test "the change of program on the Linux page: a second break in the progress, its note with the step, and the round's Crane against the day before's console says so (GitHub #549)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var recs: std.ArrayList(journal.Record) = .empty;
    // 14L and 15L timed the retired console; 16L the crane, beside 15L's console as its control.
    for ([_]u32{ 14, 15, 16 }) |round| for ([_][]const u8{ "dom.a", "dom.b" }) |w| {
        const time = try std.fmt.allocPrint(a, "2026-12-{d}T09:00:00Z", .{round - 4});
        const version = try std.fmt.allocPrint(a, "{d}{d}{d}{d}aaaaaaa", .{ round, round, round, round });
        var crane = try rec(a, .{ .round = round, .name = .crane, .version = version, .workload = w, .time = time, .instr = 4_000_000 });
        crane.engine.binary = if (round == 16) try std.fmt.allocPrint(a, "/bins/main-{s}/crane", .{version}) else try std.fmt.allocPrint(a, "/bins/main-{s}/repl", .{version});
        try recs.append(a, crane);
        if (round == 16) {
            var control = try rec(a, .{ .round = round, .name = .crane_control, .version = "1515aaaaaaa", .sha = sha_b, .workload = w, .time = time, .instr = 3_900_000 });
            control.engine.binary = "/bins/main-1515aaaaaaa/repl";
            try recs.append(a, control);
        }
        try recs.append(a, try rec(a, .{ .round = round, .name = .chrome, .version = "160.0.8195.19", .workload = w, .time = time, .instr = 2_000_000 }));
    };
    const linux = try report.build(a, recs.items);
    var mac: std.ArrayList(journal.Record) = .empty;
    try mac.append(a, try rec(a, .{ .round = 0, .name = .crane, .version = "9b0f1b1f382", .ms = 100, .host = mac_host, .time = "2026-11-05T18:00:00Z" }));
    try mac.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "1414aaaaaaa", .ms = 40, .host = mac_host, .time = "2026-12-10T17:00:00Z" }));
    const archive = try report.build(a, mac.items);
    const page = (try render(a, .{ .linux = &linux, .archive = &archive }, .{})).index_html;
    // Two changes on each progress chart: the method's at 14L, the program's at 16L.
    try testing.expectEqual(@as(usize, 4), std.mem.count(u8, page, "<line class=\"break\""));
    try testing.expect(has(page, "method change: macOS wall time -&gt; Linux instructions</text>"));
    try testing.expect(has(page, "instrument change: repl -&gt; crane</text>"));
    // The note under the charts, once.
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, page, "From round 16L Crane is timed as <code>crane</code>"));
    // The round's Crane against Crane: the control is the retired console.
    try testing.expect(has(page, "id=\"self-check\""));
    try testing.expect(has(page, "the retired console, <code>repl</code>"));
    // The method names the program the latest round timed.
    try testing.expect(has(page, "Crane is its own binary, the release <code>crane</code> (ReleaseSafe)"));
    // One program throughout: no second break, no note.
    const before = try report.build(a, recs.items[0 .. recs.items.len / 3 * 2]);
    const plain = (try render(a, .{ .linux = &before, .archive = &archive }, .{})).index_html;
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, plain, "<line class=\"break\""));
    try testing.expect(!has(plain, "instrument change"));
    try testing.expect(!has(plain, "Crane is timed as <code>"));
}

test "the change of program on Safari's week and in the method: the Mac's Crane rows carry it too (GitHub #549, [ruling norepl1-5])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const linux = try report.build(a, try round14L(a));
    var srecs: std.ArrayList(journal.Record) = .empty;
    // Week 1 timed the retired console beside Safari; week 2 the crane.
    for ([_]u32{ 1, 2 }) |week| {
        const time = if (week == 1) "2026-12-13T10:00:00Z" else "2026-12-20T10:00:00Z";
        var crane = try rec(a, .{ .round = week, .name = .crane, .version = if (week == 1) "bbbbbbbbbbb" else "ccccccccccc", .ms = 30, .host = mac_host, .time = time });
        crane.engine.binary = if (week == 1) "/w/week-1/console/repl" else "/w/week-2/console/crane";
        try srecs.append(a, crane);
        try srecs.append(a, try rec(a, .{ .round = week, .name = .safari, .version = "27.2", .ms = 10, .host = mac_host, .time = time }));
    }
    const safari = try report.build(a, srecs.items);
    const page = (try render(a, .{ .linux = &linux, .safari = &safari }, .{})).index_html;
    const at = std.mem.indexOf(u8, page, "id=\"safari\"").?;
    const end = std.mem.indexOfPos(u8, page, at, "</section>").?;
    const section = page[at..end];
    try testing.expect(std.mem.indexOf(u8, section, "From the week of 2026-12-20 Crane is timed on the Mac as <code>crane</code>, where the weeks before it timed <code>repl</code>") != null);
    try testing.expect(std.mem.indexOf(u8, section, "GitHub #549") != null);
    // One program throughout: no note.
    const one = try report.build(a, srecs.items[0..2]);
    const plain = (try render(a, .{ .linux = &linux, .safari = &one }, .{})).index_html;
    try testing.expect(!has(plain, "Crane is timed on the Mac as"));
    // The method names the program the latest round timed: round 14L's was the retired console.
    try testing.expect(has(plain, "Crane is its release console (ReleaseSafe)"));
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

test "the round's tables: a failed cell red with its status, a row not run grey, a missing row a grey dash" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var recs: std.ArrayList(journal.Record) = .empty;
    for (0..2) |i| {
        const run: u32 = @intCast(i);
        for ([_][]const u8{ "dom.a", "dom.b", "dom.c" }) |w| try recs.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .workload = w, .run = run }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .chrome, .version = "160", .workload = "dom.a", .run = run }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .chrome, .version = "160", .workload = "dom.b", .run = run, .status = .timeout }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .chrome, .version = "160", .workload = "dom.c", .run = run, .status = .unsupported }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .firefox, .version = "162", .workload = "dom.a", .run = run }));
    }
    const m = try report.build(a, recs.items);
    const out = try render(a, .{ .linux = &m }, .{});
    const page = out.index_html;
    const round = page[std.mem.indexOf(u8, page, "id=\"round\"").?..std.mem.indexOf(u8, page, "id=\"engines\"").?];
    // Chrome's timed-out row: red, its status, the message in its title - in each of the four tables.
    try testing.expectEqual(@as(usize, 4), std.mem.count(u8, round, "<td class=\"fail\" title=\"the page gave no result in 600 s\">timeout</td>"));
    // Its unsupported row: grey, not run.
    try testing.expectEqual(@as(usize, 4), std.mem.count(u8, round, "<td class=\"na\">not run</td>"));
    // Firefox has no dom.b or dom.c row: a grey dash for its figure and for the ratio beside each, and the ratios
    // beside Chrome's failed and unsupported rows are grey dashes too.
    try testing.expectEqual(@as(usize, 4 * (2 + 2 + 2)), std.mem.count(u8, round, "<td class=\"na\">&ndash;</td>"));
    try testing.expect(std.mem.indexOf(u8, round, "<td class=\"n\">&ndash;</td>") == null);
}

test "the headline leaves a browser's failed and not-run rows out of its means, and says so under the table" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var recs: std.ArrayList(journal.Record) = .empty;
    for (0..2) |i| {
        const run: u32 = @intCast(i);
        for ([_][]const u8{ "dom.a", "dom.b", "dom.c" }) |w| {
            try recs.append(a, try rec(a, .{ .round = 14, .name = .crane, .version = "9e612343f15", .workload = w, .run = run, .instr = 2_000_000 }));
            try recs.append(a, try rec(a, .{ .round = 14, .name = .chrome, .version = "160", .workload = w, .run = run, .instr = 1_000_000 }));
        }
        try recs.append(a, try rec(a, .{ .round = 14, .name = .lightpanda, .version = "1.1.0", .workload = "dom.a", .run = run, .instr = 4_000_000 }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .lightpanda, .version = "1.1.0", .workload = "dom.b", .run = run, .status = .timeout }));
        try recs.append(a, try rec(a, .{ .round = 14, .name = .lightpanda, .version = "1.1.0", .workload = "dom.c", .run = run, .status = .unsupported }));
    }
    const m = try report.build(a, recs.items);
    // Lightpanda's mean is over dom.a alone: its failed and unsupported rows are not counted as anything.
    const lp = try headline(a, &m, 14, .lightpanda);
    try testing.expectEqual(@as(usize, 1), lp.instr_n);
    try testing.expectApproxEqAbs(@as(f64, 0.5), lp.instr_ratio.?, 1e-9);
    const ch = try headline(a, &m, 14, .chrome);
    try testing.expectEqual(@as(usize, 3), ch.instr_n);
    const page = (try render(a, .{ .linux = &m }, .{})).index_html;
    const head = page[std.mem.indexOf(u8, page, "id=\"headline\"").?..std.mem.indexOf(u8, page, "id=\"fairness\"").?];
    try testing.expect(std.mem.indexOf(u8, head, "<p class=\"left-out\">A browser&rsquo;s rows that failed or were not run are left out of its means, not counted: Lightpanda 2 (dom.b timeout, dom.c not run).</p>") != null);
}
