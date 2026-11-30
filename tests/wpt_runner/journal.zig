//! Crash-tolerant run journal for the WPT runner.
//!
//! The runner executes every test in one process against one V8 isolate. A
//! segfault in any single test therefore ends the entire run, and a run that
//! cannot finish cannot produce a baseline. The journal is the piece that makes
//! a full run possible: each completed test is appended to a JSONL file and
//! written straight through to the file descriptor, so after an abnormal exit
//! the records on disk say exactly how far the process got.
//!
//! A supervisor reads `nextIndex()` from the journal, records a `crash` entry
//! for the test that did not report, and restarts the child one past it.
//!
//! Records are written unbuffered, one `writeAll` per line. Buffering would
//! lose the last few records precisely when they matter most - identifying the
//! test that crashed depends on the record *before* it having reached the disk.

const std = @import("std");
const host = @import("host");
const Allocator = std.mem.Allocator;

/// What a finished file left in its Browser that the next file would run
/// into, as the runner's adapter asks it of the Browser after the file.
pub const Leftovers = struct {
    /// Service worker registrations in the Browser's registration map. A
    /// registration outlives the page that made it - the next file's
    /// register() at its scope updates it instead of installing, its
    /// worker answers the next file's fetches at that scope, and
    /// getRegistrations() lists it - so a file that ends without
    /// unregistering what it registered hands that to whichever file runs
    /// next in the process.
    service_worker_registrations: usize = 0,
};

/// Which WPT runner build wrote a record (tests/wpt_runner/build_mode.zig
/// `RunnerBuild`; the user, 2026-11-09). Only the production run's records
/// are published (tools/wpt_progress.py refuses the others); a record with
/// none is older than the split - the hybrid runner of generation 213 and
/// before.
pub const Build = enum {
    production,
    bug_finding,

    pub fn toString(self: Build) []const u8 {
        return switch (self) {
            .production => "production",
            .bug_finding => "bug-finding",
        };
    }

    pub fn fromString(s: []const u8) ?Build {
        if (std.mem.eql(u8, s, "production")) return .production;
        if (std.mem.eql(u8, s, "bug-finding")) return .bug_finding;
        return null;
    }
};

/// The rung of the heap's reservation ladder the Browser that ran a file got
/// (runtime.BrowserScope.Heap.Rung, by name: tests/wpt_runner/main.zig
/// `heapRungOf` asserts at compile time that every rung has its name here),
/// or `none` for a Browser with no heap. Below `full` a Browser's general
/// memory is the host allocator's, not its heap's pools, so the run did not
/// exercise the hardened allocator: the bug-finding gate fails on it
/// (build_compare.zig `HeapRungs`; allocator-hardening design 10.2; audit
/// report-B H1).
pub const HeapRung = enum {
    full,
    cage_alone,
    smaller_cage,
    unreserved,
    none,

    pub fn fromString(s: []const u8) ?HeapRung {
        return std.meta.stringToEnum(HeapRung, s);
    }
};

/// Outcome of running one test file in one global context.
///
/// The first three mirror WPT's harness statuses; `crash` is ours, written by
/// the supervisor for a test that never reported one of its own.
pub const Status = enum {
    ok,
    @"error",
    timeout,
    crash,

    /// Whether the runner ends its Browser after a file that ended so, and
    /// starts the next file with a fresh one: after a TIMEOUT or an ERROR, as
    /// wptrunner restarts the browser after any unexpected result (Crane
    /// keeps no expectations: every TIMEOUT and every ERROR is unexpected). A
    /// file that times out or errors may leave state the next file would run
    /// into - a service worker whose install never settles holds its scope's
    /// job queue for the Browser's life; a file whose cleanup failed (ERROR)
    /// left one just the same (service-workers/service-worker/
    /// update-not-allowed.https.html left waiting.https.html a stuck install
    /// at 'resources/blank.html'). A CRASH is the supervisor's: the process
    /// is gone, and a new one starts. (A stall the watchdog catches ends the
    /// process too.)
    ///
    /// And after any file that left a service worker registration behind,
    /// whatever its status: wptrunner runs each file in a fresh browser
    /// profile's worth of service worker state only because WPT's tests
    /// clean up after themselves; one that does not (an error message
    /// event file that registers at 'resources' and never unregisters) left
    /// the next files a controller they never asked for (installing.https,
    /// ServiceWorkerGlobalScope/unregister.https, lane sw1-b3's A/B). The
    /// runner restarts the Browser - it never unregisters for the file,
    /// which would run script and the Unregister job on its behalf.
    pub fn restartsBrowser(self: Status, leftovers: Leftovers) bool {
        if (self == .crash) return false;
        return self == .timeout or self == .@"error" or leftovers.service_worker_registrations > 0;
    }

    pub fn toString(self: Status) []const u8 {
        return switch (self) {
            .ok => "OK",
            .@"error" => "ERROR",
            .timeout => "TIMEOUT",
            .crash => "CRASH",
        };
    }

    pub fn fromString(s: []const u8) ?Status {
        inline for (@typeInfo(Status).@"enum".field_values) |field_value| {
            const value: Status = @fromBackingInt(@intCast(field_value));
            if (std.mem.eql(u8, s, value.toString())) return value;
        }
        return null;
    }

    /// How bad an outcome is, for "worst wins" aggregation over the several
    /// global contexts one test file runs in.
    ///
    /// A timeout ranks below an error: the test at least got as far as running.
    /// Declared explicitly rather than leaning on the enum's integer values,
    /// which exist to name the wire format, not to rank it.
    pub fn severity(self: Status) u8 {
        return switch (self) {
            .ok => 0,
            .timeout => 1,
            .@"error" => 2,
            .crash => 3,
        };
    }
};

/// One journal line: what happened to one test.
pub const Record = struct {
    /// Position in the worklist. This is what makes resumption possible, so it
    /// must be the index into the worklist file, not into whatever subset of it
    /// a given child happened to run.
    index: usize,
    path: []const u8,
    context: []const u8 = "",
    status: Status,
    passed: usize = 0,
    failed: usize = 0,
    timed_out: usize = 0,
    notrun: usize = 0,
    /// Time spent waiting for the page to signal `__wpt_complete`, summed over
    /// every context of this file.
    ///
    /// This is *not* how long the file took, and it is not subtest time either:
    /// a classic `<script>` runs to completion while the HTML is being parsed,
    /// so a file whose subtests are all synchronous can register and run every
    /// one of them before this clock even starts. Zero here means the page was
    /// already finished on arrival, not that it was free. Use `wall_ms` for cost.
    duration_ms: u64 = 0,
    /// Time spent creating the V8 context and installing testharness.js, summed
    /// over every context of this file.
    ///
    /// Zero in journals written before this field existed.
    nav_ms: u64 = 0,
    /// Time spent fetching the page, parsing it, and running its scripts to the
    /// end of the document, summed over every context of this file.
    ///
    /// For a file of synchronous subtests this is where nearly all of the real
    /// work lands, which is why it is broken out from `duration_ms`.
    ///
    /// Zero in journals written before this field existed.
    load_ms: u64 = 0,
    /// Wall-clock time the runner spent on this file, measured around every
    /// context of it, so it covers the phases above plus teardown and the
    /// runner's own per-file bookkeeping.
    ///
    /// `wall_ms - nav_ms - load_ms - duration_ms` is what nothing else claims.
    ///
    /// Zero in journals written before this field existed.
    wall_ms: u64 = 0,

    /// Isolate-ownership checking (Phase 5), carried per record so a SHARDED run
    /// can be aggregated.
    ///
    /// The supervisor spawns a child process per shard and the counters live in
    /// the child, so without carrying them here a directory run reports nothing -
    /// and directory runs are how the worker variants (the paths most likely to
    /// break confinement) actually get exercised.
    ///
    /// BOTH are needed. Violations alone cannot distinguish "measured clean" from
    /// "never ran": 0/0 means the instrument did not execute, 0/40 means the
    /// invariant held. Zero in journals written before these fields existed, which
    /// reads correctly as "not measured".
    ownership_checks: usize = 0,
    ownership_violations: usize = 0,

    /// V8's used heap, in KiB, when the file finished - the page still alive.
    ///
    /// A shard runs ~1,000 files in one process, and a page that leaves
    /// anything reachable raises the floor for every file after it. When the
    /// heap hits V8's limit the process dies of FatalProcessOutOfMemory,
    /// charged to whichever file happened to be loading. The trend across a
    /// shard's records names the files that raise the floor; the one that
    /// crashed usually did not. No forced collection, so it includes garbage:
    /// read the floor, not a single value.
    ///
    /// Zero in journals written before this field existed, and for a file the
    /// supervisor recorded after its child died.
    heap_used_kb: u64 = 0,

    /// V8 native contexts alive in the heap after the file: one per window,
    /// frame and worker realm still reachable. A finished page should leave
    /// none of its own behind, so across a shard this should stay flat; a
    /// count that climbs by a page's frame count per file is a page whose
    /// contexts something still holds. Exact where `heap_used_kb` is noisy -
    /// read it with CRANE_HEAP_GC=1, or it includes contexts the collector
    /// has not reached yet. Zero in journals written before it existed.
    native_contexts: u64 = 0,

    message: ?[]const u8 = null,

    /// The same file's second run, when the run retried it
    /// (`--retry-failures`: a file that did not fully pass runs once more at
    /// the end of its run, in the same runner). It is evidence, never a
    /// result: the fields above stay the FIRST run's, and nothing sums the
    /// retry - a retry's pass is not a pass. Null for a file never retried,
    /// and in journals written before retries existed.
    retry: ?Retry = null,

    /// Set instead of `retry` when the sweep had a baseline journal
    /// (`--retry-failures=<journal>`) and this file's first result matched
    /// its record there: the file fails the way it failed last generation,
    /// so it was not run again. It tells "not retried" from "retried and
    /// agreed" (which has `retry`). Journalled as `"retry_skipped":"matches baseline"`.
    retry_skipped: bool = false,

    /// The runner build that wrote the record (`Build`); null in journals
    /// written before the split. `Journal.record` stamps its own build on a
    /// record that names none.
    build: ?Build = null,

    /// The heap rung of the Browser that ran the file (`HeapRung`), which the
    /// runner reads from it as it records the file. Null for a record the
    /// supervisor wrote after its child died (no Browser to read) and in
    /// journals written before the field: "not read", never "full" - the
    /// bug-finding gate counts a record a runner wrote with no rung as the
    /// gate not having run (build_compare.zig `HeapRungs`).
    heap_rung: ?HeapRung = null,

    /// True when the file ran in crashtest mode (`MANIFEST.json` `items.crashtest`,
    /// `wpt_browser.zig` `runCrashtest`): it has no subtests, so `status == .ok`
    /// with `passed == 0` is a full pass and does not trigger `--retry-failures`.
    /// Omitted on the wire when false so non-crashtest journals stay unchanged.
    crashtest: bool = false,

    /// The two runs disagree: the file is flaky in this run. A retried file
    /// whose second run matches its first failed the same way twice.
    pub fn isFlaky(self: Record) bool {
        const r = self.retry orelse return false;
        return r.status != self.status or r.passed != self.passed or r.failed != self.failed or
            r.timed_out != self.timed_out or r.notrun != self.notrun;
    }
};

/// What a retried file's second run reported (`Record.retry`).
pub const Retry = struct {
    status: Status,
    passed: usize = 0,
    failed: usize = 0,
    timed_out: usize = 0,
    notrun: usize = 0,
    message: ?[]const u8 = null,
};

/// Whether a sweep retries this file: anything short of a full pass - a
/// TIMEOUT, ERROR or CRASH, a subtest that did not pass, or an OK with
/// nothing passing (a blocking file under the 0.1 gate's NONE-PASSED rule).
/// A passing crashtest has no subtests by definition and is not retried.
/// Without expectations the runner cannot tell a deterministic failure from
/// a flaky one; the retry is what tells them apart.
pub fn wantsRetry(rec: Record) bool {
    if (rec.status != .ok) return true;
    if (rec.crashtest) return false;
    if (rec.failed + rec.timed_out + rec.notrun > 0) return true;
    return rec.passed == 0;
}

/// The marker a skipped retry carries on the wire.
pub const retry_skipped_marker = "matches baseline";

/// Whether two first results are the same result: the status and the four
/// counts. Durations, heap figures and messages are not part of it.
pub fn sameResult(a: Record, b: Record) bool {
    return a.status == b.status and a.passed == b.passed and a.failed == b.failed and
        a.timed_out == b.timed_out and a.notrun == b.notrun;
}

/// A previous generation's journal, kept for the one question a retry asks:
/// did this file's first result change? Owns the log; the latest record of
/// a path wins.
pub const RetryBaseline = struct {
    log: Log,
    by_path: std.StringHashMapUnmanaged(Record) = .empty,

    pub fn init(allocator: Allocator, log: Log) !RetryBaseline {
        var self: RetryBaseline = .{ .log = log };
        errdefer self.by_path.deinit(allocator);
        for (log.records) |rec| try self.by_path.put(allocator, rec.path, rec);
        return self;
    }

    pub fn deinit(self: *RetryBaseline) void {
        self.by_path.deinit(self.log.allocator);
        self.log.deinit();
    }

    /// Retry this file? Yes when it has no record (a new file) or its first
    /// result differs from the record's.
    pub fn wantsRetry(self: *const RetryBaseline, rec: Record) bool {
        const old = self.by_path.get(rec.path) orelse return true;
        return !sameResult(rec, old);
    }
};

/// Attach each retry's result to the first record of the same path that has
/// none yet. The retry worklist is the retried files in their own order,
/// indexed from 0, so paths - not indices - match them. A retry's message is
/// copied with `allocator`; a `Log` frees it with its records.
pub fn annotateRetries(allocator: Allocator, records: []Record, retries: []const Record) !void {
    for (retries) |r| {
        for (records) |*rec| {
            if (rec.retry != null or !std.mem.eql(u8, rec.path, r.path)) continue;
            rec.retry = .{
                .status = r.status,
                .passed = r.passed,
                .failed = r.failed,
                .timed_out = r.timed_out,
                .notrun = r.notrun,
                .message = if (r.message) |m| try allocator.dupe(u8, m) else null,
            };
            break;
        }
    }
}

/// The message a file's record carries: the harness's own words for why a run
/// went wrong ("Error: Illegal invocation", "Test timed out"), without which
/// an ERROR row says nothing about its cause. Fixed capacity, so a tally can
/// hold one without an allocator; truncated on a UTF-8 boundary.
pub const MessageSlot = struct {
    pub const capacity = 240;

    buf: [capacity]u8 = undefined,
    len: usize = 0,
    set_once: bool = false,

    pub fn set(self: *MessageSlot, msg: []const u8) void {
        var n = @min(msg.len, capacity);
        // Back off any continuation bytes so the cut never splits a character.
        if (n < msg.len) {
            while (n > 0 and (msg[n] & 0xC0) == 0x80) n -= 1;
        }
        @memcpy(self.buf[0..n], msg[0..n]);
        self.len = n;
        self.set_once = true;
    }

    pub fn setIfEmpty(self: *MessageSlot, msg: []const u8) void {
        if (!self.set_once) self.set(msg);
    }

    pub fn get(self: *const MessageSlot) ?[]const u8 {
        return if (self.set_once) self.buf[0..self.len] else null;
    }
};

/// Escape a string for JSON output.
///
/// Deliberately a copy of `result_reporter.writeJsonString` rather than an
/// import: this module stays std-only so it can run under `zig build test`
/// without V8 or libuv, and the reporter does not.
fn writeJsonString(w: *std.Io.Writer, str: []const u8) !void {
    try w.writeByte('"');
    for (str) |c| {
        switch (c) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            // Other control characters (0x00-0x08, 0x0B, 0x0C, 0x0E-0x1F)
            0x00...0x08, 0x0B, 0x0C, 0x0E...0x1F => {
                try w.print("\\u{x:0>4}", .{c});
            },
            else => try w.writeByte(c),
        }
    }
    try w.writeByte('"');
}

/// Serialize one record as a single JSON line, newline included.
pub fn writeRecord(w: *std.Io.Writer, rec: Record) !void {
    try w.print("{{\"index\":{d},\"path\":", .{rec.index});
    try writeJsonString(w, rec.path);
    try w.writeAll(",\"context\":");
    try writeJsonString(w, rec.context);
    try w.writeAll(",\"status\":");
    try writeJsonString(w, rec.status.toString());
    try w.print(
        ",\"passed\":{d},\"failed\":{d},\"timed_out\":{d},\"notrun\":{d}" ++
            ",\"duration_ms\":{d},\"nav_ms\":{d},\"load_ms\":{d},\"wall_ms\":{d}" ++
            ",\"ownership_checks\":{d},\"ownership_violations\":{d},\"heap_used_kb\":{d}" ++
            ",\"native_contexts\":{d}",
        .{
            rec.passed,           rec.failed,               rec.timed_out,    rec.notrun,
            rec.duration_ms,      rec.nav_ms,               rec.load_ms,      rec.wall_ms,
            rec.ownership_checks, rec.ownership_violations, rec.heap_used_kb, rec.native_contexts,
        },
    );
    if (rec.message) |msg| {
        try w.writeAll(",\"message\":");
        try writeJsonString(w, msg);
    }
    if (rec.build) |b| try w.print(",\"build\":\"{s}\"", .{b.toString()});
    if (rec.heap_rung) |r| try w.print(",\"heap_rung\":\"{t}\"", .{r});
    if (rec.crashtest) try w.writeAll(",\"crashtest\":true");
    if (rec.retry_skipped) try w.print(",\"retry_skipped\":\"{s}\"", .{retry_skipped_marker});
    if (rec.retry) |r| {
        try w.print(",\"flaky\":{s},\"retry\":{{\"status\":", .{if (rec.isFlaky()) "true" else "false"});
        try writeJsonString(w, r.status.toString());
        try w.print(",\"passed\":{d},\"failed\":{d},\"timed_out\":{d},\"notrun\":{d}", .{ r.passed, r.failed, r.timed_out, r.notrun });
        if (r.message) |msg| {
            try w.writeAll(",\"message\":");
            try writeJsonString(w, msg);
        }
        try w.writeByte('}');
    }
    try w.writeAll("}\n");
}

/// Append-only writer over a journal file.
pub const Journal = struct {
    allocator: Allocator,
    file: std.Io.File,
    line: std.Io.Writer.Allocating,
    /// The build this process is (`Build`), stamped on every record that
    /// names none - the supervisor's CRASH and TIMEOUT records included.
    build: ?Build = null,

    /// Start a fresh journal, discarding any previous run at this path.
    pub fn create(allocator: Allocator, path: []const u8) !Journal {
        const file = try host.cwd().createFile(host.io(), path, .{ .truncate = true });
        return .{
            .allocator = allocator,
            .file = file,
            .line = .init(allocator),
        };
    }

    /// Continue an existing journal, or start one if it is absent.
    pub fn append(allocator: Allocator, path: []const u8) !Journal {
        const io = host.io();
        const file = host.cwd().openFile(io, path, .{ .mode = .write_only }) catch |err| switch (err) {
            error.FileNotFound => return create(allocator, path),
            else => return err,
        };
        // 0.16 has no `File.seekFromEnd`; seeking now goes through a File.Writer.
        // A throwaway streaming writer moves the shared fd offset, which is what
        // the later `writeStreamingAll` calls append from.
        var seeker = file.writerStreaming(io, &.{});
        const len = try file.length(io);
        try seeker.seekToUnbuffered(len);
        // A process killed partway through a record left a line with no end.
        // End it, so the next record starts a line of its own instead of
        // being parsed as the rest of the broken one and lost with it - the
        // supervisor's CRASH record for that very file, or the next child's
        // first.
        if (len > 0) {
            const reader = try host.cwd().openFile(io, path, .{});
            defer reader.close(io);
            var last: [1]u8 = undefined;
            if (try reader.readPositionalAll(io, &last, len - 1) == 1 and last[0] != '\n') try file.writeStreamingAll(io, "\n");
        }
        return .{
            .allocator = allocator,
            .file = file,
            .line = .init(allocator),
        };
    }

    pub fn deinit(self: *Journal) void {
        self.line.deinit();
        self.file.close(host.io());
    }

    /// Append one record and get it onto the file descriptor before returning.
    ///
    /// The line is formatted in memory first so it reaches the file in a single
    /// `writeAll`: a record that is half-written when the process dies is a
    /// record the reader has to throw away, and throwing away the *last* record
    /// is what loses the identity of the crashing test.
    pub fn record(self: *Journal, rec: Record) !void {
        self.line.clearRetainingCapacity();
        var stamped = rec;
        if (stamped.build == null) stamped.build = self.build;
        try writeRecord(&self.line.writer, stamped);
        try self.file.writeStreamingAll(host.io(), self.line.written());
    }
};

/// Aggregate counts over a journal, for the end-of-run line.
pub const Summary = struct {
    ok: usize = 0,
    errored: usize = 0,
    timed_out: usize = 0,
    crashed: usize = 0,
    subtests_passed: usize = 0,
    subtests_failed: usize = 0,
    subtests_timed_out: usize = 0,
    subtests_notrun: usize = 0,

    /// Phase 5 isolate-ownership totals across the whole run, shards included.
    ///
    /// Read them as a PAIR: `0/0` is "the instrument never ran", `0/N` is
    /// "N checks, invariant held". Collapsing to violations alone loses that.
    ownership_checks: usize = 0,
    ownership_violations: usize = 0,

    /// Files the run retried (`--retry-failures`), and of those, the ones
    /// whose second run disagreed with the first (`Record.isFlaky`).
    retried: usize = 0,
    flaky: usize = 0,
    /// Files that did not fully pass but matched the baseline journal, so
    /// were not retried (`Record.retry_skipped`).
    retry_skipped: usize = 0,
};

/// A parsed journal.
pub const Log = struct {
    allocator: Allocator,
    records: []Record,

    pub fn deinit(self: *Log) void {
        for (self.records) |rec| freeRecordStrings(self.allocator, rec);
        self.allocator.free(self.records);
    }

    /// Worklist index to resume from.
    ///
    /// One past the *highest* index present, not one past the last line: a
    /// supervisor appends its crash record after the child has already exited,
    /// and resuming below an index that already reported would run that test
    /// twice.
    pub fn nextIndex(self: *const Log) usize {
        var highest: ?usize = null;
        for (self.records) |rec| {
            if (highest == null or rec.index > highest.?) highest = rec.index;
        }
        return if (highest) |h| h + 1 else 0;
    }

    pub fn summarize(self: *const Log) Summary {
        var s: Summary = .{};
        for (self.records) |rec| {
            switch (rec.status) {
                .ok => s.ok += 1,
                .@"error" => s.errored += 1,
                .timeout => s.timed_out += 1,
                .crash => s.crashed += 1,
            }
            s.subtests_passed += rec.passed;
            s.subtests_failed += rec.failed;
            s.subtests_timed_out += rec.timed_out;
            s.subtests_notrun += rec.notrun;
            s.ownership_checks += rec.ownership_checks;
            s.ownership_violations += rec.ownership_violations;
            if (rec.retry != null) s.retried += 1;
            if (rec.isFlaky()) s.flaky += 1;
            if (rec.retry_skipped) s.retry_skipped += 1;
        }
        return s;
    }
};

fn freeRecordStrings(allocator: Allocator, rec: Record) void {
    allocator.free(rec.path);
    allocator.free(rec.context);
    if (rec.message) |m| allocator.free(m);
    if (rec.retry) |r| if (r.message) |m| allocator.free(m);
}

/// The `retry` object of a journal line, if it has one.
fn parseRetry(allocator: Allocator, obj: std.json.ObjectMap) !?Retry {
    const v = obj.get("retry") orelse return null;
    const r = switch (v) {
        .object => |o| o,
        else => return null,
    };
    const status_str = switch (r.get("status") orelse return null) {
        .string => |s| s,
        else => return null,
    };
    const status = Status.fromString(status_str) orelse return null;
    return .{
        .status = status,
        .passed = jsonUint(r, "passed"),
        .failed = jsonUint(r, "failed"),
        .timed_out = jsonUint(r, "timed_out"),
        .notrun = jsonUint(r, "notrun"),
        .message = try jsonString(allocator, r, "message"),
    };
}

fn jsonUint(obj: std.json.ObjectMap, key: []const u8) usize {
    const v = obj.get(key) orelse return 0;
    return switch (v) {
        .integer => |i| if (i < 0) 0 else @intCast(i),
        else => 0,
    };
}

fn jsonString(allocator: Allocator, obj: std.json.ObjectMap, key: []const u8) !?[]const u8 {
    const v = obj.get(key) orelse return null;
    return switch (v) {
        .string => |s| try allocator.dupe(u8, s),
        else => null,
    };
}

/// Parse a journal's bytes.
///
/// Unparseable lines are skipped rather than fatal. A journal is read after
/// something went wrong, so its final line is routinely a partial write; a
/// parser that refused to read such a file would be useless exactly when it is
/// needed.
pub fn parseLines(allocator: Allocator, bytes: []const u8) !Log {
    var records: std.ArrayListUnmanaged(Record) = .empty;
    errdefer {
        for (records.items) |rec| freeRecordStrings(allocator, rec);
        records.deinit(allocator);
    }

    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;

        var parsed = std.json.parseFromSlice(std.json.Value, allocator, line, .{}) catch continue;
        defer parsed.deinit();

        const obj = switch (parsed.value) {
            .object => |o| o,
            else => continue,
        };

        const status_str = switch (obj.get("status") orelse continue) {
            .string => |s| s,
            else => continue,
        };
        const status = Status.fromString(status_str) orelse continue;

        const path = (try jsonString(allocator, obj, "path")) orelse continue;
        errdefer allocator.free(path);
        const context = (try jsonString(allocator, obj, "context")) orelse
            try allocator.dupe(u8, "");
        errdefer allocator.free(context);
        const message = try jsonString(allocator, obj, "message");
        errdefer if (message) |m| allocator.free(m);
        const retry = try parseRetry(allocator, obj);
        errdefer if (retry) |r| if (r.message) |m| allocator.free(m);

        try records.append(allocator, .{
            .index = jsonUint(obj, "index"),
            .path = path,
            .context = context,
            .status = status,
            .passed = jsonUint(obj, "passed"),
            .failed = jsonUint(obj, "failed"),
            .timed_out = jsonUint(obj, "timed_out"),
            .notrun = jsonUint(obj, "notrun"),
            .duration_ms = jsonUint(obj, "duration_ms"),
            .nav_ms = jsonUint(obj, "nav_ms"),
            .load_ms = jsonUint(obj, "load_ms"),
            .wall_ms = jsonUint(obj, "wall_ms"),
            .ownership_checks = jsonUint(obj, "ownership_checks"),
            .ownership_violations = jsonUint(obj, "ownership_violations"),
            .heap_used_kb = jsonUint(obj, "heap_used_kb"),
            .native_contexts = jsonUint(obj, "native_contexts"),
            .message = message,
            .retry = retry,
            .retry_skipped = switch (obj.get("retry_skipped") orelse .null) {
                .string => |m| std.mem.eql(u8, m, retry_skipped_marker),
                else => false,
            },
            .build = switch (obj.get("build") orelse .null) {
                .string => |b| Build.fromString(b),
                else => null,
            },
            .crashtest = switch (obj.get("crashtest") orelse .null) {
                .bool => |c| c,
                else => false,
            },
            .heap_rung = switch (obj.get("heap_rung") orelse .null) {
                .string => |r| HeapRung.fromString(r),
                else => null,
            },
        });
    }

    return .{
        .allocator = allocator,
        .records = try records.toOwnedSlice(allocator),
    };
}

/// Read a journal from disk. An absent file is an empty journal, not an error -
/// that is the state of the very first attempt at a run.
pub fn read(allocator: Allocator, path: []const u8) !Log {
    const bytes = host.cwd().readFileAlloc(host.io(), path, allocator, .limited(512 * 1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound => return .{ .allocator = allocator, .records = &.{} },
        else => return err,
    };
    defer allocator.free(bytes);
    return parseLines(allocator, bytes);
}

// ============================================================================
// Tests
// ============================================================================

fn expectRoundTrip(rec: Record) !void {
    const allocator = std.testing.allocator;

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try writeRecord(&out.writer, rec);

    var log = try parseLines(allocator, out.written());
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 1), log.records.len);
    const got = log.records[0];
    try std.testing.expectEqual(rec.index, got.index);
    try std.testing.expectEqualStrings(rec.path, got.path);
    try std.testing.expectEqualStrings(rec.context, got.context);
    try std.testing.expectEqual(rec.status, got.status);
    try std.testing.expectEqual(rec.passed, got.passed);
    try std.testing.expectEqual(rec.failed, got.failed);
    try std.testing.expectEqual(rec.timed_out, got.timed_out);
    try std.testing.expectEqual(rec.notrun, got.notrun);
    try std.testing.expectEqual(rec.duration_ms, got.duration_ms);
    try std.testing.expectEqual(rec.nav_ms, got.nav_ms);
    try std.testing.expectEqual(rec.load_ms, got.load_ms);
    try std.testing.expectEqual(rec.wall_ms, got.wall_ms);
    try std.testing.expectEqual(rec.heap_used_kb, got.heap_used_kb);
    try std.testing.expectEqual(rec.native_contexts, got.native_contexts);
    if (rec.message) |want| {
        try std.testing.expectEqualStrings(want, got.message.?);
    } else {
        try std.testing.expect(got.message == null);
    }
}

test "a record survives a write/parse round trip" {
    try expectRoundTrip(.{
        .index = 7,
        .path = "dom/nodes/Node-appendChild.html",
        .context = "window",
        .status = .ok,
        .passed = 41,
        .failed = 2,
        .timed_out = 1,
        .notrun = 3,
        .duration_ms = 1234,
        .wall_ms = 5678,
        .message = null,
    });
}

test "wall time is recorded even when the page finished before we waited" {
    // `duration_ms` only covers the wait for `__wpt_complete`, so it is ~0 on
    // every file whose scripts are synchronous: they run during parsing and the
    // page is already complete when the wait begins. Those are precisely the
    // expensive files, and reading `duration_ms` as "time spent on this file"
    // silently scores them as free.
    //
    // `wall_ms` is measured by the runner around the whole file, so it is
    // non-zero whenever real time passed. This record is a real one, from
    // `encoding/`: 21,269 subtests registered, none run, three minutes gone,
    // and one millisecond of it on the clock that looks like it should know.
    try expectRoundTrip(.{
        .index = 12,
        .path = "encoding/legacy-mb-japanese/iso-2022-jp/iso2022jp-encode-form-errors-han.html",
        .status = .@"error",
        .notrun = 21_269,
        .duration_ms = 1,
        .nav_ms = 244,
        .load_ms = 183_208,
        .wall_ms = 183_453,
    });
}

test "an older journal without the timing fields still parses" {
    // Journals are read back by `--resume` and by the scoreboard, both of which
    // must keep working against files written before these fields existed.
    const allocator = std.testing.allocator;

    const line =
        \\{"index":0,"path":"a.html","context":"","status":"OK","passed":1,"failed":0,"timed_out":0,"notrun":0,"duration_ms":5}
    ++ "\n";

    var log = try parseLines(allocator, line);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 1), log.records.len);
    try std.testing.expectEqual(@as(u64, 5), log.records[0].duration_ms);
    try std.testing.expectEqual(@as(u64, 0), log.records[0].nav_ms);
    try std.testing.expectEqual(@as(u64, 0), log.records[0].load_ms);
    try std.testing.expectEqual(@as(u64, 0), log.records[0].wall_ms);
}

test "the phases sum to no more than the wall clock" {
    // The point of splitting the phases is that they account for the wall time.
    // If they ever oversubscribe it, some interval is being counted twice and
    // every conclusion drawn from the split is wrong by that much.
    const allocator = std.testing.allocator;

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try writeRecord(&out.writer, .{
        .index = 0,
        .path = "encoding/legacy-mb-japanese/iso-2022-jp/iso2022jp-encode-href-errors-han.html",
        .status = .ok,
        .failed = 21_269,
        .duration_ms = 152_277,
        .nav_ms = 251,
        .load_ms = 30_402,
        .wall_ms = 182_947,
    });

    var log = try parseLines(allocator, out.written());
    defer log.deinit();

    const rec = log.records[0];
    try std.testing.expect(rec.nav_ms + rec.load_ms + rec.duration_ms <= rec.wall_ms);
}

test "record strings are JSON-escaped" {
    // A harness message can contain anything a test chose to throw, including
    // quotes, backslashes and newlines. One record must stay on one line.
    try expectRoundTrip(.{
        .index = 0,
        .path = "html/dom/\"weird\"\\name.html",
        .context = "dedicatedworker",
        .status = .@"error",
        .message = "assert_equals: expected \"a\\nb\"\n  at foo\t(bar)\x01",
    });
}

test "every status round-trips through its wire name" {
    for ([_]Status{ .ok, .@"error", .timeout, .crash }) |status| {
        try std.testing.expectEqual(status, Status.fromString(status.toString()).?);
    }
    try std.testing.expect(Status.fromString("NOPE") == null);
}

test "severity ranks a crash worst and a pass best" {
    try std.testing.expect(Status.ok.severity() < Status.timeout.severity());
    try std.testing.expect(Status.timeout.severity() < Status.@"error".severity());
    try std.testing.expect(Status.@"error".severity() < Status.crash.severity());
}

test "one record is written per line" {
    const allocator = std.testing.allocator;

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();

    try writeRecord(&out.writer, .{ .index = 0, .path = "a.html", .status = .ok });
    try writeRecord(&out.writer, .{ .index = 1, .path = "b.html", .status = .@"error" });

    const written = out.written();
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, written, "\n"));
    try std.testing.expect(std.mem.endsWith(u8, written, "\n"));
}

test "parse skips a line truncated by a crash" {
    const allocator = std.testing.allocator;

    // The process died partway through writing the third record. The first two
    // are still authoritative.
    const bytes =
        \\{"index":0,"path":"a.html","context":"","status":"OK","passed":1,"failed":0,"timed_out":0,"notrun":0,"duration_ms":5}
        \\{"index":1,"path":"b.html","context":"","status":"OK","passed":2,"failed":0,"timed_out":0,"notrun":0,"duration_ms":6}
        \\{"index":2,"path":"c.htm
    ;

    var log = try parseLines(allocator, bytes);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 2), log.records.len);
    try std.testing.expectEqualStrings("b.html", log.records[1].path);
}

test "a record appended after a line a crash cut off starts a line of its own" {
    // A child killed partway through a record leaves a line with no end; the
    // supervisor's CRASH record, or the next child's first, was appended to
    // it and lost with it - and with it the file's only record.
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir_path = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(dir_path);
    const path = try std.fs.path.join(allocator, &.{ dir_path, "run.jsonl" });
    defer allocator.free(path);
    try tmp.dir.writeFile(std.testing.io, .{
        .sub_path = "run.jsonl",
        .data = "{\"index\":0,\"path\":\"a.html\",\"status\":\"OK\"}\n{\"index\":1,\"path\":\"b.ht",
    });
    {
        var j = try Journal.append(allocator, path);
        defer j.deinit();
        try j.record(.{ .index = 1, .path = "b.html", .status = .crash });
    }
    var log = try read(allocator, path);
    defer log.deinit();
    try std.testing.expectEqual(@as(usize, 2), log.records.len);
    try std.testing.expectEqualStrings("b.html", log.records[1].path);
    try std.testing.expectEqual(Status.crash, log.records[1].status);
}

test "parse ignores blank lines and unrecognised statuses" {
    const allocator = std.testing.allocator;

    const bytes =
        \\{"index":0,"path":"a.html","status":"OK"}
        \\
        \\{"index":1,"path":"b.html","status":"WAT"}
        \\{"index":2,"path":"c.html","status":"CRASH"}
        \\
    ;

    var log = try parseLines(allocator, bytes);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 2), log.records.len);
    try std.testing.expectEqualStrings("c.html", log.records[1].path);
    try std.testing.expectEqual(Status.crash, log.records[1].status);
}

test "nextIndex is one past the highest index on disk" {
    const allocator = std.testing.allocator;

    const bytes =
        \\{"index":0,"path":"a.html","status":"OK"}
        \\{"index":5,"path":"f.html","status":"CRASH"}
        \\{"index":3,"path":"d.html","status":"OK"}
        \\
    ;

    var log = try parseLines(allocator, bytes);
    defer log.deinit();

    // Highest, not last: a resumed child may append out of order relative to a
    // supervisor's crash record, and resuming below a completed test would run
    // it twice.
    try std.testing.expectEqual(@as(usize, 6), log.nextIndex());
}

test "nextIndex is zero for an empty journal" {
    const allocator = std.testing.allocator;

    var log = try parseLines(allocator, "");
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 0), log.records.len);
    try std.testing.expectEqual(@as(usize, 0), log.nextIndex());
}

test "reading an absent journal yields an empty log" {
    const allocator = std.testing.allocator;

    var log = try read(allocator, "tests/wpt_runner/does-not-exist.jsonl");
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 0), log.records.len);
    try std.testing.expectEqual(@as(usize, 0), log.nextIndex());
}

test "a reopened journal appends rather than truncating" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const dir_path = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(dir_path);
    const path = try std.fs.path.join(allocator, &.{ dir_path, "run.jsonl" });
    defer allocator.free(path);

    {
        var journal = try Journal.create(allocator, path);
        defer journal.deinit();
        try journal.record(.{ .index = 0, .path = "a.html", .status = .ok });
    }
    {
        // This is what a resumed child does: reopen, keep what is there.
        var journal = try Journal.append(allocator, path);
        defer journal.deinit();
        try journal.record(.{ .index = 1, .path = "b.html", .status = .crash });
    }

    var log = try read(allocator, path);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 2), log.records.len);
    try std.testing.expectEqualStrings("a.html", log.records[0].path);
    try std.testing.expectEqualStrings("b.html", log.records[1].path);
    try std.testing.expectEqual(@as(usize, 2), log.nextIndex());
}

test "create truncates an existing journal" {
    const allocator = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const dir_path = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(dir_path);
    const path = try std.fs.path.join(allocator, &.{ dir_path, "run.jsonl" });
    defer allocator.free(path);

    {
        var journal = try Journal.create(allocator, path);
        defer journal.deinit();
        try journal.record(.{ .index = 0, .path = "stale.html", .status = .ok });
    }
    {
        var journal = try Journal.create(allocator, path);
        defer journal.deinit();
        try journal.record(.{ .index = 0, .path = "fresh.html", .status = .ok });
    }

    var log = try read(allocator, path);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 1), log.records.len);
    try std.testing.expectEqualStrings("fresh.html", log.records[0].path);
}

test "a record names the heap rung of the Browser that ran its file, and the name survives a round trip (report-B H1)" {
    const allocator = std.testing.allocator;
    var log = try parseLines(allocator,
        \\{"index":0,"path":"a.html","status":"OK","passed":1,"heap_rung":"full"}
        \\{"index":1,"path":"b.html","status":"OK","passed":1,"heap_rung":"cage_alone"}
        \\{"index":2,"path":"c.html","status":"OK","passed":1,"heap_rung":"none"}
        \\{"index":3,"path":"d.html","status":"CRASH"}
    );
    defer log.deinit();
    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    for (log.records) |rec| try writeRecord(&out.writer, rec);
    const text = out.written();
    try std.testing.expect(std.mem.indexOf(u8, text, "\"path\":\"a.html\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, ",\"heap_rung\":\"full\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, ",\"heap_rung\":\"cage_alone\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, ",\"heap_rung\":\"none\"") != null);
    // A record that names none (the supervisor's, or a journal from before
    // the field) writes none back: absence stays "not read", never "full".
    try std.testing.expectEqual(@as(usize, 3), std.mem.count(u8, text, "heap_rung"));
}

test "ownership counters survive a round trip" {
    try expectRoundTrip(.{
        .index = 3,
        .path = "html/webappapis/timers/timer-nesting-not-inherited-in-microtask.html",
        .status = .ok,
        .passed = 4,
        .ownership_checks = 37,
        .ownership_violations = 0,
    });
}

test "heap usage survives a round trip" {
    try expectRoundTrip(.{
        .index = 7,
        .path = "dom/nodes/Node-appendChild.html",
        .status = .ok,
        .passed = 12,
        .heap_used_kb = 812_345,
    });
}

test "a message slot keeps short messages whole" {
    var slot: MessageSlot = .{};
    try std.testing.expect(slot.get() == null);
    slot.set("Error: Illegal invocation");
    try std.testing.expectEqualStrings("Error: Illegal invocation", slot.get().?);
}

test "a message slot truncates on a UTF-8 boundary" {
    var slot: MessageSlot = .{};
    // 'é' is two bytes; put its first byte exactly at the limit.
    var long: [MessageSlot.capacity + 8]u8 = undefined;
    @memset(&long, 'a');
    long[MessageSlot.capacity - 1] = 0xC3;
    long[MessageSlot.capacity] = 0xA9;
    slot.set(&long);
    const got = slot.get().?;
    try std.testing.expectEqual(MessageSlot.capacity - 1, got.len);
    try std.testing.expect(std.unicode.utf8ValidateSlice(got));
}

test "a message slot keeps the first message it is given" {
    var slot: MessageSlot = .{};
    slot.set("first");
    slot.setIfEmpty("second");
    try std.testing.expectEqualStrings("first", slot.get().?);
}

test "live native contexts survive a round trip" {
    try expectRoundTrip(.{
        .index = 9,
        .path = "html/browsers/windows/nested-browsing-contexts/frameElement.sub.html",
        .status = .ok,
        .passed = 3,
        .heap_used_kb = 9_280,
        .native_contexts = 4,
    });
}

test "a record written before native contexts were counted reads zero" {
    const allocator = std.testing.allocator;
    var log = try parseLines(allocator,
        \\{"index":0,"path":"a.html","status":"OK","passed":1,"heap_used_kb":9000}
        \\
    );
    defer log.deinit();
    try std.testing.expectEqual(@as(u64, 0), log.records[0].native_contexts);
}

test "a record written before heap usage existed reads it as zero" {
    const allocator = std.testing.allocator;
    var log = try parseLines(allocator,
        \\{"index":0,"path":"a.html","status":"OK","passed":1}
        \\
    );
    defer log.deinit();
    try std.testing.expectEqual(@as(u64, 0), log.records[0].heap_used_kb);
}

test "summarize adds up ownership across shards" {
    // The reason these fields exist. A directory run is executed by child
    // processes, one per shard, and the counters live in the child's memory -
    // so the supervisor can only report a whole-corpus number by adding up what
    // each child wrote here.
    const allocator = std.testing.allocator;

    const bytes =
        \\{"index":0,"path":"a.html","status":"OK","ownership_checks":37,"ownership_violations":0}
        \\{"index":1,"path":"b.html","status":"OK","ownership_checks":5,"ownership_violations":2}
        \\{"index":2,"path":"c.html","status":"OK","ownership_checks":1,"ownership_violations":0}
        \\
    ;

    var log = try parseLines(allocator, bytes);
    defer log.deinit();

    const s = log.summarize();
    try std.testing.expectEqual(@as(usize, 43), s.ownership_checks);
    try std.testing.expectEqual(@as(usize, 2), s.ownership_violations);
}

test "a run that never checked is distinguishable from one that checked clean" {
    // 0 violations is ambiguous alone, and twice in this project's history a
    // zero was read as "the invariant holds" when it actually meant "the
    // instrument never executed". The pair removes the ambiguity: the checks
    // column is what separates the two.
    const allocator = std.testing.allocator;

    const never =
        \\{"index":0,"path":"a.html","status":"OK","ownership_checks":0,"ownership_violations":0}
        \\
    ;
    var never_log = try parseLines(allocator, never);
    defer never_log.deinit();
    const never_sum = never_log.summarize();
    try std.testing.expectEqual(@as(usize, 0), never_sum.ownership_checks);

    const clean =
        \\{"index":0,"path":"a.html","status":"OK","ownership_checks":40,"ownership_violations":0}
        \\
    ;
    var clean_log = try parseLines(allocator, clean);
    defer clean_log.deinit();
    const clean_sum = clean_log.summarize();
    try std.testing.expectEqual(@as(usize, 0), clean_sum.ownership_violations);
    try std.testing.expect(clean_sum.ownership_checks > 0);
}

test "a journal written before ownership existed reads as not measured" {
    // Must not be mistaken for a clean measurement: absent fields parse to 0/0,
    // and 0 checks is exactly how "not measured" is spelled.
    const allocator = std.testing.allocator;

    const line =
        \\{"index":0,"path":"a.html","status":"OK","passed":3}
        \\
    ;
    var log = try parseLines(allocator, line);
    defer log.deinit();

    try std.testing.expectEqual(@as(usize, 0), log.records[0].ownership_checks);
    try std.testing.expectEqual(@as(usize, 0), log.records[0].ownership_violations);
}

test "summarize counts records by status" {
    const allocator = std.testing.allocator;

    const bytes =
        \\{"index":0,"path":"a.html","status":"OK","passed":3,"failed":1}
        \\{"index":1,"path":"b.html","status":"ERROR"}
        \\{"index":2,"path":"c.html","status":"CRASH"}
        \\{"index":3,"path":"d.html","status":"OK","passed":2,"failed":0}
        \\{"index":4,"path":"e.html","status":"TIMEOUT"}
        \\
    ;

    var log = try parseLines(allocator, bytes);
    defer log.deinit();

    const s = log.summarize();
    try std.testing.expectEqual(@as(usize, 2), s.ok);
    try std.testing.expectEqual(@as(usize, 1), s.errored);
    try std.testing.expectEqual(@as(usize, 1), s.timed_out);
    try std.testing.expectEqual(@as(usize, 1), s.crashed);
    try std.testing.expectEqual(@as(usize, 5), s.subtests_passed);
    try std.testing.expectEqual(@as(usize, 1), s.subtests_failed);
}

test "the runner restarts its Browser after a file that timed out or errored, and only then" {
    try std.testing.expect(Status.timeout.restartsBrowser(.{}));
    try std.testing.expect(Status.@"error".restartsBrowser(.{}));
    try std.testing.expect(!Status.ok.restartsBrowser(.{}));
    // A crash is the supervisor's: the process that ran the file is gone,
    // and the next file starts in a new one.
    try std.testing.expect(!Status.crash.restartsBrowser(.{}));
}

test "the runner restarts its Browser after a file that left a service worker registration, whatever its status" {
    const left: Leftovers = .{ .service_worker_registrations = 1 };
    try std.testing.expect(Status.ok.restartsBrowser(left));
    try std.testing.expect(Status.timeout.restartsBrowser(left));
    try std.testing.expect(Status.@"error".restartsBrowser(left));
    try std.testing.expect(Status.ok.restartsBrowser(.{ .service_worker_registrations = 3 }));
    // A file that unregistered what it registered leaves nothing: an OK
    // file keeps the Browser.
    try std.testing.expect(!Status.ok.restartsBrowser(.{ .service_worker_registrations = 0 }));
    // Leftovers are a question about a live process: after a crash there
    // is no Browser left to ask.
    try std.testing.expect(!Status.crash.restartsBrowser(left));
}

// ----------------------------------------------------------------------------
// Sweep retries (`--retry-failures`): a file that does not fully pass runs once
// more at the end of its run, and the journal says whether the two runs agree.
// ----------------------------------------------------------------------------

test "a file that does not fully pass is retried, and a full pass is not" {
    try std.testing.expect(!wantsRetry(.{ .index = 0, .path = "a.html", .status = .ok, .passed = 4 }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .ok, .passed = 3, .failed = 1 }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .ok, .passed = 3, .timed_out = 1 }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .ok, .passed = 3, .notrun = 1 }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .timeout, .passed = 4 }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .@"error" }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .crash }));
    // OK with nothing passing is a blocking file (the 0.1 gate's NONE-PASSED).
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a.html", .status = .ok }));
}

test "a file that fails then passes is journalled flaky, and its first result stands" {
    const allocator = std.testing.allocator;
    var first = [_]Record{
        .{ .index = 0, .path = "x/pass.html", .status = .ok, .passed = 2 },
        .{ .index = 1, .path = "x/flaky.html", .status = .ok, .passed = 3, .failed = 1 },
        .{ .index = 2, .path = "x/steady.html", .status = .timeout, .passed = 1, .timed_out = 1 },
    };
    const retries = [_]Record{
        .{ .index = 0, .path = "x/flaky.html", .status = .ok, .passed = 4 },
        .{ .index = 1, .path = "x/steady.html", .status = .timeout, .passed = 1, .timed_out = 1 },
    };
    try annotateRetries(allocator, &first, &retries);

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    for (first) |rec| try writeRecord(&out.writer, rec);

    var log = try parseLines(allocator, out.written());
    defer log.deinit();
    try std.testing.expectEqual(@as(usize, 3), log.records.len);

    // Never retried: no retry, not flaky.
    try std.testing.expect(log.records[0].retry == null);
    try std.testing.expect(!log.records[0].isFlaky());

    // Failed, then passed: flaky, with both results - and the FIRST counts.
    const f = log.records[1];
    try std.testing.expect(f.isFlaky());
    try std.testing.expectEqual(Status.ok, f.status);
    try std.testing.expectEqual(@as(usize, 3), f.passed);
    try std.testing.expectEqual(@as(usize, 1), f.failed);
    try std.testing.expectEqual(@as(usize, 4), f.retry.?.passed);
    try std.testing.expectEqual(@as(usize, 0), f.retry.?.failed);

    // Failed the same way twice: retried, not flaky.
    const s = log.records[2];
    try std.testing.expect(s.retry != null);
    try std.testing.expect(!s.isFlaky());

    // The retry's pass is never a pass: the run's totals are the first results'.
    const sum = log.summarize();
    try std.testing.expectEqual(@as(usize, 6), sum.subtests_passed);
    try std.testing.expectEqual(@as(usize, 1), sum.subtests_failed);
    try std.testing.expectEqual(@as(usize, 2), sum.retried);
    try std.testing.expectEqual(@as(usize, 1), sum.flaky);
}

test "a flaky record says so on the wire, for the progress report" {
    const allocator = std.testing.allocator;
    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try writeRecord(&out.writer, .{
        .index = 7,
        .path = "a.html",
        .status = .timeout,
        .passed = 1,
        .timed_out = 1,
        .retry = .{ .status = .ok, .passed = 2, .message = "second \"run\"" },
    });
    const line = out.written();
    try std.testing.expect(std.mem.indexOf(u8, line, "\"flaky\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, line, "\"retry\":{\"status\":\"OK\",\"passed\":2,") != null);
    try std.testing.expect(std.mem.endsWith(u8, line, "}\n"));

    var log = try parseLines(allocator, line);
    defer log.deinit();
    try std.testing.expectEqualStrings("second \"run\"", log.records[0].retry.?.message.?);
}

test "a retry is matched to its file by path, once per first record" {
    var first = [_]Record{
        .{ .index = 0, .path = "a.html", .status = .ok, .failed = 1 },
        .{ .index = 1, .path = "b.html", .status = .ok, .failed = 1 },
    };
    // The retry worklist is the failing files in their own order, indexed from 0.
    const retries = [_]Record{
        .{ .index = 0, .path = "b.html", .status = .ok, .passed = 1 },
    };
    try annotateRetries(std.testing.allocator, &first, &retries);
    try std.testing.expect(first[0].retry == null);
    try std.testing.expect(first[1].isFlaky());
}

test "a baseline retries only the files whose first result changed" {
    const allocator = std.testing.allocator;
    const prev_text =
        \\{"index":0,"path":"same.html","status":"OK","passed":3,"failed":1,"timed_out":0,"notrun":0}
        \\{"index":1,"path":"count.html","status":"OK","passed":3,"failed":1,"timed_out":0,"notrun":0}
        \\{"index":2,"path":"status.html","status":"TIMEOUT","passed":0,"failed":0,"timed_out":1,"notrun":0}
        \\{"index":3,"path":"retried.html","status":"OK","passed":1,"failed":1,"timed_out":0,"notrun":0,"flaky":false,"retry":{"status":"OK","passed":1,"failed":1,"timed_out":0,"notrun":0}}
        \\
    ;
    var base = try RetryBaseline.init(allocator, try parseLines(allocator, prev_text));
    defer base.deinit();

    // Matches its record: not retried (the baseline's own retry is not part of the comparison).
    try std.testing.expect(!base.wantsRetry(.{ .index = 0, .path = "same.html", .status = .ok, .passed = 3, .failed = 1, .duration_ms = 999 }));
    try std.testing.expect(!base.wantsRetry(.{ .index = 0, .path = "retried.html", .status = .ok, .passed = 1, .failed = 1 }));
    // A changed count, a changed status: retried.
    try std.testing.expect(base.wantsRetry(.{ .index = 0, .path = "count.html", .status = .ok, .passed = 2, .failed = 2 }));
    try std.testing.expect(base.wantsRetry(.{ .index = 0, .path = "count.html", .status = .ok, .passed = 3, .notrun = 1 }));
    try std.testing.expect(base.wantsRetry(.{ .index = 0, .path = "status.html", .status = .@"error" }));
    // No record at all (a new file): retried.
    try std.testing.expect(base.wantsRetry(.{ .index = 0, .path = "new.html", .status = .ok, .failed = 1 }));
}

test "a skipped retry is journalled with its marker, and counted apart from retried" {
    const allocator = std.testing.allocator;
    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try writeRecord(&out.writer, .{ .index = 0, .path = "skip.html", .status = .ok, .passed = 1, .failed = 1, .retry_skipped = true });
    try writeRecord(&out.writer, .{ .index = 1, .path = "agreed.html", .status = .ok, .passed = 1, .failed = 1, .retry = .{ .status = .ok, .passed = 1, .failed = 1 } });
    try writeRecord(&out.writer, .{ .index = 2, .path = "plain.html", .status = .ok, .passed = 2 });
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"retry_skipped\":\"matches baseline\"") != null);

    var log = try parseLines(allocator, out.written());
    defer log.deinit();
    try std.testing.expect(log.records[0].retry_skipped);
    try std.testing.expect(log.records[0].retry == null);
    try std.testing.expect(!log.records[0].isFlaky());
    try std.testing.expect(!log.records[1].retry_skipped);
    try std.testing.expect(!log.records[2].retry_skipped);
    const s = log.summarize();
    try std.testing.expectEqual(@as(usize, 1), s.retry_skipped);
    try std.testing.expectEqual(@as(usize, 1), s.retried);
    try std.testing.expectEqual(@as(usize, 0), s.flaky);
}

test "a record names the build that ran it, on the wire and back" {
    // The WPT runner's two builds (build_mode.zig RunnerBuild; the user,
    // 2026-11-09): only the production run's records are published, so each
    // record says which build wrote it, and the progress report refuses a
    // bug-finding one (tools/wpt_progress.py).
    const allocator = std.testing.allocator;
    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try writeRecord(&out.writer, .{ .index = 0, .path = "a.html", .status = .ok, .build = .production });
    try writeRecord(&out.writer, .{ .index = 1, .path = "b.html", .status = .crash, .build = .bug_finding });
    try writeRecord(&out.writer, .{ .index = 2, .path = "c.html", .status = .ok });
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"build\":\"production\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "\"build\":\"bug-finding\"") != null);

    var log = try parseLines(allocator, out.written());
    defer log.deinit();
    try std.testing.expectEqual(@as(?Build, .production), log.records[0].build);
    try std.testing.expectEqual(@as(?Build, .bug_finding), log.records[1].build);
    // A record written before the field existed - today's hybrid runner,
    // generation 213 and before - names none.
    try std.testing.expectEqual(@as(?Build, null), log.records[2].build);
}

test "a journal stamps its build on every record it writes, the supervisor's CRASH records too" {
    const allocator = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir_path = try tmp.dir.realPathFileAlloc(std.testing.io, ".", allocator);
    defer allocator.free(dir_path);
    const path = try std.fs.path.join(allocator, &.{ dir_path, "run.jsonl" });
    defer allocator.free(path);
    {
        var j = try Journal.create(allocator, path);
        defer j.deinit();
        j.build = .bug_finding;
        try j.record(.{ .index = 0, .path = "a.html", .status = .ok });
    }
    {
        var j = try Journal.append(allocator, path);
        defer j.deinit();
        j.build = .bug_finding;
        try j.record(.{ .index = 1, .path = "b.html", .status = .crash, .message = "the child died" });
    }
    var log = try read(allocator, path);
    defer log.deinit();
    for (log.records) |rec| try std.testing.expectEqual(@as(?Build, .bug_finding), rec.build);
}

test "a build's wire name is the one build_mode.zig gives it" {
    try std.testing.expectEqualStrings("production", Build.production.toString());
    try std.testing.expectEqualStrings("bug-finding", Build.bug_finding.toString());
    try std.testing.expectEqual(@as(?Build, .bug_finding), Build.fromString("bug-finding"));
    try std.testing.expectEqual(@as(?Build, null), Build.fromString("release"));
}

test "a crashtest record round-trips on the wire and a passing crashtest is not retried" {
    const allocator = std.testing.allocator;
    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();

    const pass_crash: Record = .{ .index = 0, .path = "dom/nodes/insert-crash.html", .status = .ok, .crashtest = true };
    const plain_ok: Record = .{ .index = 1, .path = "dom/nodes/normal.html", .status = .ok, .passed = 1 };
    try writeRecord(&out.writer, pass_crash);
    try writeRecord(&out.writer, plain_ok);

    // crashtest:true is emitted only for crashtest records.
    var lines = std.mem.splitScalar(u8, out.written(), '\n');
    const line0 = lines.next().?;
    const line1 = lines.next().?;
    try std.testing.expect(std.mem.indexOf(u8, line0, "\"crashtest\":true") != null);
    try std.testing.expect(std.mem.indexOf(u8, line1, "\"crashtest\"") == null);

    var log = try parseLines(allocator, out.written());
    defer log.deinit();
    try std.testing.expectEqual(@as(usize, 2), log.records.len);
    try std.testing.expect(log.records[0].crashtest);
    try std.testing.expect(!log.records[1].crashtest);

    // Passing crashtest has 0 subtests by design -> no retry.
    try std.testing.expect(!wantsRetry(pass_crash));
    // Non-OK crashtests still retry.
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a-crash.html", .status = .timeout, .crashtest = true }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a-crash.html", .status = .@"error", .crashtest = true }));
    try std.testing.expect(wantsRetry(.{ .index = 0, .path = "a-crash.html", .status = .crash, .crashtest = true }));
}
