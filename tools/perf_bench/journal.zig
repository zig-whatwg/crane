//! The performance journal: one JSON line per (engine, version, workload,
//! run), the only thing the benchmark runner writes and the only thing the
//! report reads (docs/performance.md, "The journal").
//!
//! `Record` IS the format: its field names, their order and their types are
//! what a line holds, and std.json parses a line into it strictly - an
//! unknown field, a missing required one or a value of the wrong type is an
//! error, never a silent default. `validate` then checks what the types
//! cannot say (a status that needs a message, a timed row without samples).
//! The tests at the end pin a line byte for byte; changing the format means
//! changing `format_name` and those tests together.
//!
//! Units: times in milliseconds (f64, rounded to the microsecond when
//! written), memory in bytes (u64). Memory is the engine's whole process
//! set (docs/performance.md, "Memory"): phys_footprint summed over its
//! processes, the figure Activity Monitor calls Memory.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;

/// The format and its version: the first field of every line.
pub const format_name = "crane-perf/1";

pub const EngineName = enum {
    /// Crane's release build: ReleaseSafe throughout (-Dwpt-runner-release).
    /// Every headline compares it.
    crane,
    /// The same release build with only the optimize mode changed: ReleaseFast
    /// throughout, no C sanitizer (-Dwpt-runner-release-fast; the user,
    /// 2026-11-05) - a column of its own beside `crane`, never the headline.
    crane_fast,
    /// An earlier Crane release build (ReleaseSafe, as `crane`), frozen: the
    /// base a Crane-only window times the new Crane (`crane`) against,
    /// alternating with it like any other engine. The user, 2026-11-06: a
    /// re-measurement runs ONLY Crane, beside the previous Crane; the
    /// browsers keep their rows. Its rows name its own commit and modes.
    crane_base,
    /// The frozen binary an earlier round measured as `crane`, run again
    /// unchanged in a later window as its drift control: its rows are
    /// compared with that round's, never with the window's other Crane
    /// builds, so the host's drift between the rounds shows before the new
    /// Crane rows are set beside rows the browsers kept from an earlier round
    /// (the user, 2026-11-06). Its build is whatever that round's was -
    /// round 0's was tuned to its build host's CPU (`target_cpu`).
    crane_control,
    chrome,
    firefox,
    safari,
    lightpanda,
    ladybird,

    /// One of Crane's builds: launched as its own binary, `crane` (a
    /// console frozen before GitHub #549 as the retired `repl`), with
    /// Crane's build identity (commit, modes, V8) in every row.
    pub fn isCrane(e: EngineName) bool {
        return switch (e) {
            .crane, .crane_fast, .crane_base, .crane_control => true,
            .chrome, .firefox, .safari, .lightpanda, .ladybird => false,
        };
    }

    pub fn label(e: EngineName) []const u8 {
        return switch (e) {
            .crane => "Crane",
            .crane_fast => "Crane ReleaseFast",
            .crane_base => "Crane base",
            .crane_control => "Crane control",
            .chrome => "Chrome",
            .firefox => "Firefox",
            .safari => "Safari",
            .lightpanda => "Lightpanda",
            .ladybird => "Ladybird",
        };
    }
};

pub const Status = enum {
    /// The workload ran to its end and its numbers are in the record.
    ok,
    /// The page reported an exception (the message says which).
    @"error",
    /// The page did not finish the workload in its time.
    timeout,
    /// The engine's process ended before the workload did.
    crash,
    /// The engine lacks something the workload needs (the message names it).
    unsupported,
};

/// What a record measures, and so which fields an `ok` record carries.
pub const Kind = enum {
    /// In-page timed samples of `ops` operations each (`wall_ms`), with the
    /// process set's CPU between the workload's marks and its memory.
    timed,
    /// A navigation chain: one cold document load per step (`wall_ms`: from
    /// the document's time origin to its load event) and the footprint after
    /// each (`series`).
    chain,
    /// One page left idle: the settled footprint.
    idle,
    /// From launching the engine to its first page's load mark (`wall_ms`,
    /// one sample): the launcher's and the engine's start-up, reported apart
    /// so that no other row includes it.
    startup,
    /// k engine instances side by side on the idle page: the footprint of
    /// all of them with 1, 2, ... k running (`series`).
    instances,
    /// A Crane-only gc_bench row (no browser equivalent): one process run,
    /// its wall time, instructions retired and peak footprint.
    gc_bench,
    /// Objects made and kept (`perf.retain`, a `retained` page of the
    /// suite): `ops` of them; the process set's footprint before they were
    /// made (`footprint_start`) and after (`footprint_end`), each read after
    /// a collection where the engine lets a page ask for one and the page's
    /// settle time; `wall_ms` the one sample of making them. Its counters:
    /// `forced_gc` (1 when the page could ask for a full collection before
    /// both readings, 0 when it could not), `settle_ms` (the idle time
    /// before each reading), and `js_heap_before` and `js_heap_after` where
    /// the engine tells a page its JS heap.
    retained,
};

pub const Host = struct {
    /// The host's short name (`hostname -s`).
    name: []const u8,
    /// "macOS 26.1 (25B78)".
    os: []const u8,
    arch: []const u8,
    /// "Apple M4 Pro" (machdep.cpu.brand_string).
    cpu: []const u8,
    cores: u32,
    memory_bytes: u64,
};

pub const Engine = struct {
    name: EngineName,
    /// The engine's own version: Chrome's "157.0.8103.38"; Crane's commit.
    version: []const u8,
    /// How the binary was built: Crane's modes and allocator, a browser's
    /// release channel ("Chrome for Testing stable").
    build: []const u8,
    /// Crane: the commit the binary was built from.
    commit: ?[]const u8 = null,
    /// Crane: the optimize modes (root, Crane modules, C libraries, C
    /// sanitizer).
    optimize: ?[]const u8 = null,
    /// Crane: the CPU its code was generated for, as `-Dcpu` spells it
    /// ("apple_m1"; "apple_m4 (native)" for a build that took its build
    /// host's CPU) - tests/wpt_runner/build_mode.zig `writeCpu`, read from
    /// the build's crane.modes (repl.modes before GitHub #549) into its
    /// pin. Absent from rows written before
    /// it was recorded (round 0).
    target_cpu: ?[]const u8 = null,
    /// Crane: the V8 it links ("13.1.203 static").
    v8: ?[]const u8 = null,
    /// The executable launched.
    binary: []const u8,
    binary_sha256: []const u8,
    /// Every argument it was launched with but the page's URL.
    flags: []const []const u8,
};

pub const Memory = struct {
    /// phys_footprint summed over the engine's processes at the workload's
    /// first mark, at its last, and the most any 50 ms sample between them
    /// saw (a whole-run row: launch to end).
    footprint_start: u64,
    footprint_end: u64,
    footprint_peak: u64,
    /// Resident size summed at the last mark (counts shared pages once per
    /// process: for reference only).
    resident_end: u64,
    /// How many processes the set had at the last mark.
    processes: u32,
    /// The footprint once the workload's teardown ran and the page was
    /// left alone for the settle time (`--settle-ms`): what it kept, steady,
    /// beside `footprint_end` (right after its last sample) and the peak. For
    /// a page's own row, at its done mark after the settle time.
    footprint_settled: ?u64 = null,
    /// A memory-only pass run with `perf_bench run --collected` (a lane's
    /// cost pair, never a published round): the footprint once more, after
    /// the settled reading, a full collection the page asked for
    /// (`TestUtils.gc()` twice) and the settle time again - what the
    /// workload keeps once its garbage is gone, which the collector's
    /// schedule cannot choose (cost.zig). Absent from every other row: the
    /// format's name stays, a line without the field is byte for byte what
    /// it was, and a perf_bench from before 2026-11-17 reads every journal
    /// but a collected pass's.
    footprint_collected: ?u64 = null,
    /// macOS: the kernel's high-water mark of the set's footprint over the
    /// same span as `footprint_peak` - begin to end for a timed workload
    /// (its interval started again at the begin mark), the launch for a
    /// page's own row - with every transient peak a 50 ms sampler can miss
    /// ([ruling tools3-2], queue 81: observers.intersection-construct's
    /// sampled peak spread 56.3-68.9 MB over identical launches). Summed
    /// over the set's processes, so exact for one process (Crane) and an
    /// upper bound for several. Absent where the host keeps no such mark: a
    /// line without the field is byte for byte what it was.
    footprint_peak_hw: ?u64 = null,
};

/// A timed row's warm-up (tests/perf/harness.js): the untimed runs before
/// its begin mark. The run asks for at least `min_runs` of them
/// (`--warmup`) lasting at least `min_ms` in all (`--warmup-ms`), and
/// `runs` and `ms` are what the page ran - from the first run's start to
/// the last one's end. A floor in time as well as in runs, as criterion's
/// warm_up_time, JMH's timed warm-up iterations and Google Benchmark's
/// min_warmup_time have one: after the idle time before a workload the
/// CPU's clock is still rising, and a workload whose runs are short was
/// otherwise timed on the rise (GitHub #76, lane netthread1's probe of
/// 2026-12-02 - docs/performance.md, "What each workload measures").
/// Absent from rows written before it was recorded: a line without it is
/// byte for byte what it was.
pub const Warmup = struct {
    min_runs: u32,
    min_ms: f64,
    runs: u32,
    ms: f64,
};

pub const Record = struct {
    format: []const u8,
    /// The perf round (0 is the baseline before any perf change).
    round: u32,
    /// When the engine was launched, UTC, RFC 3339 ("2026-11-05T18:00:00Z").
    time: []const u8,
    host: Host,
    engine: Engine,
    /// The page, relative to tests/perf/.
    page: []const u8,
    /// "dom.getter-loop": a group, a dot, a name; lowercase.
    workload: []const u8,
    kind: Kind,
    /// Which launch of this engine on this page (0, 1, ...).
    run: u32,
    status: Status,
    message: ?[]const u8 = null,
    /// Operations per timed sample.
    ops: u64 = 0,
    /// timed: the warm-up before the samples, where the harness reports it
    /// (`Warmup`).
    warmup: ?Warmup = null,
    /// Wall time of each sample (timed), step (chain) or run (startup,
    /// gc_bench), in milliseconds.
    wall_ms: []const f64 = &.{},
    /// CPU (user + system) of the process set between the workload's marks.
    cpu_ms: ?f64 = null,
    /// Instructions retired by the process set between the marks, where the
    /// host counts them.
    instructions: ?u64 = null,
    /// CPU cycles the process set ran between the marks, where the host
    /// counts them (macOS: `ri_cycles`; Linux counts none, and the field is
    /// left out, as `instructions` is). Over `cpu_ms`, the clock the
    /// workload ran at: a time that moves with the same instructions and
    /// cycles moved with the clock, not with the code (GitHub #76). Absent
    /// from rows written before it was recorded.
    cycles: ?u64 = null,
    memory: ?Memory = null,
    /// chain: the footprint after each step; instances: with 1..k running.
    series: []const u64 = &.{},
    /// Figures beyond the common ones, by name: a gc_bench row's retained
    /// bytes per cycle, engine heap and live handles (Crane only); a
    /// retained row's collection and JS heap (`Kind.retained`); and on
    /// every record of a collected pass that has a collected figure,
    /// `pressure_notice`: 1 when the critical memory-pressure notice was
    /// answered before it was read, 0 when it was not (runner.zig
    /// `annotatePressure`, [ruling perf-2]).
    counters: []const Counter = &.{},
    /// From launch to the page's load mark.
    launch_ms: ?f64 = null,
};

pub const Counter = struct {
    name: []const u8,
    value: f64,
};

pub const ValidationError = error{
    WrongFormat,
    BadTime,
    BadWorkloadName,
    BadPage,
    MissingVersion,
    BadSha256,
    MissingBuildIdentity,
    MissingMessage,
    MissingSamples,
    MissingOps,
    MissingCpu,
    MissingMemory,
    BadSeries,
    NegativeOrNonFinite,
    PeakBelowSample,
    BadWarmup,
};

/// What the types alone cannot say about a record.
pub fn validate(r: Record) ValidationError!void {
    if (!std.mem.eql(u8, r.format, format_name)) return error.WrongFormat;
    if (!isTime(r.time)) return error.BadTime;
    if (!isWorkloadName(r.workload)) return error.BadWorkloadName;
    if (r.page.len == 0 or r.page[0] == '/' or std.mem.indexOf(u8, r.page, "..") != null) return error.BadPage;
    if (r.engine.version.len == 0 or r.engine.build.len == 0) return error.MissingVersion;
    if (!isSha256(r.engine.binary_sha256)) return error.BadSha256;
    // Crane's build identity: what the comparison rule requires (the
    // release build, never the correctness runner).
    if (r.engine.name.isCrane()) {
        if (r.engine.commit == null or r.engine.optimize == null or r.engine.v8 == null) return error.MissingBuildIdentity;
    }
    for (r.wall_ms) |v| try nonNegative(v);
    if (r.cpu_ms) |v| try nonNegative(v);
    if (r.warmup) |wu| {
        try nonNegative(wu.min_ms);
        try nonNegative(wu.ms);
        // Only a timed row warms up (harness.js runs no other kind's).
        if (r.kind != .timed) return error.BadWarmup;
        // The floor the run asked for, honoured: at least so many runs, for
        // at least so long (collector.zig fails a row whose page did not).
        if (wu.runs < wu.min_runs or wu.ms < wu.min_ms) return error.BadWarmup;
    }
    if (r.launch_ms) |v| try nonNegative(v);
    if (r.memory) |m| {
        if (m.footprint_peak < m.footprint_end or m.footprint_peak < m.footprint_start) return error.PeakBelowSample;
    }
    if (r.status != .ok) {
        if (r.message == null or r.message.?.len == 0) return error.MissingMessage;
        return;
    }
    switch (r.kind) {
        .timed => {
            if (r.wall_ms.len == 0) return error.MissingSamples;
            if (r.ops == 0) return error.MissingOps;
            if (r.cpu_ms == null) return error.MissingCpu;
            if (r.memory == null) return error.MissingMemory;
        },
        .chain => {
            if (r.wall_ms.len == 0) return error.MissingSamples;
            if (r.series.len != r.wall_ms.len) return error.BadSeries;
            if (r.memory == null) return error.MissingMemory;
        },
        .idle => if (r.memory == null) return error.MissingMemory,
        .startup => if (r.wall_ms.len != 1) return error.MissingSamples,
        .instances => if (r.series.len < 2) return error.BadSeries,
        .gc_bench => {
            if (r.wall_ms.len != 1) return error.MissingSamples;
            if (r.memory == null) return error.MissingMemory;
        },
        .retained => {
            if (r.ops == 0) return error.MissingOps;
            if (r.wall_ms.len != 1) return error.MissingSamples;
            if (r.memory == null) return error.MissingMemory;
        },
    }
}

fn nonNegative(v: f64) ValidationError!void {
    if (!std.math.isFinite(v) or v < 0) return error.NegativeOrNonFinite;
}

/// "2026-11-05T18:00:00Z", optionally with a fraction of a second.
pub fn isTime(s: []const u8) bool {
    if (s.len < 20 or s[s.len - 1] != 'Z') return false;
    const shape = "dddd-dd-ddTdd:dd:dd";
    for (shape, 0..) |c, i| {
        if (c == 'd') {
            if (!std.ascii.isDigit(s[i])) return false;
        } else if (s[i] != c) return false;
    }
    const rest = s[shape.len .. s.len - 1];
    if (rest.len == 0) return true;
    if (rest[0] != '.' or rest.len < 2) return false;
    for (rest[1..]) |c| if (!std.ascii.isDigit(c)) return false;
    return true;
}

/// A group and a name, dot-separated, of [a-z0-9-] ("dom.getter-loop",
/// "load.news").
pub fn isWorkloadName(s: []const u8) bool {
    const dot = std.mem.indexOfScalar(u8, s, '.') orelse return false;
    if (dot == 0 or dot == s.len - 1) return false;
    for (s, 0..) |c, i| {
        const ok = (c >= 'a' and c <= 'z') or std.ascii.isDigit(c) or c == '-' or (c == '.' and i > 0 and s[i - 1] != '.');
        if (!ok) return false;
    }
    return true;
}

pub fn isSha256(s: []const u8) bool {
    if (s.len != 64) return false;
    for (s) |c| if (!std.ascii.isDigit(c) and !(c >= 'a' and c <= 'f')) return false;
    return true;
}

pub const ParseError = std.json.ParseError(std.json.Scanner) || ValidationError;

/// One line, strictly: unknown fields and missing required ones fail.
/// Strings point into `line` or `arena`.
pub fn parseLine(arena: Allocator, line: []const u8) ParseError!Record {
    const r = try std.json.parseFromSliceLeaky(Record, arena, line, .{});
    try validate(r);
    return r;
}

/// Where a journal failed to read: its 1-based line and why.
pub const Failure = struct {
    line: usize = 0,
    err: anyerror = error.None,
};

/// Every record of a journal (blank lines skipped). On a bad line, `failure`
/// says which and why, and the error is returned.
pub fn parseJournal(arena: Allocator, bytes: []const u8, failure: *Failure) ![]Record {
    var out: std.ArrayList(Record) = .empty;
    var it = std.mem.splitScalar(u8, bytes, '\n');
    var n: usize = 0;
    while (it.next()) |raw| {
        n += 1;
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        const r = parseLine(arena, line) catch |err| {
            failure.* = .{ .line = n, .err = err };
            return err;
        };
        try out.append(arena, r);
    }
    return out.items;
}

/// `r` as one line, newline included. Times are rounded to the microsecond
/// first, so a line carries no float noise.
pub fn writeLine(w: *Io.Writer, r: Record) Io.Writer.Error!void {
    var buf: [max_samples]f64 = undefined;
    var copy = r;
    if (r.wall_ms.len <= max_samples) {
        for (r.wall_ms, 0..) |v, i| buf[i] = roundUs(v);
        copy.wall_ms = buf[0..r.wall_ms.len];
    }
    if (r.cpu_ms) |v| copy.cpu_ms = roundUs(v);
    if (r.launch_ms) |v| copy.launch_ms = roundUs(v);
    if (r.warmup) |wu| copy.warmup.?.ms = roundUs(wu.ms);
    try std.json.Stringify.value(copy, .{ .emit_null_optional_fields = false }, w);
    try w.writeByte('\n');
}

/// The most samples one record carries rounded (more are written as they are).
pub const max_samples = 256;

pub fn roundUs(ms: f64) f64 {
    return @round(ms * 1000.0) / 1000.0;
}

// ============================================================================
// Tests: they pin the format
// ============================================================================

const testing = std.testing;

const sample_host: Host = .{ .name = "chat", .os = "macOS 26.1 (25B78)", .arch = "aarch64", .cpu = "Apple M4 Pro", .cores = 14, .memory_bytes = 68719476736 };

const sample_crane: Engine = .{
    .name = .crane,
    .version = "e7101e588f1",
    .build = "release: ReleaseSafe everywhere, C .trap, libc malloc",
    .commit = "e7101e588f1",
    .optimize = "root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap",
    .v8 = "13.1.203 static",
    .binary = "zig-out/bin/crane",
    .binary_sha256 = "6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f",
    .flags = &.{ "--proxy=direct", "--remote-debugging-port=off", "--mcp-port=off" },
};

fn sampleTimed() Record {
    return .{
        .format = format_name,
        .round = 0,
        .time = "2026-11-05T18:00:00Z",
        .host = sample_host,
        .engine = sample_crane,
        .page = "workloads/attributes.html",
        .workload = "dom.getter-loop",
        .kind = .timed,
        .run = 2,
        .status = .ok,
        .ops = 100000,
        .wall_ms = &.{ 12.5, 12.25 },
        .cpu_ms = 25.0,
        .memory = .{ .footprint_start = 1000, .footprint_end = 1200, .footprint_peak = 1300, .resident_end = 5000, .processes = 1 },
        .launch_ms = 310.5,
    };
}

/// The line `sampleTimed` writes: the format, byte for byte.
const golden_timed =
    \\{"format":"crane-perf/1","round":0,"time":"2026-11-05T18:00:00Z","host":{"name":"chat","os":"macOS 26.1 (25B78)","arch":"aarch64","cpu":"Apple M4 Pro","cores":14,"memory_bytes":68719476736},"engine":{"name":"crane","version":"e7101e588f1","build":"release: ReleaseSafe everywhere, C .trap, libc malloc","commit":"e7101e588f1","optimize":"root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap","v8":"13.1.203 static","binary":"zig-out/bin/crane","binary_sha256":"6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f","flags":["--proxy=direct","--remote-debugging-port=off","--mcp-port=off"]},"page":"workloads/attributes.html","workload":"dom.getter-loop","kind":"timed","run":2,"status":"ok","ops":100000,"wall_ms":[12.5,12.25],"cpu_ms":25,"memory":{"footprint_start":1000,"footprint_end":1200,"footprint_peak":1300,"resident_end":5000,"processes":1},"series":[],"counters":[],"launch_ms":310.5}
    \\
;

test "a timed record is written as exactly the pinned line" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, sampleTimed());
    try testing.expectEqualStrings(golden_timed, out.written());
}

test "a collected pass's row carries the footprint after a collection; every other line is what it was" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    // The pinned line has no such field (the test above), and reads with none.
    const plain = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_timed, "\n"));
    try testing.expectEqual(@as(?u64, null), plain.memory.?.footprint_collected);
    var r = sampleTimed();
    r.memory.?.footprint_settled = 1150;
    r.memory.?.footprint_collected = 1100;
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, r);
    try testing.expect(std.mem.indexOf(u8, out.written(), "\"processes\":1,\"footprint_settled\":1150,\"footprint_collected\":1100}") != null);
    const back = try parseLine(arena.allocator(), std.mem.trimEnd(u8, out.written(), "\n"));
    try testing.expectEqual(@as(?u64, 1100), back.memory.?.footprint_collected);
    try testing.expectEqual(@as(?u64, 1150), back.memory.?.footprint_settled);
}

test "a row with the kernel's high-water mark carries it last in its memory; every other line is what it was ([ruling tools3-2])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const plain = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_timed, "\n"));
    try testing.expectEqual(@as(?u64, null), plain.memory.?.footprint_peak_hw);
    var r = sampleTimed();
    r.memory.?.footprint_peak_hw = 2048;
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, r);
    try testing.expect(std.mem.indexOf(u8, out.written(), "\"processes\":1,\"footprint_peak_hw\":2048}") != null);
    const back = try parseLine(arena.allocator(), std.mem.trimEnd(u8, out.written(), "\n"));
    try testing.expectEqual(@as(?u64, 2048), back.memory.?.footprint_peak_hw);
}

test "a timed row's warm-up and cycles: written beside their neighbours; a line without them is what it was" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    // The pinned line has neither (the first test), and reads with neither.
    const plain = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_timed, "\n"));
    try testing.expectEqual(@as(?Warmup, null), plain.warmup);
    try testing.expectEqual(@as(?u64, null), plain.cycles);
    var r = sampleTimed();
    r.instructions = 1_000_000;
    r.cycles = 400_000;
    r.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 41, .ms = 203.4567891 };
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, r);
    // The warm-up after the operations, before the samples; the cycles after
    // the instructions; the warm-up's time rounded to the microsecond.
    try testing.expect(std.mem.indexOf(u8, out.written(), "\"ops\":100000,\"warmup\":{\"min_runs\":3,\"min_ms\":200,\"runs\":41,\"ms\":203.457},\"wall_ms\":[12.5,12.25],\"cpu_ms\":25,\"instructions\":1000000,\"cycles\":400000,\"memory\":") != null);
    const back = try parseLine(arena.allocator(), std.mem.trimEnd(u8, out.written(), "\n"));
    try testing.expectEqual(@as(?u64, 400_000), back.cycles);
    try testing.expectEqual(@as(u32, 41), back.warmup.?.runs);
    try testing.expectEqual(@as(f64, 203.457), back.warmup.?.ms);
    try testing.expectEqual(@as(u32, 3), back.warmup.?.min_runs);
    try testing.expectEqual(@as(f64, 200), back.warmup.?.min_ms);
}

test "validation: a warm-up honours the floor the run asked for, and only a timed row has one" {
    var r = sampleTimed();
    // Exactly the floor honours it.
    r.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 3, .ms = 200 };
    try validate(r);
    // Fewer runs than asked.
    r.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 2, .ms = 250 };
    try testing.expectError(error.BadWarmup, validate(r));
    // Not as long as asked.
    r.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 7, .ms = 199.9 };
    try testing.expectError(error.BadWarmup, validate(r));
    // A time that is not one.
    r.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 7, .ms = std.math.nan(f64) };
    try testing.expectError(error.NegativeOrNonFinite, validate(r));
    r.warmup = .{ .min_runs = 3, .min_ms = -1, .runs = 7, .ms = 10 };
    try testing.expectError(error.NegativeOrNonFinite, validate(r));
    // A floor of no time is the count alone (`--warmup-ms=0`).
    r.warmup = .{ .min_runs = 3, .min_ms = 0, .runs = 3, .ms = 9.5 };
    try validate(r);
    // A row that failed says why; it carries no warm-up to check.
    r = sampleTimed();
    r.status = .@"error";
    r.message = "fetch.loopback-stream: the page did not warm up for the floor the run asked";
    try validate(r);
    // Only a timed row warms up.
    var kept = sampleRetained();
    kept.warmup = .{ .min_runs = 3, .min_ms = 200, .runs = 3, .ms = 200 };
    try testing.expectError(error.BadWarmup, validate(kept));
}

test "the pinned line reads back into the same record" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const r = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_timed, "\n"));
    try testing.expectEqual(EngineName.crane, r.engine.name);
    try testing.expectEqualStrings("dom.getter-loop", r.workload);
    try testing.expectEqual(Kind.timed, r.kind);
    try testing.expectEqual(@as(u64, 100000), r.ops);
    try testing.expectEqualSlices(f64, &.{ 12.5, 12.25 }, r.wall_ms);
    try testing.expectEqual(@as(?f64, 25), r.cpu_ms);
    try testing.expectEqual(@as(u64, 1300), r.memory.?.footprint_peak);
    try testing.expectEqualStrings("13.1.203 static", r.engine.v8.?);
    try testing.expectEqual(@as(?[]const u8, null), r.message);
}

test "an unknown field, a missing field or a wrong type is an error, not a default" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const line = std.mem.trimEnd(u8, golden_timed, "\n");
    // An unknown field.
    const extra = try std.mem.concat(a, u8, &.{ line[0 .. line.len - 1], ",\"surprise\":1}" });
    try testing.expectError(error.UnknownField, parseLine(a, extra));
    // A required field missing: the round.
    const missing = try std.mem.replaceOwned(u8, a, line, "\"round\":0,", "");
    try testing.expectError(error.MissingField, parseLine(a, missing));
    // A status the format does not have.
    const bad_status = try std.mem.replaceOwned(u8, a, line, "\"status\":\"ok\"", "\"status\":\"fine\"");
    try testing.expectError(error.InvalidEnumTag, parseLine(a, bad_status));
    // An engine the format does not have.
    const bad_engine = try std.mem.replaceOwned(u8, a, line, "\"name\":\"crane\"", "\"name\":\"netscape\"");
    try testing.expectError(error.InvalidEnumTag, parseLine(a, bad_engine));
}

test "validation: what the types cannot say" {
    var r = sampleTimed();
    try validate(r);

    r.format = "crane-perf/2";
    try testing.expectError(error.WrongFormat, validate(r));
    r = sampleTimed();
    r.time = "2026-11-05 18:00:00";
    try testing.expectError(error.BadTime, validate(r));
    r = sampleTimed();
    r.workload = "GetterLoop";
    try testing.expectError(error.BadWorkloadName, validate(r));
    r = sampleTimed();
    r.page = "../etc/passwd";
    try testing.expectError(error.BadPage, validate(r));
    r = sampleTimed();
    r.engine.binary_sha256 = "abc";
    try testing.expectError(error.BadSha256, validate(r));
    // Crane rows name their build: the comparison rule is the release build.
    r = sampleTimed();
    r.engine.v8 = null;
    try testing.expectError(error.MissingBuildIdentity, validate(r));
    // A browser row needs no Crane build identity.
    r = sampleTimed();
    r.engine = .{ .name = .chrome, .version = "157.0.8103.38", .build = "Chrome for Testing stable", .binary = "chrome", .binary_sha256 = "abababababababababababababababababababababababababababababababab", .flags = &.{"--headless=new"} };
    try validate(r);
    // A failed row says why, and needs no numbers.
    r = sampleTimed();
    r.status = .timeout;
    try testing.expectError(error.MissingMessage, validate(r));
    r.message = "no end mark in 300 s";
    r.wall_ms = &.{};
    r.memory = null;
    try validate(r);
    // An ok timed row needs samples, ops, CPU and memory.
    r = sampleTimed();
    r.wall_ms = &.{};
    try testing.expectError(error.MissingSamples, validate(r));
    r = sampleTimed();
    r.ops = 0;
    try testing.expectError(error.MissingOps, validate(r));
    r = sampleTimed();
    r.cpu_ms = null;
    try testing.expectError(error.MissingCpu, validate(r));
    r = sampleTimed();
    r.memory = null;
    try testing.expectError(error.MissingMemory, validate(r));
    r = sampleTimed();
    r.wall_ms = &.{ 1.0, -2.0 };
    try testing.expectError(error.NegativeOrNonFinite, validate(r));
    r = sampleTimed();
    r.memory.?.footprint_peak = 10;
    try testing.expectError(error.PeakBelowSample, validate(r));
}

test "validation: each kind's own fields" {
    var r = sampleTimed();
    r.kind = .chain;
    r.workload = "load.news";
    r.wall_ms = &.{ 40.0, 38.0 };
    r.series = &.{ 1000, 1100 };
    try validate(r);
    r.series = &.{1000};
    try testing.expectError(error.BadSeries, validate(r));

    r = sampleTimed();
    r.kind = .startup;
    r.wall_ms = &.{300.0};
    try validate(r);
    r.wall_ms = &.{ 300.0, 1.0 };
    try testing.expectError(error.MissingSamples, validate(r));

    r = sampleTimed();
    r.kind = .instances;
    r.series = &.{ 1000, 2000, 3000 };
    try validate(r);
    r.series = &.{1000};
    try testing.expectError(error.BadSeries, validate(r));

    r = sampleTimed();
    r.kind = .idle;
    r.wall_ms = &.{};
    try validate(r);
    r.memory = null;
    try testing.expectError(error.MissingMemory, validate(r));
}

fn sampleRetained() Record {
    var r = sampleTimed();
    r.page = "memory/elements-detached-div.html";
    r.workload = "elements.detached-div";
    r.kind = .retained;
    r.run = 0;
    r.ops = 100000;
    r.wall_ms = &.{41.5};
    r.cpu_ms = null;
    r.memory = .{ .footprint_start = 50_000_000, .footprint_end = 324_000_000, .footprint_peak = 330_000_000, .resident_end = 400_000_000, .processes = 1 };
    r.counters = &.{.{ .name = "forced_gc", .value = 1 }};
    r.launch_ms = null;
    return r;
}

/// The line `sampleRetained` writes: a retained row, byte for byte.
const golden_retained =
    \\{"format":"crane-perf/1","round":0,"time":"2026-11-05T18:00:00Z","host":{"name":"chat","os":"macOS 26.1 (25B78)","arch":"aarch64","cpu":"Apple M4 Pro","cores":14,"memory_bytes":68719476736},"engine":{"name":"crane","version":"e7101e588f1","build":"release: ReleaseSafe everywhere, C .trap, libc malloc","commit":"e7101e588f1","optimize":"root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap","v8":"13.1.203 static","binary":"zig-out/bin/crane","binary_sha256":"6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f6472fd2f","flags":["--proxy=direct","--remote-debugging-port=off","--mcp-port=off"]},"page":"memory/elements-detached-div.html","workload":"elements.detached-div","kind":"retained","run":0,"status":"ok","ops":100000,"wall_ms":[41.5],"memory":{"footprint_start":50000000,"footprint_end":324000000,"footprint_peak":330000000,"resident_end":400000000,"processes":1},"series":[],"counters":[{"name":"forced_gc","value":1}]}
    \\
;

test "a retained row: the objects made, the footprint before and after, and its counters" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, sampleRetained());
    try testing.expectEqualStrings(golden_retained, out.written());
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const back = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_retained, "\n"));
    try testing.expectEqual(Kind.retained, back.kind);
    try testing.expectEqual(@as(u64, 100000), back.ops);
    try testing.expectEqual(@as(u64, 50_000_000), back.memory.?.footprint_start);
    // An ok retained row needs its count, its one sample and its memory;
    // no CPU (nothing is timed between marks).
    var r = sampleRetained();
    try validate(r);
    r.ops = 0;
    try testing.expectError(error.MissingOps, validate(r));
    r = sampleRetained();
    r.wall_ms = &.{};
    try testing.expectError(error.MissingSamples, validate(r));
    r = sampleRetained();
    r.memory = null;
    try testing.expectError(error.MissingMemory, validate(r));
    // A failed one says why.
    r = sampleRetained();
    r.status = .@"error";
    r.memory = null;
    try testing.expectError(error.MissingMessage, validate(r));
    r.message = "the page reported an error";
    try validate(r);
}

test "a journal reads line by line and names the line that fails" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const line = std.mem.trimEnd(u8, golden_timed, "\n");
    const two = try std.mem.concat(a, u8, &.{ line, "\n\n", line, "\n" });
    var failure: Failure = .{};
    const records = try parseJournal(a, two, &failure);
    try testing.expectEqual(@as(usize, 2), records.len);

    const bad = try std.mem.concat(a, u8, &.{ line, "\n", "{\"format\":1}\n" });
    try testing.expectError(error.UnexpectedToken, parseJournal(a, bad, &failure));
    try testing.expectEqual(@as(usize, 2), failure.line);
}

test "Crane ReleaseFast is an engine of its own, with Crane's build identity" {
    // The user, 2026-11-05 ("yes"): round 0 also times a ReleaseFast Crane,
    // its own labelled column beside the release build (ReleaseSafe).
    try testing.expectEqualStrings("Crane ReleaseFast", EngineName.crane_fast.label());
    try testing.expectEqualStrings("Crane", EngineName.crane.label());
    try testing.expect(EngineName.crane_fast.isCrane());
    try testing.expect(EngineName.crane.isCrane());
    try testing.expect(!EngineName.chrome.isCrane());
    try testing.expect(!EngineName.lightpanda.isCrane());

    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const line = try std.mem.replaceOwned(u8, a, std.mem.trimEnd(u8, golden_timed, "\n"), "\"name\":\"crane\"", "\"name\":\"crane_fast\"");
    const r = try parseLine(a, line);
    try testing.expectEqual(EngineName.crane_fast, r.engine.name);
    // Its rows name their build as Crane's do: commit, modes, V8.
    var no_modes = r;
    no_modes.engine.optimize = null;
    try testing.expectError(error.MissingBuildIdentity, validate(no_modes));
}

test "Crane's base is an engine of its own: an earlier Crane release build, with its build identity" {
    // The user, 2026-11-06: a re-measurement runs ONLY Crane - the new
    // Crane alternating with the frozen previous one as the comparison base
    // (lane perf2's Crane-only window). The base is a Crane build, its own
    // engine and column, and its rows name its commit and modes.
    try testing.expectEqualStrings("Crane base", EngineName.crane_base.label());
    try testing.expect(EngineName.crane_base.isCrane());

    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const named = try std.mem.replaceOwned(u8, a, std.mem.trimEnd(u8, golden_timed, "\n"), "\"name\":\"crane\"", "\"name\":\"crane_base\"");
    const line = try std.mem.replaceOwned(u8, a, named, "e7101e588f1", "9b0f1b1f382");
    const r = try parseLine(a, line);
    try testing.expectEqual(EngineName.crane_base, r.engine.name);
    try testing.expectEqualStrings("9b0f1b1f382", r.engine.commit.?);
    try testing.expect(std.mem.startsWith(u8, r.engine.optimize.?, "root ReleaseSafe"));
    try validate(r);
    var no_commit = r;
    no_commit.engine.commit = null;
    try testing.expectError(error.MissingBuildIdentity, validate(no_commit));
}

test "a Crane row names its build's CPU target, and a row written before it was recorded still reads" {
    // The user, 2026-11-06: the published Crane numbers use one fixed CPU
    // target (-Dcpu=apple_m1), and the build identity says which.
    var r = sampleTimed();
    r.engine.target_cpu = "apple_m1";
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, r);
    const want = try std.mem.replaceOwned(u8, testing.allocator, golden_timed, "sanitize_c trap\",\"v8\"", "sanitize_c trap\",\"target_cpu\":\"apple_m1\",\"v8\"");
    defer testing.allocator.free(want);
    try testing.expectEqualStrings(want, out.written());
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const back = try parseLine(arena.allocator(), std.mem.trimEnd(u8, want, "\n"));
    try testing.expectEqualStrings("apple_m1", back.engine.target_cpu.?);
    // Round 0's rows have none: they read, with none.
    const old = try parseLine(arena.allocator(), std.mem.trimEnd(u8, golden_timed, "\n"));
    try testing.expectEqual(@as(?[]const u8, null), old.engine.target_cpu);
}

test "Crane's control is an engine of its own: an earlier round's binary, with its build identity" {
    try testing.expectEqualStrings("Crane control", EngineName.crane_control.label());
    try testing.expect(EngineName.crane_control.isCrane());
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const line = try std.mem.replaceOwned(u8, a, std.mem.trimEnd(u8, golden_timed, "\n"), "\"name\":\"crane\"", "\"name\":\"crane_control\"");
    const r = try parseLine(a, line);
    try testing.expectEqual(EngineName.crane_control, r.engine.name);
    var no_v8 = r;
    no_v8.engine.v8 = null;
    try testing.expectError(error.MissingBuildIdentity, validate(no_v8));
}

test "times are written rounded to the microsecond" {
    var r = sampleTimed();
    r.wall_ms = &.{12.3456789};
    r.cpu_ms = 1.0000004;
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLine(&out.writer, r);
    try testing.expect(std.mem.indexOf(u8, out.written(), "\"wall_ms\":[12.346]") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "\"cpu_ms\":1,") != null);
}

test "names: workloads and times" {
    try testing.expect(isWorkloadName("dom.getter-loop"));
    try testing.expect(isWorkloadName("gc-bench.stream-reader"));
    try testing.expect(!isWorkloadName("dom"));
    try testing.expect(!isWorkloadName(".x"));
    try testing.expect(!isWorkloadName("dom..x"));
    try testing.expect(!isWorkloadName("Dom.x"));
    try testing.expect(isTime("2026-11-05T18:00:00.123Z"));
    try testing.expect(!isTime("2026-11-05T18:00:00.Z"));
    try testing.expect(!isTime("2026-11-05T18:00:00+00:00"));
}

test "Ladybird is a browser engine in the journal format" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const line =
        \\{"format":"crane-perf/1","round":0,"time":"2026-11-25T18:00:00Z","host":{"name":"chat","os":"macOS 26.1 (25B78)","arch":"aarch64","cpu":"Apple M4 Pro","cores":14,"memory_bytes":68719476736},"engine":{"name":"ladybird","version":"2026.47.8","build":"Ladybird Alpha","binary":"/b/Ladybird","binary_sha256":"abababababababababababababababababababababababababababababababab","flags":["WebDriver","--headless","--listen-address","127.0.0.1","--port","<port>","--profile-path","<profile>"]},"page":"workloads/attributes.html","workload":"dom.getter-loop","kind":"timed","run":0,"status":"ok","ops":100000,"wall_ms":[12.5],"cpu_ms":25,"memory":{"footprint_start":1000,"footprint_end":1200,"footprint_peak":1300,"resident_end":5000,"processes":6},"series":[],"counters":[],"launch_ms":310.5}
    ;
    const r = try parseLine(a, line);
    try testing.expectEqualStrings("Ladybird", r.engine.name.label());
    try testing.expect(!r.engine.name.isCrane());
}
