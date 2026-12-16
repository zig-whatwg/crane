//! `wpt_ab`: a lane's WPT A/B, run the way .claude/rules/wpt-workflow.md
//! says, in one committed tool (lane tool1-ab, 2026-11-25). It replaces the
//! A/B scripts the lanes copied from each other (mem1's wptab.sh -> maj1 ->
//! cs1 -> core1 -> bind1's ab.sh; hard1's abfull.sh), whose faults it exists
//! to refuse:
//!
//! - a runner given no file runs EVERY test of the tree: hard1-usp's
//!   targeted url/ A/B took its timer files from the targeted list, got
//!   none, and ran the whole tree as "timers" for 70 minutes on server1
//!   (2026-11-25). Every step here refuses an empty file list, and the
//!   timer files come from the WHOLE worklist - a worklist without one
//!   skips the step with a line, never "all";
//! - pass counts come from the journals' records (a file's status and its
//!   passed subtests), never from grepping a log;
//! - each side's journal is counted against the list before any verdict: a
//!   record for every listed file, none twice, none unlisted;
//! - the compare blocks each lane re-typed in Python are this file, on
//!   build_compare.zig's readers of the journal and the result streams.
//!
//!   wpt_ab --tip=<frozen dir> --tip-commit=<sha>
//!          (--base=<frozen dir> --base-commit=<sha> | --base-generation=<frozen generation dir>
//!           | --base-shared=<main sha> --store=<root>)
//!          --out=<dir> [--out-exists=refuse|move-aside]
//!          (--dirs=<prefix,...> | --full) [--sample] [--extra-dirs=<prefix,...>] [--files=<list file>]
//!          [--crane-tests=<path,...>]
//!          [--steps=ab,bug,rerun,timers,verify[,verifybase]] [--runners=16] [--reruns=3]
//!          [--timers=3] [--verify-repeat=10] [--wpt-root=<dir>] [--measure=<crane-measure.sh>]
//!          [--label=<lane>] [--stop-file=<f> ...] [--dry-run]
//!
//! A frozen dir holds the runners of one tree: wpt_runner,
//! wpt_runner_bug_finding and wpt_build_compare with a SHA256SUMS over them
//! (in <dir>/zig-out/bin or in <dir> itself) - and over the snapshot file a
//! runner from before GitHub #211 read beside itself; a later one carries its
//! snapshot inside - and
//! worklist.txt, wpt_build_differences.txt and BUILD_INFO (naming its
//! commit) in <dir> - and, for the side the bug-finding runner runs (the
//! tip), that tree's wpt_handle_leaks_baseline.txt, which its handle gate
//! reads (`--handle-baseline`: the runs' directory is the WPT tree, which
//! has no tools/), and its wpt_handle_unsettled.txt, which the compare
//! reads (`--unsettled`). A frozen generation (~/crane-frozen/main-<sha>) is a
//! frozen dir with its full run's journal and result streams in full/: as
//! the base, only the tip runs, and the base is that run, read for the
//! listed files.
//!
//! A SHARED BASE (`--base-shared`, lane abfast1; the user's decision of
//! 2026-12-09, "go 1+2": run main's side once per main commit and share it
//! between lanes; [rulings abfast1-1, -2, -4]) is the host's store for one
//! main commit, `<store>/<sha>/`: a frozen dir (`frozen/`, the base side),
//! the base runs made so far (`parts/NNN/`, each a run's journal and result
//! streams) and a MANIFEST naming, per file, the part that holds its run -
//! keyed by the host, the store's one frozen runner, the runner count, the
//! file's served bytes and its fingerprint (the host's fonts, the harness,
//! and for a Crane test the Crane helpers). The window reads every compared
//! file the store holds, runs the rest on the store's runner first and adds
//! them as a new part, then runs the tip. Its base ran at another time, so
//! every file that changed is run again on BOTH sides in this window,
//! `--reruns` times, and a stored record that every one of those base runs
//! contradicts is STALE: the first in-window base run stands in for it, and
//! the SHARED BASE section after THE A/B block names it. The verdict is
//! strict as before: a loss against the base still needs a ruling.
//!
//! Exit: 0 no loss and every gate held; 1 a finding (a file that lost
//! subtests, a subtest that lost its PASS - in a file that gained too -, a
//! new blocking file or crash, the bug-finding gate, a verify that is not
//! stable) - the report names each, the ruling is the
//! integrator's; 2 an input check; 3 a STOP file; 4 a run is incomplete
//! (its records are not the list: no verdict).

const std = @import("std");
const host = @import("host");
const common = @import("window_common");
const journal = @import("journal.zig");
const build_compare = @import("build_compare.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;

pub const Exit = enum(u8) {
    clean = 0,
    findings = 1,
    input = 2,
    stopped = 3,
    incomplete = 4,
};

pub const Step = enum { ab, bug, rerun, timers, verify, verifybase };

pub fn parseSteps(arena: Allocator, text: []const u8) error{ OutOfMemory, UnknownStep, NoSteps }![]const Step {
    var out: std.ArrayList(Step) = .empty;
    var it = std.mem.tokenizeAny(u8, text, ", ");
    while (it.next()) |name| try out.append(arena, std.meta.stringToEnum(Step, name) orelse return error.UnknownStep);
    if (out.items.len == 0) return error.NoSteps;
    return out.items;
}

pub const Options = struct {
    tip: []const u8,
    tip_commit: []const u8,
    base: ?[]const u8 = null,
    base_commit: ?[]const u8 = null,
    base_generation: ?[]const u8 = null,
    /// `--base-shared=<main sha>`: the base is this host's shared store for
    /// that main commit, under `--store` (lane abfast1, [ruling abfast1-1]).
    base_shared: ?[]const u8 = null,
    store: ?[]const u8 = null,
    out: []const u8,
    move_aside: bool = false,
    dirs: []const []const u8 = &.{},
    full: bool = false,
    extra_dirs: []const []const u8 = &.{},
    files: ?[]const u8 = null,
    crane_tests: []const []const u8 = &.{},
    /// `--sample`: the fixed 1-in-4 sample of the tip's worklist joins the list.
    sample: bool = false,
    steps: []const Step = &.{ .ab, .bug, .rerun, .timers, .verify },
    runners: u32 = 16,
    reruns: u32 = 3,
    timers: u32 = 3,
    verify_repeat: u32 = 10,
    wpt_root: ?[]const u8 = null,
    measure: ?[]const u8 = null,
    label: []const u8 = "ab",
    stop_files: []const []const u8 = &.{},
    dry_run: bool = false,
};

// ---------------------------------------------------------------------------
// Lists.

/// The worklist's paths: every line that is not empty or a comment, trimmed.
pub fn worklistPaths(arena: Allocator, text: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        try out.append(arena, line);
    }
    return out.items;
}

/// Whether `path` is under the directory `prefix` ("url" and "url/" both
/// name url/; "url" does not take "urlpattern/").
pub fn under(path: []const u8, prefix: []const u8) bool {
    const p = std.mem.trimEnd(u8, std.mem.trimStart(u8, prefix, "/"), "/");
    if (p.len == 0) return false;
    return std.mem.startsWith(u8, path, p) and path.len > p.len and path[p.len] == '/';
}

/// The paths under any of `dirs`.
pub fn pathsUnder(arena: Allocator, paths: []const []const u8, dirs: []const []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (paths) |p| for (dirs) |d| if (under(p, d)) {
        try out.append(arena, p);
        break;
    };
    return out.items;
}

/// The timer files of the regression protocol (tests/AGENTS.md): the
/// WHOLE worklist's html/webappapis/timers/ files, whatever the A/B's own
/// list holds.
pub const timers_dir = "html/webappapis/timers";

pub fn timerFiles(arena: Allocator, worklist: []const []const u8) ![]const []const u8 {
    return pathsUnder(arena, worklist, &.{timers_dir});
}

/// `paths` sorted, each once.
pub fn sortUnique(arena: Allocator, paths: []const []const u8) ![]const []const u8 {
    const out = try arena.dupe([]const u8, paths);
    std.mem.sort([]const u8, out, {}, struct {
        fn lt(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lt);
    var n: usize = 0;
    for (out) |p| {
        if (n > 0 and std.mem.eql(u8, out[n - 1], p)) continue;
        out[n] = p;
        n += 1;
    }
    return out[0..n];
}

/// Why a step may not run on `list`, or null. A runner given no file runs
/// every test of the tree (2026-11-25), so an empty list never reaches one.
pub fn emptyListProblem(arena: Allocator, step: []const u8, list: []const []const u8, what: []const u8) !?[]const u8 {
    if (list.len > 0) return null;
    return try std.fmt.allocPrint(arena, "{s}: the file list is empty ({s}) - a runner given no file runs the whole tree; not run", .{ step, what });
}

/// The source file a result stream's test URL comes from: the journal's
/// path, with a generated test named by the file it is generated from
/// (`url/a.any.worker.html` -> `url/a.any.js`; `.window.html`,
/// `.worker.html` likewise).
pub fn sourceOf(arena: Allocator, test_id: []const u8) ![]const u8 {
    const path = build_compare.journalPathOf(test_id);
    const generated = [_]struct { []const u8, []const u8 }{
        .{ ".any.sharedworker.html", ".any.js" },
        .{ ".any.serviceworker.html", ".any.js" },
        .{ ".any.worker.html", ".any.js" },
        .{ ".any.shadowrealm.html", ".any.js" },
        .{ ".any.html", ".any.js" },
        .{ ".window.html", ".window.js" },
        .{ ".worker.html", ".worker.js" },
    };
    for (generated) |g| if (std.mem.endsWith(u8, path, g[0])) {
        return std.mem.concat(arena, u8, &.{ path[0 .. path.len - g[0].len], g[1] });
    };
    return path;
}

// ---------------------------------------------------------------------------
// Records: one side's journal against its list.

/// A file the 0.1 gate counts as blocking (tools/wpt_progress.py GATING):
/// not OK, or OK with none of its subtests passing - a file with no
/// subtests at all does not block (nothing failed).
pub fn blocks(r: journal.Record) bool {
    if (r.status != .ok) return true;
    return r.passed == 0 and r.failed + r.timed_out + r.notrun > 0;
}

/// One side's records of the listed files, counted.
pub const Side = struct {
    files: u32 = 0,
    ok: u32 = 0,
    @"error": u32 = 0,
    timeout: u32 = 0,
    crash: u32 = 0,
    blocking: u32 = 0,
    passed: u64 = 0,
    failed: u64 = 0,
};

/// A side's journal against its list: a record for every listed file, none
/// twice, none unlisted.
pub const RecordCount = struct {
    listed: u32 = 0,
    found: u32 = 0,
    missing: u32 = 0,
    duplicate: u32 = 0,
    unlisted: u32 = 0,
    first_missing: []const u8 = "",
    first_unlisted: []const u8 = "",

    pub fn complete(c: RecordCount) bool {
        return c.found == c.listed and c.missing == 0 and c.duplicate == 0 and c.unlisted == 0;
    }

    pub fn write(c: RecordCount, w: *Io.Writer) !void {
        try w.print("{d} of {d} listed files have a record", .{ c.found, c.listed });
        if (c.complete()) return;
        try w.writeAll(" - INCOMPLETE:");
        if (c.missing > 0) try w.print(" {d} missing (the first: {s})", .{ c.missing, c.first_missing });
        if (c.duplicate > 0) try w.print(" {d} recorded twice", .{c.duplicate});
        if (c.unlisted > 0) try w.print(" {d} not on the list (the first: {s}: another run's records?)", .{ c.unlisted, c.first_unlisted });
    }
};

/// `records` (one run's journal) against `list`: its count, and its side's
/// figures over the listed files. With `only_listed` (a frozen generation's
/// full run read as a base), records of other files are not this run's
/// fault and are passed over.
pub fn countSide(arena: Allocator, records: []const journal.Record, list: []const []const u8, only_listed: bool) !struct { count: RecordCount, side: Side } {
    var index: std.StringHashMapUnmanaged(u32) = .empty;
    for (list, 0..) |p, i| try index.put(arena, p, @intCast(i));
    const seen = try arena.alloc(u32, list.len);
    @memset(seen, 0);
    var c: RecordCount = .{ .listed = @intCast(list.len) };
    var s: Side = .{};
    for (records) |r| {
        const i = index.get(r.path) orelse {
            if (!only_listed) {
                if (c.unlisted == 0) c.first_unlisted = r.path;
                c.unlisted += 1;
            }
            continue;
        };
        seen[i] += 1;
        if (seen[i] > 1) {
            c.duplicate += 1;
            continue;
        }
        c.found += 1;
        s.files += 1;
        switch (r.status) {
            .ok => s.ok += 1,
            .@"error" => s.@"error" += 1,
            .timeout => s.timeout += 1,
            .crash => s.crash += 1,
        }
        if (blocks(r)) s.blocking += 1;
        s.passed += r.passed;
        s.failed += r.failed;
    }
    for (list, seen) |p, n| if (n == 0) {
        if (c.missing == 0) c.first_missing = p;
        c.missing += 1;
    };
    return .{ .count = c, .side = s };
}

// ---------------------------------------------------------------------------
// The comparison.

/// A listed file whose record differs between the sides.
pub const FileChange = struct {
    path: []const u8,
    base_status: []const u8,
    tip_status: []const u8,
    base_passed: usize,
    tip_passed: usize,
    base_blocks: bool,
    tip_blocks: bool,

    pub fn lost(f: FileChange) bool {
        return f.tip_passed < f.base_passed;
    }
    pub fn newlyBlocking(f: FileChange) bool {
        return f.tip_blocks and !f.base_blocks;
    }
    pub fn newCrash(f: FileChange) bool {
        return std.mem.eql(u8, f.tip_status, "CRASH") and !std.mem.eql(u8, f.base_status, "CRASH");
    }
};

/// The listed files whose status or passed count differs, in list order.
pub fn fileChanges(arena: Allocator, base: []const journal.Record, tip: []const journal.Record, list: []const []const u8) ![]const FileChange {
    var b: std.StringHashMapUnmanaged(journal.Record) = .empty;
    var t: std.StringHashMapUnmanaged(journal.Record) = .empty;
    for (base) |r| if (!b.contains(r.path)) try b.put(arena, r.path, r);
    for (tip) |r| if (!t.contains(r.path)) try t.put(arena, r.path, r);
    var out: std.ArrayList(FileChange) = .empty;
    for (list) |p| {
        const x = b.get(p);
        const y = t.get(p);
        const bs = if (x) |r| r.status.toString() else build_compare.missing;
        const ts = if (y) |r| r.status.toString() else build_compare.missing;
        const bp = if (x) |r| r.passed else 0;
        const tp = if (y) |r| r.passed else 0;
        if (std.mem.eql(u8, bs, ts) and bp == tp) continue;
        try out.append(arena, .{
            .path = p,
            .base_status = bs,
            .tip_status = ts,
            .base_passed = bp,
            .tip_passed = tp,
            .base_blocks = if (x) |r| blocks(r) else false,
            .tip_blocks = if (y) |r| blocks(r) else false,
        });
    }
    return out.items;
}

/// A subtest (or a test's own status, `subtest` empty) whose result differs.
pub const SubtestChange = struct {
    source: []const u8,
    test_id: []const u8,
    subtest: []const u8,
    base: []const u8,
    tip: []const u8,

    /// A subtest that passed on the base and does not on the tip (a missing
    /// one included). A test's own status (`subtest` empty) is the file
    /// record's business: FileChange counts it.
    pub fn lost(s: SubtestChange) bool {
        return s.subtest.len > 0 and std.mem.eql(u8, s.base, "PASS") and !std.mem.eql(u8, s.tip, "PASS");
    }
};

/// Every test and subtest of a listed file whose result differs between the
/// two runs' result streams.
pub fn subtestChanges(arena: Allocator, base: *const build_compare.Run, tip: *const build_compare.Run, list: []const []const u8) ![]const SubtestChange {
    var listed: std.StringHashMapUnmanaged(void) = .empty;
    for (list) |p| try listed.put(arena, p, {});
    var ids: std.StringArrayHashMapUnmanaged(void) = .empty;
    for (base.tests.keys()) |k| try ids.put(arena, k, {});
    for (tip.tests.keys()) |k| try ids.put(arena, k, {});
    var out: std.ArrayList(SubtestChange) = .empty;
    for (ids.keys()) |id| {
        const source = try sourceOf(arena, id);
        if (!listed.contains(source)) continue;
        const x = base.tests.get(id);
        const y = tip.tests.get(id);
        const xs = if (x) |r| r.status else build_compare.missing;
        const ys = if (y) |r| r.status else build_compare.missing;
        if (!std.mem.eql(u8, xs, ys)) try out.append(arena, .{ .source = source, .test_id = id, .subtest = "", .base = xs, .tip = ys });
        var names: std.StringArrayHashMapUnmanaged(void) = .empty;
        if (x) |r| for (r.subtests.keys()) |n| try names.put(arena, n, {});
        if (y) |r| for (r.subtests.keys()) |n| try names.put(arena, n, {});
        for (names.keys()) |n| {
            const a = if (x) |r| r.subtests.get(n) orelse build_compare.missing else build_compare.missing;
            const b = if (y) |r| r.subtests.get(n) orelse build_compare.missing else build_compare.missing;
            if (!std.mem.eql(u8, a, b)) try out.append(arena, .{ .source = source, .test_id = id, .subtest = n, .base = a, .tip = b });
        }
    }
    return out.items;
}

/// The files the A/B changed, sorted: those whose record changed and those
/// with a test or subtest that changed.
pub fn changedFiles(arena: Allocator, files: []const FileChange, subtests: []const SubtestChange) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (files) |f| try out.append(arena, f.path);
    for (subtests) |s| try out.append(arena, s.source);
    return sortUnique(arena, out.items);
}

/// What the comparison finds, for the verdict.
pub const Findings = struct {
    lost_files: u32 = 0,
    newly_blocking: u32 = 0,
    new_crashes: u32 = 0,
    lost_subtests: u32 = 0,

    /// The files' findings, and every subtest that lost its PASS - in a file
    /// whose passed count rose too: a per-file count hides those (lane maj1's
    /// 7 lost subtests in files that gained; lesson
    /// workflow-a-per-file-ab-hides-subtest-losses, lane mergegate1).
    pub fn of(files: []const FileChange, subtests: []const SubtestChange) Findings {
        var f: Findings = .{};
        for (files) |c| {
            if (c.lost()) f.lost_files += 1;
            if (c.newlyBlocking()) f.newly_blocking += 1;
            if (c.newCrash()) f.new_crashes += 1;
        }
        for (subtests) |s| if (s.lost()) {
            f.lost_subtests += 1;
        };
        return f;
    }

    pub fn any(f: Findings) bool {
        return f.lost_files + f.newly_blocking + f.new_crashes + f.lost_subtests > 0;
    }
};

/// One side's figures, upstream WPT and Crane's own tests apart (the user,
/// 2026-12-15 5:03 AM ET: "only ever count the actual WPT tests when you are
/// citing the numbers"; lane mgfix2). The upstream figures hold no file of
/// tests/wpt/crane/.
pub const Sides = struct { upstream: Side = .{}, crane: Side = .{} };

/// A listed path of Crane's own tests (tests/wpt/crane/, listed as crane/...).
pub fn isCraneTest(path: []const u8) bool {
    return std.mem.startsWith(u8, path, "crane/");
}

/// `records` over the listed files, split into upstream WPT and Crane's own
/// tests. Records of unlisted files are passed over (as `countSide` with
/// only_listed): the record count is `countSide`'s and is checked on the
/// whole list.
pub fn splitSide(arena: Allocator, records: []const journal.Record, list: []const []const u8) !Sides {
    var upstream: std.ArrayList([]const u8) = .empty;
    var crane: std.ArrayList([]const u8) = .empty;
    for (list) |p| try (if (isCraneTest(p)) &crane else &upstream).append(arena, p);
    return .{
        .upstream = (try countSide(arena, records, upstream.items, true)).side,
        .crane = (try countSide(arena, records, crane.items, true)).side,
    };
}

/// The A/B's summary lines: each side's figures and the deltas, the upstream
/// WPT lines first and Crane's own tests (tests/wpt/crane/) on a line of their
/// own. tools/merge_gate.zig parseCompare skips these lines by their prefixes.
pub fn writeSides(w: *Io.Writer, base_sides: Sides, tip_sides: Sides) !void {
    const base = base_sides.upstream;
    const tip = tip_sides.upstream;
    try w.print("  upstream WPT: files base {d} tip {d}; OK {d} -> {d}; ERROR {d} -> {d}; TIMEOUT {d} -> {d}; CRASH {d} -> {d}\n", .{ base.files, tip.files, base.ok, tip.ok, base.@"error", tip.@"error", base.timeout, tip.timeout, base.crash, tip.crash });
    const bp: i64 = @intCast(base.passed);
    const tp: i64 = @intCast(tip.passed);
    const bb: i64 = base.blocking;
    const tb: i64 = tip.blocking;
    try w.print("  upstream WPT: passed subtests: base {d} tip {d} ({s}{d}); blocking files: base {d} tip {d} ({s}{d})\n", .{ base.passed, tip.passed, sign(tp - bp), tp - bp, base.blocking, tip.blocking, sign(tb - bb), tb - bb });
    const cb = base_sides.crane;
    const ct = tip_sides.crane;
    const cbp: i64 = @intCast(cb.passed);
    const ctp: i64 = @intCast(ct.passed);
    const cbb: i64 = cb.blocking;
    const ctb: i64 = ct.blocking;
    try w.print("  Crane's own tests (crane/): files base {d} tip {d}; passed subtests: base {d} tip {d} ({s}{d}); blocking files: base {d} tip {d} ({s}{d})\n", .{ cb.files, ct.files, cb.passed, ct.passed, sign(ctp - cbp), ctp - cbp, cb.blocking, ct.blocking, sign(ctb - cbb), ctb - cbb });
}

/// The A/B's list against the two worklists - the base's (a frozen dir's or
/// a generation's) and the tip's (GH #240): a listed file the tip's worklist
/// holds and the base's does not was ADDED since (a suite joining the
/// worklist, Crane's own tests in 2026-12). The base never ran an added
/// file, so its run cannot be complete over the whole list; the tip runs
/// every listed file, added ones among the rest as the next generation will,
/// and the added ones are reported on their own, never as losses or gains.
/// Every other listed file is compared: the base's worklist's, and a file
/// neither worklist holds - an --extra-dirs, --files or --crane-tests file
/// both sides run as before (GH #280: cwl1 made those ADDED, so a targeted
/// A/B of extra-dirs files compared nothing).
pub fn splitAdded(arena: Allocator, list: []const []const u8, base_worklist: []const []const u8, tip_worklist: []const []const u8) !struct { compared: []const []const u8, added: []const []const u8 } {
    var in_base: std.StringHashMapUnmanaged(void) = .empty;
    for (base_worklist) |p| try in_base.put(arena, p, {});
    var in_tip: std.StringHashMapUnmanaged(void) = .empty;
    for (tip_worklist) |p| try in_tip.put(arena, p, {});
    var compared: std.ArrayList([]const u8) = .empty;
    var added: std.ArrayList([]const u8) = .empty;
    for (list) |p| {
        const is_added = in_tip.contains(p) and !in_base.contains(p);
        try (if (is_added) &added else &compared).append(arena, p);
    }
    return .{ .compared = compared.items, .added = added.items };
}

/// The ADDED section after THE A/B block: the tip's figures over the added
/// files and every one of them that blocks or crashed. Its first line is not
/// indented, so a reader of the block (tools/merge_gate.zig parseCompare)
/// stops before it: an added file is the worklist's change, not a loss for
/// a wpt-loss ruling. Returns how many added files crashed (a finding).
pub fn writeAdded(arena: Allocator, w: *Io.Writer, added: []const []const u8, tip: []const journal.Record, base_name: []const u8) !u32 {
    const side = (try countSide(arena, tip, added, true)).side;
    try w.print("==== ADDED: {d} listed files that the base {s}'s worklist does not hold, run by the tip alone (no base to compare)\n", .{ added.len, base_name });
    try w.print("  added files: OK {d}, ERROR {d}, TIMEOUT {d}, CRASH {d}; blocking {d}; passed subtests {d}\n", .{ side.ok, side.@"error", side.timeout, side.crash, side.blocking, side.passed });
    var by_path: std.StringHashMapUnmanaged(journal.Record) = .empty;
    for (tip) |r| if (!by_path.contains(r.path)) try by_path.put(arena, r.path, r);
    for (added) |p| {
        const r = by_path.get(p) orelse continue;
        if (!blocks(r)) continue;
        try w.print("  {s} {s}: {s} {d} passed, {d} failed\n", .{ if (r.status == .crash) "ADDED-CRASH" else "ADDED-BLOCKING", p, r.status.toString(), r.passed, r.failed });
    }
    return side.crash;
}

/// "+" before a delta that is not negative (a negative one prints its own)./// "+" before a delta that is not negative (a negative one prints its own).
fn sign(d: i64) []const u8 {
    return if (d >= 0) "+" else "";
}

// ---------------------------------------------------------------------------
// Frozen dirs.

/// What a frozen dir's SHA256SUMS must cover: the production runner always;
/// the bug-finding runner and wpt_build_compare when the A/B runs its `bug`
/// step. Every other file it lists is checked too (window_common
/// sumsProblem): the snapshot file beside a runner from before GitHub #211.
pub const runner_files = [_][]const u8{"wpt_runner"};
pub const bug_files = [_][]const u8{ "wpt_runner", "wpt_runner_bug_finding", "wpt_build_compare" };

pub const Frozen = struct {
    dir: []const u8,
    commit: []const u8,
    /// Where the runners and their SHA256SUMS are.
    bin: []const u8,
    runner: []const u8,
    bug_runner: []const u8,
    build_compare: []const u8,
    runner_sha256: [64]u8,
    worklist: []const u8,
    known: []const u8,
    /// The tree's tools/wpt_handle_leaks_baseline.txt and
    /// tools/wpt_handle_unsettled.txt; checked only for the side the
    /// bug-finding runner runs.
    handle_baseline: []const u8,
    handle_unsettled: []const u8,
    build_info: []const u8,
};

pub fn Checked(comptime T: type) type {
    return union(enum) { ok: T, problem: []const u8 };
}

fn exists(io: Io, path: []const u8) bool {
    Io.Dir.cwd().access(io, path, .{}) catch return false;
    return true;
}

/// `dir` as a side of the A/B: its runners' SHA256SUMS hold (in
/// <dir>/zig-out/bin, or in <dir> for a flat freeze), its worklist and
/// known differences are there, and its BUILD_INFO names `commit` (a frozen
/// generation, which has none, is named by its directory: main-<sha>).
pub fn checkFrozen(arena: Allocator, io: Io, dir: []const u8, commit: []const u8, need_bug: bool) !Checked(Frozen) {
    const bad = struct {
        fn f(a: Allocator, comptime fmt: []const u8, args: anytype) !Checked(Frozen) {
            return .{ .problem = try std.fmt.allocPrint(a, fmt, args) };
        }
    }.f;
    if (!std.fs.path.isAbsolute(dir)) return bad(arena, "{s}: a frozen dir is named by its absolute path", .{dir});
    const nested = try std.fs.path.join(arena, &.{ dir, "zig-out", "bin" });
    const bin = if (exists(io, try std.fs.path.join(arena, &.{ nested, "SHA256SUMS" }))) nested else dir;
    if (try common.sumsProblem(arena, io, bin, if (need_bug) &bug_files else &runner_files)) |p| return bad(arena, "{s}", .{p});
    const worklist = try std.fs.path.join(arena, &.{ dir, "worklist.txt" });
    if (!exists(io, worklist)) return bad(arena, "{s} missing", .{worklist});
    const known = try std.fs.path.join(arena, &.{ dir, "wpt_build_differences.txt" });
    if (!exists(io, known)) return bad(arena, "{s} missing", .{known});
    const handle_baseline = try std.fs.path.join(arena, &.{ dir, "wpt_handle_leaks_baseline.txt" });
    if (need_bug and !exists(io, handle_baseline)) return bad(arena, "{s} missing (the bug-finding runner's handle caps: copy the tree's tools/wpt_handle_leaks_baseline.txt)", .{handle_baseline});
    const handle_unsettled = try std.fs.path.join(arena, &.{ dir, "wpt_handle_unsettled.txt" });
    if (need_bug and !exists(io, handle_unsettled)) return bad(arena, "{s} missing (the files whose handle reading may be unsettled: copy the tree's tools/wpt_handle_unsettled.txt)", .{handle_unsettled});
    const info_path = try std.fs.path.join(arena, &.{ dir, "BUILD_INFO" });
    const info = Io.Dir.cwd().readFileAlloc(io, info_path, arena, .limited(64 * 1024)) catch "";
    const named_by = if (info.len > 0) info else std.fs.path.basename(dir);
    if (!common.mentionsCommit(named_by, commit)) return bad(arena, "{s}: {s} does not name commit {s}", .{ dir, if (info.len > 0) "BUILD_INFO" else "its name (no BUILD_INFO)", commit });
    const runner = try std.fs.path.join(arena, &.{ bin, "wpt_runner" });
    var sha: [64]u8 = undefined;
    try common.sha256File(io, runner, &sha);
    return .{ .ok = .{
        .dir = dir,
        .commit = commit,
        .bin = bin,
        .runner = runner,
        .bug_runner = try std.fs.path.join(arena, &.{ bin, "wpt_runner_bug_finding" }),
        .build_compare = try std.fs.path.join(arena, &.{ bin, "wpt_build_compare" }),
        .runner_sha256 = sha,
        .worklist = worklist,
        .known = known,
        .handle_baseline = handle_baseline,
        .handle_unsettled = handle_unsettled,
        .build_info = std.mem.trim(u8, info, " \t\r\n"),
    } };
}

/// A frozen generation's commit: its directory's name, main-<sha>.
pub fn generationCommit(dir: []const u8) ?[]const u8 {
    const name = std.fs.path.basename(dir);
    const prefix = "main-";
    if (!std.mem.startsWith(u8, name, prefix)) return null;
    const sha = name[prefix.len..];
    if (sha.len < 7) return null;
    for (sha) |c| if (!common.isHex(c)) return null;
    return sha;
}

// ---------------------------------------------------------------------------
// The 1-in-4 sample and the shared base store (lane abfast1; the user's
// decision of 2026-12-09 8:42 AM ET, "go 1+2"; [rulings abfast1-1..4]).

/// The fixed 1-in-4 sample every targeted A/B carries for side effects: every
/// `sample_every`th path of the worklist from the first, the lanes'
/// `awk 'NR%4==1'` (tools/ab_dirs.zig `sample`, which merge_gate holds the
/// list to).
pub const sample_every = 4;

pub fn sampleOf(arena: Allocator, worklist: []const []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < worklist.len) : (i += sample_every) try out.append(arena, worklist[i]);
    return out.items;
}

/// A store's runs are of one class: the runner count they ran at.
pub fn storeClass(arena: Allocator, runners: u32) ![]const u8 {
    return std.fmt.allocPrint(arena, "r{d}", .{runners});
}

/// A store's MANIFEST: which part holds each file's run on the store's one
/// frozen runner. Lines (tab-separated):
///
///   commit  <sha>
///   host    <host>                       the host the runs are of
///   runner  <sha256 of frozen wpt_runner>
///   part    <NNN> <class> <made, ET> <files> <the window's --out>
///   file    <path> <class> <NNN> <sha256 of the served test file> <fingerprint>
///
/// A later `file` line for the same path and class replaces an earlier one.
pub const Manifest = struct {
    commit: []const u8 = "",
    host: []const u8 = "",
    runner: []const u8 = "",
    parts: []const Part = &.{},
    files: []const FileEntry = &.{},

    pub const Part = struct { id: []const u8, class: []const u8, made: []const u8, files: u32, out: []const u8 };
    pub const FileEntry = struct { path: []const u8, class: []const u8, part: []const u8, sha256: []const u8, fingerprint: []const u8 };

    pub fn parse(arena: Allocator, text: []const u8, bad_line: *usize) (Allocator.Error || error{BadManifest})!Manifest {
        var m: Manifest = .{};
        var parts: std.ArrayList(Part) = .empty;
        var files: std.ArrayList(FileEntry) = .empty;
        var lines = std.mem.splitScalar(u8, text, '\n');
        var n: usize = 0;
        bad_line.* = 0;
        while (lines.next()) |raw| {
            n += 1;
            const l = std.mem.trimEnd(u8, raw, "\r");
            if (l.len == 0 or l[0] == '#') continue;
            var f: [7][]const u8 = undefined;
            var k: usize = 0;
            var it = std.mem.splitScalar(u8, l, '\t');
            while (it.next()) |x| {
                if (k == f.len) break;
                f[k] = x;
                k += 1;
            }
            const kind = f[0];
            const two = k == 2 and f[1].len > 0;
            if (std.mem.eql(u8, kind, "commit") and two) {
                m.commit = f[1];
            } else if (std.mem.eql(u8, kind, "host") and two) {
                m.host = f[1];
            } else if (std.mem.eql(u8, kind, "runner") and two) {
                m.runner = f[1];
            } else if (std.mem.eql(u8, kind, "part") and k == 6) {
                const count = std.fmt.parseInt(u32, f[4], 10) catch {
                    bad_line.* = n;
                    return error.BadManifest;
                };
                try parts.append(arena, .{ .id = f[1], .class = f[2], .made = f[3], .files = count, .out = f[5] });
            } else if (std.mem.eql(u8, kind, "file") and k == 6) {
                try files.append(arena, .{ .path = f[1], .class = f[2], .part = f[3], .sha256 = f[4], .fingerprint = f[5] });
            } else {
                bad_line.* = n;
                return error.BadManifest;
            }
        }
        m.parts = parts.items;
        m.files = files.items;
        return m;
    }

    pub fn format(m: Manifest, w: *Io.Writer) !void {
        try w.writeAll("# wpt_ab's shared base store (tests/wpt_runner/ab.zig): which part holds each file's run on this store's frozen runner; a later file line replaces an earlier one\n");
        if (m.commit.len > 0) try w.print("commit\t{s}\n", .{m.commit});
        if (m.host.len > 0) try w.print("host\t{s}\n", .{m.host});
        if (m.runner.len > 0) try w.print("runner\t{s}\n", .{m.runner});
        for (m.parts) |x| try w.print("part\t{s}\t{s}\t{s}\t{d}\t{s}\n", .{ x.id, x.class, x.made, x.files, x.out });
        for (m.files) |x| try w.print("file\t{s}\t{s}\t{s}\t{s}\t{s}\n", .{ x.path, x.class, x.part, x.sha256, x.fingerprint });
    }

    /// The current entry of `path` at `class`: the last one.
    pub fn current(m: Manifest, path: []const u8, class: []const u8) ?FileEntry {
        var i = m.files.len;
        while (i > 0) {
            i -= 1;
            const e = m.files[i];
            if (std.mem.eql(u8, e.path, path) and std.mem.eql(u8, e.class, class)) return e;
        }
        return null;
    }

    /// The next part's id: one past the highest, three digits.
    pub fn nextPart(m: Manifest, arena: Allocator) ![]const u8 {
        var top: u32 = 0;
        for (m.parts) |x| top = @max(top, std.fmt.parseInt(u32, x.id, 10) catch 0);
        return std.fmt.allocPrint(arena, "{d:0>3}", .{top + 1});
    }

    pub fn part(m: Manifest, id: []const u8) ?Part {
        for (m.parts) |x| if (std.mem.eql(u8, x.id, id)) return x;
        return null;
    }
};

/// What a listed file is served as now: its bytes' sha256 and the
/// fingerprint of what else its run depends on.
pub const Served = struct { sha256: []const u8, fingerprint: []const u8 };

/// A file's fingerprint: the host's font set and the harness every test
/// loads, and for a Crane test the Crane tests' shared helpers too.
pub fn fingerprintOf(arena: Allocator, path: []const u8, fonts: []const u8, harness: []const u8, crane_support: []const u8) ![]const u8 {
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    h.update(fonts);
    h.update("\x00");
    h.update(harness);
    if (under(path, crane_dir)) {
        h.update("\x00");
        h.update(crane_support);
    }
    var digest: [32]u8 = undefined;
    h.final(&digest);
    const hex = std.fmt.bytesToHex(digest, .lower);
    return arena.dupe(u8, hex[0..16]);
}

/// Crane's own tests in the WPT tree (lane cwl1: they joined the worklist).
pub const crane_dir = "crane";

/// The listed files the store can stand for (each with its part) and the
/// ones the window runs on the base: a file is read from the store only when
/// its current entry at `class` matches its served bytes and fingerprint.
pub const Coverage = struct {
    covered: []const Covered,
    lacking: []const []const u8,
    /// Of `lacking`, the files whose entry exists but no longer matches.
    changed: u32,

    pub const Covered = struct { path: []const u8, part: []const u8 };
};

pub fn coverage(arena: Allocator, m: Manifest, list: []const []const u8, class: []const u8, served: []const Served) !Coverage {
    std.debug.assert(list.len == served.len);
    // The last entry per path at `class`, found once.
    var last: std.StringHashMapUnmanaged(Manifest.FileEntry) = .empty;
    for (m.files) |e| if (std.mem.eql(u8, e.class, class)) try last.put(arena, e.path, e);
    var covered: std.ArrayList(Coverage.Covered) = .empty;
    var lacking: std.ArrayList([]const u8) = .empty;
    var changed: u32 = 0;
    for (list, served) |p, sv| {
        if (last.get(p)) |e| {
            if (std.mem.eql(u8, e.sha256, sv.sha256) and std.mem.eql(u8, e.fingerprint, sv.fingerprint)) {
                try covered.append(arena, .{ .path = p, .part = e.part });
                continue;
            }
            changed += 1;
        }
        try lacking.append(arena, p);
    }
    return .{ .covered = covered.items, .lacking = lacking.items, .changed = changed };
}

/// Why a store may not stand for this window's base, or null: its runs are
/// of another host, or of another runner than its frozen one.
pub fn storeProblem(arena: Allocator, m: Manifest, this_host: []const u8, frozen_runner: []const u8) !?[]const u8 {
    // `common.sameHost`: a store run before the pool's 2026-12-15 host rename names the old name.
    if (m.host.len > 0 and !common.sameHost(m.host, this_host))
        return try std.fmt.allocPrint(arena, "the store's runs are {s}'s and this window runs on {s}: a base is compared only on the host that ran it", .{ m.host, this_host });
    if (m.runner.len > 0 and !std.mem.eql(u8, m.runner, frozen_runner))
        return try std.fmt.allocPrint(arena, "the store's MANIFEST names runner {s}, and its frozen/ holds runner {s}: its runs are not of this runner", .{ m.runner, frozen_runner });
    return null;
}

/// The drift guard ([ruling abfast1-2]): a changed file whose stored base
/// record EVERY in-window base rerun contradicts (status or passed count) is
/// STALE; the first rerun's record stands in for it. `reruns[i]` is the i-th
/// in-window base run's records.
pub const Stale = struct { path: []const u8, stored: journal.Record, first: journal.Record, reruns: []const journal.Record };

pub fn staleRecords(arena: Allocator, changed: []const []const u8, stored: []const journal.Record, reruns: []const []const journal.Record) ![]const Stale {
    var by_path: std.StringHashMapUnmanaged(journal.Record) = .empty;
    for (stored) |r| if (!by_path.contains(r.path)) try by_path.put(arena, r.path, r);
    var out: std.ArrayList(Stale) = .empty;
    for (changed) |p| {
        const s = by_path.get(p) orelse continue;
        var seen: std.ArrayList(journal.Record) = .empty;
        for (reruns) |rows| for (rows) |r| if (std.mem.eql(u8, r.path, p)) {
            try seen.append(arena, r);
            break;
        };
        if (seen.items.len == 0) continue;
        const agrees = for (seen.items) |r| {
            if (r.status == s.status and r.passed == s.passed) break true;
        } else false;
        if (agrees) continue;
        try out.append(arena, .{ .path = p, .stored = s, .first = seen.items[0], .reruns = seen.items });
    }
    return out.items;
}

/// The SHARED BASE section after THE A/B block (and its ADDED section): its
/// first line is not indented, so merge_gate's reader of the block stops
/// before it.
pub const SharedReport = struct {
    commit: []const u8,
    store: []const u8,
    host: []const u8,
    runner: []const u8,
    read: u32,
    read_parts: []const Manifest.Part,
    ran: u32,
    ran_part: ?[]const u8,
    changed: u32,
    reruns: u32,
    stale: []const Stale,
};

pub fn writeShared(w: *Io.Writer, r: SharedReport) !void {
    try w.print("==== SHARED BASE: main {s} from {s} on {s}, runner {s}\n", .{ r.commit, r.store, r.host, r.runner[0..@min(r.runner.len, 12)] });
    try w.print("  read from the store: {d} files", .{r.read});
    if (r.read_parts.len > 0) {
        try w.writeAll(" (");
        for (r.read_parts, 0..) |x, i| {
            if (i > 0) try w.writeAll("; ");
            try w.print("part {s}, {s}, run {s}, {d} files", .{ x.id, x.class, x.made, x.files });
        }
        try w.writeAll(")");
    }
    try w.writeAll("\n");
    if (r.ran_part) |id| try w.print("  run in this window and added as part {s}: {d} files\n", .{ id, r.ran }) else try w.writeAll("  run in this window: none (the store held every compared file)\n");
    try w.print("  the {d} changed files rerun on both sides in this window, {d} times; STALE stored records: {d}\n", .{ r.changed, r.reruns, r.stale.len });
    for (r.stale) |x| {
        try w.print("  STALE {s}: stored {s} {d}, in-window base", .{ x.path, x.stored.status.toString(), x.stored.passed });
        for (x.reruns, 0..) |y, i| try w.print("{s} {s} {d}", .{ if (i > 0) "," else "", y.status.toString(), y.passed });
        try w.writeAll(": compared with the first\n");
    }
}

/// A window's view of its --base-shared store.
const SharedBase = struct {
    dir: []const u8,
    manifest_path: []const u8,
    manifest: Manifest,
    host: []const u8,
    class: []const u8,
    served: []const Served = &.{},
    coverage: Coverage = .{ .covered = &.{}, .lacking = &.{}, .changed = 0 },
    ran_part: ?[]const u8 = null,
    changed: u32 = 0,
    reruns_done: bool = false,

    /// The parts the covered files were read from, in the manifest's order.
    fn readParts(sh: SharedBase, arena: Allocator) ![]const Manifest.Part {
        var used: std.StringHashMapUnmanaged(void) = .empty;
        for (sh.coverage.covered) |c| try used.put(arena, c.part, {});
        var out: std.ArrayList(Manifest.Part) = .empty;
        for (sh.manifest.parts) |x| if (used.contains(x.id)) try out.append(arena, x);
        return out.items;
    }
};

/// The digest a file that is not there gets: no sha256 is all "m".
const missing_hex: [64]u8 = @splat('m');

/// The files every test loads from the harness: a change to one moves every
/// file's fingerprint.
pub const harness_files = [_][]const u8{ "resources/testharness.js", "resources/testdriver.js", "resources/testdriver-actions.js" };

/// The store for main `sha` under `root`: the one directory whose name is
/// that commit (abbreviated either way).
fn findStore(arena: Allocator, io: Io, root: []const u8, sha: []const u8) !Checked([]const u8) {
    var dir = Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch
        return .{ .problem = try std.fmt.allocPrint(arena, "--store={s}: no such directory (the host's shared bases: tmp/remote/abbase.sh freeze <sha> makes one)", .{root}) };
    defer dir.close(io);
    var found: ?[]const u8 = null;
    var it = dir.iterate();
    while (try it.next(io)) |e| {
        if (e.kind != .directory or !common.sameCommit(e.name, sha)) continue;
        if (found) |f| return .{ .problem = try std.fmt.allocPrint(arena, "--base-shared={s}: two stores under {s} name it ({s}, {s}): give more of the commit", .{ sha, root, f, e.name }) };
        found = try arena.dupe(u8, e.name);
    }
    const name = found orelse return .{ .problem = try std.fmt.allocPrint(arena, "--base-shared={s}: no store for that main commit under {s} (tmp/remote/abbase.sh freeze {s} freezes its runner there)", .{ sha, root, sha }) };
    return .{ .ok = try std.fs.path.join(arena, &.{ root, name }) };
}

/// This host's short name (`hostname -s`, as perf_bench names hosts).
fn hostName(arena: Allocator, io: Io) ![]const u8 {
    const r = std.process.run(arena, io, .{ .argv = &.{ "hostname", "-s" } }) catch return "unknown";
    const name = std.mem.trim(u8, r.stdout, " \t\r\n");
    return if (name.len > 0) name else "unknown";
}

/// The host's font set, which the production runner takes as a browser does
/// (.claude/rules/wpt-workflow.md, "The two runs"): `fc:` and the digest of
/// `fc-list : family style file` (the generation hosts' `fonts=` recipe);
/// where there is no fc-list (server2 has none), `files:` and the digest of
/// every file under fontconfig's default font directories by path and size -
/// the files the runner's fontconfig, when the library is there, would find.
fn fontsHash(arena: Allocator, io: Io) ![]const u8 {
    var lines: std.ArrayList([]const u8) = .empty;
    if (std.process.run(arena, io, .{ .argv = &.{ "fc-list", ":", "family", "style", "file" } })) |r| {
        var it = std.mem.splitScalar(u8, r.stdout, '\n');
        while (it.next()) |l| if (l.len > 0) try lines.append(arena, l);
        return std.fmt.allocPrint(arena, "fc:{s}", .{try linesDigest(arena, lines.items)});
    } else |_| {}
    const home = std.mem.trimEnd(u8, (std.process.run(arena, io, .{ .argv = &.{ "sh", "-c", "printf %s \"$HOME\"" } }) catch return "files:unknown").stdout, "/");
    for (font_dirs) |d| {
        const path = if (std.mem.startsWith(u8, d, "~/")) try std.fs.path.join(arena, &.{ home, d[2..] }) else d;
        var dir = Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var walker = try dir.walk(arena);
        defer walker.deinit();
        while (try walker.next(io)) |e| {
            if (e.kind != .file) continue;
            const st = e.dir.statFile(io, e.basename, .{}) catch continue;
            try lines.append(arena, try std.fmt.allocPrint(arena, "{s}/{s} {d}", .{ path, e.path, st.size }));
        }
    }
    return std.fmt.allocPrint(arena, "files:{s}", .{try linesDigest(arena, lines.items)});
}

/// The first 16 hex digits of the sha256 of `lines`, sorted and each once,
/// each followed by a newline: the same set in any order is one digest.
pub fn linesDigest(arena: Allocator, lines: []const []const u8) ![]const u8 {
    const sorted = try sortUnique(arena, lines);
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    for (sorted) |l| {
        h.update(l);
        h.update("\n");
    }
    var digest: [32]u8 = undefined;
    h.final(&digest);
    const hex = std.fmt.bytesToHex(digest, .lower);
    return arena.dupe(u8, hex[0..16]);
}

/// Where fontconfig finds installed fonts when there is no fc-list to ask
/// (its default configuration's font directories; `~` is $HOME).
pub const font_dirs = [_][]const u8{ "/usr/share/fonts", "/usr/local/share/fonts", "~/.fonts", "~/.local/share/fonts" };

/// One digest of `files` (paths under `root`), each by its name and bytes; a
/// missing one by its name.
fn filesDigest(arena: Allocator, io: Io, root: []const u8, files: []const []const u8) ![]const u8 {
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    for (files) |f| {
        var hex: [64]u8 = undefined;
        common.sha256File(io, try std.fs.path.join(arena, &.{ root, f }), &hex) catch @memcpy(&hex, &missing_hex);
        h.update(f);
        h.update("\x00");
        h.update(&hex);
    }
    var digest: [32]u8 = undefined;
    h.final(&digest);
    const out = std.fmt.bytesToHex(digest, .lower);
    return arena.dupe(u8, &out);
}

/// One digest of every file under `dir`, by relative path and bytes, in path
/// order (a walk's order is the filesystem's: lesson debugging-a-tree-scan-
/// parses-in-path-order-and-keeps-results-distinct); "none" for no directory.
fn dirDigest(arena: Allocator, io: Io, dir_path: []const u8) ![]const u8 {
    var dir = Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch return "none";
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |e| if (e.kind == .file) try names.append(arena, try arena.dupe(u8, e.path));
    const sorted = try sortUnique(arena, names.items);
    const digest = try filesDigest(arena, io, dir_path, sorted);
    return digest[0..16];
}

/// Each listed file as it is served now: its bytes' sha256 and fingerprint.
fn servedOf(arena: Allocator, io: Io, root: []const u8, list: []const []const u8, fonts: []const u8, harness: []const u8, crane_support: []const u8) ![]const Served {
    const out = try arena.alloc(Served, list.len);
    for (list, out) |p, *sv| {
        var hex: [64]u8 = undefined;
        common.sha256File(io, try std.fs.path.join(arena, &.{ root, p }), &hex) catch @memcpy(&hex, &missing_hex);
        sv.* = .{ .sha256 = try arena.dupe(u8, &hex), .fingerprint = try fingerprintOf(arena, p, fonts, harness, crane_support) };
    }
    return out;
}

/// `records` with each STALE file's record replaced by its first in-window
/// base run's.
pub fn replaceRecords(arena: Allocator, records: []const journal.Record, stale: []const Stale) ![]const journal.Record {
    const out = try arena.dupe(journal.Record, records);
    for (out) |*r| for (stale) |x| if (std.mem.eql(u8, r.path, x.path)) {
        r.* = x.first;
        break;
    };
    return out;
}

/// `dst`'s tests of the source file `path` replaced by `src`'s.
pub fn replaceTests(arena: Allocator, dst: *build_compare.Run, src: *const build_compare.Run, path: []const u8) !void {
    var gone: std.ArrayList([]const u8) = .empty;
    for (dst.tests.keys()) |id| if (std.mem.eql(u8, try sourceOf(arena, id), path)) try gone.append(arena, id);
    for (gone.items) |id| _ = dst.tests.orderedRemove(id);
    for (src.tests.keys(), src.tests.values()) |id, t| if (std.mem.eql(u8, try sourceOf(arena, id), path)) try dst.tests.put(arena, id, t);
}

/// The base side from the store: the files it lacks run now on its runner
/// and are added as a new part; then every compared file's record and result
/// streams come from the part that holds its current run.
fn sharedBase(w: *Window, sh: *SharedBase, b: Frozen, compared: []const []const u8) !struct { complete: bool, records: []const journal.Record, run: build_compare.Run } {
    const arena = w.arena;
    const io = w.io;
    var part_of: std.StringHashMapUnmanaged([]const u8) = .empty;
    for (sh.coverage.covered) |c| try part_of.put(arena, c.path, c.part);
    if (sh.coverage.lacking.len > 0) {
        const parts_dir = try std.fs.path.join(arena, &.{ sh.dir, "parts" });
        try Io.Dir.cwd().createDirPath(io, parts_dir);
        // A window holds its host alone (the window queue); the lock keeps a
        // second writer out all the same.
        var lock = try Io.Dir.cwd().createFile(io, try std.fs.path.join(arena, &.{ sh.dir, "LOCK" }), .{ .truncate = false, .lock = .exclusive });
        defer lock.close(io);
        // A part dir no MANIFEST line names is a stopped window's: never
        // reused, never read.
        var id = try sh.manifest.nextPart(arena);
        while (exists(io, try std.fs.path.join(arena, &.{ parts_dir, id })))
            id = try std.fmt.allocPrint(arena, "{d:0>3}", .{(std.fmt.parseInt(u32, id, 10) catch 0) + 1});
        const part_dir = try std.fs.path.join(arena, &.{ parts_dir, id });
        const r = try w.sweepInto("ab-base", part_dir, b.runner, sh.coverage.lacking, w.opts.runners, &.{});
        const recs = try w.readRecords(part_dir);
        const e = try w.endLine("ab-base", r.rc, recs, sh.coverage.lacking);
        if (!e.complete) return .{ .complete = false, .records = &.{}, .run = .{} };
        // The part joins the store: one manifest line per file, written whole.
        var served_of: std.StringHashMapUnmanaged(Served) = .empty;
        for (compared, sh.served) |p, sv| try served_of.put(arena, p, sv);
        var m = sh.manifest;
        if (m.commit.len == 0) m.commit = b.commit;
        if (m.host.len == 0) m.host = sh.host;
        if (m.runner.len == 0) m.runner = try arena.dupe(u8, &b.runner_sha256);
        var parts: std.ArrayList(Manifest.Part) = .empty;
        try parts.appendSlice(arena, m.parts);
        try parts.append(arena, .{ .id = id, .class = sh.class, .made = w.when(true), .files = @intCast(sh.coverage.lacking.len), .out = w.opts.out });
        var files: std.ArrayList(Manifest.FileEntry) = .empty;
        try files.appendSlice(arena, m.files);
        for (sh.coverage.lacking) |p| {
            const sv = served_of.get(p).?;
            try files.append(arena, .{ .path = p, .class = sh.class, .part = id, .sha256 = sv.sha256, .fingerprint = sv.fingerprint });
            try part_of.put(arena, p, id);
        }
        m.parts = parts.items;
        m.files = files.items;
        var text: Io.Writer.Allocating = .init(arena);
        try m.format(&text.writer);
        const tmp_path = try std.fmt.allocPrint(arena, "{s}.tmp", .{sh.manifest_path});
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = tmp_path, .data = text.written() });
        try Io.Dir.cwd().rename(tmp_path, Io.Dir.cwd(), sh.manifest_path, io);
        sh.manifest = m;
        sh.ran_part = id;
        w.say("-- ab-base: part {s} added to the store ({d} files)", .{ id, sh.coverage.lacking.len });
    }
    // Each part's journal and streams, read once.
    var records: std.ArrayList(journal.Record) = .empty;
    var combined: build_compare.Run = .{};
    var read: std.StringHashMapUnmanaged(void) = .empty;
    for (compared) |p| {
        const id = part_of.get(p) orelse continue;
        if (read.contains(id)) continue;
        try read.put(arena, id, {});
        const dir = try std.fs.path.join(arena, &.{ sh.dir, "parts", id });
        var part_run: build_compare.Run = .{};
        try build_compare.loadRun(arena, &part_run, dir);
        for (try w.readRecords(dir)) |r| {
            const owner = part_of.get(r.path) orelse continue;
            if (std.mem.eql(u8, owner, id)) try records.append(arena, r);
        }
        for (part_run.tests.keys(), part_run.tests.values()) |tid, t| {
            const owner = part_of.get(try sourceOf(arena, tid)) orelse continue;
            if (std.mem.eql(u8, owner, id) and !combined.tests.contains(tid)) try combined.tests.put(arena, tid, t);
        }
    }
    const counted = try countSide(arena, records.items, compared, false);
    var line: Io.Writer.Allocating = .init(arena);
    try counted.count.write(&line.writer);
    const split = try splitSide(arena, records.items, compared);
    w.say("-- ab-base (the store: {d} files read, {d} run now): {s}; upstream WPT: OK {d}, CRASH {d}, blocking {d}, passed subtests {d}; Crane's own tests: passed subtests {d}", .{ sh.coverage.covered.len, sh.coverage.lacking.len, line.written(), split.upstream.ok, split.upstream.crash, split.upstream.blocking, split.upstream.passed, split.crane.passed });
    return .{ .complete = counted.count.complete(), .records = records.items, .run = combined };
}

// ---------------------------------------------------------------------------
// The window.

const Window = struct {
    arena: Allocator,
    io: Io,
    opts: Options,
    measure: []const u8,
    wpt_root: []const u8,
    log: ?Io.File = null,
    findings: bool = false,

    fn nowS(w: *const Window) i64 {
        return @intCast(@divFloor(Io.Clock.real.now(w.io).nanoseconds, std.time.ns_per_s));
    }

    fn when(w: *const Window, date: bool) []const u8 {
        const buf = w.arena.alloc(u8, 48) catch return "?";
        return common.easternTime(buf, w.nowS(), date);
    }

    fn say(w: *Window, comptime fmt: []const u8, args: anytype) void {
        const text = std.fmt.allocPrint(w.arena, fmt ++ "\n", args) catch return;
        Io.File.stdout().writeStreamingAll(w.io, text) catch {};
        if (w.log) |f| f.writeStreamingAll(w.io, text) catch {};
    }

    fn stopFile(w: *const Window) ?[]const u8 {
        for (w.opts.stop_files) |f| if (exists(w.io, f)) return f;
        return null;
    }

    fn path(w: *const Window, name: []const u8) ![]const u8 {
        return std.fs.path.join(w.arena, &.{ w.opts.out, name });
    }

    fn writeList(w: *Window, name: []const u8, list: []const []const u8) ![]const u8 {
        var text: Io.Writer.Allocating = .init(w.arena);
        for (list) |p| try text.writer.print("{s}\n", .{p});
        const p = try w.path(name);
        try Io.Dir.cwd().writeFile(w.io, .{ .sub_path = p, .data = text.written() });
        return p;
    }

    /// Runs `argv` in the WPT tree, its output to `log_path`; its exit
    /// status (128 + n for signal n).
    fn child(w: *Window, argv: []const []const u8, log_path: []const u8) !u8 {
        var file = try Io.Dir.cwd().createFile(w.io, log_path, .{ .exclusive = true });
        defer file.close(w.io);
        var c = try std.process.spawn(w.io, .{
            .argv = argv,
            .cwd = .{ .path = w.wpt_root },
            .stdin = .ignore,
            .stdout = .{ .file = file },
            .stderr = .{ .file = file },
        });
        const term = try c.wait(w.io);
        return switch (term) {
            .exited => |code| code,
            .signal, .stopped => |s| 128 +| @as(u8, @truncate(@backingInt(s))),
            .unknown => 255,
        };
    }

    /// One runner over a list (never an empty one), through the host's
    /// fair-share wrapper: `crane-measure.sh run`, or `sweep` for a whole
    /// worklist. Its journal is <out>/<name>/journal.jsonl.
    /// A run's exit status and its journal's directory.
    const SweepRun = struct { rc: u8, dir: []const u8 };

    fn sweep(w: *Window, name: []const u8, runner: []const u8, list: []const []const u8, parallel: u32, extra: []const []const u8) !SweepRun {
        return w.sweepInto(name, try w.path(name), runner, list, parallel, extra);
    }

    /// `sweep` with its journal in `dir` (a store's part) - its list and
    /// log stay in the window's out as <name>.list and <name>.log.
    fn sweepInto(w: *Window, name: []const u8, dir: []const u8, runner: []const u8, list: []const []const u8, parallel: u32, extra: []const []const u8) !SweepRun {
        std.debug.assert(list.len > 0);
        const list_path = try w.writeList(try std.fmt.allocPrint(w.arena, "{s}.list", .{name}), list);
        const label = try std.fmt.allocPrint(w.arena, "{s}-{s}", .{ w.opts.label, name });
        var argv: std.ArrayList([]const u8) = .empty;
        const n = try std.fmt.allocPrint(w.arena, "{d}", .{parallel});
        if (w.opts.full and list.len >= 5000) {
            try argv.appendSlice(w.arena, &.{ w.measure, "sweep", label, n, list_path, dir, runner, try std.fmt.allocPrint(w.arena, "--wpt-root={s}", .{w.wpt_root}) });
        } else {
            try argv.appendSlice(w.arena, &.{ w.measure, "run", label, n, runner, try std.fmt.allocPrint(w.arena, "--wpt-root={s}", .{w.wpt_root}), try std.fmt.allocPrint(w.arena, "--output={s}", .{dir}), try std.fmt.allocPrint(w.arena, "--parallel={s}", .{n}), try std.fmt.allocPrint(w.arena, "--from-file={s}", .{list_path}) });
        }
        try argv.appendSlice(w.arena, extra);
        w.say("-- {s} START {s}: {d} files, {d} runners", .{ name, w.when(false), list.len, parallel });
        const rc = try w.child(argv.items, try w.path(try std.fmt.allocPrint(w.arena, "{s}.log", .{name})));
        return .{ .rc = rc, .dir = dir };
    }

    fn readRecords(w: *Window, dir: []const u8) ![]const journal.Record {
        const log = try journal.read(w.arena, try std.fs.path.join(w.arena, &.{ dir, "journal.jsonl" }));
        return log.records;
    }

    /// A run's records against its list, on its END line; false when it is
    /// not the list.
    fn endLine(w: *Window, name: []const u8, rc: u8, records: []const journal.Record, list: []const []const u8) !struct { complete: bool, side: Side } {
        const counted = try countSide(w.arena, records, list, false);
        var line: Io.Writer.Allocating = .init(w.arena);
        try counted.count.write(&line.writer);
        const split = try splitSide(w.arena, records, list);
        w.say("-- {s} END {s} rc={d}: {s}; upstream WPT: OK {d}, CRASH {d}, blocking {d}, passed subtests {d}; Crane's own tests: passed subtests {d}", .{ name, w.when(false), rc, line.written(), split.upstream.ok, split.upstream.crash, split.upstream.blocking, split.upstream.passed, split.crane.passed });
        return .{ .complete = counted.count.complete(), .side = counted.side };
    }
};

/// The whole A/B; its exit status.
pub fn run(arena: Allocator, io: Io, opts: Options) !Exit {
    var w: Window = .{ .arena = arena, .io = io, .opts = opts, .measure = "", .wpt_root = "" };
    const input = struct {
        fn f(win: *Window, comptime fmt: []const u8, args: anytype) Exit {
            win.say("INPUT CHECK FAILED: " ++ fmt, args);
            return .input;
        }
    }.f;
    w.say("== wpt_ab {s}: tip {s} ({s}), base {s}{s}", .{ w.when(true), opts.tip, opts.tip_commit, opts.base orelse opts.base_generation orelse opts.base_shared orelse "?", if (opts.dry_run) " (DRY RUN: checks only)" else "" });
    if (w.stopFile()) |f| {
        w.say("STOP ({s}) present: not started", .{f});
        return .stopped;
    }
    if (!std.fs.path.isAbsolute(opts.out)) return input(&w, "--out={s}: name it by its absolute path", .{opts.out});

    // The sides.
    const need_bug = std.mem.indexOfScalar(Step, opts.steps, .bug) != null;
    const tip = switch (try checkFrozen(arena, io, opts.tip, opts.tip_commit, need_bug)) {
        .ok => |f| f,
        .problem => |p| return input(&w, "{s}", .{p}),
    };
    w.say("check: tip {s} OK: {s}", .{ tip.dir, tip.build_info[0..@min(tip.build_info.len, 200)] });
    var base: ?Frozen = null;
    var generation: ?[]const u8 = null;
    // The base's own worklist (a frozen dir's, or the generation's): a listed
    // file it does not hold is ADDED.
    var base_worklist: ?[]const u8 = null;
    // --base-shared: the store, and what it covers of this list (below).
    var shared: ?SharedBase = null;
    if (opts.base) |dir| {
        if (opts.base_generation != null) return input(&w, "--base and --base-generation: one or the other", .{});
        const commit = opts.base_commit orelse return input(&w, "--base needs --base-commit=<sha>", .{});
        base = switch (try checkFrozen(arena, io, dir, commit, false)) {
            .ok => |f| f,
            .problem => |p| return input(&w, "{s}", .{p}),
        };
        w.say("check: base {s} OK: {s}", .{ base.?.dir, base.?.build_info[0..@min(base.?.build_info.len, 200)] });
        base_worklist = base.?.worklist;
        if (std.mem.eql(u8, &tip.runner_sha256, &base.?.runner_sha256)) return input(&w, "the base and the tip are one runner: the A/B compares nothing", .{});
        w.say("check: two different runners", .{});
    } else if (opts.base_generation) |dir| {
        const commit = generationCommit(dir) orelse return input(&w, "--base-generation={s}: a frozen generation is ~/crane-frozen/main-<sha>", .{dir});
        base_worklist = switch (try checkFrozen(arena, io, dir, commit, false)) {
            .ok => |f| f.worklist,
            .problem => |p| return input(&w, "{s}", .{p}),
        };
        const j = try std.fs.path.join(arena, &.{ dir, "full", "journal.jsonl" });
        if (!exists(io, j)) return input(&w, "{s} missing: the generation's full run", .{j});
        generation = try std.fs.path.join(arena, &.{ dir, "full" });
        w.say("check: base generation {s} (main {s}): its full run, read for the listed files", .{ dir, commit });
    } else if (opts.base_shared) |sha| {
        // The host's shared store for main `sha` ([ruling abfast1-1]): its
        // frozen/ is the base side, its parts the base runs already made.
        const root = opts.store.?;
        if (!std.fs.path.isAbsolute(root)) return input(&w, "--store={s}: name it by its absolute path", .{root});
        const dir = switch (try findStore(arena, io, root, sha)) {
            .ok => |d| d,
            .problem => |p| return input(&w, "{s}", .{p}),
        };
        base = switch (try checkFrozen(arena, io, try std.fs.path.join(arena, &.{ dir, "frozen" }), sha, false)) {
            .ok => |f| f,
            .problem => |p| return input(&w, "{s}", .{p}),
        };
        base_worklist = base.?.worklist;
        if (std.mem.eql(u8, &tip.runner_sha256, &base.?.runner_sha256)) return input(&w, "the base and the tip are one runner: the A/B compares nothing", .{});
        const manifest_path = try std.fs.path.join(arena, &.{ dir, "MANIFEST" });
        const text = Io.Dir.cwd().readFileAlloc(io, manifest_path, arena, .limited(64 << 20)) catch |err| switch (err) {
            error.FileNotFound => "",
            else => return input(&w, "{s}: {t}", .{ manifest_path, err }),
        };
        var bad: usize = 0;
        const m = Manifest.parse(arena, text, &bad) catch |err| switch (err) {
            error.BadManifest => return input(&w, "{s}:{d}: not a line of a store's MANIFEST", .{ manifest_path, bad }),
            else => return err,
        };
        const this_host = try hostName(arena, io);
        if (try storeProblem(arena, m, this_host, &base.?.runner_sha256)) |p| return input(&w, "{s}: {s}", .{ dir, p });
        shared = .{ .dir = dir, .manifest_path = manifest_path, .manifest = m, .host = this_host, .class = try storeClass(arena, opts.runners) };
        w.say("check: base store {s} (main {s}, runner {s}, {s}): {d} parts, {d} file runs; two different runners", .{ dir, sha, base.?.runner_sha256[0..12], this_host, m.parts.len, m.files.len });
    } else return input(&w, "a base: --base=<frozen dir> --base-commit=<sha>, --base-generation=<frozen generation dir>, or --base-shared=<main sha> --store=<root>", .{});

    // The tree, the wrapper.
    w.wpt_root = opts.wpt_root orelse if (opts.base_generation) |g| try std.fs.path.join(arena, &.{ g, "tests", "wpt" }) else return input(&w, "--wpt-root=<the WPT tree the runs serve> (the mirror's tests/wpt)", .{});
    if (!exists(io, try std.fs.path.join(arena, &.{ w.wpt_root, "resources", "testharness.js" }))) return input(&w, "no WPT tree at {s} (no resources/testharness.js)", .{w.wpt_root});
    w.measure = opts.measure orelse return input(&w, "--measure=<crane-measure.sh>: the host's fair-share wrapper every WPT run goes through", .{});
    if (!exists(io, w.measure)) return input(&w, "--measure={s} missing", .{w.measure});
    for (opts.crane_tests) |t| if (!exists(io, try std.fs.path.join(arena, &.{ w.wpt_root, t }))) return input(&w, "{s} is not in the served tree {s}", .{ t, w.wpt_root });

    // The lists.
    const worklist_text = Io.Dir.cwd().readFileAlloc(io, tip.worklist, arena, .limited(16 << 20)) catch |err| return input(&w, "{s}: {t}", .{ tip.worklist, err });
    const worklist = try worklistPaths(arena, worklist_text);
    var listed: std.ArrayList([]const u8) = .empty;
    if (opts.full) {
        if (opts.dirs.len > 0) return input(&w, "--full and --dirs: one or the other", .{});
        try listed.appendSlice(arena, worklist);
    } else try listed.appendSlice(arena, try pathsUnder(arena, worklist, opts.dirs));
    if (opts.files) |f| {
        const text = Io.Dir.cwd().readFileAlloc(io, f, arena, .limited(16 << 20)) catch |err| return input(&w, "--files={s}: {t}", .{ f, err });
        try listed.appendSlice(arena, try worklistPaths(arena, text));
    }
    try listed.appendSlice(arena, opts.crane_tests);
    const sample: []const []const u8 = if (opts.sample) try sampleOf(arena, worklist) else &.{};
    try listed.appendSlice(arena, sample);
    const extra = try extraFiles(arena, io, w.wpt_root, opts.extra_dirs);
    try listed.appendSlice(arena, extra);
    const list = try sortUnique(arena, listed.items);
    if (try emptyListProblem(arena, "the A/B", list, "no worklist file under --dirs, and no --files, --crane-tests or --extra-dirs file")) |p| return input(&w, "{s}", .{p});
    const timers = try timerFiles(arena, worklist);
    w.say("check: list {d} files ({s}{s}{s}; {d} outside the worklist from --extra-dirs); timers {d} files of the whole worklist", .{ list.len, if (opts.full) "the whole worklist" else "--dirs", if (opts.files != null) " + --files" else "", if (opts.sample) " + the 1-in-4 sample" else "", extra.len, timers.len });
    // The listed files the base's worklist does not hold were ADDED since:
    // the tip runs them with the rest, the base runs (or a generation's run
    // is read for) the others, and the two are compared over those
    // ([ruling cwl1-7]: a frozen base as well as a generation).
    var compared: []const []const u8 = list;
    var added: []const []const u8 = &.{};
    if (base_worklist) |bw| {
        const bw_text = Io.Dir.cwd().readFileAlloc(io, bw, arena, .limited(16 << 20)) catch |err| return input(&w, "{s}: {t}", .{ bw, err });
        const split = try splitAdded(arena, list, try worklistPaths(arena, bw_text), worklist);
        compared = split.compared;
        added = split.added;
        if (added.len > 0) w.say("check: {d} listed files are in the tip's worklist and not the base's ({s}): ADDED - the tip runs them with the rest, the two sides are compared over the other {d}", .{ added.len, bw, compared.len });
        if (try emptyListProblem(arena, "the base", compared, "the base's worklist holds none of the listed files")) |p| return input(&w, "{s}", .{p});
    }
    // What the store already holds of the compared files: each one's run on
    // this host's runner at this runner count, for its served bytes now.
    if (shared) |*sh| {
        const fonts = try fontsHash(arena, io);
        const harness = try filesDigest(arena, io, w.wpt_root, &harness_files);
        const crane_support = try dirDigest(arena, io, try std.fs.path.join(arena, &.{ w.wpt_root, crane_dir, "resources" }));
        sh.served = try servedOf(arena, io, w.wpt_root, compared, fonts, harness, crane_support);
        sh.coverage = try coverage(arena, sh.manifest, compared, sh.class, sh.served);
        w.say("check: the store holds {d} of the {d} compared files at {s} (fonts {s}, harness {s}); the base runs the other {d} in this window ({d} of them changed since their run)", .{ sh.coverage.covered.len, compared.len, sh.class, fonts, harness[0..@min(harness.len, 16)], sh.coverage.lacking.len, sh.coverage.changed });
    }

    // A fresh out.
    if (exists(io, opts.out)) {
        if (!opts.move_aside) return input(&w, "{s} exists: an earlier run's records would be read as this A/B's - give it a fresh --out, or --out-exists=move-aside", .{opts.out});
        var sb: [32]u8 = undefined;
        const aside = try std.fmt.allocPrint(arena, "{s}.moved-{s}", .{ opts.out, common.utcStamp(&sb, w.nowS()) });
        try Io.Dir.cwd().rename(opts.out, Io.Dir.cwd(), aside, io);
        w.say("check: {s} existed: moved aside to {s}", .{ opts.out, aside });
    }
    if (opts.dry_run) {
        w.say("== checks passed {s} (DRY RUN: nothing run)", .{w.when(false)});
        return .clean;
    }
    try Io.Dir.cwd().createDirPath(io, opts.out);
    w.log = try Io.Dir.cwd().createFile(io, try w.path("ab.log"), .{ .exclusive = true });
    defer if (w.log) |f| f.close(io);
    const list_txt = try w.writeList("list.txt", list);
    var list_sha: [64]u8 = undefined;
    try common.sha256File(io, list_txt, &list_sha);
    w.say("list: {d} files, list.txt sha256 {s}", .{ list.len, &list_sha });

    var steps_text: std.ArrayList(u8) = .empty;
    for (opts.steps, 0..) |st, i| {
        if (i > 0) try steps_text.append(arena, ' ');
        try steps_text.appendSlice(arena, @tagName(st));
    }
    w.say("A/B START {s}: {d} files; steps {s}; out {s}", .{ w.when(true), list.len, steps_text.items, opts.out });
    const ended = struct {
        fn f(win: *Window, code: Exit) Exit {
            win.say("A/B END {s} -> {s}: exit {d} ({t})", .{ win.when(true), win.opts.out, @backingInt(code), code });
            return code;
        }
    }.f;
    var changed: []const []const u8 = &.{};
    var tip_ab_dir: ?[]const u8 = null;
    for (opts.steps) |step| {
        if (w.stopFile()) |f| {
            w.say("STOP ({s}) before {t}", .{ f, step });
            return ended(&w, .stopped);
        }
        switch (step) {
            .ab => {
                var base_records: []const journal.Record = &.{};
                var base_run: build_compare.Run = .{};
                if (shared) |*sh| {
                    const got = try sharedBase(&w, sh, base.?, compared);
                    if (!got.complete) return ended(&w, .incomplete);
                    base_records = got.records;
                    base_run = got.run;
                } else if (base) |b| {
                    const r = try w.sweep("ab-base", b.runner, compared, opts.runners, &.{});
                    base_records = try w.readRecords(r.dir);
                    const e = try w.endLine("ab-base", r.rc, base_records, compared);
                    if (!e.complete) return ended(&w, .incomplete);
                    try build_compare.loadRun(arena, &base_run, r.dir);
                } else {
                    base_records = try w.readRecords(generation.?);
                    const counted = try countSide(arena, base_records, compared, true);
                    var line: Io.Writer.Allocating = .init(arena);
                    try counted.count.write(&line.writer);
                    w.say("-- ab-base (the generation's full run): {s}", .{line.written()});
                    if (!counted.count.complete()) return ended(&w, .incomplete);
                    try build_compare.loadRun(arena, &base_run, generation.?);
                }
                // Against a generation, the tip retries its failures as the
                // generation's sweep did (gen-sweep.sh; hard1's abfull.sh).
                const extra_args: []const []const u8 = if (generation) |g| try arena.dupe([]const u8, &.{try std.fmt.allocPrint(arena, "--retry-failures={s}/journal.jsonl", .{g})}) else &.{};
                const r = try w.sweep("ab-tip", tip.runner, list, opts.runners, extra_args);
                const tip_records = try w.readRecords(r.dir);
                const e = try w.endLine("ab-tip", r.rc, tip_records, list);
                if (!e.complete) return ended(&w, .incomplete);
                tip_ab_dir = r.dir;
                var tip_run: build_compare.Run = .{};
                try build_compare.loadRun(arena, &tip_run, r.dir);
                // A shared base ran at another time: every file that changed is
                // run again on both sides in this window, and a stored record
                // all of those base runs contradict is STALE - the first stands
                // in for it ([ruling abfast1-2]). The verdict stays strict.
                var stale: []const Stale = &.{};
                if (shared) |*sh| {
                    const pre_files = try fileChanges(arena, base_records, tip_records, compared);
                    const pre_subs = try subtestChanges(arena, &base_run, &tip_run, compared);
                    const pre = try changedFiles(arena, pre_files, pre_subs);
                    sh.changed = @intCast(pre.len);
                    if (pre.len > 0) {
                        var base_rows: std.ArrayList([]const journal.Record) = .empty;
                        var first_base: ?build_compare.Run = null;
                        var i: u32 = 1;
                        while (i <= opts.reruns) : (i += 1) {
                            for ([_]bool{ false, true }) |is_tip| {
                                const name = try std.fmt.allocPrint(arena, "rerun{d}-{s}", .{ i, if (is_tip) "tip" else "base" });
                                const rr = try w.sweep(name, if (is_tip) tip.runner else base.?.runner, pre, opts.runners, &.{});
                                const rows = try w.readRecords(rr.dir);
                                const ee = try w.endLine(name, rr.rc, rows, pre);
                                if (!ee.complete) return ended(&w, .incomplete);
                                if (!is_tip) {
                                    try base_rows.append(arena, rows);
                                    if (first_base == null) {
                                        first_base = .{};
                                        try build_compare.loadRun(arena, &first_base.?, rr.dir);
                                    }
                                }
                            }
                        }
                        sh.reruns_done = true;
                        stale = try staleRecords(arena, pre, base_records, base_rows.items);
                        if (stale.len > 0) {
                            base_records = try replaceRecords(arena, base_records, stale);
                            for (stale) |x| try replaceTests(arena, &base_run, &first_base.?, x.path);
                        }
                    }
                }
                const base_side = try splitSide(arena, base_records, compared);
                // The tip over the files the base has too; the added ones go to their own section.
                const tip_side = try splitSide(arena, tip_records, compared);
                const files = try fileChanges(arena, base_records, tip_records, compared);
                const subs = try subtestChanges(arena, &base_run, &tip_run, compared);
                changed = try changedFiles(arena, files, subs);
                _ = try w.writeList("changed.txt", changed);
                const findings = Findings.of(files, subs);
                var report: Io.Writer.Allocating = .init(arena);
                try report.writer.print("==== THE A/B {s}: base {s} against tip {s}\n", .{ w.when(false), if (base) |b| b.commit else generationCommit(opts.base_generation.?).?, tip.commit });
                try writeSides(&report.writer, base_side, tip_side);
                try report.writer.print("  files whose record changed: {d} ({d} lost subtests, {d} newly blocking, {d} new crashes); tests and subtests that differ: {d}; changed files: {d}; subtests that lost their PASS: {d}\n", .{ files.len, findings.lost_files, findings.newly_blocking, findings.new_crashes, subs.len, changed.len, findings.lost_subtests });
                for (files) |f| try report.writer.print("  {s}{s} {s}: {s} {d} -> {s} {d}\n", .{ if (f.lost()) "LOST " else if (f.tip_passed > f.base_passed) "GAINED " else "", if (f.newlyBlocking()) "NEWLY-BLOCKING" else "", f.path, f.base_status, f.base_passed, f.tip_status, f.tip_passed });
                for (subs) |s| try report.writer.print("    {s} :: {s}  {s} -> {s}\n", .{ s.test_id, if (s.subtest.len > 0) s.subtest[0..@min(s.subtest.len, 160)] else "<test>", s.base, s.tip });
                if (added.len > 0) {
                    const base_name = if (base) |b| b.commit else std.fs.path.basename(opts.base_generation.?);
                    const added_crashes = try writeAdded(arena, &report.writer, added, tip_records, base_name);
                    if (added_crashes > 0) w.findings = true;
                }
                if (shared) |sh| try writeShared(&report.writer, .{
                    .commit = base.?.commit,
                    .store = sh.dir,
                    .host = sh.host,
                    .runner = &base.?.runner_sha256,
                    .read = @intCast(sh.coverage.covered.len),
                    .read_parts = try sh.readParts(arena),
                    .ran = @intCast(sh.coverage.lacking.len),
                    .ran_part = sh.ran_part,
                    .changed = sh.changed,
                    .reruns = opts.reruns,
                    .stale = stale,
                });
                const text = report.written();
                try Io.Dir.cwd().writeFile(io, .{ .sub_path = try w.path("ab-compare.txt"), .data = text });
                // The whole comparison is in ab-compare.txt; the log takes its head.
                w.say("{s}", .{text[0..@min(text.len, 64 * 1024)]});
                if (findings.any()) w.findings = true;
            },
            .bug => {
                const tip_dir = tip_ab_dir orelse {
                    w.say("== bug: no tip A/B run in this window to compare with: not run", .{});
                    return ended(&w, .incomplete);
                };
                const r = try w.sweep("bug-tip", tip.bug_runner, list, opts.runners, &.{try std.fmt.allocPrint(arena, "--handle-baseline={s}", .{tip.handle_baseline})});
                const records = try w.readRecords(r.dir);
                const e = try w.endLine("bug-tip", r.rc, records, list);
                if (!e.complete) return ended(&w, .incomplete);
                const rc = try w.child(&.{ tip.build_compare, try std.fmt.allocPrint(arena, "--production={s}", .{tip_dir}), try std.fmt.allocPrint(arena, "--bug-finding={s}", .{r.dir}), try std.fmt.allocPrint(arena, "--log={s}.log", .{r.dir}), try std.fmt.allocPrint(arena, "--known={s}", .{tip.known}), try std.fmt.allocPrint(arena, "--unsettled={s}", .{tip.handle_unsettled}), try std.fmt.allocPrint(arena, "--handle-baseline={s}", .{tip.handle_baseline}) }, try w.path("bug-compare.txt"));
                const text = Io.Dir.cwd().readFileAlloc(io, try w.path("bug-compare.txt"), arena, .limited(64 << 20)) catch "";
                w.say("==== the bug-finding gate (wpt_build_compare) rc={d}:\n{s}", .{ rc, lastLines(text, 30) });
                if (rc != 0) w.findings = true;
            },
            .rerun => {
                if (shared) |sh| if (sh.reruns_done) {
                    w.say("== rerun: done in the ab step against the shared base (its {d} changed files, {d} times on each side)", .{ sh.changed, opts.reruns });
                    continue;
                };
                if (try emptyListProblem(arena, "rerun", changed, "the A/B changed no file")) |p| {
                    w.say("== {s}", .{p});
                    continue;
                }
                var i: u32 = 1;
                while (i <= opts.reruns) : (i += 1) {
                    var rows: [2][]const journal.Record = undefined;
                    for ([_]bool{ false, true }, 0..) |is_tip, k| {
                        const name = try std.fmt.allocPrint(arena, "rerun{d}-{s}", .{ i, if (is_tip) "tip" else "base" });
                        const runner = if (is_tip) tip.runner else if (base) |b| b.runner else {
                            rows[k] = try w.readRecords(generation.?);
                            continue;
                        };
                        const r = try w.sweep(name, runner, changed, opts.runners, &.{});
                        rows[k] = try w.readRecords(r.dir);
                        const e = try w.endLine(name, r.rc, rows[k], changed);
                        if (!e.complete) return ended(&w, .incomplete);
                    }
                    const files = try fileChanges(arena, rows[0], rows[1], changed);
                    const f = Findings.of(files, &.{});
                    w.say("   rerun {d}: {d} of the {d} changed files differ again ({d} lost subtests, {d} newly blocking, {d} new crashes)", .{ i, files.len, changed.len, f.lost_files, f.newly_blocking, f.new_crashes });
                }
            },
            .timers => {
                if (try emptyListProblem(arena, "timers", timers, "the worklist has no " ++ timers_dir ++ "/ file")) |p| {
                    w.say("== {s}", .{p});
                    continue;
                }
                var i: u32 = 1;
                while (i <= opts.timers) : (i += 1) {
                    for ([_]bool{ false, true }) |is_tip| {
                        const runner = if (is_tip) tip.runner else if (base) |b| b.runner else continue;
                        const name = try std.fmt.allocPrint(arena, "timers{d}-{s}", .{ i, if (is_tip) "tip" else "base" });
                        const r = try w.sweep(name, runner, timers, 3, &.{});
                        const e = try w.endLine(name, r.rc, try w.readRecords(r.dir), timers);
                        if (!e.complete) return ended(&w, .incomplete);
                        if (is_tip and e.side.crash > 0) w.findings = true;
                    }
                }
            },
            .verify, .verifybase => {
                const on_base = step == .verifybase;
                var vlist: std.ArrayList([]const u8) = .empty;
                try vlist.appendSlice(arena, opts.crane_tests);
                try vlist.appendSlice(arena, changed);
                const v = try sortUnique(arena, vlist.items);
                if (try emptyListProblem(arena, @tagName(step), v, "no --crane-tests and the A/B changed no file")) |p| {
                    w.say("== {s}", .{p});
                    continue;
                }
                const runner = if (!on_base) tip.runner else if (base) |b| b.runner else {
                    w.say("== verifybase: the base is a generation's run, no runner: not run", .{});
                    continue;
                };
                const r = try w.sweep(@tagName(step), runner, v, opts.runners, &.{ try std.fmt.allocPrint(arena, "--repeat={d}", .{opts.verify_repeat}), "--verify" });
                // The runner's tally (repeat.zig): "verify<label>: STABLE over
                // N runs" or "UNSTABLE - ...", and exit 1 when unstable.
                const tally = Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(arena, &.{ r.dir, "repeat-tally.txt" }), arena, .limited(64 << 20)) catch "";
                const stable = verifyStable(r.rc, tally);
                w.say("-- {t} END {s} rc={d} over {d} files: {s}", .{ step, w.when(false), r.rc, v.len, if (stable) "STABLE" else "NOT STABLE (its log has the unstable entries)" });
                if (!stable and !on_base) w.findings = true;
            },
        }
    }
    return ended(&w, if (w.findings) .findings else .clean);
}

/// Whether a `--repeat --verify` run was stable: it exited 0 and its tally
/// says STABLE and nothing UNSTABLE (a missing tally is not stable).
pub fn verifyStable(rc: u8, tally: []const u8) bool {
    return rc == 0 and std.mem.indexOf(u8, tally, ": STABLE over") != null and std.mem.indexOf(u8, tally, "UNSTABLE") == null;
}

/// The test files under `dirs` in the tree, outside the worklist's own
/// choice: lanes' "record dirs" (bind1, core1), with the same exclusions.
fn extraFiles(arena: Allocator, io: Io, root: []const u8, dirs: []const []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (dirs) |d| {
        const rel = std.mem.trim(u8, d, "/");
        var dir = Io.Dir.cwd().openDir(io, try std.fs.path.join(arena, &.{ root, rel }), .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var walker = try dir.walk(arena);
        defer walker.deinit();
        while (try walker.next(io)) |e| {
            if (e.kind != .file) continue;
            const p = try std.fs.path.join(arena, &.{ rel, e.path });
            if (isTestFile(p)) try out.append(arena, p);
        }
    }
    return out.items;
}

/// A WPT test file by its name (the lanes' find: .html, .htm, .xhtml,
/// .any.js, .window.js, .worker.js), outside the support directories and
/// reference and manual files.
pub fn isTestFile(path: []const u8) bool {
    const exts = [_][]const u8{ ".html", ".htm", ".xhtml", ".any.js", ".window.js", ".worker.js" };
    const ok = for (exts) |e| {
        if (std.mem.endsWith(u8, path, e)) break true;
    } else false;
    if (!ok) return false;
    const excluded = [_][]const u8{ "/resources/", "/support/", "-ref.html", "-manual.", "/tools/", "/helpers", "/common/" };
    for (excluded) |x| if (std.mem.indexOf(u8, path, x) != null) return false;
    for ([_][]const u8{ "resources/", "support/", "tools/", "common/" }) |x| if (std.mem.startsWith(u8, path, x)) return false;
    return true;
}

/// The last `n` lines of `text`.
pub fn lastLines(text: []const u8, n: usize) []const u8 {
    const t = std.mem.trimEnd(u8, text, "\n");
    var seen: usize = 0;
    var i = t.len;
    while (i > 0) {
        i -= 1;
        if (t[i] == '\n') {
            seen += 1;
            if (seen == n) return t[i + 1 ..];
        }
    }
    return t;
}

// ---------------------------------------------------------------------------
// The command line.

const usage =
    \\usage: wpt_ab --tip=<frozen dir> --tip-commit=<sha>
    \\              (--base=<frozen dir> --base-commit=<sha> | --base-generation=<frozen generation dir>
    \\               | --base-shared=<main sha> --store=<root>)
    \\              --out=<dir> [--out-exists=refuse|move-aside]
    \\              (--dirs=<prefix,...> | --full) [--sample] [--extra-dirs=<prefix,...>] [--files=<list>] [--crane-tests=<path,...>]
    \\              [--steps=ab,bug,rerun,timers,verify[,verifybase]] [--runners=16] [--reruns=3] [--timers=3]
    \\              [--verify-repeat=10] [--wpt-root=<dir>] --measure=<crane-measure.sh> [--label=<lane>]
    \\              [--stop-file=<f> ...] [--dry-run]
    \\       (tests/wpt_runner/ab.zig says what each does)
    \\
;

fn valueOf(arg: []const u8, comptime name: []const u8) ?[]const u8 {
    if (std.mem.startsWith(u8, arg, name ++ "=")) return arg[name.len + 1 ..];
    return null;
}

fn splitList(arena: Allocator, text: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var it = std.mem.tokenizeAny(u8, text, ", ");
    while (it.next()) |p| try out.append(arena, p);
    return out.items;
}

/// The options `argv` names; null (and the reason on `why`) when it is not
/// a command.
pub fn parseArgs(arena: Allocator, argv: []const []const u8, why: *[]const u8) !?Options {
    var o: Options = .{ .tip = "", .tip_commit = "", .out = "" };
    var stops: std.ArrayList([]const u8) = .empty;
    for (argv) |arg| {
        const int = struct {
            fn f(v: []const u8) ?u32 {
                return std.fmt.parseInt(u32, v, 10) catch null;
            }
        }.f;
        if (valueOf(arg, "--tip")) |v| o.tip = v else if (valueOf(arg, "--tip-commit")) |v| o.tip_commit = v else if (valueOf(arg, "--base")) |v| o.base = v else if (valueOf(arg, "--base-commit")) |v| o.base_commit = v else if (valueOf(arg, "--base-generation")) |v| o.base_generation = v else if (valueOf(arg, "--base-shared")) |v| o.base_shared = v else if (valueOf(arg, "--store")) |v| o.store = v else if (std.mem.eql(u8, arg, "--sample")) o.sample = true else if (valueOf(arg, "--out")) |v| o.out = v else if (valueOf(arg, "--out-exists")) |v| {
            if (std.mem.eql(u8, v, "move-aside")) o.move_aside = true else if (!std.mem.eql(u8, v, "refuse")) {
                why.* = "--out-exists: refuse or move-aside";
                return null;
            }
        } else if (valueOf(arg, "--dirs")) |v| o.dirs = try splitList(arena, v) else if (std.mem.eql(u8, arg, "--full")) o.full = true else if (valueOf(arg, "--extra-dirs")) |v| o.extra_dirs = try splitList(arena, v) else if (valueOf(arg, "--files")) |v| o.files = v else if (valueOf(arg, "--crane-tests")) |v| o.crane_tests = try splitList(arena, v) else if (valueOf(arg, "--steps")) |v| {
            o.steps = parseSteps(arena, v) catch {
                why.* = "--steps: ab, bug, rerun, timers, verify, verifybase, comma-separated";
                return null;
            };
        } else if (valueOf(arg, "--runners")) |v| o.runners = int(v) orelse 0 else if (valueOf(arg, "--reruns")) |v| o.reruns = int(v) orelse 0 else if (valueOf(arg, "--timers")) |v| o.timers = int(v) orelse 0 else if (valueOf(arg, "--verify-repeat")) |v| o.verify_repeat = int(v) orelse 0 else if (valueOf(arg, "--wpt-root")) |v| o.wpt_root = v else if (valueOf(arg, "--measure")) |v| o.measure = v else if (valueOf(arg, "--label")) |v| o.label = v else if (valueOf(arg, "--stop-file")) |v| try stops.append(arena, v) else if (std.mem.eql(u8, arg, "--dry-run")) o.dry_run = true else {
            why.* = try std.fmt.allocPrint(arena, "unknown argument {s}", .{arg});
            return null;
        }
    }
    o.stop_files = stops.items;
    if (o.tip.len == 0 or o.tip_commit.len == 0 or o.out.len == 0) {
        why.* = "--tip, --tip-commit and --out are required";
        return null;
    }
    if (o.runners == 0 or o.verify_repeat == 0) {
        why.* = "--runners and --verify-repeat are whole numbers above 0";
        return null;
    }
    const bases = @as(u32, @intFromBool(o.base != null)) + @intFromBool(o.base_generation != null) + @intFromBool(o.base_shared != null);
    if (bases > 1) {
        why.* = "one base: --base, --base-generation or --base-shared";
        return null;
    }
    if (o.base_shared != null and o.store == null) {
        why.* = "--base-shared needs --store=<the host's store root>";
        return null;
    }
    if (o.base_shared != null and o.reruns == 0) {
        why.* = "--base-shared reruns every changed file on both sides in the window: --reruns of at least 1";
        return null;
    }
    return o;
}

pub fn main(init: std.process.Init) !u8 {
    host.adopt(init.io);
    var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var why: []const u8 = "";
    const opts = (try parseArgs(arena, args[1..], &why)) orelse {
        std.debug.print("wpt_ab: {s}\n{s}", .{ why, usage });
        return 2;
    };
    return @backingInt(try run(arena, init.io, opts));
}

// ---------------------------------------------------------------------------

const testing = std.testing;

test "the list: --dirs takes worklist files under each directory, and an empty list is refused, never run as the whole tree" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const worklist = try worklistPaths(a, "# the 0.1 worklist\nurl/a.any.js\nurl/b.html\nurlpattern/c.any.js\n\nhtml/webappapis/timers/negative-settimeout.any.js\n");
    try testing.expectEqual(@as(usize, 4), worklist.len);
    const url = try pathsUnder(a, worklist, &.{"url"});
    try testing.expectEqual(@as(usize, 2), url.len);
    // "url" does not take "urlpattern/", and "url/" names the same directory.
    try testing.expectEqual(@as(usize, 2), (try pathsUnder(a, worklist, &.{"url/"})).len);
    try testing.expectEqual(@as(?[]const u8, null), try emptyListProblem(a, "the A/B", url, "-"));
    // hard1-usp, 2026-11-25: a directory with no worklist file.
    const none = try pathsUnder(a, worklist, &.{"no-such-dir"});
    const why = (try emptyListProblem(a, "the A/B", none, "no worklist file under --dirs")).?;
    try testing.expect(std.mem.indexOf(u8, why, "runs the whole tree") != null);
    try testing.expect(std.mem.startsWith(u8, why, "the A/B: the file list is empty"));
}

test "the timer files come from the WHOLE worklist, whatever the A/B's own list; a worklist without one gives an empty list the step refuses" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const worklist = try worklistPaths(a, "url/a.any.js\nhtml/webappapis/timers/negative-settimeout.any.js\nhtml/webappapis/timers/evil-spec-example.any.js\nhtml/webappapis/timersx/other.html\n");
    // A targeted url/ list holds no timer file (hard1-usp's window took its
    // timers from it and ran the whole tree for 70 minutes).
    try testing.expectEqual(@as(usize, 0), (try timerFiles(a, try pathsUnder(a, worklist, &.{"url"}))).len);
    const timers = try timerFiles(a, worklist);
    try testing.expectEqual(@as(usize, 2), timers.len);
    try testing.expectEqualStrings("html/webappapis/timers/negative-settimeout.any.js", timers[0]);
    const none = try timerFiles(a, try worklistPaths(a, "url/a.any.js\n"));
    try testing.expect((try emptyListProblem(a, "timers", none, "the worklist has no timer file")) != null);
}

fn rec(path: []const u8, status: journal.Status, passed: usize, failed: usize) journal.Record {
    return .{ .index = 0, .path = path, .status = status, .passed = passed, .failed = failed };
}

test "a run's records against its list: complete, or INCOMPLETE with what is missing, twice or not listed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const list = [_][]const u8{ "url/a.any.js", "url/b.html", "url/c.html" };
    const whole = [_]journal.Record{ rec("url/a.any.js", .ok, 10, 0), rec("url/b.html", .ok, 0, 3), rec("url/c.html", .crash, 0, 0) };
    const c = try countSide(a, &whole, &list, false);
    try testing.expect(c.count.complete());
    try testing.expectEqual(@as(u32, 2), c.side.ok);
    try testing.expectEqual(@as(u32, 1), c.side.crash);
    // b.html is OK with nothing passing, c.html crashed: both block.
    try testing.expectEqual(@as(u32, 2), c.side.blocking);
    try testing.expectEqual(@as(u64, 10), c.side.passed);
    var line: Io.Writer.Allocating = .init(a);
    try c.count.write(&line.writer);
    try testing.expectEqualStrings("3 of 3 listed files have a record", line.written());

    // A run cut short: one file missing, one recorded twice, one of another list.
    const short = [_]journal.Record{ rec("url/a.any.js", .ok, 10, 0), rec("url/a.any.js", .ok, 10, 0), rec("dom/x.html", .ok, 1, 0) };
    const s = try countSide(a, &short, &list, false);
    try testing.expect(!s.count.complete());
    var line2: Io.Writer.Allocating = .init(a);
    try s.count.write(&line2.writer);
    try testing.expectEqualStrings("1 of 3 listed files have a record - INCOMPLETE: 2 missing (the first: url/b.html) 1 recorded twice 1 not on the list (the first: dom/x.html: another run's records?)", line2.written());
    // A generation's full run as the base: its other files are not unlisted.
    const g = try countSide(a, &[_]journal.Record{ rec("dom/x.html", .ok, 1, 0), whole[0], whole[1], whole[2] }, &list, true);
    try testing.expect(g.count.complete());
}

test "the comparison: files that lost subtests, newly blocking or crashing, and each test and subtest that changed, named by its source file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const list = [_][]const u8{ "url/a.any.js", "url/b.html", "url/c.html", "url/d.html" };
    const base = [_]journal.Record{ rec("url/a.any.js", .ok, 10, 0), rec("url/b.html", .ok, 3, 0), rec("url/c.html", .ok, 5, 0), rec("url/d.html", .ok, 2, 2) };
    const tip = [_]journal.Record{ rec("url/a.any.js", .ok, 9, 1), rec("url/b.html", .ok, 0, 3), rec("url/c.html", .crash, 0, 0), rec("url/d.html", .ok, 4, 0) };
    const files = try fileChanges(a, &base, &tip, &list);
    try testing.expectEqual(@as(usize, 4), files.len);
    const f = Findings.of(files, &.{});
    try testing.expectEqual(@as(u32, 3), f.lost_files);
    // b.html: OK with nothing passing now. c.html: a crash.
    try testing.expectEqual(@as(u32, 2), f.newly_blocking);
    try testing.expectEqual(@as(u32, 1), f.new_crashes);
    try testing.expect(f.any());
    try testing.expect(!Findings.of(files[3..], &.{}).any());

    // The result streams: a generated test is named by its source file.
    var b_run: build_compare.Run = .{};
    var t_run: build_compare.Run = .{};
    try b_run.addStream(a,
        \\{"test":"/url/a.any.worker.html","status":"OK","subtests":[{"name":"x","status":"PASS"},{"name":"y","status":"PASS"}]}
        \\{"test":"/dom/z.html","status":"OK","subtests":[{"name":"q","status":"PASS"}]}
    );
    try t_run.addStream(a,
        \\{"test":"/url/a.any.worker.html","status":"OK","subtests":[{"name":"x","status":"PASS"},{"name":"y","status":"FAIL"}]}
        \\{"test":"/dom/z.html","status":"OK","subtests":[{"name":"q","status":"FAIL"}]}
    );
    const subs = try subtestChanges(a, &b_run, &t_run, &list);
    // dom/z.html is not on the list.
    try testing.expectEqual(@as(usize, 1), subs.len);
    try testing.expectEqualStrings("url/a.any.js", subs[0].source);
    try testing.expectEqualStrings("y", subs[0].subtest);
    const changed = try changedFiles(a, files, subs);
    try testing.expectEqual(@as(usize, 4), changed.len);
    try testing.expectEqualStrings("url/a.any.js", changed[0]);
    // y went PASS -> FAIL: one subtest lost, counted with the files.
    try testing.expectEqual(@as(u32, 1), Findings.of(files, subs).lost_subtests);
}

test "a subtest that loses its PASS is a finding even when its file's passed count rises (lesson workflow-a-per-file-ab-hides-subtest-losses)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const list = [_][]const u8{"css/p.html"};
    // The file gains: 2 passed -> 3 passed. Per file, nothing was lost.
    const base = [_]journal.Record{rec("css/p.html", .ok, 2, 2)};
    const tip = [_]journal.Record{rec("css/p.html", .ok, 3, 1)};
    const files = try fileChanges(a, &base, &tip, &list);
    try testing.expect(!Findings.of(files, &.{}).any());
    var b_run: build_compare.Run = .{};
    var t_run: build_compare.Run = .{};
    try b_run.addStream(a,
        \\{"test":"/css/p.html","status":"OK","subtests":[{"name":"a","status":"PASS"},{"name":"b","status":"PASS"},{"name":"c","status":"FAIL"},{"name":"d","status":"FAIL"}]}
    );
    try t_run.addStream(a,
        \\{"test":"/css/p.html","status":"OK","subtests":[{"name":"a","status":"PASS"},{"name":"b","status":"FAIL"},{"name":"c","status":"PASS"},{"name":"d","status":"PASS"},{"name":"e","status":"PASS"}]}
    );
    const subs = try subtestChanges(a, &b_run, &t_run, &list);
    // b lost; c, d gained; e is new on the tip (a gain, not a loss).
    try testing.expectEqual(@as(usize, 4), subs.len);
    const f = Findings.of(files, subs);
    try testing.expectEqual(@as(u32, 0), f.lost_files);
    try testing.expectEqual(@as(u32, 1), f.lost_subtests);
    try testing.expect(f.any());
    // A subtest that only the base had, PASS, is lost too (the tip lost it).
    const gone = [_]SubtestChange{.{ .source = "css/p.html", .test_id = "/css/p.html", .subtest = "z", .base = "PASS", .tip = build_compare.missing }};
    try testing.expectEqual(@as(u32, 1), Findings.of(&.{}, &gone).lost_subtests);
    // A harness status change is not a subtest loss.
    const harness = [_]SubtestChange{.{ .source = "css/p.html", .test_id = "/css/p.html", .subtest = "", .base = "PASS", .tip = "FAIL" }};
    try testing.expectEqual(@as(u32, 0), Findings.of(&.{}, &harness).lost_subtests);
}

test "the A/B's summary lines: upstream WPT first, Crane's own tests on a line of their own" {
    var buf: [1024]u8 = undefined;
    var w: Io.Writer = .fixed(&buf);
    const none: Side = .{};
    try writeSides(
        &w,
        .{ .upstream = .{ .files = 3, .ok = 3, .passed = 15, .blocking = 0 }, .crane = .{ .files = 2, .ok = 2, .passed = 7, .blocking = 0 } },
        .{ .upstream = .{ .files = 3, .ok = 2, .crash = 1, .passed = 13, .blocking = 2 }, .crane = .{ .files = 2, .ok = 1, .timeout = 1, .passed = 9, .blocking = 1 } },
    );
    try testing.expectEqualStrings(
        \\  upstream WPT: files base 3 tip 3; OK 3 -> 2; ERROR 0 -> 0; TIMEOUT 0 -> 0; CRASH 0 -> 1
        \\  upstream WPT: passed subtests: base 15 tip 13 (-2); blocking files: base 0 tip 2 (+2)
        \\  Crane's own tests (crane/): files base 2 tip 2; passed subtests: base 7 tip 9 (+2); blocking files: base 0 tip 1 (+1)
        \\
    , w.buffered());
    // No Crane test in the list: the line is still there, all zero.
    var w2: Io.Writer = .fixed(&buf);
    try writeSides(&w2, .{ .upstream = .{ .files = 1, .ok = 1, .passed = 2 }, .crane = none }, .{ .upstream = .{ .files = 1, .ok = 1, .passed = 2 }, .crane = none });
    try testing.expect(std.mem.indexOf(u8, w2.buffered(), "  Crane's own tests (crane/): files base 0 tip 0; passed subtests: base 0 tip 0 (+0); blocking files: base 0 tip 0 (+0)\n") != null);
}

test "a side splits into upstream WPT and Crane's own tests: every crane/ file is excluded from the upstream figures" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const list = [_][]const u8{ "crane/a.html", "crane/b.html", "css/c.html", "url/d.any.js", "cranefile/e.html" };
    const records = [_]journal.Record{ rec("crane/a.html", .ok, 40, 0), rec("crane/b.html", .ok, 0, 3), rec("css/c.html", .ok, 5, 1), rec("url/d.any.js", .crash, 0, 0), rec("cranefile/e.html", .ok, 2, 0), rec("dom/x.html", .ok, 99, 0) };
    const s = try splitSide(a, &records, &list);
    // cranefile/ is not crane/: it is upstream.
    try testing.expectEqual(@as(u32, 3), s.upstream.files);
    try testing.expectEqual(@as(u64, 7), s.upstream.passed);
    try testing.expectEqual(@as(u32, 1), s.upstream.blocking);
    try testing.expectEqual(@as(u32, 1), s.upstream.crash);
    try testing.expectEqual(@as(u32, 2), s.crane.files);
    try testing.expectEqual(@as(u64, 40), s.crane.passed);
    try testing.expectEqual(@as(u32, 1), s.crane.blocking);
    try testing.expect(isCraneTest("crane/a.html"));
    try testing.expect(!isCraneTest("cranefile/e.html"));
    try testing.expect(!isCraneTest("css/crane/x.html"));
}

test "against a generation, a listed file its worklist lacks is ADDED, not missing: the base is compared on the rest" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The tip's worklist gained crane/ (GH #240); the generation's did not have it.
    const list = [_][]const u8{ "crane/a.html", "crane/b.html", "url/a.any.js", "url/b.html" };
    const generation_worklist = [_][]const u8{ "url/a.any.js", "url/b.html", "url/gone.html" };
    const tip_worklist = [_][]const u8{ "crane/a.html", "crane/b.html", "url/a.any.js", "url/b.html" };
    const s = try splitAdded(a, &list, &generation_worklist, &tip_worklist);
    try testing.expectEqual(@as(usize, 2), s.compared.len);
    try testing.expectEqualStrings("url/a.any.js", s.compared[0]);
    try testing.expectEqualStrings("url/b.html", s.compared[1]);
    try testing.expectEqual(@as(usize, 2), s.added.len);
    try testing.expectEqualStrings("crane/a.html", s.added[0]);
    // The generation's run has no record of an added file, and is complete over the rest.
    const generation_run = [_]journal.Record{ rec("url/a.any.js", .ok, 10, 0), rec("url/b.html", .ok, 3, 0), rec("url/gone.html", .ok, 1, 0) };
    try testing.expect(!(try countSide(a, &generation_run, &list, true)).count.complete());
    try testing.expect((try countSide(a, &generation_run, s.compared, true)).count.complete());
    // A list with nothing added compares every file.
    const same = try splitAdded(a, s.compared, &generation_worklist, &tip_worklist);
    try testing.expectEqual(@as(usize, 0), same.added.len);
    try testing.expectEqual(@as(usize, 2), same.compared.len);
}

test "a frozen base is split by its own worklist as a generation is: the base runs only the files it lists ([ruling cwl1-7])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // main's frozen worklist.txt (no crane/), the tip's list with Crane's tests.
    const base_worklist = try worklistPaths(a, "# main\ndom/a.html\nurl/b.html\n");
    const list = [_][]const u8{ "crane/x.html", "dom/a.html", "url/b.html" };
    const tip_worklist = try worklistPaths(a, "# lane\ncrane/x.html\ndom/a.html\nurl/b.html\n");
    const s = try splitAdded(a, &list, base_worklist, tip_worklist);
    // The base side's sweep list and the comparison's: the base's files.
    try testing.expectEqual(@as(usize, 2), s.compared.len);
    try testing.expectEqualStrings("dom/a.html", s.compared[0]);
    // Its run over them is complete; over the whole list it would not be.
    const base_run = [_]journal.Record{ rec("dom/a.html", .ok, 2, 0), rec("url/b.html", .ok, 1, 0) };
    try testing.expect((try countSide(a, &base_run, s.compared, false)).count.complete());
    try testing.expect(!(try countSide(a, &base_run, &list, false)).count.complete());
    // The added file is named by the base's commit in the section.
    var out: Io.Writer.Allocating = .init(a);
    _ = try writeAdded(a, &out.writer, s.added, &[_]journal.Record{rec("crane/x.html", .ok, 3, 0)}, "98ca033b9");
    try testing.expect(std.mem.startsWith(u8, out.written(), "==== ADDED: 1 listed files that the base 98ca033b9's worklist does not hold"));
    // A base whose worklist holds none of the list has nothing to compare: refused.
    try testing.expect((try emptyListProblem(a, "the base", (try splitAdded(a, &list, &.{}, tip_worklist)).compared, "none")) != null);
}

test "ADDED is a file the tip's worklist holds and the base's does not; a listed file neither holds (--extra-dirs, --files, --crane-tests) is compared (GH #280)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base_worklist = try worklistPaths(a, "# main\nhtml/canvas/a.html\nurl/b.html\n");
    const tip_worklist = try worklistPaths(a, "# lane\ncrane/new.html\nhtml/canvas/a.html\nurl/b.html\n");
    // An --extra-dirs file (html/canvas/element/ is outside both worklists),
    // a --files one, and a test only the tip's worklist holds.
    const list = [_][]const u8{ "crane/new.html", "html/canvas/a.html", "html/canvas/element/extra.html", "html/canvas/offscreen/listed.html", "url/b.html" };
    const s = try splitAdded(a, &list, base_worklist, tip_worklist);
    try testing.expectEqual(@as(usize, 1), s.added.len);
    try testing.expectEqualStrings("crane/new.html", s.added[0]);
    try testing.expectEqual(@as(usize, 4), s.compared.len);
    try testing.expectEqualStrings("html/canvas/a.html", s.compared[0]);
    try testing.expectEqualStrings("html/canvas/element/extra.html", s.compared[1]);
    try testing.expectEqualStrings("html/canvas/offscreen/listed.html", s.compared[2]);
    try testing.expectEqualStrings("url/b.html", s.compared[3]);
    // A targeted canvas A/B of extra-dirs files only: every one compared, none ADDED.
    const extra = [_][]const u8{ "html/canvas/element/x.html", "html/canvas/element/y.html" };
    const e = try splitAdded(a, &extra, base_worklist, tip_worklist);
    try testing.expectEqual(@as(usize, 0), e.added.len);
    try testing.expectEqual(@as(usize, 2), e.compared.len);
}

test "the ADDED section: the tip's figures over the added files, each blocking one named, a crash counted" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const added = [_][]const u8{ "crane/a.html", "crane/b.html", "crane/c.html", "crane/d.html" };
    const tip = [_]journal.Record{ rec("crane/a.html", .ok, 4, 0), rec("crane/b.html", .ok, 0, 2), rec("crane/c.html", .timeout, 1, 0), rec("crane/d.html", .crash, 0, 0), rec("url/a.any.js", .ok, 10, 0) };
    var out: Io.Writer.Allocating = .init(a);
    const crashes = try writeAdded(a, &out.writer, &added, &tip, "main-0e1dc1c717");
    try testing.expectEqual(@as(u32, 1), crashes);
    try testing.expectEqualStrings(
        \\==== ADDED: 4 listed files that the base main-0e1dc1c717's worklist does not hold, run by the tip alone (no base to compare)
        \\  added files: OK 2, ERROR 0, TIMEOUT 1, CRASH 1; blocking 3; passed subtests 5
        \\  ADDED-BLOCKING crane/b.html: OK 0 passed, 2 failed
        \\  ADDED-BLOCKING crane/c.html: TIMEOUT 1 passed, 0 failed
        \\  ADDED-CRASH crane/d.html: CRASH 0 passed, 0 failed
        \\
    , out.written());
    // The section begins with a line that is not indented: a reader of THE A/B block (merge_gate parseCompare) ends there.
    try testing.expect(out.written()[0] != ' ');
}

test "a verify run is stable only when it exited 0 and its tally says so" {
    try testing.expect(verifyStable(0, "verify: STABLE over 10 runs (every file, harness status and subtest had one status in every run)\n"));
    try testing.expect(verifyStable(0, "verify (tip): STABLE over 10 runs\n"));
    try testing.expect(!verifyStable(1, "verify: UNSTABLE - 1 with a status that differs between the 10 runs:\n"));
    try testing.expect(!verifyStable(0, ""));
    try testing.expect(!verifyStable(1, "verify: STABLE over 10 runs\n"));
}

test "a test URL's source file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("url/a.any.js", try sourceOf(a, "/url/a.any.html"));
    try testing.expectEqualStrings("url/a.any.js", try sourceOf(a, "/url/a.any.sharedworker.html?x=1"));
    try testing.expectEqualStrings("url/a.window.js", try sourceOf(a, "/url/a.window.html"));
    try testing.expectEqualStrings("url/a.worker.js", try sourceOf(a, "/url/a.worker.html"));
    try testing.expectEqualStrings("url/b.html", try sourceOf(a, "/url/b.html#frag"));
}

test "a frozen generation is named by its directory; a WPT test file by its name" {
    try testing.expectEqualStrings("f8e6c08c23", generationCommit("/home/u/crane-frozen/main-f8e6c08c23").?);
    try testing.expectEqual(@as(?[]const u8, null), generationCommit("/home/u/crane-frozen/latest"));
    try testing.expect(isTestFile("webaudio/a.html"));
    try testing.expect(isTestFile("webaudio/b.any.js"));
    try testing.expect(!isTestFile("webaudio/resources/c.html"));
    try testing.expect(!isTestFile("webaudio/d-ref.html"));
    try testing.expect(!isTestFile("webaudio/e.js"));
}

test "a frozen dir: its runners' sums, its worklist, its commit; nested or flat" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "zig-out/bin");
    var sums: Io.Writer.Allocating = .init(a);
    for (bug_files) |f| {
        try tmp.dir.writeFile(io, .{ .sub_path = try std.fs.path.join(a, &.{ "zig-out/bin", f }), .data = f });
        var hex: [64]u8 = undefined;
        const root = try tmp.dir.realPathFileAlloc(io, ".", a);
        try common.sha256File(io, try std.fs.path.join(a, &.{ root, "zig-out/bin", f }), &hex);
        try sums.writer.print("{s}  {s}\n", .{ &hex, f });
    }
    try tmp.dir.writeFile(io, .{ .sub_path = "zig-out/bin/SHA256SUMS", .data = sums.written() });
    try tmp.dir.writeFile(io, .{ .sub_path = "worklist.txt", .data = "url/a.any.js\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "wpt_build_differences.txt", .data = "" });
    try tmp.dir.writeFile(io, .{ .sub_path = "BUILD_INFO", .data = "tree=lane/tool1-ab 97ab1aaf2 built on server1\n" });
    const dir = try tmp.dir.realPathFileAlloc(io, ".", a);
    // The side the bug-finding runner runs needs the tree's handle caps; a
    // base side does not (lane gate2).
    try testing.expect(std.mem.indexOf(u8, (try checkFrozen(a, io, dir, "97ab1aaf2", true)).problem, "wpt_handle_leaks_baseline.txt missing") != null);
    try testing.expect((try checkFrozen(a, io, dir, "97ab1aaf2", false)) == .ok);
    try tmp.dir.writeFile(io, .{ .sub_path = "wpt_handle_leaks_baseline.txt", .data = "# none\n" });
    try testing.expect(std.mem.indexOf(u8, (try checkFrozen(a, io, dir, "97ab1aaf2", true)).problem, "wpt_handle_unsettled.txt missing") != null);
    try tmp.dir.writeFile(io, .{ .sub_path = "wpt_handle_unsettled.txt", .data = "# none\n" });
    const ok = (try checkFrozen(a, io, dir, "97ab1aaf2", true)).ok;
    try testing.expect(std.mem.endsWith(u8, ok.runner, "zig-out/bin/wpt_runner"));
    try testing.expect(std.mem.endsWith(u8, ok.handle_baseline, "wpt_handle_leaks_baseline.txt"));
    try testing.expect(std.mem.indexOf(u8, (try checkFrozen(a, io, dir, "0aa42fcdc", true)).problem, "does not name commit 0aa42fcdc") != null);
    try tmp.dir.deleteFile(io, "worklist.txt");
    try testing.expect(std.mem.indexOf(u8, (try checkFrozen(a, io, dir, "97ab1aaf2", true)).problem, "worklist.txt missing") != null);
}

test "the command line: required options, steps, and what is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var why: []const u8 = "";
    const o = (try parseArgs(a, &.{ "--tip=/t", "--tip-commit=97ab1aaf2", "--base-generation=/g/main-f8e6c08c23", "--out=/o", "--dirs=url,dom/nodes", "--steps=ab,timers,rerun", "--timers=1", "--stop-file=/s1", "--stop-file=/s2" }, &why)).?;
    try testing.expectEqual(@as(usize, 2), o.dirs.len);
    try testing.expectEqualSlices(Step, &.{ .ab, .timers, .rerun }, o.steps);
    try testing.expectEqual(@as(u32, 1), o.timers);
    try testing.expectEqual(@as(usize, 2), o.stop_files.len);
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{"--tip=/t"}, &why));
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{ "--tip=/t", "--tip-commit=x", "--out=/o", "--steps=ab,cost" }, &why));
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{ "--tip=/t", "--tip-commit=x", "--out=/o", "--bogus" }, &why));
    try testing.expectEqualStrings("unknown argument --bogus", why);
}

test "the 1-in-4 sample is the lanes' awk 'NR%4==1': every fourth worklist path from the first" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const wl = try worklistPaths(a, "# c\na/1.html\na/2.html\na/3.html\na/4.html\nb/5.html\nb/6.html\n\nb/7.html\nb/8.html\nc/9.html\n");
    const s = try sampleOf(a, wl);
    try testing.expectEqual(@as(usize, 3), s.len);
    try testing.expectEqualStrings("a/1.html", s[0]);
    try testing.expectEqualStrings("b/5.html", s[1]);
    try testing.expectEqualStrings("c/9.html", s[2]);
    try testing.expectEqual(@as(usize, 0), (try sampleOf(a, &.{})).len);
}

const manifest_text = "# wpt_ab shared base store\n" ++
    "commit\t5a4bfd4a7\n" ++
    "host\tserver1\n" ++
    "runner\tcac9096ae8f817dcc92c50dbc666bb9be87d74d3cb8292a1ee2313ae31107cf4\n" ++
    "part\t001\tr16\t8:34 AM ET 2026-12-09\t3\t/w/conc1/ab\n" ++
    "file\tdom/a.html\tr16\t001\taaaa\tfp1\n" ++
    "file\tdom/b.html\tr16\t001\tbbbb\tfp1\n" ++
    "file\turl/c.html\tr16\t001\tcccc\tfp1\n" ++
    "part\t002\tr16\t9:40 AM ET 2026-12-09\t1\t/w/restore1/ab\n" ++
    "file\tdom/b.html\tr16\t002\tbbb2\tfp1\n" ++
    "file\tdom/a.html\tr8\t003\taaaa\tfp1\n";

test "a store's manifest: its parts and files, a file's later run replaces its earlier one, a line it cannot read refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var bad: usize = 0;
    const m = try Manifest.parse(a, manifest_text, &bad);
    try testing.expectEqualStrings("server1", m.host);
    try testing.expectEqualStrings("5a4bfd4a7", m.commit);
    try testing.expectEqual(@as(usize, 2), m.parts.len);
    try testing.expectEqual(@as(usize, 5), m.files.len);
    try testing.expectEqualStrings("002", m.current("dom/b.html", "r16").?.part);
    try testing.expectEqualStrings("bbb2", m.current("dom/b.html", "r16").?.sha256);
    try testing.expectEqualStrings("001", m.current("dom/a.html", "r16").?.part);
    try testing.expectEqualStrings("003", m.current("dom/a.html", "r8").?.part);
    try testing.expect(m.current("dom/z.html", "r16") == null);
    try testing.expectEqualStrings("9:40 AM ET 2026-12-09", m.part("002").?.made);
    try testing.expectEqualStrings("003", try m.nextPart(a));
    try testing.expectEqualStrings("001", try (Manifest{}).nextPart(a));
    // It writes back what it read.
    var out: Io.Writer.Allocating = .init(a);
    try m.format(&out.writer);
    const again = try Manifest.parse(a, out.written(), &bad);
    try testing.expectEqual(m.files.len, again.files.len);
    try testing.expectEqualStrings("002", again.current("dom/b.html", "r16").?.part);
    try testing.expectEqualStrings(m.runner, again.runner);
    // A line it does not know, or a file line short of a field.
    try testing.expectError(error.BadManifest, Manifest.parse(a, "commit\tx\nwhat\ty\n", &bad));
    try testing.expectEqual(@as(usize, 2), bad);
    try testing.expectError(error.BadManifest, Manifest.parse(a, "file\tdom/a.html\tr16\t001\taaaa\n", &bad));
}

test "a file's fingerprint: fonts and harness for every file; the Crane helpers for a Crane test only" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const dom1 = try fingerprintOf(a, "dom/a.html", "f1", "h1", "c1");
    const dom2 = try fingerprintOf(a, "dom/a.html", "f1", "h1", "c2");
    try testing.expectEqual(@as(usize, 16), dom1.len);
    // A change to crane/resources/ does not touch an upstream file's.
    try testing.expectEqualStrings(dom1, dom2);
    try testing.expect(!std.mem.eql(u8, dom1, try fingerprintOf(a, "dom/a.html", "f2", "h1", "c1")));
    try testing.expect(!std.mem.eql(u8, dom1, try fingerprintOf(a, "dom/a.html", "f1", "h2", "c1")));
    const crane1 = try fingerprintOf(a, "crane/x.html", "f1", "h1", "c1");
    try testing.expect(!std.mem.eql(u8, crane1, try fingerprintOf(a, "crane/x.html", "f1", "h1", "c2")));
}

test "coverage: a file is read from the store only when its last run is this class and its served bytes and fingerprint match" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var bad: usize = 0;
    const m = try Manifest.parse(a, manifest_text, &bad);
    const list = [_][]const u8{ "dom/a.html", "dom/b.html", "url/c.html", "url/new.html" };
    const served = [_]Served{
        .{ .sha256 = "aaaa", .fingerprint = "fp1" },
        // dom/b.html's later run (part 002) is the one that counts.
        .{ .sha256 = "bbb2", .fingerprint = "fp1" },
        // url/c.html's bytes changed since its run.
        .{ .sha256 = "cc22", .fingerprint = "fp1" },
        .{ .sha256 = "nnnn", .fingerprint = "fp1" },
    };
    const c = try coverage(a, m, &list, "r16", &served);
    try testing.expectEqual(@as(usize, 2), c.covered.len);
    try testing.expectEqualStrings("dom/a.html", c.covered[0].path);
    try testing.expectEqualStrings("001", c.covered[0].part);
    try testing.expectEqualStrings("002", c.covered[1].part);
    try testing.expectEqual(@as(usize, 2), c.lacking.len);
    try testing.expectEqualStrings("url/c.html", c.lacking[0]);
    try testing.expectEqualStrings("url/new.html", c.lacking[1]);
    try testing.expectEqual(@as(u32, 1), c.changed);
    // Another class (8 runners) reads only what ran at 8.
    const c8 = try coverage(a, m, &list, "r8", &served);
    try testing.expectEqual(@as(usize, 1), c8.covered.len);
    // A new fingerprint (the fonts or the harness moved): nothing is read.
    const moved = [_]Served{ .{ .sha256 = "aaaa", .fingerprint = "fp2" }, .{ .sha256 = "bbb2", .fingerprint = "fp2" }, .{ .sha256 = "cccc", .fingerprint = "fp2" }, .{ .sha256 = "nnnn", .fingerprint = "fp2" } };
    try testing.expectEqual(@as(usize, 0), (try coverage(a, m, &list, "r16", &moved)).covered.len);
}

test "a store stands for this host's runs on its own frozen runner only" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var bad: usize = 0;
    const m = try Manifest.parse(a, manifest_text, &bad);
    try testing.expectEqual(@as(?[]const u8, null), try storeProblem(a, m, "server1", m.runner));
    try testing.expect(std.mem.indexOf(u8, (try storeProblem(a, m, "server2", m.runner)).?, "server1") != null);
    try testing.expect(std.mem.indexOf(u8, (try storeProblem(a, m, "server1", "0000000000000000000000000000000000000000000000000000000000000000")).?, "runner") != null);
    // A new store (no runs yet) stands for any host.
    try testing.expectEqual(@as(?[]const u8, null), try storeProblem(a, .{}, "server2", m.runner));
    // The pool's host rename (the user, 2026-12-15): a store run on server1 before it is the renamed
    // linux-1's own; linux-2 (server2) is still another host.
    try testing.expectEqual(@as(?[]const u8, null), try storeProblem(a, m, "linux-1", m.runner));
    try testing.expect(std.mem.indexOf(u8, (try storeProblem(a, m, "linux-2", m.runner)).?, "server1") != null);
}

test "the drift guard: a stored record every in-window base rerun contradicts is STALE, and the first rerun stands in; one agreeing rerun keeps it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const changed = [_][]const u8{ "sw/nav.html", "dom/a.html", "url/b.html" };
    const stored = [_]journal.Record{ rec("sw/nav.html", .ok, 1, 0), rec("dom/a.html", .ok, 5, 0), rec("url/b.html", .ok, 3, 0), rec("x/other.html", .ok, 1, 0) };
    const r1 = [_]journal.Record{ rec("sw/nav.html", .ok, 0, 1), rec("dom/a.html", .ok, 4, 1), rec("url/b.html", .timeout, 0, 0) };
    const r2 = [_]journal.Record{ rec("sw/nav.html", .ok, 1, 0), rec("dom/a.html", .ok, 4, 1), rec("url/b.html", .timeout, 0, 0) };
    const r3 = [_]journal.Record{ rec("sw/nav.html", .ok, 0, 1), rec("dom/a.html", .ok, 4, 1), rec("url/b.html", .ok, 2, 1) };
    const stale = try staleRecords(a, &changed, &stored, &.{ &r1, &r2, &r3 });
    // sw/nav.html: rerun 2 agrees with the store - kept. dom/a.html: every
    // rerun says 4, the store 5 - STALE. url/b.html: no rerun says OK 3 - STALE.
    try testing.expectEqual(@as(usize, 2), stale.len);
    try testing.expectEqualStrings("dom/a.html", stale[0].path);
    try testing.expectEqual(@as(usize, 4), stale[0].first.passed);
    try testing.expectEqual(@as(usize, 5), stale[0].stored.passed);
    try testing.expectEqual(@as(usize, 3), stale[0].reruns.len);
    try testing.expectEqualStrings("url/b.html", stale[1].path);
    try testing.expectEqual(journal.Status.timeout, stale[1].first.status);
    // No rerun, no verdict on the store.
    try testing.expectEqual(@as(usize, 0), (try staleRecords(a, &changed, &stored, &.{})).len);
}

test "the SHARED BASE section: after the block, unindented first line, every STALE file named" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const parts = [_]Manifest.Part{.{ .id = "001", .class = "r16", .made = "8:34 AM ET 2026-12-09", .files = 15158, .out = "/w/conc1/ab" }};
    const stale = [_]Stale{.{ .path = "dom/a.html", .stored = rec("dom/a.html", .ok, 5, 0), .first = rec("dom/a.html", .ok, 4, 1), .reruns = &.{ rec("dom/a.html", .ok, 4, 1), rec("dom/a.html", .ok, 4, 1), rec("dom/a.html", .ok, 4, 1) } }};
    try writeShared(&out.writer, .{ .commit = "5a4bfd4a7", .store = "/h/crane-abbase/5a4bfd4a7", .host = "server1", .runner = "cac9096ae8f817dcc92c50dbc666bb9be87d74d3cb8292a1ee2313ae31107cf4", .read = 4100, .read_parts = &parts, .ran = 41, .ran_part = "002", .changed = 2, .reruns = 3, .stale = &stale });
    const text = out.written();
    try testing.expect(std.mem.startsWith(u8, text, "==== SHARED BASE: main 5a4bfd4a7 from /h/crane-abbase/5a4bfd4a7 on server1, runner cac9096ae8f8"));
    try testing.expect(std.mem.indexOf(u8, text, "  read from the store: 4100 files (part 001, r16, run 8:34 AM ET 2026-12-09, 15158 files)") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  run in this window and added as part 002: 41 files") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  the 2 changed files rerun on both sides in this window, 3 times") != null);
    try testing.expect(std.mem.indexOf(u8, text, "  STALE dom/a.html: stored OK 5, in-window base OK 4, OK 4, OK 4: compared with the first") != null);
    // merge_gate's reader of the block: THE A/B ends at the first unindented line.
    const both = try std.mem.concat(a, u8, &.{ ab_compare_fixture, text });
    try testing.expect(both.len > ab_compare_fixture.len and both[ab_compare_fixture.len] != ' ');
}

const ab_compare_fixture = "==== THE A/B 9:44 AM ET: base 5a4bfd4a7 against tip 4757838a5\n  files: base 1 tip 1; OK 1 -> 1; ERROR 0 -> 0; TIMEOUT 0 -> 0; CRASH 0 -> 0\n";

test "the command line: a shared base needs its store and is the only base; --sample" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var why: []const u8 = "";
    const o = (try parseArgs(a, &.{ "--tip=/t", "--tip-commit=4757838a5", "--base-shared=5a4bfd4a7", "--store=/h/crane-abbase", "--out=/o", "--dirs=url", "--sample" }, &why)).?;
    try testing.expectEqualStrings("5a4bfd4a7", o.base_shared.?);
    try testing.expectEqualStrings("/h/crane-abbase", o.store.?);
    try testing.expect(o.sample);
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{ "--tip=/t", "--tip-commit=x", "--base-shared=5a4bfd4a7", "--out=/o" }, &why));
    try testing.expectEqualStrings("--base-shared needs --store=<the host's store root>", why);
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{ "--tip=/t", "--tip-commit=x", "--base-shared=5a4bfd4a7", "--store=/s", "--base=/b", "--base-commit=y", "--out=/o" }, &why));
    try testing.expectEqualStrings("one base: --base, --base-generation or --base-shared", why);
    // The drift guard needs its reruns.
    try testing.expectEqual(@as(?Options, null), try parseArgs(a, &.{ "--tip=/t", "--tip-commit=x", "--base-shared=5a4bfd4a7", "--store=/s", "--out=/o", "--reruns=0" }, &why));
    try testing.expectEqualStrings("--base-shared reruns every changed file on both sides in the window: --reruns of at least 1", why);
}

test "the window and the command line compile in the test build (the tests above reach only their parts)" {
    _ = &run;
    _ = &main;
}

test "a font set's digest: the same lines in any order, each once, are one digest; another line moves it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const one = try linesDigest(a, &.{ "/usr/share/fonts/a.ttf 100", "/usr/share/fonts/b.ttf 200" });
    try testing.expectEqual(@as(usize, 16), one.len);
    try testing.expectEqualStrings(one, try linesDigest(a, &.{ "/usr/share/fonts/b.ttf 200", "/usr/share/fonts/a.ttf 100", "/usr/share/fonts/a.ttf 100" }));
    try testing.expect(!std.mem.eql(u8, one, try linesDigest(a, &.{ "/usr/share/fonts/a.ttf 100", "/usr/share/fonts/b.ttf 201" })));
    // No font at all is a digest too, not an empty name.
    try testing.expectEqual(@as(usize, 16), (try linesDigest(a, &.{})).len);
}
