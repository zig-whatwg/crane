//! WPT parity through the shipped browser: run WPT test files in `crane`
//! (tools/crane.zig, `zig-out/bin/crane`) against a host's `wpt serve`, the
//! way a person would with DevTools open - open the page, let
//! testharness.js finish, read its results in the console - and compare
//! each file's passing subtests with a WPT runner journal of the same files.
//! What the WPT runner says passes should pass in the crane too; every
//! difference is a bug or a known difference of the two hosts' setup (the
//! runner's testing platform: its media and image backends, testdriver's
//! vendor actions).
//!
//!     zig build crane console-parity -j2
//!     ./zig-out/bin/console_parity --crane=zig-out/bin/crane --list=<sources.txt> \
//!         --journal=<journal.jsonl> --wpt-root=tests/wpt --out=<dir> [--jobs=4] [--timeout=70000]
//!
//! A source runs once per global it declares that the runner runs, times
//! each variant - the runner's own loop (tests/wpt_runner/main.zig), with its
//! own parser (tests/wpt_runner/test_parser.zig) and its URLs
//! (wpt_server.zig buildTestUrl, mirrored in `testUrl`) - and its counts are
//! the sum, as the journal's are. Each run is one crane process, driven over
//! CDP (tools/crane_cdp.zig; GitHub #549 retired the console that took typed
//! input): the page opened with Page.navigate, its load waited for, then one
//! expression evaluated as DevTools' console evaluates a typed line, which
//! waits for testharness's completion and logs the results as JSON
//! (`collector`), and Browser.close. The crane is given WPT's CA bundle
//! (`--ca-bundle`), as the runner trusts it, so https tests verify as they do
//! there, and the TestUtils switch (`--enable-test-utils`, GitHub #601), as
//! the runner's Browser has it (`craneFlags`).
//!
//! Writes `<out>/parity.tsv` (a row per source: both sides' status and
//! counts), `<out>/summary.txt` (totals, and every source whose passing
//! count differs, with hints of the known host differences its source
//! shows), and `<out>/logs/` (the page's output and the crane's log for each
//! differing run).
const std = @import("std");
const test_parser = @import("wpt_test_parser");
const crane_cdp = @import("crane_cdp");

pub const usage =
    \\usage: console_parity --crane=<crane binary> --list=<sources> --journal=<journal.jsonl>
    \\                      --wpt-root=<tests/wpt> --out=<dir> [--jobs=<n>] [--timeout=<ms>]
    \\
;

const Options = struct {
    crane: []const u8 = "zig-out/bin/crane",
    list: []const u8 = "",
    journal: []const u8 = "",
    wpt_root: []const u8 = "tests/wpt",
    out: []const u8 = "",
    jobs: usize = 4,
    /// The load and evaluation ceilings (the console's --timeout was). Above
    /// testharness's own long timeout (60 s), which reports a TIMEOUT first.
    timeout_ms: u64 = 70_000,
};

fn valueOf(arg: []const u8, name: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, arg, name) or arg.len <= name.len or arg[name.len] != '=') return null;
    return arg[name.len + 1 ..];
}

fn parseOptions(args: []const []const u8) !Options {
    var options: Options = .{};
    for (args) |arg| {
        if (valueOf(arg, "--crane")) |v| options.crane = v else if (valueOf(arg, "--list")) |v| options.list = v else if (valueOf(arg, "--journal")) |v| options.journal = v else if (valueOf(arg, "--wpt-root")) |v| options.wpt_root = v else if (valueOf(arg, "--out")) |v| options.out = v else if (valueOf(arg, "--jobs")) |v| {
            options.jobs = try std.fmt.parseUnsigned(usize, v, 10);
        } else if (valueOf(arg, "--timeout")) |v| {
            options.timeout_ms = try std.fmt.parseUnsigned(u64, v, 10);
        } else return error.UnknownOption;
    }
    if (options.list.len == 0 or options.journal.len == 0 or options.out.len == 0 or options.jobs == 0) return error.MissingOption;
    return options;
}

// ============================================================================
// Test URLs: the runner's
// ============================================================================

const WPT_HOST = "web-platform.test";

/// wpt_server.zig `Listener.of`: `.h2.` in the filename is wpt serve's
/// HTTP/2 listener (9000), `.https.` its TLS one (8443), else plain (8000).
fn listenerOf(path: []const u8) enum { http, https, h2 } {
    const base = std.fs.path.basename(path);
    if (std.mem.indexOf(u8, base, ".h2.") != null) return .h2;
    if (std.mem.indexOf(u8, base, ".https.") != null) return .https;
    return .http;
}

/// wpt_server.zig `hasQueryFlag`: a variant's `wpt_flags=<flag>`.
fn hasQueryFlag(variant: []const u8, flag: []const u8) bool {
    const before_fragment = variant[0 .. std.mem.indexOfScalar(u8, variant, '#') orelse variant.len];
    const query_start = std.mem.indexOfScalar(u8, before_fragment, '?') orelse return false;
    var fields = std.mem.splitScalar(u8, before_fragment[query_start + 1 ..], '&');
    while (fields.next()) |field| {
        const equals = std.mem.indexOfScalar(u8, field, '=') orelse continue;
        var key_buffer: ["wpt_flags".len]u8 = undefined;
        const key = (std.Uri.Component{ .percent_encoded = field[0..equals] }).toRaw(&key_buffer) catch continue;
        if (!std.mem.eql(u8, key, "wpt_flags")) continue;
        var value_buffer: ["https".len]u8 = undefined;
        const value = (std.Uri.Component{ .percent_encoded = field[equals + 1 ..] }).toRaw(&value_buffer) catch continue;
        if (std.mem.eql(u8, value, flag)) return true;
    }
    return false;
}

/// wpt_server.zig `WptServer.buildTestUrl`, on wpt serve's default ports.
/// OWNED by `allocator`.
pub fn testUrl(allocator: std.mem.Allocator, path: []const u8, context: test_parser.GlobalType, variant: []const u8) ![]u8 {
    var url_path = path;
    var suffix: []const u8 = "";
    if (std.mem.endsWith(u8, path, ".any.js")) {
        url_path = path[0 .. path.len - 7];
        suffix = switch (context) {
            .worker => ".any.worker.html",
            .sharedworker => ".any.sharedworker.html",
            .serviceworker => ".any.serviceworker.html",
            .worker_module => ".any.worker-module.html",
            .sharedworker_module => ".any.sharedworker-module.html",
            .serviceworker_module => ".any.serviceworker-module.html",
            else => ".any.html",
        };
    } else if (std.mem.endsWith(u8, path, ".window.js")) {
        url_path = path[0 .. path.len - 10];
        suffix = ".window.html";
    } else if (std.mem.endsWith(u8, path, ".worker.js")) {
        url_path = path[0 .. path.len - 10];
        suffix = ".worker.html";
    }
    var listener = listenerOf(path);
    switch (context) {
        .serviceworker, .serviceworker_module => if (listener != .h2) {
            listener = .https;
        },
        else => {},
    }
    // wpt_server.zig: wpt_flags=h2 before wpt_flags=https (wptrunner's
    // server_protocol).
    if (listener != .h2 and hasQueryFlag(variant, "h2")) {
        listener = .h2;
    } else if (listener == .http and hasQueryFlag(variant, "https")) listener = .https;
    const scheme: []const u8 = if (listener == .http) "http" else "https";
    const port: u16 = switch (listener) {
        .http => 8000,
        .https => 8443,
        .h2 => 9000,
    };
    return std.fmt.allocPrint(allocator, "{s}://{s}:{d}/{s}{s}{s}", .{ scheme, WPT_HOST, port, url_path, suffix, variant });
}

test "testUrl builds the runner's URLs" {
    const a = std.testing.allocator;
    const cases = [_]struct { path: []const u8, context: test_parser.GlobalType, variant: []const u8, url: []const u8 }{
        .{ .path = "url/url-constructor.any.js", .context = .window, .variant = "", .url = "http://web-platform.test:8000/url/url-constructor.any.html" },
        .{ .path = "url/url-constructor.any.js", .context = .worker, .variant = "", .url = "http://web-platform.test:8000/url/url-constructor.any.worker.html" },
        .{ .path = "url/url-constructor.any.js", .context = .serviceworker, .variant = "", .url = "https://web-platform.test:8443/url/url-constructor.any.serviceworker.html" },
        .{ .path = "cookiestore/x.https.any.js", .context = .serviceworker, .variant = "?v", .url = "https://web-platform.test:8443/cookiestore/x.https.any.serviceworker.html?v" },
        .{ .path = "dom/nodes/Element-matches.html", .context = .window, .variant = "", .url = "http://web-platform.test:8000/dom/nodes/Element-matches.html" },
        .{ .path = "encoding/single-byte-decoder.html", .context = .window, .variant = "?windows-1252", .url = "http://web-platform.test:8000/encoding/single-byte-decoder.html?windows-1252" },
        .{ .path = "fetch/x.h2.any.js", .context = .window, .variant = "", .url = "https://web-platform.test:9000/fetch/x.h2.any.html" },
        .{ .path = "websockets/x.any.js", .context = .worker, .variant = "?wpt_flags=h2", .url = "https://web-platform.test:9000/websockets/x.any.worker.html?wpt_flags=h2" },
        .{ .path = "websockets/x.any.js", .context = .window, .variant = "?wss", .url = "http://web-platform.test:8000/websockets/x.any.html?wss" },
    };
    for (cases) |case| {
        const url = try testUrl(a, case.path, case.context, case.variant);
        defer a.free(url);
        try std.testing.expectEqualStrings(case.url, url);
    }
}

test "the options: --crane names the crane; a switch naming another program is refused" {
    const options = try parseOptions(&.{ "--crane=/bins/crane", "--list=l.txt", "--journal=j.jsonl", "--out=o", "--jobs=2", "--timeout=5000" });
    try std.testing.expectEqualStrings("/bins/crane", options.crane);
    try std.testing.expectEqual(@as(usize, 2), options.jobs);
    try std.testing.expectEqual(@as(u64, 5000), options.timeout_ms);
    try std.testing.expectError(error.UnknownOption, parseOptions(&.{ "--console=/bins/console", "--list=l.txt", "--journal=j.jsonl", "--out=o" }));
}

// ============================================================================
// One run: a crane on one test URL
// ============================================================================

/// The expression evaluated in the page: wait for testharness to complete - its completion
/// callback, or, when it completed before the line ran, the "getmessages"
/// replay of its "complete" message (testharness.js WindowTestEnvironment) -
/// then log the results, one line, and end. The line carries each failing
/// subtest's name and message too, for the logs of a differing run.
///
/// The replay is asked for only once the harness has finished - its summary
/// is on the page (testharness.js Output, section#summary), or 20 s passed
/// for a page that shows none: the request is a `message` event at the test's
/// own window, and a test still running that listens for messages
/// (navigating-across-documents/004.html, choose-_parent-003.html) would take
/// it for one of its own. After the harness completes, a test's steps are
/// ignored.
const collector =
    \\await new Promise(resolve => { let done = false; const finish = (tests, status) => { if (done) return; done = true; console.log('@@WPT ' + JSON.stringify({status: status ? status.status : -1, message: status ? status.message : null, tests: Array.from(tests || [], t => t.status), failures: Array.from(tests || [], t => t.status ? String(t.name).slice(0, 200) + ': ' + String(t.message).slice(0, 300) : null).filter(Boolean)})); resolve(); }; if (typeof add_completion_callback !== 'function') { console.log('@@WPT {"status":-2,"tests":[]}'); return resolve(); } add_completion_callback(finish); addEventListener('message', e => { if (e.data && e.data.type === 'complete') finish(e.data.tests, e.data.status); }); const started = Date.now(); const ask = () => { if (done) return; if (document.querySelector('section#summary') || Date.now() - started > 20000) postMessage({type: 'getmessages'}, '*'); else setTimeout(ask, 250); }; ask(); }), undefined
;

/// A run's outcome, as the journal counts it.
pub const Counts = struct {
    /// testharness's harness status (0 OK, 1 ERROR, 2 TIMEOUT, 3
    /// PRECONDITION_FAILED), or: -1 no status, -2 no harness on the page,
    /// -3 no results logged (the crane ended first, or the wait was
    /// abandoned at the timeout), -4 killed at the deadline.
    status: i32 = 0,
    passed: u32 = 0,
    failed: u32 = 0,
    timed_out: u32 = 0,
    notrun: u32 = 0,

    fn add(self: *Counts, other: Counts) void {
        // The worst status: anything not OK wins over OK.
        if (self.status == 0) self.status = other.status;
        self.passed += other.passed;
        self.failed += other.failed;
        self.timed_out += other.timed_out;
        self.notrun += other.notrun;
    }

    fn total(self: Counts) u32 {
        return self.passed + self.failed + self.timed_out + self.notrun;
    }
};

/// The counts in the page's output: its `@@WPT` line.
pub fn parseOutput(output: []const u8) Counts {
    const marker = "@@WPT ";
    const at = std.mem.indexOf(u8, output, marker) orelse return .{ .status = -3 };
    const start = at + marker.len;
    const end = std.mem.indexOfScalarPos(u8, output, start, '\n') orelse output.len;
    const Line = struct { status: i32, tests: []const i32 };
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const parsed = std.json.parseFromSliceLeaky(Line, arena.allocator(), output[start..end], .{ .ignore_unknown_fields = true }) catch return .{ .status = -3 };
    var counts: Counts = .{ .status = parsed.status };
    // testharness's test statuses: 0 PASS, 1 FAIL, 2 TIMEOUT, 3 NOTRUN,
    // 4 PRECONDITION_FAILED (counted as a failure, as the runner does).
    for (parsed.tests) |status| switch (status) {
        0 => counts.passed += 1,
        2 => counts.timed_out += 1,
        3 => counts.notrun += 1,
        else => counts.failed += 1,
    };
    return counts;
}

test "parseOutput reads the collector's line" {
    // As crane_cdp writes the page's output.
    const counts = parseOutput("[frame http://web-platform.test:8000/x.html] loaded\n@@WPT {\"status\":0,\"tests\":[0,0,1,3,2]}\n");
    try std.testing.expectEqual(@as(i32, 0), counts.status);
    try std.testing.expectEqual(@as(u32, 2), counts.passed);
    try std.testing.expectEqual(@as(u32, 1), counts.failed);
    try std.testing.expectEqual(@as(u32, 1), counts.notrun);
    try std.testing.expectEqual(@as(u32, 1), counts.timed_out);
    try std.testing.expectEqual(@as(i32, -3), parseOutput("no results\n").status);
}

const Run = struct {
    source: usize,
    url: []u8,
    counts: Counts = .{},
    /// The page's output and the crane's log, kept for a run whose source
    /// differs.
    output: []u8 = &.{},
};

/// A child process's end, watched by a thread of its own (std's Child has
/// no wait with a timeout; fw_matrix's external.Waiter).
const Waiter = struct {
    child: std.process.Child,
    io: std.Io,
    term: ?std.process.Child.Term = null,
    done: std.atomic.Value(bool) = .init(false),

    fn wait(self: *Waiter) void {
        self.term = self.child.wait(self.io) catch null;
        self.done.store(true, .release);
    }

    fn waitFor(self: *Waiter, ms: u64) void {
        var waited: u64 = 0;
        while (!self.done.load(.acquire) and waited < ms) : (waited += 50) std.Io.sleep(self.io, .fromMilliseconds(50), .awake) catch {};
    }
};

/// `sig` to the process group led by `pid` and to `pid` itself.
fn signalGroup(pid: i32, sig: std.posix.SIG) void {
    std.posix.kill(-pid, sig) catch {};
    std.posix.kill(pid, sig) catch {};
}

/// How long a crane has to exit after its conversation ended.
const close_grace_ms: u64 = 10_000;

/// The crane's own flags: what the WPT runner gives its Browser, through the
/// options crane takes for it - WPT's certificate authority (`--ca-bundle`)
/// and the TestUtils switch (GitHub #601: the runner's Browser has
/// BrowserConfig.enable_test_utils, which crane's --enable-test-utils sets).
fn craneFlags(arena: std.mem.Allocator, wpt_root: []const u8) ![]const []const u8 {
    const ca_bundle = try std.fmt.allocPrint(arena, "--ca-bundle={s}/tools/certs/cacert.pem", .{wpt_root});
    return arena.dupe([]const u8, &.{ ca_bundle, "--enable-test-utils" });
}

test "the crane is launched as the runner launches its Browser: WPT's CA bundle and the TestUtils switch" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const flags = try craneFlags(arena.allocator(), "/w/tests/wpt");
    try std.testing.expectEqual(@as(usize, 2), flags.len);
    try std.testing.expectEqualStrings("--ca-bundle=/w/tests/wpt/tools/certs/cacert.pem", flags[0]);
    try std.testing.expectEqualStrings("--enable-test-utils", flags[1]);
}

/// One run: a fresh crane (`crane_cdp.argv`, `craneFlags`) on `run.url`,
/// its stdout and stderr to `log_path` (deleted after), the collector
/// evaluated over CDP, the counts from the page's output.
fn runCrane(allocator: std.mem.Allocator, io: std.Io, options: *const Options, run: *Run, log_path: []const u8) void {
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    run.counts = .{ .status = -3 };
    const argv = crane_cdp.argv(arena, options.crane, craneFlags(arena, options.wpt_root) catch return) catch return;
    const cwd = std.Io.Dir.cwd();
    const log_file = cwd.createFile(io, log_path, .{}) catch return;
    defer cwd.deleteFile(io, log_path) catch {};
    var waiter: Waiter = .{ .io = io, .child = std.process.spawn(io, .{
        .argv = argv,
        .stdin = .ignore,
        .stdout = .{ .file = log_file },
        .stderr = .{ .file = log_file },
        .pgid = 0,
    }) catch {
        log_file.close(io);
        return;
    } };
    log_file.close(io);
    const pid: i32 = waiter.child.id.?;
    const wait_thread = std.Thread.spawn(.{}, Waiter.wait, .{&waiter}) catch {
        signalGroup(pid, .KILL);
        if (waiter.child.wait(io)) |_| {} else |_| {}
        return;
    };
    var output: std.Io.Writer.Allocating = .init(allocator);
    defer output.deinit();
    var talk: crane_cdp.Conversation = .{
        .gpa = allocator,
        .io = io,
        .log_path = log_path,
        .out = &output.writer,
        .script = .{ .url = run.url, .timeout_ms = options.timeout_ms, .expressions = &.{collector} },
        .exited = &waiter.done,
    };
    const talker = std.Thread.spawn(.{}, crane_cdp.Conversation.run, .{&talk}) catch null;
    // The load and the evaluation each within --timeout, and a margin for
    // the crane's start and its end; a crane whose conversation is over
    // has its grace to exit.
    const deadline_ms = 2 * options.timeout_ms + 30_000;
    var waited: u64 = 0;
    var talk_ended_at: ?u64 = if (talker == null) 0 else null;
    while (!waiter.done.load(.acquire) and waited < deadline_ms) : (waited += 100) {
        waiter.waitFor(100);
        if (talker == null or talk.done.load(.acquire)) {
            if (talk_ended_at) |at| {
                if (waited - at >= close_grace_ms) break;
            } else talk_ended_at = waited;
        }
    }
    // Killed at the deadline while the page still ran (-4); a crane that
    // would not exit after its conversation is ended too, its counts kept.
    const killed = !waiter.done.load(.acquire) and talk_ended_at == null;
    if (!waiter.done.load(.acquire)) {
        signalGroup(pid, .TERM);
        waiter.waitFor(5000);
        if (!waiter.done.load(.acquire)) {
            signalGroup(pid, .KILL);
            waiter.waitFor(10000);
        }
    }
    wait_thread.join();
    if (talker) |t| t.join();
    const log = cwd.readFileAlloc(io, log_path, arena, .limited(64 << 20)) catch "";
    const problem = (talk.problem(arena) catch null) orelse "";
    run.counts = if (killed) .{ .status = -4 } else parseOutput(output.written());
    run.output = std.mem.concat(allocator, u8, &.{ output.written(), "\n--- the crane's log ---\n", log, if (problem.len > 0) "\n--- " else "", problem }) catch &.{};
}

/// Writes `path` once the fake crane has answered Browser.close: the
/// stand-in crane exits on it, as a crane exits on Browser.close.
fn closeWhenClosed(fake: *crane_cdp.FakeCrane, path: []const u8) void {
    while (!fake.closed.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(10), .awake) catch {};
    std.Io.Dir.cwd().writeFile(std.testing.io, .{ .sub_path = path, .data = "" }) catch {};
}

test "a run: a crane on the test URL, the collector evaluated over CDP, its @@WPT line counted, the crane's log kept and deleted" {
    const testing = std.testing;
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const dir = try tmp.dir.realPathFileAlloc(io, ".", a);
    const closed = try std.fmt.allocPrint(a, "{s}/CLOSED", .{dir});
    const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(0) };
    var fake: crane_cdp.FakeCrane = .{ .io = io, .listener = try address.listen(io, .{ .reuse_address = true }), .result_line = "@@WPT {\"status\":0,\"tests\":[0,0,1,3]}" };
    try fake.start();
    const closer = try std.Thread.spawn(.{}, closeWhenClosed, .{ &fake, closed });
    // A stand-in crane: its arguments ignored, its banner on stderr, then
    // it runs until the browser is closed.
    var banner_buf: [256]u8 = undefined;
    const script = try std.fmt.allocPrint(a, "#!/bin/sh\nprintf '%s' '{s}' >&2\nwhile [ ! -e '{s}' ]; do sleep 0.05; done\n", .{ try fake.banner(&banner_buf), closed });
    try tmp.dir.writeFile(io, .{ .sub_path = "crane", .data = script, .flags = .{ .permissions = .executable_file } });
    const options: Options = .{ .crane = try std.fmt.allocPrint(a, "{s}/crane", .{dir}), .list = "l", .journal = "j", .out = dir, .timeout_ms = 10_000 };
    var run: Run = .{ .source = 0, .url = try a.dupe(u8, "http://web-platform.test:8000/dom/x.html") };
    const log_path = try std.fmt.allocPrint(a, "{s}/crane-0.log", .{dir});
    runCrane(testing.allocator, io, &options, &run, log_path);
    defer testing.allocator.free(run.output);
    closer.join();
    fake.join();
    try testing.expectEqual(@as(i32, 0), run.counts.status);
    try testing.expectEqual(@as(u32, 2), run.counts.passed);
    try testing.expectEqual(@as(u32, 1), run.counts.failed);
    try testing.expectEqual(@as(u32, 1), run.counts.notrun);
    try testing.expectEqualStrings("http://web-platform.test:8000/dom/x.html", fake.navigated[0..fake.navigated_len]);
    // The collector was evaluated as a typed line: REPL mode, awaited.
    const params = fake.evaluate_params[0][0..fake.evaluate_lens[0]];
    try testing.expect(std.mem.indexOf(u8, params, "\"expression\":\"await new Promise(resolve => {") != null);
    try testing.expect(std.mem.indexOf(u8, params, "\"replMode\":true,\"awaitPromise\":true") != null);
    // The output keeps the crane's log; the log file itself is gone.
    try testing.expect(std.mem.indexOf(u8, run.output, crane_cdp.listening_line) != null);
    try testing.expectError(error.FileNotFound, std.Io.Dir.cwd().access(io, log_path, .{}));
}

// ============================================================================
// The journal
// ============================================================================

const JournalEntry = struct {
    status: []const u8,
    counts: Counts,
};

fn readJournal(arena: std.mem.Allocator, io: std.Io, path: []const u8) !std.StringHashMapUnmanaged(JournalEntry) {
    const text = try std.Io.Dir.cwd().readFileAlloc(io, path, arena, .unlimited);
    var map: std.StringHashMapUnmanaged(JournalEntry) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    const Record = struct { path: []const u8, status: []const u8 = "", passed: u32 = 0, failed: u32 = 0, timed_out: u32 = 0, notrun: u32 = 0 };
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        const record = std.json.parseFromSliceLeaky(Record, arena, line, .{ .ignore_unknown_fields = true }) catch continue;
        // The latest record of a file wins, as the progress report takes it.
        try map.put(arena, record.path, .{ .status = record.status, .counts = .{
            .passed = record.passed,
            .failed = record.failed,
            .timed_out = record.timed_out,
            .notrun = record.notrun,
        } });
    }
    return map;
}

// ============================================================================
// Hints: the known differences of the two hosts' setup
// ============================================================================

/// What a source uses that the runner's host supplies and the console's does
/// not: testdriver's actions (wptrunner's testdriver-extra.js, which the
/// runner answers as a WebDriver client of Crane's remote end:
/// tests/wpt_runner/testdriver_client.zig) and the testing platform's media
/// and image backends. (TestUtils was one until GitHub #601: the crane is
/// now given the runner's switch, `craneFlags`.)
fn hintsOf(source: []const u8, out: *std.Io.Writer) !void {
    const hints = [_]struct { needle: []const u8, name: []const u8 }{
        .{ .needle = "testdriver", .name = "testdriver" },
        .{ .needle = "<video", .name = "media" },
        .{ .needle = "<audio", .name = "media" },
        .{ .needle = "HTMLMediaElement", .name = "media" },
        .{ .needle = "<img", .name = "image" },
        .{ .needle = "\"img-tag\"", .name = "image" },
        .{ .needle = "createImageBitmap", .name = "image" },
        .{ .needle = "new Image(", .name = "image" },
    };
    var first = true;
    var said: [hints.len]bool = @splat(false);
    for (hints, 0..) |hint, i| {
        if (std.mem.indexOf(u8, source, hint.needle) == null) continue;
        var repeated = false;
        for (hints[0..i], 0..) |earlier, j| if (said[j] and std.mem.eql(u8, earlier.name, hint.name)) {
            repeated = true;
        };
        said[i] = true;
        if (repeated) continue;
        try out.print("{s}{s}", .{ if (first) "" else ",", hint.name });
        first = false;
    }
}

// ============================================================================
// main
// ============================================================================

const Work = struct {
    allocator: std.mem.Allocator,
    io: std.Io,
    options: *const Options,
    runs: []Run,
    /// Where each run's crane log is while it runs.
    logs_dir: []const u8,
    next: std.atomic.Value(usize) = .init(0),
    done: std.atomic.Value(usize) = .init(0),

    fn worker(self: *Work) void {
        while (true) {
            const index = self.next.fetchAdd(1, .monotonic);
            if (index >= self.runs.len) return;
            const log_path = std.fmt.allocPrint(self.allocator, "{s}/crane-{d}.log", .{ self.logs_dir, index }) catch return;
            defer self.allocator.free(log_path);
            runCrane(self.allocator, self.io, self.options, &self.runs[index], log_path);
            const finished = self.done.fetchAdd(1, .monotonic) + 1;
            if (finished % 25 == 0) std.debug.print("console_parity: {d}/{d} runs\n", .{ finished, self.runs.len });
        }
    }
};

pub fn main(init: std.process.Init) !u8 {
    const allocator = init.gpa;
    const arena = init.arena.allocator();
    const io = init.io;
    const argv = try init.minimal.args.toSlice(arena);
    const args = try arena.alloc([]const u8, argv.len -| 1);
    for (args, 0..) |*arg, i| arg.* = argv[i + 1];
    const options = parseOptions(args) catch {
        std.debug.print("{s}", .{usage});
        return 2;
    };
    const cwd = std.Io.Dir.cwd();

    // The sources, their runs.
    const list_text = try cwd.readFileAlloc(io, options.list, arena, .unlimited);
    var sources: std.ArrayListUnmanaged([]const u8) = .empty;
    var source_texts: std.ArrayListUnmanaged([]const u8) = .empty;
    var runs: std.ArrayListUnmanaged(Run) = .empty;
    var lines = std.mem.splitScalar(u8, list_text, '\n');
    while (lines.next()) |raw| {
        const path = std.mem.trim(u8, raw, " \t\r");
        if (path.len == 0 or path[0] == '#') continue;
        const file_path = try std.fs.path.join(arena, &.{ options.wpt_root, path });
        const content = cwd.readFileAlloc(io, file_path, arena, .unlimited) catch {
            std.debug.print("console_parity: {s}: not readable under {s}\n", .{ path, options.wpt_root });
            continue;
        };
        var parsed = test_parser.parseTestFile(arena, path, content) catch continue;
        defer parsed.deinit();
        const index = sources.items.len;
        try sources.append(arena, path);
        try source_texts.append(arena, content);
        for (parsed.metadata.globals.items) |global| {
            if (!global.isImplemented()) continue;
            for (parsed.metadata.variantsOrDefault()) |variant| {
                try runs.append(arena, .{ .source = index, .url = try testUrl(arena, path, global, variant) });
            }
        }
    }
    if (sources.items.len == 0 or runs.items.len == 0) {
        std.debug.print("console_parity: no runs (sources {d}, runs {d})\n", .{ sources.items.len, runs.items.len });
        return 2;
    }
    var journal = try readJournal(arena, io, options.journal);
    _ = &journal;
    std.debug.print("console_parity: {d} sources, {d} runs, {d} at once\n", .{ sources.items.len, runs.items.len, options.jobs });

    try cwd.createDirPath(io, options.out);
    const running_dir = try std.fs.path.join(arena, &.{ options.out, "running" });
    try cwd.createDirPath(io, running_dir);
    var work: Work = .{ .allocator = allocator, .io = io, .options = &options, .runs = runs.items, .logs_dir = running_dir };
    const threads = try arena.alloc(std.Thread, options.jobs);
    for (threads) |*thread| thread.* = try std.Thread.spawn(.{}, Work.worker, .{&work});
    for (threads) |thread| thread.join();
    defer for (runs.items) |run| allocator.free(run.output);
    cwd.deleteDir(io, running_dir) catch {};

    // Per source: the crane's sum, the journal's.
    const console_counts = try arena.alloc(Counts, sources.items.len);
    @memset(console_counts, .{});
    for (runs.items) |run| console_counts[run.source].add(run.counts);

    try cwd.createDirPath(io, options.out);
    const logs_dir = try std.fs.path.join(arena, &.{ options.out, "logs" });
    try cwd.createDirPath(io, logs_dir);
    var tsv: std.Io.Writer.Allocating = .init(arena);
    var summary: std.Io.Writer.Allocating = .init(arena);
    try tsv.writer.writeAll("source\trunner_status\trunner_passed\trunner_total\tconsole_status\tconsole_passed\tconsole_total\tdiff\thints\n");
    var same: usize = 0;
    var fewer: usize = 0;
    var more: usize = 0;
    var missing: usize = 0;
    var runner_passed: u64 = 0;
    var console_passed: u64 = 0;
    var differences: std.Io.Writer.Allocating = .init(arena);
    for (sources.items, 0..) |source, i| {
        const counts = console_counts[i];
        var hints: std.Io.Writer.Allocating = .init(arena);
        try hintsOf(source_texts.items[i], &hints.writer);
        const entry = journal.get(source) orelse {
            missing += 1;
            try tsv.writer.print("{s}\t-\t-\t-\t{d}\t{d}\t{d}\t-\t{s}\n", .{ source, counts.status, counts.passed, counts.total(), hints.written() });
            continue;
        };
        runner_passed += entry.counts.passed;
        console_passed += counts.passed;
        const diff = @as(i64, counts.passed) - @as(i64, entry.counts.passed);
        try tsv.writer.print("{s}\t{s}\t{d}\t{d}\t{d}\t{d}\t{d}\t{d}\t{s}\n", .{ source, entry.status, entry.counts.passed, entry.counts.total(), counts.status, counts.passed, counts.total(), diff, hints.written() });
        if (diff == 0) {
            same += 1;
            continue;
        }
        if (diff < 0) fewer += 1 else more += 1;
        try differences.writer.print("{d:>5}  {s}  (runner {s} {d}/{d}, console status {d} {d}/{d}){s}{s}\n", .{ diff, source, entry.status, entry.counts.passed, entry.counts.total(), counts.status, counts.passed, counts.total(), if (hints.written().len > 0) "  hints: " else "", hints.written() });
        // The page's output and the crane's log for each run of the source.
        for (runs.items, 0..) |run, r| {
            if (run.source != i) continue;
            const name = try std.fmt.allocPrint(arena, "{s}/{d}.txt", .{ logs_dir, r });
            var log: std.Io.Writer.Allocating = .init(arena);
            try log.writer.print("{s}\n{s}\n", .{ run.url, run.output });
            try cwd.writeFile(io, .{ .sub_path = name, .data = log.written() });
            try differences.writer.print("         log {s}\n", .{name});
        }
    }
    try summary.writer.print(
        \\console parity: {d} sources ({d} runs) in {s}
        \\journal: {s}
        \\same passing count: {d}; console fewer: {d}; console more: {d}; not in the journal: {d}
        \\passing subtests: runner {d}, console {d}
        \\
        \\differences (console - runner):
        \\{s}
    , .{ sources.items.len, runs.items.len, options.crane, options.journal, same, fewer, more, missing, runner_passed, console_passed, differences.written() });
    const tsv_path = try std.fs.path.join(arena, &.{ options.out, "parity.tsv" });
    try cwd.writeFile(io, .{ .sub_path = tsv_path, .data = tsv.written() });
    const summary_path = try std.fs.path.join(arena, &.{ options.out, "summary.txt" });
    try cwd.writeFile(io, .{ .sub_path = summary_path, .data = summary.written() });
    std.debug.print("{s}", .{summary.written()[0 .. std.mem.indexOf(u8, summary.written(), "differences") orelse summary.written().len]});
    return 0;
}
