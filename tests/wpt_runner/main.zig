//! WPT Test Runner Entry Point
//!
//! Main entry point for the WPT (Web Platform Tests) test runner.
//! Parses command-line arguments, discovers tests, executes them,
//! and generates the wptreport.json output.
//!
//! ## Usage
//!
//! ```bash
//! # Run all in-scope tests
//! zig build wpt
//!
//! # Run specific categories
//! zig build wpt -- url/
//! zig build wpt -- url/ encoding/
//!
//! # Run specific test file
//! zig build wpt -- url/url-constructor.any.js
//! ```
//!
//! ## Options
//!
//! Build-time options (passed before `--`):
//! - `-Dwpt-debug=true` - Enable debug log output (std.log.debug statements)
//! - `-Dwpt-verbose=true` - Show verbose output for each test
//!
//! Runtime options (passed after `--`):
//! - `--output=path` - Output directory for results (default: wpt-results/)
//! - `--quiet` or `-q` - Minimal output (progress bar only, no individual tests)
//! - `--parallel=N` - Number of parallel test runners
//! - `--limit=N` - Run only the first N test files (useful for quick iteration)
//! - `--pattern=GLOB` - Only run tests matching glob pattern (e.g., "*constructor*")
//! - `--legacy-scan` - Discover by walking the filesystem instead of MANIFEST.json
//! - `--discover-only` - Report what would run, then stop
//! - `--worklist-out=path` - Write the discovered sources, one per line
//!
//! Crash-tolerant runs:
//! - `--supervise` - Discover, then respawn this binary past any test that
//!   kills the process, until the worklist is exhausted. Writes
//!   `<output>/worklist.txt` and `<output>/journal.jsonl`.
//! - `--parallel=N` (and `--supervise`, which is one runner) - Every runner
//!   claims its next file from one shared queue (`<output>/queue.txt`,
//!   work_queue.zig), so a runner is idle only when the queue is empty; each
//!   journals to `<output>/journal.shard<i>.jsonl` and the run's journal is
//!   their merge, in worklist order.
//! - `--stop-file=path` - Stop before the next file once `path` exists: every
//!   child checks it before each claim, so the run ends within one file's
//!   time, journals what finished and exits 3 (`stopped_exit_code`).
//! - `--resume` - Rerun a stopped (or killed) run: over the worklist the
//!   earlier run in the same `--output` had, keep its journalled files and run
//!   the rest; over another worklist, start afresh.
//! - `--files-per-runner=N` - A child ends after N files and its runner starts
//!   a fresh one (default 0: no limit).
//! - `--handle-baseline=path` - The bug-finding runner's per-file V8 handle
//!   caps (handle_gate.zig; default tools/wpt_handle_leaks_baseline.txt from
//!   the run's directory, or 0 / 0 for every file when there is none). Each
//!   runner process ends with a `handle gate:` summary line, which
//!   wpt_build_compare reconciles with the run's OK files.
//! - `--capabilities` - Print what this runner supports (`shared-queue
//!   stop-file resume files-per-runner handle-baseline`) and exit: how a sweep
//!   script tells it from a frozen runner without them.
//!
//! Flakiness (repeat.zig):
//! - `--repeat=N` - Run the worklist (normally one file: name it as an
//!   argument) N times, each time in a fresh child process, and print each
//!   subtest's failure rate over the N runs; written to
//!   `<output>/repeat-tally.txt`. The children journal under
//!   `<output>/repeat/<k>/`, never at `--journal=`: a repeat series is never a
//!   sweep record.
//! - `--repeat-with=path` - Also run N repetitions of that runner binary (a
//!   frozen main's), alternating with this one, the other first; the tally's
//!   second column is its rate.
//! - `--load=K` - Keep K supervisor threads busy for the whole series
//!   (background CPU load, stated in the tally). Ask the pool for K+1 tokens.
//!
//! A lane measures in the compute pool under its own pair id, on the
//! measurement host the integrator names for it, with both runners on that
//! host (the integrator: `--pair <lane>-m` -> chat2.local, which keeps the
//! frozen bases in ~/crane-frozen/):
//!
//! ```bash
//! tmp/remote/crane-pool.sh wpt <mirror> --pair <lane>-m \
//!   '~/crane-measure.sh run <lane>-rep 1 ./zig-out/bin/wpt_runner --repeat=50 \
//!      --repeat-with=$HOME/crane-frozen/main-0aa6c6c8cf/zig-out/bin/wpt_runner \
//!      <path/to/test.html> --wpt-root=tests/wpt --output=tmp/<lane>-rep/<name>'
//! # under load: --load=4, and ask for 5 runners: crane-measure.sh run <lane>-rep 5 ...
//! # the result: crane-pool.sh on <mirror> --pair <lane>-m 'cat tmp/<lane>-rep/<name>/repeat-tally.txt'
//! ```
//!
//! Sweep retries:
//! - `--retry-failures` - After a supervised run, run every file that did not
//!   fully pass once more, in the same runner, at the end of the run, and
//!   journal its second result beside its first: `"retry": {...}` and
//!   `"flaky": true` when the two disagree. The first result stands; the
//!   retry's pass never counts (`retryFailures`).
//! - `--retry-failures=<previous journal.jsonl>` - The same, but a file whose
//!   first result (status and the four counts) equals its record in that
//!   journal is not retried: it fails as it failed last generation. It is
//!   journalled with `"retry_skipped":"matches baseline"` and no `retry`. A
//!   changed file, and a file the baseline has no record of, are retried.
//!
//! Regression gating:
//! - `--baseline=path` - Compare the finished run against recorded
//!   expectations. Exits nonzero if anything regressed.
//! - `--update-baseline` - Rewrite that file from this run instead.
//!
//! Child-process options, set by the supervisor (rarely used directly):
//! - `--from-file=path` - Run the paths in this worklist instead of discovering
//! - `--start-index=N` - Begin at this worklist index
//! - `--journal=path` - Append a JSONL record per completed test file
//! - `--heartbeat=path` - Append a byte as each run starts; the supervisor's
//!   stall watchdog counts it with the journal (stall_watchdog.Heartbeat)
//! - `--queue=path --runner=N --spawn=K` - Claim each file from the
//!   supervisor's shared queue as runner N's child K (work_queue.Claimer)

const std = @import("std");
const builtin = @import("builtin");
const build_mode = @import("build_mode.zig");
const config = @import("config.zig");
const test_parser = @import("test_parser.zig");
const test_harness = @import("test_harness.zig");
const browser_adapter = @import("browser_adapter.zig");
const result_reporter = @import("result_reporter.zig");
const wpt_server = @import("wpt_server.zig");
const wpt_manifest = @import("manifest.zig");
const selection = @import("selection.zig");
const journal = @import("journal.zig");
const repeat = @import("repeat.zig");
const baseline = @import("baseline.zig");
const options_mod = @import("options.zig");
const discovery_mod = @import("discovery.zig");
const output = @import("output.zig");
const stall_watchdog = @import("stall_watchdog.zig");
const file_lock = @import("file_lock.zig");
const work_queue = @import("work_queue.zig");
const runner_allocator = @import("runner_allocator.zig");
const handle_gate = @import("handle_gate.zig");
const wpt_options = @import("wpt_options");
/// Which of the WPT runner's two builds this binary is (build_mode.zig
/// `RunnerBuild`; the user, 2026-11-09): `wpt_runner`, the PRODUCTION run -
/// Crane exactly as its own browser, the release console, runs it, which
/// alone is published and timed - or `wpt_runner_bug_finding`, the same
/// product with detection added, which never is.
const runner_build: build_mode.RunnerBuild = if (wpt_options.production) .production else .bug_finding;
/// The build every journal record this process writes names (journal.Build).
const journal_build: journal.Build = if (wpt_options.production) .production else .bug_finding;
const clock = @import("clock");
const host = @import("host");
/// The JavaScript engine, for its diagnostics tier only: the runner prints what
/// the adapter reports (heap statistics, its counters) and never reaches the
/// engine itself.
const engine = @import("engine");

/// Thread-local verbose flag for log filtering
var verbose_mode: bool = false;

/// std.debug's allocator (std.debug.getDebugInfoAllocator) for debug info and for the unwinder's
/// per-capture scratch. On aarch64-macos a stack capture unwinds with the module's unwind info and
/// frees that scratch when it ends (Zig 0.17 lib/std/debug/Dwarf/SelfUnwinder.zig, `deinit`);
/// std's default is an ArenaAllocator over page_allocator (lib/std/debug.zig,
/// `getDebugInfoAllocator`), where a free does nothing, so every capture's scratch stayed mapped.
/// Under CRANE_LEAK_TRACES=1, which captures on every allocation and every free, that grew the
/// runner by ~85 MB per page of a 4,000-element churn: 26.3 GB over 300 pages, against 138 MB
/// with a real allocator, the same as without traces (lane zig017mem; docs/lessons/
/// testing-a-debugallocator-that-captures-traces-grows-rss-per-allocation.md). Not the tracked
/// allocator: a capture made inside the DebugAllocator would re-enter it, and the scratch would
/// count in its leak report. c_allocator is thread-safe, as this must be.
pub const debug = struct {
    pub fn getDebugInfoAllocator() std.mem.Allocator {
        return std.heap.c_allocator;
    }
};

/// Custom log function that suppresses error logs in non-verbose mode.
/// This prevents the engine adapter's errors from cluttering the test output.
pub const std_options: std.Options = .{
    // Control log level based on -Dwpt-debug build flag
    // When debug is disabled (default), only show warnings and errors
    // When debug is enabled, show all log levels including debug
    .log_level = if (wpt_options.debug_enabled) .debug else .warn,
    .logFn = wptLogFn,
    // No thread-local signal stack: Zig std's default (`signal_stack_size`,
    // 1 << 18) is a 256 KB thread-local array, which every thread that touches
    // any thread-local pays for - V8's worker threads included, which never use
    // it. The platform maps each thread's alternate stack instead
    // (platform.attachSignalStack, src/platform/kit/posix/signal_stack.zig);
    // build.zig's thread-local block check (tools/thread_local_size.zig) holds it.
    .signal_stack_size = null,
};

// The line a Browser logs when its heap got a rung below the full one is a
// diagnostic for the person reading the run's log (the gate reads each
// journal record's `heap_rung` instead: `heapRungOf`, audit report-B H1): a
// line under this runner's log level is never written (it was `log.info`,
// the runner logs `.warn`).
comptime {
    if (!std.log.logEnabled(@import("browser").Browser.heap_rung_log_level, .browser)) @compileError(std.fmt.comptimePrint(
        "src/browser/Browser.zig logs its heap rung line at .{t}, below this runner's log level (.{t}): the bug-finding gate would never see a Browser off the full rung",
        .{ @import("browser").Browser.heap_rung_log_level, std_options.log_level },
    ));
}

/// The runner's own threads get the platform's alternate signal stack
/// (signal_stack.zig reaches these through `@import("root")`, so the
/// runner's std-only modules need no platform import).
pub fn attachThreadSignalStack() usize {
    return @import("platform").attachSignalStack().handle;
}

pub fn detachThreadSignalStack(handle: usize) void {
    @import("platform").detachSignalStack(.{ .handle = handle });
}

fn wptLogFn(
    comptime level: std.log.Level,
    comptime scope: @TypeOf(.enum_literal),
    comptime format: []const u8,
    args: anytype,
) void {
    runner_allocator.noteLog(level, scope);

    // In non-verbose mode, suppress error-level logs from the engine adapter.
    // These are expected during test execution (test failures cause JS errors)
    if (!verbose_mode and level == .err and scope == engine.log_scope) {
        return;
    }

    // Use default implementation for everything else
    std.log.defaultLog(level, scope, format, args);

    // A double free (or a mismatched free) names the file it happened in.
    // The leak reports at the end are named by printLeaksByFile instead.
    // Never under the attribution's lock: it is held only around its map,
    // and the DebugAllocator reports from inside the child's free.
    if (level == .err and scope == .DebugAllocator and comptime std.mem.indexOf(u8, format, "leaked") == null) {
        if (attribution) |*a| std.log.defaultLog(.err, .wpt_runner, "the DebugAllocator report above came while running {s}", .{a.currentFile()});
    }
}

/// The attribution's summary, before the DebugAllocator's leak reports: one
/// `leaked-by-file:` line per file, then the total, which must equal the
/// number of `leaked:` lines that follow. Rendered in page_allocator memory,
/// which the leak check does not see.
fn printLeaksByFile(a: *runner_allocator.Attributing) void {
    const summary = a.summarize(std.heap.page_allocator) catch {
        print("leaked-by-file: the summary could not be made (out of memory)\n", .{});
        return;
    };
    defer runner_allocator.Attributing.freeSummary(std.heap.page_allocator, summary);
    var text: std.Io.Writer.Allocating = .init(std.heap.page_allocator);
    defer text.deinit();
    runner_allocator.printLeaksByFile(summary, &text.writer) catch return;
    if (text.written().len == 0) return;
    print("{s}", .{text.written()});
    flushOutput();
}

// The runner's command-line surface and test discovery live in their own
// modules so `zig build test` can cover them. main.zig links V8 and libuv and
// is only ever built as an executable, which means any test block in this file
// is never compiled, let alone run.
pub const Options = options_mod.Options;
pub const parseArgs = options_mod.parseArgs;
const isTestFile = options_mod.isTestFile;

pub const TestFile = discovery_mod.TestFile;
pub const SkippedEntry = discovery_mod.SkippedEntry;
pub const DiscoveryResult = discovery_mod.DiscoveryResult;
pub const discoverTests = discovery_mod.discoverTests;

/// Stored failure detail for final report
const FailureDetail = struct {
    test_path: []const u8,
    context: ?[]const u8,
    status: test_harness.HarnessStatus,
    message: ?[]const u8,
    duration_ms: u64,
    subtests: std.ArrayList(SubtestFailure),

    const SubtestFailure = struct {
        name: []const u8,
        status: test_harness.TestStatus,
        message: ?[]const u8,
        stack: ?[]const u8,
    };

    fn deinit(self: *FailureDetail, allocator: std.mem.Allocator) void {
        allocator.free(self.test_path);
        if (self.context) |ctx| allocator.free(ctx);
        if (self.message) |msg| allocator.free(msg);
        for (self.subtests.items) |*sub| {
            allocator.free(sub.name);
            if (sub.message) |msg| allocator.free(msg);
            if (sub.stack) |stk| allocator.free(stk);
        }
        self.subtests.deinit(allocator);
    }
};

/// Progress tracker for test execution
pub const ProgressTracker = struct {
    allocator: std.mem.Allocator,
    total: usize,
    completed: usize = 0,
    passed: usize = 0,
    failed: usize = 0,
    errors: usize = 0,
    timeouts: usize = 0,
    notrun: usize = 0,
    start_time: i64,
    verbose: bool,
    /// Failures by category for summary
    failures_by_category: std.StringHashMap(usize),
    /// Detailed failure records for final report
    failure_details: std.ArrayList(FailureDetail),

    pub fn init(allocator: std.mem.Allocator, total: usize, verbose: bool) ProgressTracker {
        return ProgressTracker{
            .allocator = allocator,
            .total = total,
            .start_time = clock.monotonicMillis(),
            .verbose = verbose,
            .failures_by_category = std.StringHashMap(usize).init(allocator),
            .failure_details = .empty,
        };
    }

    pub fn deinit(self: *ProgressTracker) void {
        self.failures_by_category.deinit();
        for (self.failure_details.items) |*detail| {
            detail.deinit(self.allocator);
        }
        self.failure_details.deinit(self.allocator);
    }

    pub fn recordResult(self: *ProgressTracker, test_path: []const u8, result: test_harness.TestResult) void {
        self.recordResultWithExpected(test_path, result, null);
    }

    pub fn recordResultWithExpected(self: *ProgressTracker, test_path: []const u8, result: test_harness.TestResult, expected: ?*const result_reporter.ExpectedResults) void {
        self.completed += 1;

        // Check if this test is expected to fail/error
        const is_expected_error = if (expected) |exp| blk: {
            if (exp.test_expected) |test_exp| {
                break :blk test_exp == .fail or test_exp == .@"error";
            }
            break :blk false;
        } else false;

        // In verbose mode, always show the test file being run with its status
        if (self.verbose) {
            const status_icon = switch (result.status) {
                .ok => "✅",
                .@"error" => "💥",
                .timeout => "⏰",
            };
            print("\n[{d}/{d}] {s} {s}", .{ self.completed, self.total, status_icon, test_path });
            if (result.context) |ctx| {
                print(" [{s}]", .{ctx});
            }
            print(" ({d}ms)\n", .{result.duration_ms});

            // Show error message at test level
            if (result.status == .@"error") {
                if (result.message) |msg| {
                    print("  💬 Error: {s}\n", .{msg});
                }
            }

            // Show timeout message at test level
            if (result.status == .timeout) {
                if (result.message) |msg| {
                    print("  💬 {s}\n", .{msg});
                } else {
                    print("  💬 Test timed out\n", .{});
                }
            }
        }

        // Count by test status (only count as error if not expected)
        switch (result.status) {
            .ok => {},
            .@"error" => {
                if (!is_expected_error) {
                    self.errors += 1;
                }
            },
            .timeout => self.timeouts += 1,
        }

        // Track if this test has any failures for the final report
        var has_failures = result.status != .ok;
        var failure_subtests: std.ArrayList(FailureDetail.SubtestFailure) = .empty;

        // Count ALL subtests including notrun/precondition_failed
        for (result.subtests.items) |sub| {
            // Check if this is an expected failure
            const is_expected_fail = if (expected) |exp| blk: {
                // Sanitize name for lookup (matches result_reporter logic)
                const sanitized_name = result_reporter.sanitizeLoneSurrogates(self.failures_by_category.allocator, sub.name) catch sub.name;
                defer if (sanitized_name.ptr != sub.name.ptr) self.failures_by_category.allocator.free(sanitized_name);

                // Check if expected to fail
                if (exp.getExpectedForSubtest(sanitized_name)) |exp_status| {
                    break :blk exp_status == .fail;
                } else if (exp.getExpectedForSubtestCaseInsensitive(sanitized_name)) |exp_status| {
                    break :blk exp_status == .fail;
                } else if (exp.test_expected) |test_exp| {
                    break :blk test_exp == .fail;
                }
                break :blk false;
            } else false;

            switch (sub.status) {
                .pass => {
                    self.passed += 1;
                    // In verbose mode, show passing subtests too
                    if (self.verbose) {
                        print("  ├── ✅ {s}\n", .{sub.name});
                    }
                },
                .fail => {
                    if (is_expected_fail) {
                        // Expected failure counts as pass
                        self.passed += 1;
                        if (self.verbose) {
                            print("  ├── ✅ (expected fail) {s}\n", .{sub.name});
                        }
                    } else {
                        self.failed += 1;
                        has_failures = true;

                        // Store failure for final report
                        failure_subtests.append(self.allocator, .{
                            .name = self.allocator.dupe(u8, sub.name) catch sub.name,
                            .status = sub.status,
                            .message = if (sub.message) |msg| self.allocator.dupe(u8, msg) catch null else null,
                            .stack = if (sub.stack) |stk| self.allocator.dupe(u8, stk) catch null else null,
                        }) catch {};

                        // Track failures by category
                        if (std.mem.indexOf(u8, test_path, "/")) |sep_pos| {
                            const category = test_path[0..sep_pos];
                            const entry = self.failures_by_category.getOrPut(category) catch continue;
                            if (!entry.found_existing) {
                                entry.value_ptr.* = 0;
                            }
                            entry.value_ptr.* += 1;
                        }
                        // Always print failure details in verbose mode
                        if (self.verbose) {
                            print("  ├── ❌ {s}\n", .{sub.name});
                            if (sub.message) |msg| {
                                print("  │      📝 {s}\n", .{msg});
                            }
                            if (sub.stack) |stack| {
                                // Print full stack trace
                                print("  │      📍 Stack:\n", .{});
                                var iter = std.mem.splitScalar(u8, stack, '\n');
                                while (iter.next()) |line| {
                                    if (line.len > 0) {
                                        print("  │         {s}\n", .{line});
                                    }
                                }
                            }
                        }
                    }
                },
                .timeout => {
                    self.timeouts += 1;
                    has_failures = true;

                    // Store timeout for final report
                    failure_subtests.append(self.allocator, .{
                        .name = self.allocator.dupe(u8, sub.name) catch sub.name,
                        .status = sub.status,
                        .message = if (sub.message) |msg| self.allocator.dupe(u8, msg) catch null else null,
                        .stack = null,
                    }) catch {};

                    if (self.verbose) {
                        print("  ├── ⏰ {s}\n", .{sub.name});
                        if (sub.message) |msg| {
                            print("  │      📝 {s}\n", .{msg});
                        }
                    }
                },
                .notrun, .precondition_failed => {
                    self.notrun += 1;
                    if (self.verbose) {
                        print("  ├── ⚪ ({s}) {s}\n", .{ sub.status.toString(), sub.name });
                    }
                },
            }
        }

        // Store failure detail for final report (if there were any failures)
        if (has_failures) {
            self.failure_details.append(self.allocator, .{
                .test_path = self.allocator.dupe(u8, test_path) catch test_path,
                .context = if (result.context) |ctx| self.allocator.dupe(u8, ctx) catch null else null,
                .status = result.status,
                .message = if (result.message) |msg| self.allocator.dupe(u8, msg) catch null else null,
                .duration_ms = result.duration_ms,
                .subtests = failure_subtests,
            }) catch {
                // If we can't store, at least clean up subtests
                for (failure_subtests.items) |*sub| {
                    self.allocator.free(sub.name);
                    if (sub.message) |msg| self.allocator.free(msg);
                    if (sub.stack) |stk| self.allocator.free(stk);
                }
                failure_subtests.deinit(self.allocator);
            };
        } else {
            // No failures, clean up the empty list
            failure_subtests.deinit(self.allocator);
        }

        // One test file is the unit of crash recovery in this runner - the
        // journal restarts at a file boundary - so it is also the point at
        // which buffered output has to become visible. A segfault in the next
        // file cannot then swallow the report for this one.
        flushOutput();
    }

    /// Print progress with optional context suffix
    /// For single-context tests: [X/Y] path/test.any.js
    /// For multi-context tests: [X/Y] path/test.any.js [worker]
    pub fn printProgress(self: *ProgressTracker, current_test: []const u8) void {
        self.printProgressWithContext(current_test, null);
    }

    /// Print progress with explicit context
    /// In verbose mode, this is a no-op since recordResultWithExpected prints detailed output
    pub fn printProgressWithContext(self: *ProgressTracker, current_test: []const u8, context: ?[]const u8) void {
        // In verbose mode, don't print progress here - it's done in recordResultWithExpected
        if (self.verbose) {
            return;
        }

        // Build display name with context suffix if present
        var display_buf: [256]u8 = undefined;
        const display_name = if (context) |ctx| blk: {
            const len = std.fmt.bufPrint(&display_buf, "{s} [{s}]", .{ current_test, ctx }) catch current_test;
            break :blk len;
        } else current_test;

        // Print progress bar on same line
        const percent = if (self.total > 0) (self.completed * 100) / self.total else 0;
        const elapsed = self.getElapsedTime();

        // Truncate test path if too long
        const max_path_len: usize = 50;
        const display_path = if (display_name.len > max_path_len)
            display_name[display_name.len - max_path_len ..]
        else
            display_name;

        print("\r[{d}/{d}] {d}% | Pass: {d} | Fail: {d} | Time: {s} | {s}   ", .{
            self.completed,
            self.total,
            percent,
            self.passed,
            self.failed,
            elapsed,
            display_path,
        });

        // This bar rewrites one line with \r and is the only output in quiet
        // mode, so it has to reach the terminal as it is written. It is one
        // flush per test file, not per subtest, which is the cost this module
        // was buffered to avoid.
        flushOutput();
    }

    pub fn getElapsedTime(self: *ProgressTracker) []const u8 {
        const elapsed_ms: u64 = @intCast(clock.monotonicMillis() - self.start_time);
        const seconds = (elapsed_ms / 1000) % 60;
        const minutes = (elapsed_ms / 60000) % 60;
        const hours = elapsed_ms / 3600000;

        // Use a static buffer for the formatted time
        const Static = struct {
            var buf: [20]u8 = undefined;
        };

        const len = std.fmt.bufPrint(&Static.buf, "{d:0>2}:{d:0>2}:{d:0>2}", .{ hours, minutes, seconds }) catch return "??:??:??";
        return len;
    }

    pub fn printSummary(self: *ProgressTracker, output_path: []const u8) void {
        // Clear progress line
        if (!self.verbose) {
            print("\r{s: <80}\r", .{""});
        }

        const elapsed = self.getElapsedTime();
        const total_subtests = self.passed + self.failed + self.timeouts + self.notrun;

        // Print detailed failure report first (before summary)
        if (self.failure_details.items.len > 0) {
            print("\n", .{});
            print("┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓\n", .{});
            print("┃  ❌ FAILURE REPORT                                                           ┃\n", .{});
            print("┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛\n", .{});

            for (self.failure_details.items, 0..) |detail, idx| {
                // Test file header
                const status_icon = switch (detail.status) {
                    .ok => "✅",
                    .@"error" => "💥",
                    .timeout => "⏰",
                };

                print("\n┌─ {d}. {s} {s}", .{ idx + 1, status_icon, detail.test_path });
                if (detail.context) |ctx| {
                    print(" [{s}]", .{ctx});
                }
                print(" ({d}ms)\n", .{detail.duration_ms});

                // Show test-level error message
                if (detail.message) |msg| {
                    print("│  💬 {s}\n", .{msg});
                }

                // Show failed/timed-out subtests
                if (detail.subtests.items.len > 0) {
                    for (detail.subtests.items, 0..) |sub, sub_idx| {
                        const is_last = sub_idx == detail.subtests.items.len - 1;
                        const prefix = if (is_last) "└" else "├";
                        const cont = if (is_last) " " else "│";

                        const sub_icon = switch (sub.status) {
                            .pass => "✅",
                            .fail => "❌",
                            .timeout => "⏰",
                            .notrun, .precondition_failed => "⚪",
                        };
                        print("│  {s}── {s} {s}\n", .{ prefix, sub_icon, sub.name });

                        // Show assertion message
                        if (sub.message) |msg| {
                            print("│  {s}      📝 {s}\n", .{ cont, msg });
                        }

                        // Show full stack trace for failures
                        if (sub.stack) |stack| {
                            print("│  {s}      📍 Stack trace:\n", .{cont});
                            var iter = std.mem.splitScalar(u8, stack, '\n');
                            while (iter.next()) |line| {
                                if (line.len > 0) {
                                    print("│  {s}         {s}\n", .{ cont, line });
                                }
                            }
                        }
                    }
                }
                print("│\n", .{});
            }
        }

        // Summary section
        print("\n", .{});
        print("┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓\n", .{});
        print("┃  📊 WPT TEST RESULTS                                                         ┃\n", .{});
        print("┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛\n", .{});
        print("\n", .{});

        // Test files section
        print("  📁 Test Files\n", .{});
        print("  ├── Total:     {d}\n", .{self.total});
        print("  ├── Completed: {d}\n", .{self.completed});
        print("  ├── Errors:    {d}\n", .{self.errors});
        print("  └── Timeouts:  {d}\n", .{self.timeouts});
        print("\n", .{});

        // Subtests section
        print("  🧪 Subtests\n", .{});
        if (total_subtests > 0) {
            const pass_rate = @as(f64, @floatFromInt(self.passed)) / @as(f64, @floatFromInt(total_subtests)) * 100.0;

            // Create a simple progress bar
            const bar_width: usize = 20;
            const filled = @as(usize, @intFromFloat(@as(f64, @floatFromInt(bar_width)) * pass_rate / 100.0));
            var bar_buf: [20]u8 = undefined;
            for (0..bar_width) |bi| {
                bar_buf[bi] = if (bi < filled) '#' else '-';
            }

            print("  ├── Progress:  [{s}] {d:.1}%\n", .{ bar_buf[0..bar_width], pass_rate });
            print("  ├── ✅ Passed:  {d}\n", .{self.passed});
            print("  ├── ❌ Failed:  {d}\n", .{self.failed});
            print("  ├── ⏰ Timeout: {d}\n", .{self.timeouts});
            if (self.notrun > 0) {
                print("  ├── ⚪ Not Run: {d}\n", .{self.notrun});
            }
            print("  └── Total:     {d}\n", .{total_subtests});
        } else {
            print("  └── No subtests executed\n", .{});
        }
        print("\n", .{});

        // Duration
        print("  ⏱️  Duration: {s}\n", .{elapsed});

        // Agent ownership (Phase 5), as the engine adapter reports it. Reported as
        // violations/checks rather than violations alone: 0 violations out of 0
        // checks means the instrument never ran, which is NOT the same as the
        // invariant holding, and the two are indistinguishable if only violations
        // are shown.
        if (readOwnership()) |ownership| {
            if (ownership.checks == 0) {
                print("  🔒 Agent ownership: not measured (0 checks ran)\n", .{});
            } else {
                print("  🔒 Agent ownership: {d} violation(s) in {d} checks\n", .{ ownership.violations, ownership.checks });
            }
        } else {
            print("  🔒 Agent ownership: not measured ({s} reports no ownership counters)\n", .{engine.name});
        }

        // Top failing categories
        if (self.failures_by_category.count() > 0) {
            print("\n  📉 Top Failing Categories\n", .{});

            // Collect and sort by failure count
            var iter = self.failures_by_category.iterator();
            var entries: [20]struct { cat: []const u8, count: usize } = undefined;
            var entry_count: usize = 0;
            while (iter.next()) |entry| {
                if (entry_count < 20) {
                    entries[entry_count] = .{ .cat = entry.key_ptr.*, .count = entry.value_ptr.* };
                    entry_count += 1;
                }
            }

            // Simple bubble sort (small array)
            var i: usize = 0;
            while (i < entry_count) : (i += 1) {
                var j: usize = i + 1;
                while (j < entry_count) : (j += 1) {
                    if (entries[j].count > entries[i].count) {
                        const tmp = entries[i];
                        entries[i] = entries[j];
                        entries[j] = tmp;
                    }
                }
            }

            // Print top 5
            const to_print = @min(entry_count, 5);
            for (entries[0..to_print], 0..) |entry, ei| {
                const prefix = if (ei == to_print - 1) "└" else "├";
                print("  {s}── {s}/: {d} failures\n", .{ prefix, entry.cat, entry.count });
            }
        }

        print("\n  📄 Results written to: {s}\n", .{output_path});
        print("\n", .{});
    }
};

/// Calculate the total number of test runs, accounting for multi-context and
/// multi-variant execution.
///
/// A test file may run several times: once per implemented global it declares,
/// times once per `<meta name="variant">` it declares. Only contexts that are
/// actually implemented (window, worker) are counted, because the unimplemented
/// ones are skipped rather than run - counting them would leave the progress
/// bar short of its own total on every multi-global file.
fn calculateTotalTests(
    allocator: std.mem.Allocator,
    discovery: DiscoveryResult,
    options: Options,
) !usize {
    var total: usize = 0;

    for (discovery.test_files.items) |test_file| {
        // Load and parse each test file to get its globals
        const content = loadTestContent(allocator, options, test_file) catch {
            // If we can't load the file, count it as 1 (will be an error)
            total += 1;
            continue;
        };
        defer allocator.free(content);

        var parsed = test_parser.parseTestFile(allocator, test_file.path, content) catch {
            // If we can't parse the file, count it as 1 (will be an error)
            total += 1;
            continue;
        };
        defer parsed.deinit();

        // Once per implemented context, times once per declared variant. The
        // rule lives on the metadata so it can be tested against the same
        // parser the execution loop runs on; see `TestMetadata.runCount`.
        total += parsed.metadata.runCount();
    }

    return total;
}

/// Execute all discovered tests
pub fn executeTests(
    allocator: std.mem.Allocator,
    discovery: DiscoveryResult,
    options: Options,
    report: *result_reporter.WptReport,
    server: *wpt_server.WptServer,
    /// Marked as each file starts and once after the last; inert when this
    /// process is a supervised child (its parent watches the journal).
    deadline: *stall_watchdog.SelfWatchdog,
) !void {
    // Calculate total accounting for multi-context and multi-variant execution.
    // This requires parsing all files upfront, but gives accurate progress
    // tracking - and it is what makes this number comparable to the "Scope:"
    // line printed above it, which counts manifest URLs.
    const file_count = discovery.test_files.items.len;
    // A child of the shared queue runs only what it claims: counting every
    // file's runs up front would parse the whole worklist in every child.
    const total = if (options.queue_path != null) file_count else try calculateTotalTests(allocator, discovery, options);
    if (options.queue_path) |q| {
        print("\nRunner {d}, child {d}: claiming from {s} ({d} files in the worklist)...\n\n", .{ options.queue_runner, options.queue_spawn, q, file_count });
    } else print("\nRunning {d} test files ({d} total test runs)...\n\n", .{ file_count, total });

    // The process first (crane.Process): the engine and every hook, once,
    // before any Browser. It ends after the browser (defers run in reverse).
    // Its snapshot is the one beside this binary, as Crane's own browser
    // starts from (tools/repl.zig, main) - zig-out/bin/whatwg_snapshot.bin
    // for a built or frozen runner - else the process's own search.
    const exe_dir = std.process.executableDirPathAlloc(host.io(), allocator) catch null;
    defer if (exe_dir) |dir| allocator.free(dir);
    const snapshot = if (exe_dir) |dir| try std.fs.path.join(allocator, &.{ dir, "whatwg_snapshot.bin" }) else null;
    defer if (snapshot) |path| allocator.free(path);
    const has_snapshot = if (snapshot) |path| blk: {
        host.cwd().access(host.io(), path, .{}) catch break :blk false;
        break :blk true;
    } else false;
    var process = try @import("browser").Process.init(.{ .snapshot_path = if (has_snapshot) snapshot else null });
    defer process.deinit();

    // Create BrowserAdapter for tests. Following Chromium's approach:
    // - Single V8 isolate per browser instance
    // - New V8 context per test (navigation)
    // Context isolation is handled by the browser, not the test runner
    var browser = try browser_adapter.BrowserAdapter.init(allocator, options.wpt_root, poisoning != null);
    defer browser.deinit();

    var progress = ProgressTracker.init(allocator, total, options.verbose);
    defer progress.deinit();

    // The journal is what lets a run survive a segfault: one record per test
    // file, written straight to the file descriptor as soon as the file is
    // done, so a supervisor can tell which test never reported. A supervised
    // child joins the ledger already in progress; anyone else starts a fresh
    // one, so a baseline comparison reads this run and not the last one too.
    const journal_path = try options.journalPath(allocator);
    defer if (journal_path) |p| allocator.free(p);
    var run_journal: ?journal.Journal = if (journal_path) |p|
        if (options.appendsToJournal())
            try journal.Journal.append(allocator, p)
        else
            try journal.Journal.create(allocator, p)
    else
        null;
    defer if (run_journal) |*j| j.deinit();
    if (run_journal) |*j| j.build = journal_build;

    // A supervised child beats once per run (stall_watchdog.Heartbeat) into the
    // file its supervisor names: a file is `globals x variants` runs, each
    // under its own ceiling, and the supervisor's watchdog counts the beats
    // with the journal, so a legal many-variant file is not taken for a hang.
    var heartbeat: stall_watchdog.Heartbeat = if (options.heartbeat_path) |p| stall_watchdog.Heartbeat.open(p) else .{};
    defer heartbeat.close();

    // Beside the journal, each finished file's results as JSON lines
    // (result_reporter.ResultStream): the report below is written only when
    // this process finishes, so a crash or a stall kill would lose every
    // result it held. Created and appended exactly as the journal is.
    const stream_path = try options.resultsStreamPath(allocator);
    defer if (stream_path) |p| allocator.free(p);
    var result_stream: ?result_reporter.ResultStream = if (stream_path) |p|
        if (options.appendsToJournal())
            try result_reporter.ResultStream.append(allocator, p)
        else
            try result_reporter.ResultStream.create(allocator, p)
    else
        null;
    defer if (result_stream) |*s| s.deinit();

    // A test file never runs twice at once against one server (file_lock.zig):
    // its lock is on the file under the WPT root, and its holders name
    // themselves in the host's temporary directory. Without either, runs go
    // unlocked, as they always did.
    const io = host.io();
    const wpt_root_dir: ?std.Io.Dir = host.cwd().openDir(io, options.wpt_root, .{}) catch null;
    defer if (wpt_root_dir) |d| d.close(io);
    const lock_notes: ?std.Io.Dir = openLockNotes(io);
    defer if (lock_notes) |d| d.close(io);

    // The files this process runs, one at a time: its worklist in order, or,
    // under a supervisor's shared queue, whatever it claims next. Either way
    // it stops before the next file once `--stop-file` exists.
    var claimer: ?work_queue.Claimer = if (options.queue_path) |q| try work_queue.Claimer.open(q, options.queue_runner, options.queue_spawn) else null;
    defer if (claimer) |*c| c.close();
    var source: work_queue.FileSource = .{
        .count = file_count,
        .base_index = discovery.base_index,
        .claimer = if (claimer) |*c| c else null,
        .stop_file = options.stop_file,
        .max_files = if (options.queue_path != null) options.files_per_runner else 0,
    };

    // Bug-finding per-file V8 handle-count delta gate (`handle_gate.zig`):
    // compiled out in production so the production runner has zero extra GCs
    // or `about:blank` navigations.
    // Every OK file is checked and counted (`handle_tally`), and the run
    // ends with the tally's summary line, which wpt_build_compare reconciles
    // with the run's OK files: a gate that did not run is a failure there,
    // never a silent pass.
    var handle_baseline: handle_gate.Baseline = handle_gate.Baseline.empty(allocator);
    defer handle_baseline.deinit();
    var handle_tally: handle_gate.Tally = .{};
    if (comptime !wpt_options.production) {
        // `--handle-baseline=<path>` must name a baseline that exists; with
        // none, the checkout's tools/wpt_handle_leaks_baseline.txt from the
        // run's directory, and when there is none either, every file is held
        // to 0 / 0 (the summary says so).
        const baseline_path = options.handle_baseline orelse handle_gate.default_baseline_path;
        var hdiag: handle_gate.ParseDiagnostic = .{};
        const loaded = if (options.handle_baseline != null)
            handle_gate.Baseline.load(allocator, baseline_path, &hdiag)
        else
            handle_gate.Baseline.loadOptional(allocator, baseline_path, &hdiag);
        handle_baseline = loaded catch |err| {
            print("warning(handle): could not load {s}:{d}: {s} ({})\n", .{
                baseline_path,
                hdiag.line,
                hdiag.reason,
                err,
            });
            return err;
        };
        if (handle_baseline.found) {
            handle_tally.baseline = baseline_path;
            handle_tally.baseline_entries = handle_baseline.entries.len;
        }
    }
    var handle_before: ?handle_gate.Snapshot = null;

    while (try source.next()) |file_offset| {
        const test_file = discovery.test_files.items[file_offset];
        if (comptime !wpt_options.production) {
            if (handle_before == null) {
                _ = browser.wpt_browser.settleForHandleGate(null);
                handle_before = readHandleSnapshot();
            }
        }
        var tally: FileTally = FileTally.start();
        tally.index = discovery.base_index + file_offset;
        deadline.mark(tally.index, test_file.path);
        if (attribution) |*a| a.enterFile(test_file.path);
        // This file's results are the report's entries from here on. They are
        // streamed BEFORE the journal record: a crash between the two then
        // leaves real results under a CRASH record the supervisor writes, never
        // a finished record whose results are missing.
        const file_first = report.results.items.len;

        // Load content once per test file (still needed for parsing metadata)
        const content = loadTestContent(allocator, options, test_file) catch |err| {
            // Create error result for load failure
            var error_result = try test_harness.TestResult.init(allocator, test_file.path);
            error_result.status = .@"error";
            error_result.message = try std.fmt.allocPrint(allocator, "Failed to load test file: {}", .{err});

            progress.recordResult(test_file.path, error_result);
            progress.printProgress(test_file.path);

            try report.addResult(error_result);
            error_result.deinit(allocator);

            tally.status = .@"error";
            if (result_stream) |*rs| try rs.writeResults(report.resultsSince(file_first));
            if (run_journal) |*j| try tally.record(j, test_file.path, currentAgent(browser), heapRungOf(browser));
            continue;
        };
        defer allocator.free(content);

        // Parse once per test file (to get metadata like globals and timeout)
        var parsed = test_parser.parseTestFile(allocator, test_file.path, content) catch |err| {
            // Create error result for parse failure
            var error_result = try test_harness.TestResult.init(allocator, test_file.path);
            error_result.status = .@"error";
            error_result.message = try std.fmt.allocPrint(allocator, "Failed to parse test file: {}", .{err});

            progress.recordResult(test_file.path, error_result);
            progress.printProgress(test_file.path);

            try report.addResult(error_result);
            error_result.deinit(allocator);

            tally.status = .@"error";
            if (result_stream) |*rs| try rs.writeResults(report.resultsSince(file_first));
            if (run_journal) |*j| try tally.record(j, test_file.path, currentAgent(browser), heapRungOf(browser));
            continue;
        };
        defer parsed.deinit();

        // Load expected results metadata for this test (XFAIL support)
        var expected_results = result_reporter.loadExpectedResults(allocator, options.wpt_root, test_file.path) catch null;
        defer if (expected_results) |*e| e.deinit();

        // Wait while another runner on this host runs this file - beating, so
        // neither watchdog takes the wait for a hang - then hold the file for
        // ALL of its runs, every global times every variant, to the end of
        // this file (its journal record, and the fresh Browser a TIMEOUT or
        // ERROR asks for). A lock taken per run was taken back within
        // microseconds of its release, so a waiter sat through every run of
        // the holder's file and gave up at ONE run's bound (file_lock.zig).
        // Give up once the other has held the file longer than all of its
        // runs last: then every run of this file is journalled as not run.
        var waiting: WaitingForFile = .{ .heartbeat = &heartbeat, .deadline = deadline, .index = tally.index, .path = test_file.path };
        const lock_bound_ms = file_lock.fileBound(parsed.metadata.runCount(), parsed.metadata.timeout.toMillis(), file_lock_margin_ms);
        var holder_buf: [128]u8 = undefined;
        var held_by: ?[]const u8 = null;
        const file_hold: ?file_lock.FileLock = if (wpt_root_dir) |root| file_lock.FileLock.acquire(io, root, test_file.path, .{
            .bound_ms = lock_bound_ms,
            .waiting = .{ .context = &waiting, .beat = WaitingForFile.beat },
            .notes = lock_notes,
        }) catch |err| switch (err) {
            error.HeldTooLong => refused: {
                held_by = file_lock.describeHolder(io, root, test_file.path, lock_notes, &holder_buf);
                break :refused null;
            },
            // The file cannot be opened or locked here: run it unlocked.
            else => null,
        } else null;
        defer if (file_hold) |held| held.release(io);
        if (file_hold) |held| if (held.waited_ms >= 100) {
            print("wpt_runner: {s}: waited {d} ms while another runner on this host ran it (file_lock.zig)\n", .{ test_file.path, held.waited_ms });
        };

        // Execute for each global context specified in metadata
        // For .any.js files, this might be [window, worker]
        // For .window.js files, this will be [window]
        // For .worker.js files, this will be [worker]
        for (parsed.metadata.globals.items) |global_context| {
            // Skip unimplemented contexts (sharedworker, serviceworker, shadowrealm, etc.)
            if (!global_context.isImplemented()) {
                continue;
            }

            // ...and once per variant within each of them. The two axes
            // multiply, and MANIFEST.json lists every combination as its own
            // test URL, so this loop is what makes the runner's numerator count
            // in the same unit as the scoreboard's denominator. A file with no
            // variants iterates exactly once, over a single empty string.
            for (parsed.metadata.variantsOrDefault()) |variant| {
                // Each run is progress, for both deadlines: the supervisor's
                // (the heartbeat) and this process's own (`deadline`).
                heartbeat.beat();
                deadline.mark(tally.index, test_file.path);
                if (attribution) |*a| a.enterFile(test_file.path);

                // How this run is named in the results. Owned rather than
                // borrowed: a run told apart by both axes at once has no static
                // string to point at.
                const context_name: ?[]const u8 = try test_parser.runLabel(
                    allocator,
                    global_context,
                    parsed.metadata.globals.items.len,
                    variant,
                );
                defer if (context_name) |n| allocator.free(n);

                // Another runner held this file for longer than all of its
                // runs last: none of them runs here.
                if (held_by) |holder| {
                    var error_result = try test_harness.TestResult.initWithContext(allocator, test_file.path, context_name);
                    error_result.status = .@"error";
                    error_result.message = try std.fmt.allocPrint(allocator, "Not run: another runner on this host held the file for over {d} s ({s}); a test file never runs twice at once against one server (file_lock.zig)", .{ lock_bound_ms / 1000, holder });
                    print("wpt_runner: {s}: {s}\n", .{ test_file.path, error_result.message.? });
                    if (expected_results) |*exp| {
                        progress.recordResultWithExpected(test_file.path, error_result, exp);
                    } else {
                        progress.recordResult(test_file.path, error_result);
                    }
                    progress.printProgressWithContext(test_file.path, context_name);
                    try report.addResult(error_result);
                    tally.add(error_result);
                    error_result.deinit(allocator);
                    continue;
                }

                // Execute test in this context
                const test_result = executeTestFileInContext(
                    allocator,
                    test_file,
                    browser,
                    global_context,
                    &parsed,
                    context_name,
                    variant,
                    server,
                    if (report.manifest) |m| m.isCrashtest(test_file.path) else false,
                ) catch |err| {
                    // Create error result with stack trace and context
                    var error_result = try test_harness.TestResult.initWithContext(allocator, test_file.path, context_name);
                    error_result.status = .@"error";

                    // Capture and print full stack trace for debugging
                    const trace = @errorReturnTrace();
                    if (trace) |t| {
                        std.debug.print("\n=== ERROR in test: {s} ({s}) ===\n", .{ test_file.path, global_context.toString() });
                        std.debug.print("Error: {}\n", .{err});
                        // 0.16 split the two StackTrace types: @errorReturnTrace()
                        // yields std.builtin.StackTrace {index, instruction_addresses}
                        // while dumpStackTrace now takes *const std.debug.StackTrace
                        // {return_addresses, skipped}. Convert rather than cast - the
                        // valid entries are instruction_addresses[0..index], and index
                        // exceeding the buffer means the trace wrapped.
                        const valid = @min(t.index, t.instruction_addresses.len);
                        const dbg_trace: std.debug.StackTrace = .{
                            .return_addresses = t.instruction_addresses[0..valid],
                            .skipped = @fromBackingInt(@intCast(t.index - valid)),
                        };
                        std.debug.dumpStackTrace(&dbg_trace);
                        std.debug.print("=== END ERROR ===\n\n", .{});
                    } else {
                        std.debug.print("\n=== ERROR in test: {s} ({s}) ===\n", .{ test_file.path, global_context.toString() });
                        std.debug.print("Error: {} (no stack trace available)\n", .{err});
                        std.debug.print("=== END ERROR ===\n\n", .{});
                    }

                    error_result.message = try std.fmt.allocPrint(allocator, "Execution error in {s} context: {}", .{ global_context.toString(), err });

                    // Record with expected status so expected-fail tests don't increment error count
                    if (expected_results) |*exp| {
                        progress.recordResultWithExpected(test_file.path, error_result, exp);
                    } else {
                        progress.recordResult(test_file.path, error_result);
                    }
                    progress.printProgressWithContext(test_file.path, context_name);

                    try report.addResult(error_result);
                    tally.add(error_result);
                    error_result.deinit(allocator);
                    continue;
                };

                // Record result with expected status metadata for proper counting
                if (expected_results) |*exp| {
                    progress.recordResultWithExpected(test_file.path, test_result, exp);
                } else {
                    progress.recordResult(test_file.path, test_result);
                }
                progress.printProgressWithContext(test_file.path, context_name);

                // Add result with expected status metadata (for XFAIL tracking)
                if (expected_results) |*exp| {
                    try report.addResultWithExpected(test_result, exp);
                } else {
                    try report.addResult(test_result);
                }

                tally.add(test_result);

                // Clean up the test result (addResult copies the data)
                var mutable_result = test_result;
                mutable_result.deinit(allocator);
            }
        }

        // Every run of this file reported - every global, times every variant -
        // so the file is done. Journal it before starting the next one:
        // anything after this point that kills the process must not be blamed
        // on this test.
        if (result_stream) |*rs| try rs.writeResults(report.resultsSince(file_first));
        if (run_journal) |*j| try tally.record(j, test_file.path, currentAgent(browser), heapRungOf(browser));

        // Bug-finding V8 handle-count delta check: close the file's page,
        // force GC, and compare against the clean `about:blank` baseline
        // captured before the file ran. Skip on TIMEOUT/ERROR since the
        // Browser is discarded below anyway.
        const will_restart = tally.status.restartsBrowser(browser.leftovers());
        if (comptime !wpt_options.production) {
            if (tally.status == .ok) {
                const settle = browser.wpt_browser.settleForHandleGate(if (handle_before) |b| b.live_agents else null);
                if (!settle.settled) {
                    var unsettled_buf: [1024]u8 = undefined;
                    var unsettled: std.Io.Writer = .fixed(&unsettled_buf);
                    handle_gate.writeUnsettled(&unsettled, test_file.path, settle.pending_work, settle.extra_agents, settle.rounds, settle.kept_pages) catch {};
                    print("{s}\n", .{unsettled.buffered()});
                }
                // One line per OK file, written as it ends: a runner process
                // that dies later keeps every check it made (handle_gate.zig).
                const after = readHandleSnapshot();
                var line_buf: [1024]u8 = undefined;
                var line: std.Io.Writer = .fixed(&line_buf);
                if (after != null and handle_before != null) {
                    const check = handle_baseline.check(test_file.path, handle_before.?, after.?);
                    handle_tally.record(check);
                    if (check.leaked) {
                        handle_gate.writeDiagnostic(&line, test_file.path, check, settle.kept_pages) catch {};
                        print("warning(handle): {s}\n", .{line.buffered()});
                    } else {
                        handle_gate.writeChecked(&line, test_file.path) catch {};
                        print("{s}\n", .{line.buffered()});
                    }
                } else {
                    handle_tally.unread += 1;
                    handle_gate.writeUnread(&line, test_file.path) catch {};
                    print("{s}\n", .{line.buffered()});
                }
                if (after) |a| handle_before = a;
            }
        }

        // A file that timed out or errored may have left state behind that
        // the next file would run into - a service worker whose install never
        // settles holds its scope's job queue for the Browser's life. Do what
        // wptrunner does after an unexpected result (it restarts the browser;
        // Crane keeps no expectations, so every TIMEOUT and every ERROR is
        // unexpected): end this Browser and start the next file with a fresh
        // one. The same after a file that left a service worker registration
        // behind, whatever its status (journal.Status.restartsBrowser).
        if (will_restart) {
            browser.deinit();
            browser = try browser_adapter.BrowserAdapter.init(allocator, options.wpt_root, poisoning != null);
            handle_before = null;
        }
    }
    if (comptime !wpt_options.production) {
        var summary_buf: [std.Io.Dir.max_path_bytes + 256]u8 = undefined;
        var summary: std.Io.Writer = .fixed(&summary_buf);
        handle_tally.writeSummary(&summary) catch {};
        print("{s}\n", .{summary.buffered()});
    }
    if (source.end) |end| switch (end) {
        .done => {},
        .stop_file => print("wpt_runner: {s} exists: stopping before the next file\n", .{options.stop_file.?}),
        .limit => print("wpt_runner: ran {d} files, this child's limit (--files-per-runner); its runner starts a fresh one\n", .{source.taken}),
        .orphaned => print("wpt_runner: the supervisor is gone; claiming nothing more\n", .{}),
    };

    // Every file has finished; what follows is the report and the teardown,
    // which the deadline keeps bounding under a label of its own.
    deadline.mark(discovery.base_index + file_count, "(teardown after the last file)");
    if (attribution) |*a| a.enterFile("(teardown after the last file)");

    // Generate output path
    const output_path = try options.reportPath(allocator);
    defer allocator.free(output_path);

    // Write the report NOW, before this function's deferred `browser.deinit()`
    // runs. Browser teardown sweeps every DOM registry and can crash on its own
    // - custom-elements/connected-callbacks.html died in that sweep after all
    // its tests had run - and `run()` only writes the report after we return,
    // so a teardown crash used to erase a finished run and leave "NO REPORT"
    // in its place. `finish()` just stamps time_end and `run()`'s later write
    // overwrites this file with the same results, so writing twice is safe.
    report.finish();
    report.writeToFile(output_path) catch |err| {
        print("warning: could not write early report to {s}: {}\n", .{ output_path, err });
    };

    progress.printSummary(output_path);
}

/// What the in-process deadline (`stall_watchdog.SelfWatchdog`) does when it
/// fires: record the file as TIMEOUT in the run's journal, if it keeps one -
/// what the supervisor records for a child it kills - then end the run.
///
/// It runs on the watchdog thread while the test thread is stuck, possibly
/// inside the run's allocator (a traced DebugAllocator holds its mutex for the
/// whole of an allocation), so it takes no lock and allocates nothing: the
/// record is formatted into a stack buffer and appended with open/write.
const SelfStall = struct {
    /// Files in the run: a mark at or past this index is the teardown, which
    /// is no file's TIMEOUT.
    files: usize,
    journal_buf: [std.Io.Dir.max_path_bytes + 1]u8 = undefined,
    journal_len: usize = 0,

    fn setJournal(self: *SelfStall, path: []const u8) void {
        if (path.len >= self.journal_buf.len) return;
        @memcpy(self.journal_buf[0..path.len], path);
        self.journal_buf[path.len] = 0;
        self.journal_len = path.len;
    }

    fn action(w: *stall_watchdog.SelfWatchdog) void {
        const self: *SelfStall = @ptrCast(@alignCast(w.context.?));
        if (self.journal_len > 0 and w.currentIndex() < self.files) self.recordTimeout(w);
        stall_watchdog.endRun(w);
    }

    fn recordTimeout(self: *SelfStall, w: *stall_watchdog.SelfWatchdog) void {
        var message_buf: [128]u8 = undefined;
        const message = std.fmt.bufPrint(&message_buf, "runner ended a run that made no progress for {d}ms", .{w.stall_limit_ms}) catch return;
        var line_buf: [2048]u8 = undefined;
        var line: std.Io.Writer = .fixed(&line_buf);
        journal.writeRecord(&line, .{
            .index = w.currentIndex(),
            .path = w.currentLabel(),
            .status = .timeout,
            .message = message,
            .build = journal_build,
        }) catch return;
        const path: [*:0]const u8 = @ptrCast(self.journal_buf[0..self.journal_len :0].ptr);
        const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .APPEND = true, .CREAT = true }, @as(c_uint, 0o644));
        if (fd < 0) return;
        defer _ = std.c.close(fd);
        stall_watchdog.writeAllFd(fd, line.buffered());
    }
};

/// Per-file totals accumulated across the runs a test file fans out into - one
/// per implemented global, times one per declared variant.
///
/// The journal records one line per *file*, not per run. Neither a global nor a
/// variant is a resumable unit: a supervisor can only restart at a file
/// boundary, so a half-finished file has to look unfinished, which means no
/// record until every run of it has reported.
const FileTally = struct {
    index: usize,
    status: journal.Status = .ok,
    passed: usize = 0,
    failed: usize = 0,
    timed_out: usize = 0,
    notrun: usize = 0,
    duration_ms: u64 = 0,
    nav_ms: u64 = 0,
    load_ms: u64 = 0,
    /// How many (global, variant) pairs reported into this tally.
    runs: usize = 0,
    /// True if any run of this file executed in crashtest mode.
    crashtest: bool = false,
    /// The harness's message for the run that set the file's status - why it
    /// is an ERROR or TIMEOUT, in the journal where triage can group by it.
    message: journal.MessageSlot = .{},
    /// Wall clock across everything this file cost, started at the top of the
    /// loop so loading and parsing are inside it. `duration_ms` cannot serve
    /// this purpose: it only covers the wait for `__wpt_complete`, and a page
    /// whose subtests are synchronous has already run them all before that wait
    /// begins - so the most expensive files in the corpus score near zero on it.
    timer: ?clock.Timer = null,

    /// Phase 5 agent-ownership counters as they stood BEFORE this file ran.
    ///
    /// The instrument's counters are process-global and monotonic, so the number
    /// belonging to one file is a delta. Snapshotting here rather than resetting
    /// keeps the running total intact for `printSummary`, which reports the whole
    /// process - both readings come from the same source and cannot disagree.
    ownership_checks_at_start: usize = 0,
    ownership_violations_at_start: usize = 0,

    fn start() FileTally {
        const ownership = readOwnership() orelse Ownership{};
        return .{
            .index = 0,
            .timer = clock.Timer.start(),
            .ownership_checks_at_start = ownership.checks,
            .ownership_violations_at_start = ownership.violations,
        };
    }

    fn wallMs(self: *const FileTally) u64 {
        var t = self.timer orelse return 0;
        return t.read() / std.time.ns_per_ms;
    }

    fn add(self: *FileTally, result: test_harness.TestResult) void {
        self.runs += 1;
        if (result.crashtest) self.crashtest = true;
        self.duration_ms += result.duration_ms;
        self.nav_ms += result.nav_ms;
        self.load_ms += result.load_ms;

        // Worst status across runs wins - a file that errored in one global or
        // one variant has not passed, however well it did in the others.
        const status: journal.Status = switch (result.status) {
            .ok => .ok,
            .timeout => .timeout,
            else => .@"error",
        };
        if (status != .ok) {
            if (result.message) |msg| {
                if (status.severity() > self.status.severity()) self.message.set(msg) else self.message.setIfEmpty(msg);
            }
        }
        if (status.severity() > self.status.severity()) self.status = status;

        for (result.subtests.items) |sub| {
            switch (sub.status) {
                .pass => self.passed += 1,
                .fail, .precondition_failed => self.failed += 1,
                .timeout => self.timed_out += 1,
                .notrun => self.notrun += 1,
            }
        }
    }

    /// Journal this file. `agent`: the page's, whose heap the record reports;
    /// `heap_rung`: its Browser's heap reservation (`heapRungOf`).
    fn record(self: *const FileTally, j: *journal.Journal, path: []const u8, agent: ?*engine.Agent, heap_rung: journal.HeapRung) !void {
        const heap = readHeap(agent);
        const ownership = readOwnership() orelse Ownership{};
        try j.record(.{
            .index = self.index,
            .path = path,
            .status = self.status,
            .passed = self.passed,
            .failed = self.failed,
            .timed_out = self.timed_out,
            .notrun = self.notrun,
            .duration_ms = self.duration_ms,
            .nav_ms = self.nav_ms,
            .load_ms = self.load_ms,
            .wall_ms = self.wallMs(),
            .ownership_checks = ownership.checks -| self.ownership_checks_at_start,
            .ownership_violations = ownership.violations -| self.ownership_violations_at_start,
            .heap_used_kb = heap.used_kb,
            .native_contexts = heap.native_contexts,
            .message = self.message.get(),
            .crashtest = self.crashtest,
            .heap_rung = heap_rung,
        });
    }
};

const HeapReading = struct { used_kb: u64 = 0, native_contexts: u64 = 0 };

/// The agent's used heap, in KiB, and the realms alive in it, as the engine
/// reports them (engine.heapStatistics); zeros with no agent, or an engine
/// without heap statistics. See `journal.Record.heap_used_kb` and
/// `native_contexts` for how to read them.
///
/// `CRANE_HEAP_GC=1` runs a full collection first, so the reading is what is
/// actually retained rather than retained-plus-garbage - the difference
/// between a leak and a collector that has not run yet. It costs a full GC per
/// file, so it is for diagnosis, not sweeps.
fn readHeap(agent_or_null: ?*engine.Agent) HeapReading {
    const agent = agent_or_null orelse return .{};
    if (heapGcRequested()) engine.requestGarbageCollection(agent);
    // `CRANE_HEAP_SNAPSHOT=<path>` writes a heap snapshot there after each
    // file, overwriting the last: what the final file left alive. (V8's is a
    // DevTools snapshot: a leaked handle shows as a path from "(Global
    // handles)" to its target.)
    if (engine.capabilities.heap_snapshots != .unsupported) {
        if (std.c.getenv("CRANE_HEAP_SNAPSHOT")) |path| _ = engine.writeHeapSnapshot(agent, std.mem.span(path));
    }
    if (engine.capabilities.heap_statistics == .unsupported) return .{};
    const statistics = engine.heapStatistics(agent);
    return .{ .used_kb = statistics.used / 1024, .native_contexts = statistics.realm_count };
}

/// Phase 5's agent-ownership counters, process-wide and monotonic.
const Ownership = struct { checks: usize = 0, violations: usize = 0 };

/// The ownership counters the engine adapter reports among its diagnostic
/// counters, or null when it reports neither - "not measured", which is not
/// the same as clean.
fn readOwnership() ?Ownership {
    if (engine.capabilities.diagnostic_counters == .unsupported) return null;
    // A handful of counters: no allocation worth a real allocator.
    var buffer: [1024]u8 = undefined;
    var fixed = std.heap.FixedBufferAllocator.init(&buffer);
    const counters = engine.diagnosticCounters(fixed.allocator()) catch return null;
    var checks: ?usize = null;
    var violations: ?usize = null;
    for (counters) |counter| {
        if (std.mem.eql(u8, counter.name, "ownership_checks")) checks = @intCast(counter.value);
        if (std.mem.eql(u8, counter.name, "ownership_violations")) violations = @intCast(counter.value);
    }
    return .{ .checks = checks orelse return null, .violations = violations orelse return null };
}

fn readHandleSnapshot() ?handle_gate.Snapshot {
    if (engine.capabilities.diagnostic_counters == .unsupported) return null;
    var buffer: [4096]u8 = undefined;
    var fixed = std.heap.FixedBufferAllocator.init(&buffer);
    const counters = engine.diagnosticCounters(fixed.allocator()) catch return null;
    return handle_gate.extractSnapshot(counters);
}

/// The agent the current page's realm lives in - the page's Window's - read
/// from the browser without touching the engine; null before the first page.
fn currentAgent(browser: *browser_adapter.BrowserAdapter) ?*engine.Agent {
    const page = browser.wpt_browser.browser.current_context orelse return null;
    const window = page.window_instance orelse return null;
    return window.ctx.agent;
}

/// The heap rung of the Browser that ran the file, as its journal record
/// names it (journal.Record.heap_rung): the bug-finding gate fails a run
/// whose records name a rung below full, or none (build_compare.zig
/// `HeapRungs`; audit report-B H1) - a reading of the Browser itself, in
/// either build, not a log line.
fn heapRungOf(browser: *browser_adapter.BrowserAdapter) journal.HeapRung {
    const Rung = @import("runtime").BrowserScope.Heap.Rung;
    // Every rung the heap can have has its name in the journal.
    comptime for (std.enums.values(Rung)) |r| {
        if (journal.HeapRung.fromString(@tagName(r)) == null) @compileError("journal.HeapRung has no " ++ @tagName(r) ++ ": the journal could not name a Browser's rung");
    };
    const rung = browser.wpt_browser.browser.heapRung() orelse return .none;
    return switch (rung) {
        inline else => |r| @field(journal.HeapRung, @tagName(r)),
    };
}

fn heapGcRequested() bool {
    const value = std.c.getenv("CRANE_HEAP_GC") orelse return false;
    return value[0] != 0 and value[0] != '0';
}

/// Execute a single test file in a specific context and variant using the shared
/// BrowserAdapter.
///
/// This function is called once per (context, variant) pair for each test file -
/// e.g. window and worker, times each `<meta name="variant">` the file declares.
/// File content and parsed metadata are passed in to avoid re-loading/re-parsing.
/// context_name is the string to include in results (null when the file runs
/// only once and there is nothing to tell apart); `variant` goes into the URL,
/// not into `test_path`, which stays the bare source path everything else keys
/// off.
/// How long past each run's ceiling (config.Timeout) another runner may hold
/// a file before the waiter gives up (file_lock.fileBound, once per run of
/// the file): the holder's run, its script-deadline slack, its harness
/// report and its page's teardown, under load.
const file_lock_margin_ms: u64 = 30_000;

/// What a run does while it waits for another runner to finish its file: a
/// heartbeat and a deadline mark every second, so neither the supervisor's
/// watchdog nor this process's takes the wait for a hang.
const WaitingForFile = struct {
    heartbeat: *const stall_watchdog.Heartbeat,
    deadline: *stall_watchdog.SelfWatchdog,
    index: usize,
    path: []const u8,
    beats: u64 = 0,

    fn beat(context: ?*anyopaque, waited_ms: u64) void {
        const self: *WaitingForFile = @ptrCast(@alignCast(context.?));
        if (waited_ms / 1000 < self.beats) return;
        self.beats += 1;
        self.heartbeat.beat();
        self.deadline.mark(self.index, self.path);
    }
};

/// The host's directory for file_lock's holder notes, made if missing; null
/// when it cannot be (the lock works without notes).
fn openLockNotes(io: std.Io) ?std.Io.Dir {
    const path = "/tmp/crane-wpt-file-locks";
    host.cwd().createDirPath(io, path) catch return null;
    return host.cwd().openDir(io, path, .{}) catch null;
}

fn executeTestFileInContext(
    allocator: std.mem.Allocator,
    test_file: TestFile,
    browser: *browser_adapter.BrowserAdapter,
    context: test_parser.GlobalType,
    parsed: *test_parser.ParsedTest,
    context_name: ?[]const u8,
    variant: []const u8,
    server: *wpt_server.WptServer,
    crashtest: bool,
) !test_harness.TestResult {
    // A WPT crashtest (MANIFEST.json items.crashtest) runs as wptrunner's
    // crashtest executor runs it: load, then test-wait (wpt_browser.zig
    // `runCrashtest`); it passes when nothing crashed.
    if (crashtest and (test_file.file_type == .html or test_file.file_type == .xml)) {
        const test_url = try server.buildTestUrl(allocator, test_file.path, .window, variant);
        defer allocator.free(test_url);
        var result = try browser.runCrashtest(test_url, test_file.path, parsed.metadata.timeout);
        if (context_name) |ctx| result.context = try allocator.dupe(u8, ctx);
        return result;
    }

    // For documents, fetch from HTTP and let the response's MIME type select
    // HTML or XML parsing (HTML §7.5.2/§7.5.3). The suffix is not a MIME override.
    // This enables proper resource loading via wpt serve (URL rewrites, headers, etc.)
    if (test_file.file_type == .html or test_file.file_type == .xml) {
        // Build HTTP URL for this test
        const test_url = try server.buildTestUrl(allocator, test_file.path, .window, variant);
        defer allocator.free(test_url);

        // Fetch and run from HTTP URL
        // The wpt serve handles proper resource serving (testharness.js, etc.)
        var result = try browser.runTestFromUrl(test_url, test_file.path, parsed.metadata.timeout, .window);

        // HTML tests have a single global, so context_name is set only when the
        // file declares variants - the label is then the variant alone.
        if (context_name) |ctx| {
            result.context = try allocator.dupe(u8, ctx);
        }
        return result;
    }

    // For JS files (.any.js, .window.js, .worker.js), fetch from HTTP server
    // The wpt serve generates proper HTML wrappers (e.g., test.any.html) that:
    // 1. Include testharness.js and testharnessreport.js
    // 2. Handle META: script directives automatically
    // 3. Apply URL rewrites (WebIDLParser.js -> webidl2.js, etc.)
    // This is the correct browser-like behavior
    const test_url = try server.buildTestUrl(allocator, test_file.path, context, variant);
    defer allocator.free(test_url);

    // Fetch and run from HTTP URL
    var result = try browser.runTestFromUrl(test_url, test_file.path, parsed.metadata.timeout, context);

    // Set the label for tests that run more than once
    if (context_name) |ctx| {
        result.context = try allocator.dupe(u8, ctx);
    }

    return result;
}

/// Load test file content from disk
fn loadTestContent(allocator: std.mem.Allocator, options: Options, test_file: TestFile) ![]u8 {
    const full_path = try std.fs.path.join(allocator, &.{ options.wpt_root, test_file.path });
    defer allocator.free(full_path);

    return try host.cwd().readFileAlloc(host.io(), full_path, allocator, .limited(10 * 1024 * 1024));
}

/// Buffer behind `print`. Sized to hold a heavy test file's worth of subtest
/// lines - `encoding/legacy-mb-korean/euckr-encode-href-errors-han.html` alone
/// emits about 11,000 - so a whole file usually drains in a handful of writes
/// rather than one per line. See output.zig for the measurements.
var stderr_buffer: [256 * 1024]u8 = undefined;
var stderr_writer: std.Io.File.Writer = undefined;
var stderr_sink: output.Sink = undefined;

/// One-shot initialisation of `stderr_sink`.
///
/// Zig 0.16 removed `std.once`, so this open-codes the same contract: the
/// winner of the compare-and-swap runs `initStderrSink`, and every other caller
/// blocks until it is `done` rather than reading a half-built sink. A plain
/// bool would not do - `print` is reached from V8's worker threads as well as
/// the runner's main loop. `std.Io.Mutex` would not do either, because this can
/// run before the process `Io` is up.
const OnceState = enum(u8) { uninitialized, initializing, done };
var stderr_state: std.atomic.Value(OnceState) = .init(.uninitialized);

fn initStderrSink() void {
    stderr_writer = output.logWriter(std.Io.File.stderr(), host.io(), &stderr_buffer);
    stderr_sink = .{ .w = &stderr_writer.interface };
}

fn sink() *output.Sink {
    if (stderr_state.load(.acquire) != .done) {
        if (stderr_state.cmpxchgStrong(.uninitialized, .initializing, .acq_rel, .acquire) == null) {
            initStderrSink();
            stderr_state.store(.done, .release);
        } else {
            while (stderr_state.load(.acquire) != .done) std.atomic.spinLoopHint();
        }
    }
    return &stderr_sink;
}

/// Output helper. Buffered, so a subtest line costs a memcpy rather than a
/// syscall; `flushOutput` marks the points where that buffer has to reach the
/// terminal - after each test file, and before anything that could end the
/// process. Diagnostics that must survive a crash belong in journal.zig, which
/// writes straight through for exactly that reason.
fn print(comptime fmt: []const u8, args: anytype) void {
    sink().print(fmt, args);
}

/// Pushes buffered output to stderr.
fn flushOutput() void {
    sink().flush();
}

/// Main entry point.
///
/// A regression has to make the process exit nonzero - that is the whole point
/// of a baseline, and it is what lets a CI job go red. Returning an error from
/// main would do it too, but it would print a stack trace, and a run that
/// correctly detected a regression is not a crash.
pub fn main(init: std.process.Init) !void {
    // The main thread's alternate signal stack, for the life of the process
    // (platform 6.4): std_options sets std's own off.
    _ = @import("platform").attachSignalStack();
    // First, before any thread exists - the server's, the supervisor's, a
    // Browser's: the engine's per-process state that only threads created
    // after it inherit (V8's thread isolation key on x86-64 Linux;
    // docs/engine-protocol.md 4.1).
    engine.initializeBeforeThreadCreation();
    // Adopt the Io std.start already built rather than letting host.io() build a
    // second one. A self-built Io.Threaded starts with an EMPTY environment, so
    // every std.process.spawn through it - notably `wpt serve` - would run with no
    // PATH at all. See src/platform/host.zig.
    host.adopt(init.io);

    // Neither path out of here runs deferred code: std.process.exit does not,
    // and an error return prints a trace and exits. So the flush is explicit on
    // both, or the tail of a run - including its summary - is lost.
    const code = run(init) catch |err| {
        flushOutput();
        return err;
    };
    flushOutput();
    if (code != 0) std.process.exit(code);
}

/// The runner's allocator, chosen at startup: `runner_allocator.Fast`, or
/// `runner_allocator.Traced` under `CRANE_LEAK_TRACES=1`. Both are pinned there
/// so that double-free and leak detection, and the traces, are the same in a
/// ReleaseSafe runner (the default) and a Debug one (`-Dwpt-runner-optimize=Debug`).
///
/// `init.gpa` is a `DebugAllocator(.{})`, whose Debug-mode default is
/// `stack_trace_frames = 6`: every allocation AND every free captures a
/// six-frame trace, and a two-subtest page took 37 SECONDS to exit
/// (docs/lessons/debugging-a-two-subtest-page-took-37-seconds-to-exit-and.md).
var gpa_fast: runner_allocator.Fast = .{};
var gpa_traced: runner_allocator.Traced = .{};
/// Per-file leak attribution (`runner_allocator.Attributing`), in front of
/// gpa_fast or gpa_traced under `CRANE_LEAK_FILES=1` (off by default: it
/// costs about 18% of a run's time): at the run's end it
/// prints, for each file, the allocations made while it ran that are still
/// live - the ones the DebugAllocator then reports as `leaked:`. Beside the
/// two allocators it fronts, and for the same reason: it is this process's
/// allocator, and the log function reaches it to name the file a double free
/// was reported in.
var attribution: ?runner_allocator.Attributing = null;
/// `runner_allocator.Poisoning` in front of gpa_fast or gpa_traced: every
/// small block overwritten as it is freed, so a read after a free faults
/// instead of finding the old bytes (on unless `CRANE_POISON_FREES=0`; never
/// on the release runner, whose libc malloc it would only slow; lane crashes8).
var poisoning: ?runner_allocator.Poisoning = null;

fn run(init: std.process.Init) !u8 {
    // 0.16 removed std.process.argsAlloc - arguments are no longer process-global.
    // std.process.Init carries them and a process-lifetime arena. Its gpa is not
    // used: see `gpa_fast` above for why the runner owns its allocator.
    //
    // The PRODUCTION run (wpt_runner) allocates exactly as Crane's own
    // browser does: libc's malloc, what tools/repl.zig passes to Browser.init
    // and src/lib_exports.zig's createBrowser gives a host - with no
    // poisoning, no leak or double-free detection and none of the diagnostic
    // switches below, which exist only in the BUG-FINDING run (the user,
    // 2026-11-09: "the exact same configuration and memory setup that Crane
    // would have running in a production environment. We should never
    // special case something"). Thread-safe for the worker and
    // service-worker threads.
    const production = comptime wpt_options.production;
    comptime std.debug.assert(production == wpt_options.production_allocator);
    const environ = init.minimal.environ;
    const want_traces = !production and runner_allocator.wantsTraces(environ.getPosix("CRANE_LEAK_TRACES"));
    if (!production) {
        // `CRANE_REFCOUNT_CHECK=1`: every DOM mutation checks the reference
        // counts' invariants (src/dom/refcount.zig, shadow mode), as unit tests
        // always do; a violation is an error line in the output
        // ("refcount: ..."). Changes no behaviour.
        if (runner_allocator.wantsTraces(environ.getPosix("CRANE_REFCOUNT_CHECK"))) @import("dom").refcount.enableTreeChecks();
        // `CRANE_REFCOUNT_AUDIT=1`: refcount step 6's zombie audit - trees the
        // counts call garbage are marked zombie at their agent's next teardown
        // slice, and later reads of them reported (src/dom/refcount_audit.zig).
        // Frees nothing differently.
        if (runner_allocator.wantsTraces(environ.getPosix("CRANE_REFCOUNT_AUDIT"))) @import("dom").refcount_audit.enable();
    }
    const debug_allocator = if (want_traces) gpa_traced.allocator() else gpa_fast.allocator();
    if (!production and runner_allocator.wantsPoison(environ.getPosix("CRANE_POISON_FREES"))) poisoning = .{ .child = debug_allocator };
    const tracked = if (production) std.heap.c_allocator else if (poisoning) |*p| p.allocator() else debug_allocator;
    if (!production and runner_allocator.wantsAttribution(environ.getPosix("CRANE_LEAK_FILES"))) attribution = runner_allocator.Attributing.init(tracked);
    const allocator = if (attribution) |*a| a.allocator() else tracked;
    defer {
        // What is still live now is what the DebugAllocator reports below,
        // so its file names come first.
        if (attribution) |*a| {
            printLeaksByFile(a);
            a.deinit();
        }
        // Leak detection still runs; only the traces are gone in the fast case.
        // The production run's allocator has none to run.
        if (production) {} else if (want_traces) {
            _ = gpa_traced.deinit();
        } else {
            _ = gpa_fast.deinit();
        }
    }

    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var diag: options_mod.Diagnostic = .{};
    var options = options_mod.parseArgsDiagnosed(allocator, args[1..], &diag) catch |err| switch (err) {
        error.UnknownOption => {
            print("{s}: unknown option {s}\n", .{ runner_build.binaryName(), diag.unknown_option });
            return 2;
        },
        error.VerifyWithoutRepeat => {
            print("{s}: --verify needs --repeat=N: it checks that the N runs agree\n", .{runner_build.binaryName()});
            return 2;
        },
        else => return err,
    };
    defer options.deinit();

    // The bug-finding run's children start with libc's poison-on-free on
    // (runner_allocator.addLibcScribble); the production run's with this
    // process's environment, unchanged.
    var child_environ: ?std.process.Environ.Map = null;
    defer if (child_environ) |*env| env.deinit();
    if (!production) {
        child_environ = try init.environ_map.clone(allocator);
        try runner_allocator.addLibcScribble(&child_environ.?, builtin.os.tag);
        options.child_environ = &child_environ.?;
    }

    // What a sweep script asks before it relies on the shared queue: a frozen
    // runner from before it rejects the option (exit 2) and is run the old way.
    if (options.capabilities) {
        print("wpt_runner capabilities: {s}\n", .{capabilities});
        return 0;
    }

    // Which build produced this run, once per run (not per supervised child).
    // The production run is the release console's build; the bug-finding
    // run's root is ReleaseSafe by default and Debug on request
    // (`-Dwpt-runner-optimize=Debug`), timeouts differ between the two, and a
    // log must say which one it came from. The root's mode is the LLVM
    // pipeline; Crane's modules keep their own `builtin.mode`
    // (tests/wpt_runner/build_mode.zig).
    if (!options.isChild() or options.wantsSupervisor()) {
        print("{s}: {s} build (Crane modules {s}, C libraries {s})\n", .{
            runner_build.binaryName(),
            build_mode.displayName(builtin.mode),
            build_mode.displayName(wpt_options.crane_modules_mode),
            build_mode.displayName(wpt_options.c_libraries_mode),
        });
        switch (runner_build) {
            .production => print("{s}: the PRODUCTION run - Crane's production configuration, the release console's ({s}; the console's platform graph): published and timed\n", .{ runner_build.binaryName(), wpt_options.modes }),
            .bug_finding => {
                print("{s}: the BUG-FINDING run ({s}; the console's platform graph, poison-on-free{s}): never published or timed\n", .{
                    runner_build.binaryName(),
                    wpt_options.modes,
                    if (poisoning != null) "" else " OFF (CRANE_POISON_FREES=0)",
                });
                if (runner_allocator.tracesNote(builtin.mode, want_traces)) |note| print("{s}: {s}\n", .{ runner_build.binaryName(), note });
            },
        }
    }

    if (options.allocator_self_check and production) {
        print("allocator self-check ({s}): the production run allocates as Crane's own browser does (libc's malloc) and detects nothing - run the self-check on wpt_runner_bug_finding\n", .{build_mode.displayName(builtin.mode)});
        return 1;
    }
    if (options.allocator_self_check) {
        const check = runner_allocator.selfCheck();
        print("allocator self-check ({s}): double free {s}, leak {s}, leak {s}\n", .{
            build_mode.displayName(builtin.mode),
            if (check.double_free_reported) "reported" else "NOT REPORTED",
            if (check.leak_reported) "reported" else "NOT REPORTED",
            if (check.leak_attributed) "attributed to its file" else "NOT ATTRIBUTED",
        });
        return if (check.passed()) 0 else 1;
    }

    // Set verbose mode for log filtering
    verbose_mode = options.verbose;

    // Check WPT submodule exists
    const harness_path = try std.fs.path.join(allocator, &.{ options.wpt_root, "resources", "testharness.js" });
    defer allocator.free(harness_path);

    host.cwd().access(host.io(), harness_path, .{}) catch {
        print("Error: WPT submodule not found.\n", .{});
        print("Please initialize the submodule with:\n", .{});
        print("  git submodule update --init tests/wpt\n", .{});
        return error.WptNotFound;
    };

    // Discover tests
    print("Discovering tests...\n", .{});
    var discovery = try discoverTests(allocator, options);
    defer discovery.deinit();

    print("Found {d} test files in {d} directories\n", .{ discovery.test_files.items.len, discovery.directories_scanned });

    if (discovery.total_manifest_urls > 0) {
        const pct = 100.0 * @as(f64, @floatFromInt(discovery.total_in_scope_urls)) /
            @as(f64, @floatFromInt(discovery.total_manifest_urls));
        const url_kind: []const u8 = if (options.crashtests_only and !options.include_crashtests)
            "crashtests"
        else if (options.include_crashtests)
            "test URLs"
        else
            "testharness URLs";
        print("Scope: {d} of {d} {s} ({d:.1}%), across {d} source files\n", .{
            discovery.total_in_scope_urls,
            discovery.total_manifest_urls,
            url_kind,
            pct,
            discovery.test_files.items.len,
        });
        if (discovery.missing_sources > 0) {
            print("  ({d} manifest sources absent from this checkout)\n", .{discovery.missing_sources});
        }
    }

    if (discovery.test_files.items.len == 0) {
        print("No tests found. Check your filter paths.\n", .{});
        if (discovery.skipped.items.len > 0) {
            print("Skipped {d} items.\n", .{discovery.skipped.items.len});
        }
        return 0;
    }

    // Print breakdown by type
    print("\nBy file type:\n", .{});
    var type_iter = discovery.by_type.iterator();
    while (type_iter.next()) |entry| {
        const type_name = switch (entry.key_ptr.*) {
            .html => ".html",
            .xml => ".xhtml/.xht/.svg/.xml",
            .any_js => ".any.js",
            .window_js => ".window.js",
            .worker_js => ".worker.js",
            .unknown => "unknown",
        };
        print("  {s}: {d}\n", .{ type_name, entry.value_ptr.* });
    }

    // Print breakdown by category
    print("\nBy category:\n", .{});
    var cat_iter = discovery.by_category.iterator();
    while (cat_iter.next()) |entry| {
        print("  {s}/: {d}\n", .{ entry.key_ptr.*, entry.value_ptr.* });
    }

    if (discovery.skipped.items.len > 0) {
        print("\nSkipped {d} items\n", .{discovery.skipped.items.len});
    }

    if (options.worklist_out) |path| {
        try writeWorklistFile(allocator, path, discovery);
        print("\nWrote {d} paths to {s}\n", .{ discovery.test_files.items.len, path });
    }

    if (options.discover_only) {
        print("\n--discover-only: stopping before execution.\n", .{});
        return 0;
    }

    if (options.wantsSupervisor()) {
        return supervise(allocator, init.io, options, discovery);
    }

    // Create report
    var report = result_reporter.WptReport.init(allocator);
    defer report.deinit();

    // wpt.fyi keys a test on its URL, and MANIFEST.json is where the runner
    // got each run's URL from; the run's identity (product, versions, upstream
    // revision) comes from the tree and the host.
    var report_manifest = try wpt_manifest.loadManifest(allocator, options.wpt_root);
    defer report_manifest.deinit();
    report.manifest = &report_manifest;
    {
        var revision_known = false;
        const detected = try result_reporter.RunInfo.detect(allocator, options.wpt_root, &revision_known);
        report.run_info = detected;
        if (!revision_known) {
            print("\nwptreport: {s}/{s} is absent or not a 40-character commit; " ++
                "revision is \"\" and the report is NOT uploadable to wpt.fyi.\n", .{ options.wpt_root, result_reporter.upstream_revision_file });
        }
    }

    // Start WPT server (provides URL rewrites and proper resource serving).
    // Under --supervise the parent already started one and this adopts it,
    // which is what keeps a restart from fighting over the ports.
    const server = try wpt_server.WptServer.init(allocator, options.wpt_root);
    defer server.deinit();
    try server.start();
    // The page fetches the runner's testharnessreport.js from it
    // (wpt_server.zig `report_js`): refuse one that serves the stock file.
    try server.requireRunnerReport();
    const base_url = try server.getBaseUrl(allocator);
    defer allocator.free(base_url);
    print("\nwpt serve {s} at {s} (TLS on :{d})\n", .{
        if (server.we_spawned) "started" else "adopted",
        base_url,
        server.https_port,
    });

    // Nobody supervises this process, so nobody else can end it: give it the
    // deadline a supervisor gives its child, on a thread of its own. It stays
    // up through teardown and the report, which are unbounded too.
    var self_stall: SelfStall = .{ .files = discovery.test_files.items.len };
    const self_journal = try options.journalPath(allocator);
    defer if (self_journal) |p| allocator.free(p);
    if (self_journal) |p| self_stall.setJournal(p);
    var deadline: stall_watchdog.SelfWatchdog = .{
        .stall_limit_ms = if (options.wantsSelfDeadline()) options.stall_limit_ms else 0,
        .on_stall = SelfStall.action,
        .context = &self_stall,
    };
    try deadline.start();
    defer deadline.stop();

    // Execute tests (prints progress and summary)
    try executeTests(allocator, discovery, options, &report, server, &deadline);

    // Finish and write report
    report.finish();

    const output_path = try options.reportPath(allocator);
    defer allocator.free(output_path);

    try report.writeToFile(output_path);

    const selected = try selectedPaths(allocator, discovery);
    defer allocator.free(selected);
    return settleBaseline(allocator, options, selected);
}

/// The paths this run set out to cover. Borrows from `discovery`.
fn selectedPaths(
    allocator: std.mem.Allocator,
    discovery: DiscoveryResult,
) ![]const []const u8 {
    const paths = try allocator.alloc([]const u8, discovery.test_files.items.len);
    for (discovery.test_files.items, 0..) |tf, i| paths[i] = tf.path;
    return paths;
}

/// Compare the finished run against its baseline, or rewrite the baseline from
/// it. Returns the process exit code: nonzero means something regressed.
///
/// Reads the journal rather than the in-memory results because a supervised run
/// is several processes and the journal is the only place all of them meet.
///
/// `selected` is what this run set out to do, and scopes the comparison to it:
/// a run of url/ must not be told that every dom/ expectation went missing.
/// Recording reaches the same end by merging rather than by scoping, so that a
/// run of url/ does not delete them either.
fn settleBaseline(
    allocator: std.mem.Allocator,
    options: Options,
    selected: []const []const u8,
) !u8 {
    const baseline_path = options.baseline_path orelse return 0;

    const journal_path = (try options.journalPath(allocator)) orelse return 0;
    defer allocator.free(journal_path);

    var log = try journal.read(allocator, journal_path);
    defer log.deinit();

    var current = try baseline.fromLog(allocator, log);
    defer current.deinit();

    if (options.update_baseline) {
        // Fold into whatever is already recorded, so recording a subset keeps
        // the rest. An absent file starts from nothing, which is the same
        // thing with an empty baseline.
        var previous = baseline.read(allocator, baseline_path) catch |err| switch (err) {
            error.FileNotFound => baseline.Set{ .allocator = allocator, .entries = &.{} },
            else => return err,
        };
        defer previous.deinit();

        var updated = try baseline.merge(allocator, previous, current);
        defer updated.deinit();

        try baseline.writeToFile(baseline_path, updated);
        print("\nRecorded {d} of {d} expectations in {s}\n", .{
            current.entries.len,
            updated.entries.len,
            baseline_path,
        });
        return 0;
    }

    var recorded = baseline.read(allocator, baseline_path) catch |err| switch (err) {
        // Not "nothing is expected, so nothing can regress" - a comparison with
        // no baseline has checked nothing, and reporting that as a pass is the
        // one answer a gate must never give.
        error.FileNotFound => {
            print("\nNo baseline at {s}. Record one with --update-baseline.\n", .{baseline_path});
            return 1;
        },
        else => return err,
    };
    defer recorded.deinit();

    var expected = try baseline.restrictTo(allocator, recorded, selected);
    defer expected.deinit();

    if (expected.entries.len < recorded.entries.len) {
        print("\nComparing {d} of {d} recorded expectations (this run's selection).\n", .{
            expected.entries.len,
            recorded.entries.len,
        });
    }

    var d = try baseline.diff(allocator, expected, current);
    defer d.deinit();

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    try baseline.report(&out.writer, d, 40);
    print("{s}", .{out.written()});

    return if (d.ok()) 0 else 1;
}

/// Write the discovered sources as a worklist file.
fn writeWorklistFile(
    allocator: std.mem.Allocator,
    path: []const u8,
    discovery: DiscoveryResult,
) !void {
    const io = host.io();
    if (std.fs.path.dirname(path)) |dir| {
        host.cwd().createDirPath(io, dir) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
    }

    var paths = try allocator.alloc([]const u8, discovery.test_files.items.len);
    defer allocator.free(paths);
    for (discovery.test_files.items, 0..) |tf, i| paths[i] = tf.path;

    var file = try host.cwd().createFile(io, path, .{});
    defer file.close(io);
    var buf: [4096]u8 = undefined;
    var file_writer = file.writer(io, &buf);
    try selection.writeWorklist(&file_writer.interface, paths);
    try file_writer.interface.flush();
}

/// Everything one shard's restart loop needs. A shard is a worklist file, a
/// journal to write, and the paths in that worklist so a crash can be named.
///
/// The static loop: one child after another over a private worklist, resumed
/// at the first index nobody journalled. Only a repeat series runs it now -
/// its other runner may be a frozen one that knows no queue; a supervised run
/// claims from the shared queue instead (`runQueue`, work_queue.zig).
const Shard = struct {
    allocator: std.mem.Allocator,
    /// The process Io. Carried on the shard rather than reached for globally so
    /// it travels with the shard into its worker thread; 0.16 needs one to spawn
    /// and wait on the child process.
    io: std.Io,
    options: *const Options,
    self_exe: []const u8,
    worklist_path: []const u8,
    journal_path: []const u8,
    /// Shard-local order, so `paths[i]` is the test at local index `i`.
    paths: []const []const u8,
    /// Prefix for this shard's progress lines. Null when there is only one
    /// shard and the output needs no disambiguating.
    label: ?[]const u8,
    /// The child's working directory, or null for this process's own. A
    /// runner finds its snapshot from its working directory
    /// (browser.Process, zig-out/bin/whatwg_snapshot.bin first), so a repeat
    /// series' other runner runs from its own root (repeat.runnerRoot), with
    /// every path it is given absolute.
    cwd: ?[]const u8 = null,
};

/// Run one shard's worklist to exhaustion, respawning past each crash.
///
/// This is the original single-process supervise loop with the worklist and
/// journal made parameters. Nothing about it is aware of other shards: they
/// share the server and nothing else, so each one's resume point is its own.
fn runShard(allocator: std.mem.Allocator, shard: Shard) !void {
    const total = shard.paths.len;
    if (total == 0) return;

    const options = shard.options;
    var attempt: usize = 0;

    // The child's per-run heartbeat, which the watchdog counts with the
    // journal. Started empty, removed with the shard.
    const heartbeat_path = try stall_watchdog.heartbeatPath(allocator, shard.journal_path);
    defer allocator.free(heartbeat_path);
    host.cwd().deleteFile(shard.io, heartbeat_path) catch {};
    defer host.cwd().deleteFile(shard.io, heartbeat_path) catch {};

    while (true) {
        // Each restart consumes exactly one worklist entry, so this can only
        // spin as many times as there are tests. The bound is a backstop
        // against a bug in that reasoning, not part of the design.
        attempt += 1;
        if (attempt > total + 1) {
            print("{s}giving up after {d} restarts\n", .{ shard.label orelse "Supervisor: ", attempt - 1 });
            break;
        }

        var log = try journal.read(allocator, shard.journal_path);
        const next = log.nextIndex();
        log.deinit();

        if (next >= total) break;

        var argv_arena: std.heap.ArenaAllocator = .init(allocator);
        defer argv_arena.deinit();
        const argv = try options_mod.childArgv(argv_arena.allocator(), options.*, .{
            .exe = shard.self_exe,
            .worklist = shard.worklist_path,
            .start_index = next,
            .journal = shard.journal_path,
            .output_dir = options.output_dir,
            .heartbeat = heartbeat_path,
        });

        print("{s}running tests {d}..{d}\n", .{ shard.label orelse "--> ", next, total });

        // The child writes to this same stderr. Anything still sitting in our
        // buffer has to go out first or it would surface after the child's
        // output and misreport the order of the run.
        flushOutput();

        // 0.16: Child.init + spawnAndWait become std.process.spawn(io, options)
        // followed by wait(io). Behaviour is unchanged - still a blocking wait for
        // this one shard - and Term's union tags are lowercase now.
        var child = try std.process.spawn(shard.io, .{
            .argv = argv,
            .cwd = if (shard.cwd) |dir| .{ .path = dir } else .inherit,
            .environ_map = options.child_environ,
        });

        // The per-file ceiling only bounds the wait for `__wpt_complete`. The
        // navigation, the parse and every script the parser runs are unbounded,
        // and `fetch()` is synchronous down to `curl_easy_perform`, so a page
        // that polls in a loop never returns to the ceiling at all. This wait
        // is the only place left that can end it. See stall_watchdog.zig.
        var watchdog: stall_watchdog.Watchdog = .{
            .journal_path = shard.journal_path,
            .heartbeat_path = heartbeat_path,
            // A spawned child always has an id; a null one means there is
            // nothing to watch, and a zero pid would name our own group.
            .child_id = child.id orelse 0,
            .stall_limit_ms = if (child.id == null) 0 else options.stall_limit_ms,
        };
        try watchdog.start();

        const term = try child.wait(shard.io);
        watchdog.stop();

        if (watchdog.killedChild()) {
            // A hang is not a crash: nothing faulted, the file simply never
            // finished. Recording it as one would put it in the crash column,
            // which gates, and would say the process was unsound when it was
            // the test that would not end.
            var after = try journal.read(allocator, shard.journal_path);
            const hung = after.nextIndex();
            after.deinit();

            if (hung >= total) break;

            const path = shard.paths[hung];
            print("\n{s}!!! hung on [{d}] {s} (no progress for {d}ms; killed)\n\n", .{
                shard.label orelse "", hung, path, options.stall_limit_ms,
            });

            var j = try journal.Journal.append(allocator, shard.journal_path);
            defer j.deinit();
            j.build = journal_build;
            const message = try std.fmt.allocPrint(
                allocator,
                "supervisor killed a child that made no progress for {d}ms",
                .{options.stall_limit_ms},
            );
            defer allocator.free(message);
            try j.record(.{
                .index = hung,
                .path = path,
                .status = .timeout,
                .message = message,
            });
            continue;
        }

        const clean = switch (term) {
            .exited => |code| code == 0,
            else => false,
        };
        if (clean) {
            // A clean exit that did not finish the worklist means the child
            // stopped for a reason of its own. Looping again would either
            // repeat that or spin, so stop and let the journal speak.
            var after = try journal.read(allocator, shard.journal_path);
            defer after.deinit();
            if (after.nextIndex() >= total) break;
            if (after.nextIndex() <= next) {
                print("{s}child exited cleanly without running anything; stopping\n", .{shard.label orelse "Supervisor: "});
                break;
            }
            continue;
        }

        // Abnormal exit. Everything before the crashing test wrote its record,
        // so the first unreported index is the culprit.
        var after = try journal.read(allocator, shard.journal_path);
        const crashed = after.nextIndex();
        after.deinit();

        if (crashed >= total) break;

        const path = shard.paths[crashed];
        print("\n{s}!!! crashed on [{d}] {s} ({any})\n\n", .{ shard.label orelse "", crashed, path, term });

        var j = try journal.Journal.append(allocator, shard.journal_path);
        defer j.deinit();
        j.build = journal_build;
        const message = try std.fmt.allocPrint(allocator, "process terminated: {any}", .{term});
        defer allocator.free(message);
        try j.record(.{
            .index = crashed,
            .path = path,
            .status = .crash,
            .message = message,
        });
    }
}

/// What `--capabilities` prints: the options a sweep script may rely on.
const capabilities = "shared-queue stop-file resume files-per-runner handle-baseline";

/// The exit status of a run its `--stop-file` stopped with files left: what
/// finished is journalled, and `--resume` runs the rest.
const stopped_exit_code: u8 = 3;

/// Starts one child of the shared queue (work_queue.Launcher) and waits for
/// it, under the stall watchdog: this same binary over the run's worklist,
/// claiming from the queue as the runner and spawn work_queue names.
const QueueLauncher = struct {
    allocator: std.mem.Allocator,
    /// The process Io; 0.16 needs one to spawn and wait on the child.
    io: std.Io,
    /// The run's options: the child's `--output`, `--stop-file`,
    /// `--files-per-runner` and the watchdog's limit.
    options: *const Options,
    self_exe: []const u8,

    fn run(context: ?*anyopaque, child: work_queue.Child) anyerror!work_queue.Exit {
        const self: *QueueLauncher = @ptrCast(@alignCast(context.?));
        const options = self.options;
        // The child's per-run heartbeat, which the watchdog counts with the
        // journal.
        const heartbeat_path = try stall_watchdog.heartbeatPath(self.allocator, child.journal_path);
        defer self.allocator.free(heartbeat_path);
        var argv_arena: std.heap.ArenaAllocator = .init(self.allocator);
        defer argv_arena.deinit();
        const argv = try options_mod.childArgv(argv_arena.allocator(), options.*, .{
            .exe = self.self_exe,
            .worklist = child.worklist_path,
            .start_index = 0,
            .journal = child.journal_path,
            .output_dir = options.output_dir,
            .heartbeat = heartbeat_path,
            .queue = .{ .path = child.queue_path, .runner = child.runner, .spawn = child.spawn },
        });

        print("[runner {d}] child {d} claims from {s}\n", .{ child.runner, child.spawn, child.queue_path });
        // The child writes to this same stderr. Anything still sitting in our
        // buffer has to go out first or it would surface after the child's
        // output and misreport the order of the run.
        flushOutput();

        var proc = try std.process.spawn(self.io, .{ .argv = argv, .environ_map = options.child_environ });

        // The per-file ceiling only bounds the wait for `__wpt_complete`. The
        // navigation, the parse and every script the parser runs are unbounded,
        // and `fetch()` is synchronous down to `curl_easy_perform`, so a page
        // that polls in a loop never returns to the ceiling at all. This wait
        // is the only place left that can end it. See stall_watchdog.zig.
        var watchdog: stall_watchdog.Watchdog = .{
            .journal_path = child.journal_path,
            .heartbeat_path = heartbeat_path,
            // A spawned child always has an id; a null one means there is
            // nothing to watch, and a zero pid would name our own group.
            .child_id = proc.id orelse 0,
            .stall_limit_ms = if (proc.id == null) 0 else options.stall_limit_ms,
        };
        try watchdog.start();
        const term = try proc.wait(self.io);
        watchdog.stop();

        if (watchdog.killedChild()) return .{ .how = .hung };
        switch (term) {
            .exited => |code| if (code == 0) return .{ .how = .clean },
            else => {},
        }
        // Abnormal exit - a signal, or a nonzero status (an error that
        // unwound out of the runner): a crash, as the static loop had it.
        return work_queue.Exit.crashed("{any}", .{term});
    }
};

fn printText(_: ?*anyopaque, text: []const u8) void {
    print("{s}", .{text});
}

/// Run `paths` through the shared queue on `runners` children of this binary
/// (work_queue.run), then fold the runners' journals into `journal_path`, in
/// worklist order. The queue, the worklist and the runners' journals are in
/// `options.output_dir`.
fn runQueue(
    allocator: std.mem.Allocator,
    io: std.Io,
    options: *const Options,
    paths: []const []const u8,
    self_exe: []const u8,
    journal_path: []const u8,
    runners: usize,
    resume_run: bool,
) !work_queue.Outcome {
    var launcher: QueueLauncher = .{ .allocator = allocator, .io = io, .options = options, .self_exe = self_exe };
    print("Running {d} files on {d} runner(s), each claiming its next file from one queue (work_queue.zig)\n\n", .{ paths.len, runners });
    const outcome = try work_queue.run(.{
        .allocator = allocator,
        .paths = paths,
        .output_dir = options.output_dir,
        .runners = runners,
        .stop_file = options.stop_file,
        .resume_run = resume_run,
        .stall_limit_ms = options.stall_limit_ms,
        .launcher = .{ .context = &launcher, .run = QueueLauncher.run },
        .reporter = .{ .write = printText },
        .build = journal_build,
    });
    const counts = try work_queue.writeMerged(allocator, options.output_dir, paths.len, journal_path, journal_build);
    if (counts.duplicates > 0) print("\nSupervisor: WARNING: {d} record(s) of files already journalled; the first record of each file stands\n", .{counts.duplicates});
    if (outcome == .finished and counts.missing > 0) print("\nSupervisor: WARNING: {d} file(s) of the worklist have no record\n", .{counts.missing});
    return outcome;
}

/// Run the whole worklist, restarting past anything that kills the process.
///
/// The runner executes every test in one process against one V8 isolate, so a
/// segfault anywhere ends the run. Without this, a single crashing test makes a
/// full-corpus number impossible to obtain - not "hard to obtain", impossible,
/// because the process never reaches the point where it writes a report.
///
/// Every runner keeps a child of this same binary going while the shared
/// queue has files (work_queue.zig): each child claims its next file, runs
/// it and journals it, so when one dies the file it claimed and did not
/// journal is the one it died on. That file gets a CRASH record (TIMEOUT when
/// the stall watchdog killed it) and the runner's next child claims the next
/// unclaimed file, so the run always advances.
fn supervise(
    allocator: std.mem.Allocator,
    io: std.Io,
    options: Options,
    discovery: DiscoveryResult,
) !u8 {
    const total = discovery.test_files.items.len;
    if (total == 0) return 0;

    host.cwd().createDirPath(host.io(), options.output_dir) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };

    // A repeat series writes no journal of its own and never the
    // `--journal=` it was given: each repetition's child journals under
    // <output>/repeat/<k>/, and the series' result is repeat-tally.txt.
    if (options.repeat > 0) return superviseRepeat(allocator, io, options, discovery);

    // work_queue writes it, once it knows whether an earlier run of the same
    // worklist is being resumed.
    const worklist_path = try std.fs.path.join(allocator, &.{ options.output_dir, "worklist.txt" });
    defer allocator.free(worklist_path);

    // Same path settleBaseline will read afterwards, so a `--journal=` override
    // does not leave the comparison reading a file nobody wrote.
    const journal_path = (try options.journalPath(allocator)) orelse
        try std.fs.path.join(allocator, &.{ options.output_dir, "journal.jsonl" });
    defer allocator.free(journal_path);

    // Start from an empty ledger: the run's journal is the merge of the
    // runners' journals, written when the queue ends (a resumed run's
    // included), never an old run's.
    {
        var fresh = try journal.Journal.create(allocator, journal_path);
        fresh.deinit();
    }

    const self_exe = try std.process.executablePathAlloc(host.io(), allocator);
    defer allocator.free(self_exe);

    // The supervisor owns the server for the whole run; children adopt it
    // through the lockfile and leave it alone. Letting each child spawn its
    // own would pay the startup cost once per crash, and a child killed
    // mid-run would orphan the server it was holding.
    const server = try wpt_server.WptServer.init(allocator, options.wpt_root);
    defer server.deinit();
    try server.start();
    // The page fetches the runner's testharnessreport.js from it
    // (wpt_server.zig `report_js`): refuse one that serves the stock file.
    try server.requireRunnerReport();
    const base_url = try server.getBaseUrl(allocator);
    defer allocator.free(base_url);
    print("\nwpt serve {s} at {s} (TLS on :{d})\n", .{
        if (server.we_spawned) "started" else "adopted",
        base_url,
        server.https_port,
    });

    print("\nSupervising {d} test files\n", .{total});
    print("  worklist: {s}\n", .{worklist_path});
    print("  journal:  {s}\n\n", .{journal_path});

    const runners = selection.resolveShardCount(
        options.shardRequest(),
        total,
        std.Thread.getCpuCount() catch 1,
    );

    const worklist_paths = try allocator.alloc([]const u8, total);
    defer allocator.free(worklist_paths);
    for (discovery.test_files.items, 0..) |f, i| worklist_paths[i] = f.path;

    const outcome = try runQueue(allocator, io, &options, worklist_paths, self_exe, journal_path, runners, options.resume_run);
    if (outcome == .finished and options.retry_failures) {
        if (try retryFailures(allocator, io, options, self_exe, journal_path, runners) == .stopped) {
            var partial = try journal.read(allocator, journal_path);
            defer partial.deinit();
            print("\n=== Run stopped during its retries: {s} exists ===\nFiles: {d} of {d} journalled, not yet retried; rerun with --resume to retry them\nJournal: {s}\n", .{ options.stop_file.?, partial.records.len, total, journal_path });
            return stopped_exit_code;
        }
    }

    var log = try journal.read(allocator, journal_path);
    defer log.deinit();

    if (outcome == .stopped) {
        print("\n=== Run stopped: {s} exists ===\n", .{options.stop_file.?});
        print("Files:    {d} of {d} journalled; rerun with --resume to run the rest\n", .{ log.records.len, total });
        print("\nJournal: {s}\n", .{journal_path});
        return stopped_exit_code;
    }

    const s = log.summarize();

    print("\n=== Run complete ===\n", .{});
    print("Files:    {d} of {d} journalled\n", .{ log.records.len, total });
    print("  ok:      {d}\n", .{s.ok});
    print("  error:   {d}\n", .{s.errored});
    print("  timeout: {d}\n", .{s.timed_out});
    print("  crash:   {d}\n", .{s.crashed});
    print("Subtests: {d} passed, {d} failed, {d} timed out, {d} not run\n", .{
        s.subtests_passed,
        s.subtests_failed,
        s.subtests_timed_out,
        s.subtests_notrun,
    });

    // Phase 5. The supervisor's own counters are meaningless - it runs no tests -
    // so this is summed out of the journal, which is the only place the children's
    // numbers survive their exit. Printed as a pair because `0 violations` from an
    // instrument that never executed is indistinguishable from a clean run.
    if (s.ownership_checks == 0) {
        print("Agent ownership: not measured (0 checks across {d} records)\n", .{log.records.len});
    } else {
        print("Agent ownership: {d} violation(s) in {d} checks\n", .{
            s.ownership_violations,
            s.ownership_checks,
        });
    }

    if (options.retry_failures) {
        print("Retried:  {d} files that did not fully pass; {d} flaky (the second run disagreed; the first result stands); {d} skipped (same result as the baseline journal)\n", .{ s.retried, s.flaky, s.retry_skipped });
    }

    print("\nJournal: {s}\n", .{journal_path});

    const selected = try selectedPaths(allocator, discovery);
    defer allocator.free(selected);
    return settleBaseline(allocator, options, selected);
}

/// `--retry-failures`: every file the run journalled short of a full pass
/// (journal.wantsRetry) runs once more, at the end of the run, in this same
/// runner, and its second result is journalled beside its first
/// (journal.Record.retry; flaky when the two differ). The first result stays
/// the result - a retry's pass never counts as a pass.
///
/// The retry is a supervised run of its own under `<output>/retry/` - its
/// worklist, queue, runner journals and result streams - so nothing of it
/// lands where a sweep's journals and streams are collected (crane-measure.sh
/// takes `<output>/journal.jsonl`; the site's streams are
/// `<output>/journal*.wptreport.jsonl`). Only the run's own journal changes:
/// it is rewritten with the retries attached, in one rename. A retry the
/// stop file stops changes nothing, and a resumed run retries afresh.
fn retryFailures(
    allocator: std.mem.Allocator,
    io: std.Io,
    options: Options,
    self_exe: []const u8,
    journal_path: []const u8,
    runners: usize,
) !work_queue.Outcome {
    var log = try journal.read(allocator, journal_path);
    defer log.deinit();

    // `--retry-failures=<journal>`: the previous generation's journal. An
    // absent or empty one is no baseline (journal.read answers an absent file
    // with an empty log), and the run says so rather than silently retrying
    // everything or nothing.
    var retry_base: ?journal.RetryBaseline = null;
    defer if (retry_base) |*b| b.deinit();
    if (options.retry_baseline) |bp| {
        const prev = try journal.read(allocator, bp);
        if (prev.records.len == 0) {
            var empty = prev;
            empty.deinit();
            print("\nNo records in the retry baseline {s}: retrying every file that did not fully pass\n", .{bp});
        } else {
            retry_base = try journal.RetryBaseline.init(allocator, prev);
        }
    }

    var paths: std.ArrayList([]const u8) = .empty;
    defer paths.deinit(allocator);
    var skipped: usize = 0;
    for (log.records) |*rec| {
        if (!journal.wantsRetry(rec.*)) continue;
        if (retry_base) |*b| {
            if (!b.wantsRetry(rec.*)) {
                // Same result as the previous generation: a known failure, not retried.
                rec.retry_skipped = true;
                skipped += 1;
                continue;
            }
        }
        const seen = for (paths.items) |p| {
            if (std.mem.eql(u8, p, rec.path)) break true;
        } else false;
        if (!seen) try paths.append(allocator, rec.path);
    }
    if (skipped > 0) print("\nSkipping the retry of {d} files whose result matches the baseline journal\n", .{skipped});
    if (paths.items.len == 0) {
        if (skipped > 0) try rewriteJournal(allocator, journal_path, log.records);
        return .finished;
    }

    const retry_dir = try std.fs.path.join(allocator, &.{ options.output_dir, "retry" });
    defer allocator.free(retry_dir);
    host.cwd().createDirPath(host.io(), retry_dir) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };
    const retry_journal = try std.fs.path.join(allocator, &.{ retry_dir, "journal.jsonl" });
    defer allocator.free(retry_journal);
    {
        var fresh = try journal.Journal.create(allocator, retry_journal);
        fresh.deinit();
    }

    var retry_options = options;
    retry_options.output_dir = retry_dir;

    print("\nRetrying {d} files that did not fully pass (results under {s})\n\n", .{ paths.items.len, retry_dir });
    if (try runQueue(allocator, io, &retry_options, paths.items, self_exe, retry_journal, @min(runners, paths.items.len), false) == .stopped) return .stopped;

    var retried = try journal.read(allocator, retry_journal);
    defer retried.deinit();
    try journal.annotateRetries(allocator, log.records, retried.records);

    try rewriteJournal(allocator, journal_path, log.records);
    return .finished;
}

/// Rewrite the run's journal with the retries (and skip markers) attached:
/// written whole beside it, then renamed over it, so a reader sees the old
/// journal or the new one and never half of either.
fn rewriteJournal(allocator: std.mem.Allocator, journal_path: []const u8, records: []const journal.Record) !void {
    const tmp_path = try std.fmt.allocPrint(allocator, "{s}.retry-tmp", .{journal_path});
    defer allocator.free(tmp_path);
    {
        var out = try journal.Journal.create(allocator, tmp_path);
        defer out.deinit();
        out.build = journal_build;
        for (records) |rec| try out.record(rec);
    }
    try host.cwd().rename(tmp_path, host.cwd(), journal_path, host.io());
}

/// `--repeat=N` (repeat.zig): the worklist N times, each repetition a fresh
/// child under this supervisor's server and watchdog, alternating with
/// `--repeat-with`'s runner when one is given, with `--load` busy threads
/// beside the whole series. Writes `<output>/repeat-tally.txt` and prints it.
fn superviseRepeat(
    allocator: std.mem.Allocator,
    io: std.Io,
    options: Options,
    discovery: DiscoveryResult,
) !u8 {
    // Absolute paths throughout: `--repeat-with`'s runner runs from its own
    // root (repeat.runnerRoot), not from here.
    host.cwd().createDirPath(host.io(), options.output_dir) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };
    const output_abs = try host.cwd().realPathFileAlloc(host.io(), options.output_dir, allocator);
    defer allocator.free(output_abs);
    const wpt_root_abs = try host.cwd().realPathFileAlloc(host.io(), options.wpt_root, allocator);
    defer allocator.free(wpt_root_abs);
    var abs_options = options;
    abs_options.output_dir = output_abs;
    abs_options.wpt_root = wpt_root_abs;
    const layout: repeat.Layout = .{ .output_dir = output_abs };
    const repeat_dir = try layout.dir(allocator);
    defer allocator.free(repeat_dir);
    host.cwd().createDirPath(host.io(), repeat_dir) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };
    const worklist_path = try layout.worklist(allocator);
    defer allocator.free(worklist_path);
    try writeWorklistFile(allocator, worklist_path, discovery);

    const paths = try selectedPaths(allocator, discovery);
    defer allocator.free(paths);

    const self_exe = try std.process.executablePathAlloc(host.io(), allocator);
    defer allocator.free(self_exe);

    const server = try wpt_server.WptServer.init(allocator, options.wpt_root);
    defer server.deinit();
    try server.start();
    // The page fetches the runner's testharnessreport.js from it
    // (wpt_server.zig `report_js`): refuse one that serves the stock file.
    try server.requireRunnerReport();

    const alternating = options.repeat_with != null;
    const runs = repeat.totalRuns(options.repeat, alternating);
    print("\nRepeating {d} file(s) {d} times{s}{s}{s}\n", .{
        paths.len,
        options.repeat,
        if (alternating) " with each of this runner and " else "",
        options.repeat_with orelse "",
        if (options.load_threads > 0) " under load" else "",
    });

    var load: repeat.Load = .{};
    try load.start(allocator, options.load_threads);
    defer load.stop(allocator);

    var tally = repeat.Tally.init(allocator);
    defer tally.deinit();

    var k: usize = 0;
    while (k < runs) : (k += 1) {
        const side = repeat.sideOf(k, alternating);
        const exe = if (side == .with) options.repeat_with.? else self_exe;

        const run_dir = try layout.runDir(allocator, k);
        defer allocator.free(run_dir);
        host.cwd().createDirPath(host.io(), run_dir) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
        const run_journal = try layout.runJournal(allocator, k);
        defer allocator.free(run_journal);
        {
            var fresh = try journal.Journal.create(allocator, run_journal);
            fresh.deinit();
        }
        var run_options = abs_options;
        run_options.output_dir = run_dir;

        const label = try std.fmt.allocPrint(allocator, "[repeat {d}/{d} {s}] ", .{ k + 1, runs, @tagName(side) });
        defer allocator.free(label);
        try runShard(allocator, .{
            .allocator = allocator,
            .io = io,
            .options = &run_options,
            .self_exe = exe,
            .worklist_path = worklist_path,
            .journal_path = run_journal,
            .paths = paths,
            .label = label,
            .cwd = if (side == .with) repeat.runnerRoot(exe) else null,
        });

        const stream_path = try layout.runStream(allocator, k);
        defer allocator.free(stream_path);
        const journal_bytes = host.cwd().readFileAlloc(host.io(), run_journal, allocator, .limited(64 * 1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => try allocator.dupe(u8, ""),
            else => return err,
        };
        defer allocator.free(journal_bytes);
        const stream_bytes = host.cwd().readFileAlloc(host.io(), stream_path, allocator, .limited(256 * 1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => try allocator.dupe(u8, ""),
            else => return err,
        };
        defer allocator.free(stream_bytes);
        try tally.addRun(side, journal_bytes, stream_bytes);

        var one = try journal.parseLines(allocator, journal_bytes);
        defer one.deinit();
        const sum = one.summarize();
        print("{s}OK {d} TIMEOUT {d} ERROR {d} CRASH {d}; subtests passed {d} failed {d}\n", .{
            label, sum.ok, sum.timed_out, sum.errored, sum.crashed, sum.subtests_passed, sum.subtests_failed + sum.subtests_timed_out + sum.subtests_notrun,
        });
    }

    var report: std.Io.Writer.Allocating = .init(allocator);
    defer report.deinit();
    try tally.write(&report.writer, .{ .this = self_exe, .with = options.repeat_with, .load_threads = options.load_threads, .verify = options.verify });

    const tally_path = try layout.tally(allocator);
    defer allocator.free(tally_path);
    {
        var file = try host.cwd().createFile(host.io(), tally_path, .{ .truncate = true });
        defer file.close(host.io());
        try file.writeStreamingAll(host.io(), report.written());
    }
    print("\n{s}\nTally: {s}\n", .{ report.written(), tally_path });
    // --verify: the series fails when a status differed between runs.
    if (options.verify) return tally.verifyExitCode();
    return 0;
}

// The tests below never run: main.zig is only ever built as an executable, so
// Zig neither compiles nor executes its test blocks. The argument-parsing,
// discovery and filtering tests that used to sit here now live in options.zig
// and discovery.zig, which `zig build test` does run. What remains covers the
// V8-dependent execution path and is kept until it can be given a home that
// runs too.
test "multi-context: TestResult can hold context information" {
    const allocator = std.testing.allocator;

    // Test that TestResult can be initialized with context
    var result = try test_harness.TestResult.initWithContext(allocator, "test.any.js", "worker");
    defer result.deinit(allocator);

    try std.testing.expectEqualStrings("worker", result.context.?);
    try std.testing.expectEqualStrings("test.any.js", result.test_path);
}

test "multi-context: TestResult display name includes context" {
    const allocator = std.testing.allocator;

    // Test with context
    {
        var result = try test_harness.TestResult.initWithContext(allocator, "url/test.any.js", "worker");
        defer result.deinit(allocator);

        const display_name = try result.getDisplayName(allocator);
        defer allocator.free(display_name);

        try std.testing.expectEqualStrings("url/test.any.js [worker]", display_name);
    }

    // Test without context (single-context test)
    {
        var result = try test_harness.TestResult.init(allocator, "url/test.window.js");
        defer result.deinit(allocator);

        const display_name = try result.getDisplayName(allocator);
        defer allocator.free(display_name);

        try std.testing.expectEqualStrings("url/test.window.js", display_name);
    }
}

test "multi-context: parsing and context iteration integration" {
    const allocator = std.testing.allocator;

    // Parse a multi-context test file
    const content =
        \\// META: global=window,worker,sharedworker
        \\test(() => { assert_true(true); });
    ;

    var parsed = try test_parser.parseTestFile(allocator, "encoding/test.any.js", content);
    defer parsed.deinit();

    // Simulate the execution loop that would run in each context
    var results: std.ArrayListUnmanaged(test_harness.TestResult) = .empty;
    defer {
        for (results.items) |*r| r.deinit(allocator);
        results.deinit(allocator);
    }

    for (parsed.metadata.globals.items) |ctx| {
        if (ctx.isImplemented()) {
            // Create a result for this context
            var result = try test_harness.TestResult.initWithContext(
                allocator,
                parsed.path,
                ctx.toString(),
            );
            result.status = .ok;
            try results.append(allocator, result);
        }
    }

    // Should have 1 result (only window is implemented, worker/sharedworker are not)
    try std.testing.expectEqual(@as(usize, 1), results.items.len);

    // Verify contexts
    try std.testing.expectEqualStrings("window", results.items[0].context.?);
}

test "multi-context: GlobalType iteration for test execution" {
    // Test that we can iterate over parsed globals and filter by implementation status
    const globals = [_]test_parser.GlobalType{
        .window,
        .worker,
        .sharedworker,
        .serviceworker,
        .shadowrealm,
    };

    var implemented_count: usize = 0;
    var skipped_count: usize = 0;

    for (globals) |g| {
        if (g.isImplemented()) {
            implemented_count += 1;
        } else {
            skipped_count += 1;
        }
    }

    // only window is implemented (worker disabled due to missing fetch_tests_from_worker)
    try std.testing.expectEqual(@as(usize, 1), implemented_count);
    // worker, sharedworker, serviceworker, shadowrealm are not implemented
    try std.testing.expectEqual(@as(usize, 4), skipped_count);
}

test "multi-context: result collection per context" {
    const allocator = std.testing.allocator;

    // Simulate collecting results from multiple context executions
    var collector = test_harness.ResultCollector.init(allocator);
    defer collector.deinit();

    // Simulate window context execution
    try collector.startTest("test.any.js [window]");
    try collector.addResult(test_harness.SubtestResult{
        .name = try allocator.dupe(u8, "basic test"),
        .status = .pass,
        .duration_ms = 5,
    });
    try collector.finishTest(.ok, null, 10);

    // Simulate worker context execution
    try collector.startTest("test.any.js [worker]");
    try collector.addResult(test_harness.SubtestResult{
        .name = try allocator.dupe(u8, "basic test"),
        .status = .pass,
        .duration_ms = 8,
    });
    try collector.finishTest(.ok, null, 15);

    // Should have 2 test results (one per context)
    try std.testing.expectEqual(@as(usize, 2), collector.results.items.len);

    // Both should pass
    const totals = collector.getTotals();
    try std.testing.expectEqual(@as(usize, 2), totals.passed);
    try std.testing.expectEqual(@as(usize, 0), totals.failed);
}

// `calculateTotalTests` used to be covered by a test here that re-implemented
// its counting inline rather than calling it. Two things were wrong with that:
// test blocks in main.zig are not part of `harness_sources` and so never run,
// and the copy drifted - it still asserted the dedicated worker was
// unimplemented long after it started running. The rule now lives in
// `TestMetadata.runCount`, in a module the test step actually compiles, and is
// covered there by the `runCount:` tests.
