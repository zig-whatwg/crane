//! `fw_matrix run`: each suite's pages in Crane, the result read from the
//! framework's own report, one journal record per test and per page
//! (tmp/plans/framework-matrix-plan.md, section 2.1).
//!
//! Per suite: a static server over its fetched tree (server.zig) - or the
//! project's own test server where the manifest names one (external.zig:
//! jQuery's jtr serve under the pinned Node) - then per page a FRESH crane
//! (`crane --remote-debugging-port=0 --mcp-port=off`), driven over the
//! Chrome DevTools Protocol as a test runner drives a browser
//! (tools/crane_cdp.zig; GitHub #549 retired the console that took typed
//! input): the page is opened with Page.navigate, its load waited for, then
//! the reader's two expressions (readers.zig) are evaluated in it as Chrome
//! DevTools' console evaluates a typed line - the wait, then the read - and
//! the page's console output (Runtime.consoleAPICalled, exceptionThrown) is
//! written to `<suite>-<page>.out` the way the console printed it; the
//! crane's own log goes to `.err` (its head and tail kept: `capLog`). The
//! page is opened the way a user opens
//! it and read the way a user reads it in DevTools; the harness injects
//! nothing and edits no upstream file (jQuery's own server adds its runner's
//! listeners.js to test/'s page, as it does for every browser; without a
//! reportId in the URL that script returns at once). The exclusion list becomes the framework's
//! own URL filter (exclusions.zig), so excluded tests never run, and each is
//! journaled as NOTRUN with its kind and reason. At most `parallel` cranes
//! at once (perf_bench's shape: a process per page, its own process group,
//! Browser.close, else SIGTERM then SIGKILL to end it).
//!
//! A page's outcome:
//!   OK       the framework's final summary was read and its own counts
//!            agree with the per-test list;
//!   TIMEOUT  the wait ended on the page's budget or a stall: the tests
//!            reported so far are kept, the rest of the page's due tests are
//!            TIMEOUT records;
//!   CRASH    the crane ended abnormally: its due tests unreported are
//!            CRASH records (none when nothing could be read);
//!   ERROR    no report, the counts disagree, or an exclusion names a test
//!            the page does not define (an upstream rename: the run fails).

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const manifest = @import("manifest.zig");
const exclusions = @import("exclusions.zig");
const readers = @import("readers.zig");
const journal = @import("journal.zig");
const server_mod = @import("server.zig");
const external = @import("external.zig");
const fetch = @import("fetch.zig");
const crane_cdp = @import("crane_cdp");

pub const Config = struct {
    suites: []const manifest.Suite,
    frameworks_dir: []const u8,
    excluded_dir: []const u8,
    /// The crane binary; for a comparison run (`browser`), that browser's
    /// executable.
    console: []const u8,
    console_sha256: []const u8,
    crane_commit: []const u8,
    label: []const u8,
    generation: ?u32 = null,
    out_dir: []const u8,
    /// Only these page ids (all when null).
    pages: ?[]const []const u8 = null,
    /// The diagnosis run: no exclusion filter (the list is still checked).
    no_exclusions: bool = false,
    parallel: u32 = 2,
    stop_file: ?[]const u8 = null,
    /// The environment a project's own server starts from (the tool's).
    environ: ?*const std.process.Environ.Map = null,
    /// The comparison run: `console` is this browser's executable (headless
    /// Chrome), named so in every record; the page's result is QUnit's TAP
    /// on its console, read from its stderr (readers.parseChromeTap).
    browser: ?[]const u8 = null,
};

pub const Totals = struct {
    counts: journal.Counts = .{},
    pages: u32 = 0,
    pages_ok: u32 = 0,
    missing_exclusions: u32 = 0,
    stopped: bool = false,
};

/// What a page needs to start its own server: the fetched Bazel, its
/// environment, and the tree it runs in.
const PerPage = struct {
    server: manifest.ExternalServer,
    bazel: [2][]const u8,
    environ: *const std.process.Environ.Map,
    tree_abs: []const u8,
};

const Shared = struct {
    gpa: Allocator,
    io: Io,
    config: *const Config,
    suite: manifest.Suite,
    entries: []const exclusions.Entry,
    /// The page URLs' host and port.
    host: []const u8,
    port: u16,
    /// The project's own server, when it serves the pages.
    server: ?journal.ServerInfo,
    /// A server per page (the project's own Bazel target for each page):
    /// started by the page itself.
    per_page: ?PerPage = null,
    journal_file: Io.File,
    mutex: Io.Mutex = .init,
    next: std.atomic.Value(usize) = .init(0),
    pages: []const manifest.Page,
    totals: *Totals,
};

pub fn run(gpa: Allocator, io: Io, config: Config) !Totals {
    try Io.Dir.cwd().createDirPath(io, config.out_dir);
    const console_dir = try std.fmt.allocPrint(gpa, "{s}/console", .{config.out_dir});
    defer gpa.free(console_dir);
    try Io.Dir.cwd().createDirPath(io, console_dir);
    const journal_path = try std.fmt.allocPrint(gpa, "{s}/journal.jsonl", .{config.out_dir});
    defer gpa.free(journal_path);
    // A journal is one run's: a second run writes elsewhere, never into it.
    const journal_file = Io.Dir.cwd().createFile(io, journal_path, .{ .exclusive = true }) catch |err| {
        std.debug.print("fw_matrix: {s}: {t} (each run writes a journal of its own: pass a new --out)\n", .{ journal_path, err });
        return err;
    };
    defer journal_file.close(io);

    var totals: Totals = .{};
    for (config.suites) |suite| {
        if (totals.stopped) break;
        try runSuite(gpa, io, &config, suite, journal_file, &totals);
    }
    return totals;
}

fn stopRequested(io: Io, config: *const Config) bool {
    const f = config.stop_file orelse return false;
    Io.Dir.cwd().access(io, f, .{}) catch return false;
    return true;
}

fn runSuite(gpa: Allocator, io: Io, config: *const Config, suite: manifest.Suite, journal_file: Io.File, totals: *Totals) !void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // Ruling R6: a page that loads resources live from another origin runs
    // only when the manifest allows it.
    if (suite.remote.len > 0 and !suite.allow_live_loads) {
        std.debug.print("fw_matrix: {s}: its page loads {d} resource(s) from another origin and allow_live_loads is false\n", .{ suite.id, suite.remote.len });
        return error.LiveLoadsNotAllowed;
    }
    const tree = try std.fmt.allocPrint(arena, "{s}/{s}", .{ config.frameworks_dir, try manifest.treeName(arena, suite) });
    const stamp = try std.fmt.allocPrint(arena, "{s}/{s}", .{ tree, fetch.stamp_name });
    const have = Io.Dir.cwd().readFileAlloc(io, stamp, arena, .limited(256)) catch {
        std.debug.print("fw_matrix: {s}: {s} is not fetched (run `fw_matrix fetch` first)\n", .{ suite.id, tree });
        return error.NotFetched;
    };
    const want = try fetch.entryHash(arena, suite);
    if (!std.mem.eql(u8, std.mem.trim(u8, have, " \n"), &want)) {
        std.debug.print("fw_matrix: {s}: {s} was fetched for another manifest entry (run `fw_matrix fetch` again)\n", .{ suite.id, tree });
        return error.StaleFetch;
    }

    const list_path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ config.excluded_dir, suite.excluded });
    const list_text = try Io.Dir.cwd().readFileAlloc(io, list_path, arena, .limited(16 << 20));
    var pf: exclusions.ParseFailure = .{};
    const entries = exclusions.parse(arena, list_text, &pf) catch |err| {
        std.debug.print("{s}:{d}: {t}\n", .{ list_path, pf.line, err });
        return err;
    };
    try checkFileEntries(arena, io, tree, suite, entries, list_path);

    var pages: std.ArrayList(manifest.Page) = .empty;
    for (suite.pages) |p| {
        if (config.pages) |only| {
            var wanted = false;
            for (only) |o| if (std.mem.eql(u8, o, p.id)) {
                wanted = true;
            };
            if (!wanted) continue;
        }
        try pages.append(arena, p);
    }

    // The pages' server: the project's own when the manifest names one (its
    // Node and node_modules checked as fetched first), else the harness's
    // static server over the tree.
    var host: []const u8 = "127.0.0.1";
    var port: u16 = 0;
    var server_info: ?journal.ServerInfo = null;
    var static: ?*server_mod.Server = null;
    defer if (static) |s| s.stop();
    var project_server: ?*external.External = null;
    defer if (project_server) |s| {
        s.stop();
        std.debug.print("fw_matrix: {s}: its server stopped\n", .{suite.id});
    };
    var per_page: ?PerPage = null;
    if (suite.server) |s| if (manifest.serverPerPage(s)) {
        // Each page starts the project's own target that serves it (Angular:
        // `bazel run <target>_debug`, web-test-runner's manual mode).
        const bz = suite.bazel.?; // manifest.validate: "{bazel}" needs a Bazel
        const frameworks_abs = try Io.Dir.cwd().realPathFileAlloc(io, config.frameworks_dir, arena);
        const bazelisk = try fetch.fetchBazelisk(gpa, arena, io, frameworks_abs, bz);
        const env = try arena.create(std.process.Environ.Map);
        env.* = try fetch.bazelEnviron(arena, config.environ, frameworks_abs, bz);
        const tree_abs = try Io.Dir.cwd().realPathFileAlloc(io, tree, arena);
        const lock = Io.Dir.cwd().readFileAlloc(io, try std.fmt.allocPrint(arena, "{s}/MODULE.bazel.lock", .{tree_abs}), arena, .limited(64 << 20)) catch "";
        per_page = .{ .server = s, .bazel = try fetch.bazelArgv(arena, bazelisk, frameworks_abs), .environ = env, .tree_abs = tree_abs };
        host = s.host;
        server_info = .{ .name = s.name, .bazel = bz.version, .bazel_lock_sha256 = try arena.dupe(u8, &fetch.sha256Hex(lock)) };
        std.debug.print("fw_matrix: {s} ({s} {s}): {d} page(s), each served by its own target ({s}, Bazel {s}) from {s}\n", .{ suite.id, suite.title, suite.version, pages.items.len, s.name, bz.version, tree });
    };
    if (per_page != null) {} else if (suite.server) |s| {
        const node = suite.node.?; // manifest.validate: a server needs Node
        const node_dir = try fetch.nodeDirChecked(arena, io, config.frameworks_dir, node);
        const tree_abs = try Io.Dir.cwd().realPathFileAlloc(io, tree, arena);
        const node_modules = try fetch.checkNodeModules(gpa, io, tree_abs);
        const npm_cache = try std.fmt.allocPrint(arena, "{s}/downloads/npm-cache", .{try Io.Dir.cwd().realPathFileAlloc(io, config.frameworks_dir, arena)});
        const env = try arena.create(std.process.Environ.Map);
        env.* = try fetch.nodeEnviron(arena, config.environ, try std.fmt.allocPrint(arena, "{s}/bin", .{node_dir}), npm_cache);
        project_server = try external.External.start(gpa, io, .{
            .argv = s.argv,
            .cwd = tree_abs,
            .environ = env,
            .ready_path = s.ready_path,
            .ready_ms = @as(u64, s.ready_s) * 1000,
            .log_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-server.log", .{ config.out_dir, suite.id }),
            .pid_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-server.pid", .{ config.out_dir, suite.id }),
        });
        host = s.host;
        port = project_server.?.port();
        server_info = .{ .name = s.name, .node = node.version, .node_modules_sha256 = try arena.dupe(u8, &node_modules) };
        std.debug.print("fw_matrix: {s} ({s} {s}): {d} page(s), served by the project's own server ({s}, Node {s}, pid {d}) from {s} at {s}:{d}\n", .{ suite.id, suite.title, suite.version, pages.items.len, s.name, node.version, project_server.?.pid, tree, host, port });
    } else {
        static = try server_mod.Server.start(gpa, io, .{ .root = tree, .overlays = try serverOverlays(arena, suite) });
        port = static.?.port();
        std.debug.print("fw_matrix: {s} ({s} {s}): {d} page(s), served from {s} on 127.0.0.1:{d}\n", .{ suite.id, suite.title, suite.version, pages.items.len, tree, port });
    }

    var shared: Shared = .{
        .gpa = gpa,
        .io = io,
        .config = config,
        .suite = suite,
        .entries = entries,
        .host = host,
        .port = port,
        .server = server_info,
        .per_page = per_page,
        .journal_file = journal_file,
        .pages = pages.items,
        .totals = totals,
    };
    const n_workers = @max(1, @min(config.parallel, @as(u32, @intCast(pages.items.len))));
    var threads: [16]std.Thread = undefined;
    const n = @min(n_workers, threads.len);
    for (threads[0..n]) |*t| t.* = try std.Thread.spawn(.{}, worker, .{&shared});
    for (threads[0..n]) |t| t.join();
}

/// A per-page server's command: "{bazel}" becomes the fetched Bazel (two
/// arguments: bazelisk and its output root), "{target}" the page's target;
/// "{port}" is left for the server's start.
pub fn pageServerArgv(arena: Allocator, argv: []const []const u8, bazel: [2][]const u8, target: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (argv) |arg| {
        if (std.mem.eql(u8, arg, manifest.bazel_placeholder)) {
            try out.appendSlice(arena, &bazel);
            continue;
        }
        try out.append(arena, try std.mem.replaceOwned(u8, arena, arg, manifest.target_placeholder, target));
    }
    return out.items;
}

/// The suite's overlays as the server takes them (directories relative to
/// the repository root the tool runs in).
pub fn serverOverlays(arena: Allocator, suite: manifest.Suite) ![]const server_mod.Overlay {
    const out = try arena.alloc(server_mod.Overlay, suite.overlay.len);
    for (suite.overlay, out) |o, *s| s.* = .{ .prefix = o.prefix, .dir = o.dir };
    return out;
}

/// Each `[file:<path>]` entry (a file the project runs only through its
/// Node runner) must exist in the tree and be loaded by none of the pages.
fn checkFileEntries(arena: Allocator, io: Io, tree: []const u8, suite: manifest.Suite, entries: []const exclusions.Entry, list_path: []const u8) !void {
    var bad = false;
    for (entries) |e| {
        if (!e.file) continue;
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ tree, e.id });
        Io.Dir.cwd().access(io, path, .{}) catch {
            std.debug.print("{s}:{d}: [file:{s}] is not in the tree: renamed or removed upstream\n", .{ list_path, e.line, e.id });
            bad = true;
            continue;
        };
        for (suite.pages) |p| {
            const page_file = try manifest.pageFile(arena, p.path);
            const html = try Io.Dir.cwd().readFileAlloc(io, try std.fmt.allocPrint(arena, "{s}/{s}", .{ tree, page_file }), arena, .limited(16 << 20));
            const base = std.fs.path.basename(e.id);
            if (std.mem.indexOf(u8, html, base) != null) {
                std.debug.print("{s}:{d}: [file:{s}] is loaded by {s}: it runs in the browser page now\n", .{ list_path, e.line, e.id, page_file });
                bad = true;
            }
        }
    }
    if (bad) return error.ExclusionListOutOfDate;
}

fn worker(shared: *Shared) void {
    while (true) {
        const i = shared.next.fetchAdd(1, .acq_rel);
        if (i >= shared.pages.len) return;
        if (stopRequested(shared.io, shared.config)) {
            shared.mutex.lockUncancelable(shared.io);
            defer shared.mutex.unlock(shared.io);
            if (!shared.totals.stopped) std.debug.print("fw_matrix: the stop file is there: no further page starts\n", .{});
            shared.totals.stopped = true;
            return;
        }
        runPage(shared, shared.pages[i]) catch |err| {
            std.debug.print("fw_matrix: {s} {s}: {t}\n", .{ shared.suite.id, shared.pages[i].id, err });
        };
    }
}

/// How the console ended.
const ConsoleEnd = struct {
    term: ?std.process.Child.Term,
    killed: bool,
    /// Ended because the stop file appeared: the page is not recorded.
    stopped: bool = false,
    /// A browser ended by the harness once its page's run had ended: the
    /// normal end of a browser that never exits by itself.
    at_end: bool = false,
    /// Ended because the output it is read from stopped growing for the
    /// page's stall time before its report appeared.
    stalled: bool = false,
    wall_ms: u64,
    /// A crane's CDP conversation that ended early on its own (not because
    /// the harness ended the crane): where and why.
    problem: ?[]const u8 = null,

    fn text(e: ConsoleEnd, arena: Allocator) ![]const u8 {
        if (e.term) |t| {
            const s = try std.fmt.allocPrint(arena, "{f}", .{t});
            if (e.at_end) return std.fmt.allocPrint(arena, "{s} (ended by the harness after the page's run ended)", .{s});
            return if (e.killed) std.fmt.allocPrint(arena, "{s} (ended by the harness at its deadline)", .{s}) else s;
        }
        return "unknown";
    }

    fn clean(e: ConsoleEnd) bool {
        if (e.at_end) return true;
        const t = e.term orelse return false;
        return !e.killed and t == .exited and t.exited == 0;
    }
};

const Waiter = external.Waiter;
const signalGroup = external.signalGroup;

/// When the harness ends a browser whose page's report is its console
/// output: a browser that never exits by itself, once its stderr holds the
/// end of QUnit's TAP; a crane on a Jasmine page, once the page's output
/// holds Jasmine's summary.
const Until = enum { exit, tap_on_stderr, jasmine_in_output };

/// How long a crane has to exit after its conversation ended (Browser.close,
/// or a conversation that could not go on) before the harness ends it.
const close_grace_ms: u64 = 10_000;

/// How much of a crane's log (`.err`) a page's run keeps: its head - the
/// banner, the endpoint, the start - and its tail - the end, a crash's
/// banner. A crane logs every console message of its page there, which
/// `.out` already holds from CDP, so a chatty page's log ran to megabytes
/// (htmx's 9.7 MB, GitHub #549 batch 3c's proof run).
const log_keep_head: usize = 64 * 1024;
const log_keep_tail: usize = 192 * 1024;

/// Cut the log at `path` to its first `head` and last `tail` bytes, each at
/// a line's end, with one line between them naming how much was cut. A log
/// within `head + tail` bytes is left as it is.
fn capLog(gpa: Allocator, io: Io, path: []const u8, head: usize, tail: usize) !void {
    const text = try Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(2 << 30));
    defer gpa.free(text);
    if (text.len <= head + tail) return;
    // The head up to its last whole line, the tail from its first.
    const head_end = if (std.mem.lastIndexOfScalar(u8, text[0..head], '\n')) |i| i + 1 else head;
    const tail_start = if (std.mem.indexOfScalarPos(u8, text, text.len - tail, '\n')) |i| i + 1 else text.len - tail;
    const file = try Io.Dir.cwd().createFile(io, path, .{});
    defer file.close(io);
    var buffer: [64 * 1024]u8 = undefined;
    var writer = file.writerStreaming(io, &buffer);
    try writer.interface.writeAll(text[0..head_end]);
    try writer.interface.print("[fw_matrix: {d} bytes of the crane's log cut here; the page's output is in .out]\n", .{tail_start - head_end});
    try writer.interface.writeAll(text[tail_start..]);
    try writer.interface.flush();
}

/// One browser on one page: `argv`, ended by the harness at `deadline_ms`,
/// or as `until` says. With a `script` it is a crane driven over CDP: its
/// stdout and stderr go to `err_path` (its own log, where its endpoint is
/// printed) and the conversation (crane_cdp.Conversation, on a thread of
/// its own) writes the page's output to `out_path`; otherwise the browser's
/// stdout goes to `out_path` and its stderr to `err_path`. Stdin is
/// /dev/null.
fn runConsole(gpa: Allocator, arena: Allocator, io: Io, argv: []const []const u8, out_path: []const u8, err_path: []const u8, deadline_ms: u64, stop_file: ?[]const u8, until: Until, stall_ms: u64, script: ?crane_cdp.Script) !ConsoleEnd {
    const out_file = try Io.Dir.cwd().createFile(io, out_path, .{});
    defer out_file.close(io);
    const err_file = try Io.Dir.cwd().createFile(io, err_path, .{});
    defer err_file.close(io);
    const t0 = Io.Timestamp.now(io, .awake);
    var w: Waiter = .{ .io = io, .child = try std.process.spawn(io, .{
        .argv = argv,
        .stdin = .ignore,
        .stdout = .{ .file = if (script != null) err_file else out_file },
        .stderr = .{ .file = err_file },
        .pgid = 0,
    }) };
    // The pid before the waiter owns the Child (perf_bench runner.zig).
    const pid: i32 = w.child.id.?;
    const thread = try std.Thread.spawn(.{}, Waiter.wait, .{&w});
    var out_buffer: [64 * 1024]u8 = undefined;
    var out_writer = out_file.writerStreaming(io, &out_buffer);
    var talk: ?crane_cdp.Conversation = if (script) |sc| .{ .gpa = gpa, .io = io, .log_path = err_path, .out = &out_writer.interface, .script = sc, .exited = &w.done } else null;
    const talker: ?std.Thread = if (talk) |*t| (std.Thread.spawn(.{}, crane_cdp.Conversation.run, .{t}) catch |err| {
        signalGroup(pid, .KILL);
        thread.join();
        return err;
    }) else null;
    // Wait in one-second steps, so a stop file (a host's CLOSING NOTICE)
    // ends the browser within a second.
    var waited: u64 = 0;
    var stopped = false;
    var at_end = false;
    var stalled = false;
    var last_len: usize = 0;
    var grew_at: u64 = 0;
    var talk_ended_at: ?u64 = null;
    while (!w.done.load(.acquire) and waited < deadline_ms) : (waited += 1000) {
        w.waitFor(@min(1000, deadline_ms - waited));
        if (stop_file) |f| if (Io.Dir.cwd().access(io, f, .{})) {
            stopped = true;
            break;
        } else |_| {};
        // A crane whose conversation is over exits; one that does not is
        // ended once its grace is over.
        if (talk) |*t| if (t.done.load(.acquire)) {
            if (talk_ended_at) |at| {
                if (waited - at >= close_grace_ms) break;
            } else talk_ended_at = waited;
        };
        if (until != .exit) {
            var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
            defer arena_state.deinit();
            const a = arena_state.allocator();
            const text = Io.Dir.cwd().readFileAlloc(io, if (until == .tap_on_stderr) err_path else out_path, a, .limited(1 << 30)) catch "";
            const ended = switch (until) {
                .exit => unreachable,
                .tap_on_stderr => readers.tapEnded(a, text) catch false,
                .jasmine_in_output => readers.jasmineEnded(a, text) catch false,
            };
            if (ended) {
                at_end = true;
                break;
            }
            // Nothing new for the stall time: the run is not progressing.
            if (text.len != last_len) {
                last_len = text.len;
                grew_at = waited;
            } else if (waited - grew_at >= stall_ms) {
                stalled = true;
                break;
            }
        }
    }
    var killed = false;
    if (!w.done.load(.acquire)) {
        killed = true;
        signalGroup(pid, .TERM);
        w.waitFor(5000);
        if (!w.done.load(.acquire)) {
            signalGroup(pid, .KILL);
            w.waitFor(10000);
        }
    }
    thread.join();
    // The crane is gone, so is its socket: the conversation ends.
    if (talker) |t| t.join();
    out_writer.interface.flush() catch {};
    const wall: u64 = @intCast(@max(0, t0.durationTo(Io.Timestamp.now(io, .awake)).toMilliseconds()));
    // A conversation that ended early on its own, not at the harness's end
    // of the crane.
    const problem: ?[]const u8 = if (talk) |*t| (if (t.stage != .closed and !(killed and talk_ended_at == null) and !stopped and !at_end) try t.problem(arena) else null) else null;
    return .{ .term = w.term, .killed = killed and !at_end, .stopped = stopped, .at_end = at_end, .stalled = stalled, .wall_ms = wall, .problem = problem };
}

/// The tests `defined` that belong to a page: a QUnit module page's module
/// (compared lower-cased, as QUnit's module filter does), else all.
fn definedForPage(arena: Allocator, defined: []const []const u8, module: ?[]const u8) ![]const []const u8 {
    const m = module orelse return defined;
    var out: std.ArrayList([]const u8) = .empty;
    for (defined) |d| {
        const dm = exclusions.qunitModule(d) orelse continue;
        if (std.ascii.eqlIgnoreCase(dm, m)) try out.append(arena, d);
    }
    return out.items;
}

/// The first line of a console's output that begins "Error: " or another
/// "<Name>Error: " (an error the page's framework logged), trimmed.
fn firstErrorLine(output: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, output, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        const colon = std.mem.indexOf(u8, line, "Error: ") orelse continue;
        const name = line[0 .. colon + "Error".len];
        var ok = true;
        for (name) |c| ok = ok and std.ascii.isAlphanumeric(c);
        if (ok) return line[0..@min(line.len, 300)];
    }
    return null;
}

/// The lines of the page's output that report an uncaught exception or an
/// unhandled rejection (crane_cdp writes them as the console printed them,
/// beginning "Uncaught ").
fn uncaughtLines(arena: Allocator, output: []const u8, into: *std.ArrayList([]const u8)) !void {
    var it = std.mem.splitScalar(u8, output, '\n');
    while (it.next()) |line| {
        if (into.items.len >= journal.max_errors) return;
        // At the line's start, or after a "[frame <url>] " / "[worker
        // <url>] " mark - never inside the page's own log text.
        const at = std.mem.indexOf(u8, line, "Uncaught ") orelse continue;
        if (at != 0 and !(line[0] == '[' and at >= 2 and line[at - 2] == ']' and line[at - 1] == ' ')) continue;
        try into.append(arena, try arena.dupe(u8, line[at..@min(line.len, at + 500)]));
    }
}

fn runPage(shared: *Shared, page: manifest.Page) !void {
    const gpa = shared.gpa;
    const io = shared.io;
    const config = shared.config;
    const suite = shared.suite;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // The page's entries: every kind for the existence check, the manifest's
    // skip_kinds for the filter (none in a diagnosis run).
    const all_kinds = [_]exclusions.Kind{ .rendering, .needs_server, .needs_node_build, .node_runner_only };
    const page_entries = try exclusions.forPage(arena, shared.entries, page.module, &all_kinds);
    // A page that takes no filter (web-test-runner's, Angular) runs every
    // test; its listed tests are classified after the run instead.
    const after_run = suite.reader == .jasmine_console;
    const classified = if (after_run and !config.no_exclusions) page_entries else &[_]exclusions.Entry{};
    const applied = if (config.no_exclusions or after_run) &[_]exclusions.Entry{} else try exclusions.forPage(arena, shared.entries, page.module, suite.skip_kinds);
    const query = try exclusions.filterQuery(arena, suite.reader, applied);
    // A page served by its own target: the project's server for it, started
    // now and stopped when the page ends.
    var port = shared.port;
    var page_server: ?*external.External = null;
    defer if (page_server) |srv| srv.stop();
    var server_info = shared.server;
    if (shared.per_page) |pp| {
        const target = page.target.?; // manifest.validate
        page_server = try external.External.start(gpa, io, .{
            .argv = try pageServerArgv(arena, pp.server.argv, pp.bazel, target),
            .cwd = pp.tree_abs,
            .environ = pp.environ,
            .ready_path = pp.server.ready_path,
            .ready_ms = @as(u64, pp.server.ready_s) * 1000,
            .log_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-{s}-server.log", .{ config.out_dir, suite.id, page.id }),
            .pid_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-{s}-server.pid", .{ config.out_dir, suite.id, page.id }),
        });
        port = page_server.?.port();
        if (server_info) |*si| si.target = target;
    }
    const url = try std.fmt.allocPrint(arena, "http://{s}:{d}/{s}", .{ shared.host, port, try exclusions.withQuery(arena, page.path, query) });

    const budget_ms: u64 = @as(u64, suite.page_budget_s) * 1000;
    const stall_ms: u64 = @as(u64, suite.page_stall_s) * 1000;
    const exprs = try readers.expressions(arena, suite.reader, budget_ms, stall_ms);
    const out_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-{s}.out", .{ config.out_dir, suite.id, page.id });
    const err_path = try std.fmt.allocPrint(arena, "{s}/console/{s}-{s}.err", .{ config.out_dir, suite.id, page.id });
    // A browser for the comparison column: headless, a profile of its own
    // deleted after, its console on stderr (lesson workflow-headless-chromes-
    // console-log-carries-a-pages-tap.md); the page's run read from there.
    const profile = try std.fmt.allocPrint(arena, "{s}/console/{s}-{s}.profile", .{ config.out_dir, suite.id, page.id });
    defer if (config.browser != null) Io.Dir.cwd().deleteTree(io, profile) catch {};
    const browser_argv = [_][]const u8{
        config.console,                                                   "--headless=new",             "--no-first-run",          "--no-default-browser-check",
        "--disable-background-networking",                                "--disable-component-update", "--enable-logging=stderr", "--log-level=0",
        try std.fmt.allocPrint(arena, "--user-data-dir={s}", .{profile}), url,
    };
    // A crane: its page's load, then the wait and the read, each waited for
    // at most the budget and a minute (the console's --timeout was); the
    // whole run within the budget and two minutes.
    const crane_expressions: []const []const u8 = if (exprs.read) |read| try arena.dupe([]const u8, &.{ exprs.wait, read }) else try arena.dupe([]const u8, &.{exprs.wait});
    const end = if (config.browser != null)
        try runConsole(gpa, arena, io, &browser_argv, out_path, err_path, budget_ms, config.stop_file, .tap_on_stderr, stall_ms, null)
    else
        try runConsole(gpa, arena, io, try crane_cdp.argv(arena, config.console, &.{}), out_path, err_path, budget_ms + 120_000, config.stop_file, if (suite.reader == .jasmine_console) .jasmine_in_output else .exit, stall_ms, .{
            .url = url,
            .timeout_ms = budget_ms + 60_000,
            .expressions = crane_expressions,
        });
    // A crane's log, once its run has ended: its head and its tail
    // (`capLog`). Nothing reads it after; the Chrome column's is its report.
    if (config.browser == null) capLog(gpa, io, err_path, log_keep_head, log_keep_tail) catch |err| {
        std.debug.print("fw_matrix: {s} {s}: the crane's log was not cut: {t}\n", .{ suite.id, page.id, err });
    };
    if (end.stopped) {
        shared.mutex.lockUncancelable(io);
        defer shared.mutex.unlock(io);
        shared.totals.stopped = true;
        std.debug.print("fw_matrix: {s} {s}: ended by the stop file after {d} s; not recorded\n", .{ suite.id, page.id, end.wall_ms / 1000 });
        return;
    }

    const output = Io.Dir.cwd().readFileAlloc(io, out_path, arena, .limited(2 << 30)) catch "";
    const result_json = if (config.browser != null or suite.reader == .jasmine_console) null else readers.findResult(output);
    const result: ?readers.PageResult = if (suite.reader == .jasmine_console and config.browser == null)
        readers.parseJasmineConsole(arena, output) catch null
    else if (config.browser != null) blk: {
        const log = Io.Dir.cwd().readFileAlloc(io, err_path, arena, .limited(2 << 30)) catch "";
        const r = readers.parseChromeTap(arena, log) catch break :blk null;
        break :blk if (r.tests.len == 0 and r.reported_total == null) null else r;
    } else if (result_json) |j| readers.parse(arena, suite.reader, j) catch null else null;

    var problems: std.ArrayList([]const u8) = .empty;
    if (end.problem) |p| try problems.append(arena, p);
    var console_errors: std.ArrayList([]const u8) = .empty;
    var records: std.ArrayList(journal.TestRecord) = .empty;
    const base: journal.TestRecord = .{
        .label = config.label,
        .generation = config.generation,
        .crane_commit = config.crane_commit,
        .console_sha256 = config.console_sha256,
        .framework = suite.framework,
        .version = suite.version,
        .suite = suite.id,
        .suite_kind = suite.kind,
        .source_sha256 = suite.source.sha256,
        .page = page.id,
        .module = "",
        .name = "",
        .id = "",
        .status = .PASS,
        .browser = config.browser,
    };
    var status: journal.PageStatus = .OK;
    var missing_count: u32 = 0;
    if (result) |r| {
        for (r.errors) |e| if (console_errors.items.len < journal.max_errors) try console_errors.append(arena, e);
        // The exclusion list against what the page defines: a rename
        // upstream fails the run instead of excluding nothing.
        // (A page that names only its failures defines nothing to check.)
        const missing = if (after_run) &[_]exclusions.Entry{} else try exclusions.missing(arena, page_entries, r.defined);
        for (missing) |e| {
            try problems.append(arena, try std.fmt.allocPrint(arena, "excluded test not defined by the page (renamed or removed upstream?): [{s}] (list line {d})", .{ e.id, e.line }));
        }
        missing_count = @intCast(missing.len);
        for (try readers.countProblems(arena, suite.reader, r)) |p| try problems.append(arena, p);

        var reported: std.StringHashMapUnmanaged(u32) = .empty;
        for (r.tests) |t| {
            var rec = base;
            rec.module = t.module;
            rec.name = t.name;
            rec.id = t.id;
            rec.status = t.status;
            if (t.project_skip) rec.not_run = .project_skip;
            rec.assertions_passed = t.assertions_passed;
            rec.assertions_total = t.assertions_total;
            rec.message = t.message;
            rec.duration_ms = t.duration_ms;
            // A listed test that ran and failed on a page that takes no
            // filter: classified after the run, with the list's reason, and
            // its failure kept.
            if (t.status == .FAIL) for (classified) |e| if (std.mem.eql(u8, e.id, t.id)) {
                rec.status = .NOTRUN;
                rec.not_run = e.kind.notRun();
                rec.reason = try std.fmt.allocPrint(arena, "ran and failed; classified after the run, as its page takes no filter: {s}", .{e.why});
                break;
            };
            try records.append(arena, rec);
            const gop = try reported.getOrPut(arena, t.id);
            gop.value_ptr.* = if (gop.found_existing) gop.value_ptr.* + 1 else 1;
        }
        // Excluded tests: one NOTRUN record each, with the list's reason.
        var excluded_ids: std.StringHashMapUnmanaged(void) = .empty;
        for (applied) |e| {
            try excluded_ids.put(arena, e.id, {});
            if (for (missing) |m| {
                if (std.mem.eql(u8, m.id, e.id)) break true;
            } else false) continue;
            var rec = base;
            rec.module = exclusions.qunitModule(e.id) orelse "";
            rec.name = if (exclusions.qunitModule(e.id)) |m| e.id[m.len + 2 ..] else e.id;
            if (suite.reader == .mocha) {
                rec.module = "";
                rec.name = e.id;
            }
            rec.id = e.id;
            rec.status = .NOTRUN;
            rec.not_run = e.kind.notRun();
            rec.reason = e.why;
            try records.append(arena, rec);
        }
        // Due tests the framework never reported.
        const due = try definedForPage(arena, r.defined, page.module);
        const unreported_status: journal.Status = if (!end.clean()) .CRASH else .TIMEOUT;
        var unreported: u32 = 0;
        for (due) |d| {
            if (excluded_ids.contains(d)) continue;
            if (reported.getPtr(d)) |c| if (c.* > 0) {
                c.* -= 1;
                continue;
            };
            var rec = base;
            if (suite.reader == .qunit) {
                const m = exclusions.qunitModule(d) orelse "";
                rec.module = m;
                rec.name = if (m.len > 0) d[m.len + 2 ..] else d;
            } else rec.name = d;
            rec.id = d;
            rec.status = unreported_status;
            rec.message = if (unreported_status == .CRASH) "the crane ended before the framework reported it" else "the page's run did not reach it in its time";
            try records.append(arena, rec);
            unreported += 1;
        }
        if (!end.clean()) {
            status = .CRASH;
        } else if (missing.len > 0) {
            status = .ERROR;
        } else if (!r.finished) {
            status = .TIMEOUT;
        } else if (problems.items.len > 0 or unreported > 0) {
            status = .ERROR;
            if (unreported > 0) try problems.append(arena, try std.fmt.allocPrint(arena, "{d} due test(s) were not reported though the run ended", .{unreported}));
        }
        if (status == .TIMEOUT) try problems.append(arena, try std.fmt.allocPrint(arena, "the framework's run did not end within the page's budget ({d} s) or stalled ({d} s without progress); {d} due test(s) unreported", .{ suite.page_budget_s, suite.page_stall_s, unreported }));
    } else {
        status = if (end.stalled) .TIMEOUT else if (!end.clean()) .CRASH else .ERROR;
        try problems.append(arena, if (config.browser != null) "the browser's console carried no TAP report" else if (result_json == null) "the page logged no report" else "the report could not be parsed");
        if (end.stalled) try problems.append(arena, try std.fmt.allocPrint(arena, "its output stopped growing for {d} s", .{suite.page_stall_s}));
        // What the page printed that stopped its framework: Jasmine's
        // runner logs the error that aborted the run (web-test-runner-
        // jasmine: console.log(error)).
        if (suite.reader == .jasmine_console) if (firstErrorLine(output)) |line| try problems.append(arena, line);
    }
    try uncaughtLines(arena, output, &console_errors);

    var loaded: std.ArrayList(journal.Loaded) = .empty;
    if (result) |r| for (r.resources) |u| {
        var sha: ?[]const u8 = null;
        for (suite.remote) |rem| if (std.mem.eql(u8, rem.url, u)) {
            sha = rem.sha256;
        };
        try loaded.append(arena, .{ .url = u, .sha256 = sha });
    };

    var counts: journal.Counts = .{};
    for (records.items) |rec| counts.add(rec);
    const page_record: journal.PageRecord = .{
        .label = config.label,
        .generation = config.generation,
        .crane_commit = config.crane_commit,
        .console_sha256 = config.console_sha256,
        .framework = suite.framework,
        .version = suite.version,
        .suite = suite.id,
        .suite_kind = suite.kind,
        .source_sha256 = suite.source.sha256,
        .page = page.id,
        .url = url,
        .status = status,
        .wall_ms = end.wall_ms,
        .reported_total = if (result) |r| r.reported_total else null,
        .reported_failed = if (result) |r| r.reported_failed else null,
        .ran = counts.ran(),
        .records = @intCast(records.items.len),
        .exit = try end.text(arena),
        .console_errors = console_errors.items,
        .loaded = loaded.items,
        .message = if (problems.items.len > 0) try std.mem.join(arena, "; ", problems.items) else null,
        .server = server_info,
        .browser = config.browser,
        .unnamed_passed = if (result) |r| (if (r.unnamed_passed > 0) r.unnamed_passed else null) else null,
        .unnamed_pending = if (result) |r| (if (r.unnamed_pending > 0) r.unnamed_pending else null) else null,
    };

    var buf: Io.Writer.Allocating = .init(arena);
    for (records.items) |rec| try journal.writeTest(&buf.writer, rec);
    try journal.writePage(&buf.writer, page_record);
    // The tests the framework counted without naming, in the run's totals.
    counts.pass += page_record.unnamed_passed orelse 0;
    counts.project_skip += page_record.unnamed_pending orelse 0;

    shared.mutex.lockUncancelable(io);
    defer shared.mutex.unlock(io);
    try shared.journal_file.writeStreamingAll(io, buf.written());
    shared.totals.counts.merge(counts);
    shared.totals.pages += 1;
    if (status == .OK) shared.totals.pages_ok += 1;
    shared.totals.missing_exclusions += missing_count;
    std.debug.print("fw_matrix: {s} {s}: {t} in {d} s: {d} pass, {d} fail, {d} errored, {d} rendering, {d} not run, {d} skipped by the project{s}{s}\n", .{
        suite.id,                                       page.id,                       status, end.wall_ms / 1000, counts.pass, counts.fail, counts.errored(), counts.rendering, counts.not_run, counts.project_skip,
        if (page_record.message != null) " - " else "", page_record.message orelse "",
    });
}

const testing = std.testing;

test "a page's own server: the fetched Bazel and the page's target in the project's command; the port left to the start" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const argv = try pageServerArgv(arena_state.allocator(), &.{ "{bazel}", "run", "{target}", "--", "--port", "{port}" }, .{ "/f/bazelisk-1.30.0-darwin-arm64/bazelisk", "--output_user_root=/f/bazel-root" }, "//packages/common/http/test:test_web_debug");
    const want = [_][]const u8{ "/f/bazelisk-1.30.0-darwin-arm64/bazelisk", "--output_user_root=/f/bazel-root", "run", "//packages/common/http/test:test_web_debug", "--", "--port", "{port}" };
    try testing.expectEqual(want.len, argv.len);
    for (want, argv) |w, a| try testing.expectEqualStrings(w, a);
}

test "definedForPage: a module page's tests, compared lower-cased" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const defined = [_][]const u8{ "css: a", "CSS: b", "core: c", "global" };
    try testing.expectEqual(@as(usize, 2), (try definedForPage(arena_state.allocator(), &defined, "css")).len);
    try testing.expectEqual(@as(usize, 4), (try definedForPage(arena_state.allocator(), &defined, null)).len);
}

test "uncaughtLines: the page's uncaught reports, capped" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    var into: std.ArrayList([]const u8) = .empty;
    try uncaughtLines(arena_state.allocator(), "log\nUncaught TypeError: x is not a function\n  at y\n[frame http://a/] Uncaught ReferenceError: z\nsaid Uncaught later\n[x] said Uncaught\n", &into);
    try testing.expectEqual(@as(usize, 2), into.items.len);
    try testing.expectEqualStrings("Uncaught TypeError: x is not a function", into.items[0]);
}

test "a crane's log over the cap keeps its head and its tail at line ends, and names what it cut; a short one is left as it is" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    const path = try std.fmt.allocPrint(testing.allocator, "{s}/k.err", .{dir});
    defer testing.allocator.free(path);

    // 1,000 lines of 10 bytes: "line 0000\n" ... "line 0999\n".
    var log: std.Io.Writer.Allocating = .init(testing.allocator);
    defer log.deinit();
    for (0..1000) |i| try log.writer.print("line {d:0>4}\n", .{i});
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "k.err", .data = log.written() });
    // A head of 25 bytes keeps two whole lines; a tail of 25, the last two.
    try capLog(testing.allocator, testing.io, path, 25, 25);
    const got = try tmp.dir.readFileAlloc(testing.io, "k.err", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("line 0000\nline 0001\n[fw_matrix: 9960 bytes of the crane's log cut here; the page's output is in .out]\nline 0998\nline 0999\n", got);

    // Within the cap: untouched.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "short.err", .data = "banner\nend\n" });
    const short = try std.fmt.allocPrint(testing.allocator, "{s}/short.err", .{dir});
    defer testing.allocator.free(short);
    try capLog(testing.allocator, testing.io, short, 25, 25);
    const kept = try tmp.dir.readFileAlloc(testing.io, "short.err", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(kept);
    try testing.expectEqualStrings("banner\nend\n", kept);
}

test "a browser run: its output to its file, its end; a deadline ends a hung one; a stop file ends one within a second" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    const out = try std.fmt.allocPrint(testing.allocator, "{s}/c.out", .{dir});
    defer testing.allocator.free(out);
    const err = try std.fmt.allocPrint(testing.allocator, "{s}/c.err", .{dir});
    defer testing.allocator.free(err);
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    // Stdin is /dev/null: `cat` ends at once.
    const e = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sh", "-c", "cat; echo 'CRANE-FW-RESULT {}'; echo bye >&2" }, out, err, 10_000, null, .exit, 60_000, null);
    try testing.expect(e.clean());
    try testing.expect(e.wall_ms < 5_000);
    const got = try tmp.dir.readFileAlloc(testing.io, "c.out", testing.allocator, .limited(100));
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("{}", readers.findResult(got).?);

    const hung = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sh", "-c", "trap '' TERM; while :; do sleep 0.1; done" }, out, err, 300, null, .exit, 60_000, null);
    try testing.expect(hung.killed);
    try testing.expect(!hung.clean());

    // A stop file ends a browser at the next one-second step.
    const stop = try std.fmt.allocPrint(testing.allocator, "{s}/STOP", .{dir});
    defer testing.allocator.free(stop);
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "STOP", .data = "" });
    const stopped = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sleep", "30" }, out, err, 60_000, stop, .exit, 60_000, null);
    try testing.expect(stopped.stopped);
    try testing.expect(stopped.wall_ms < 20_000);
}

/// Writes `path` once the fake crane has answered Browser.close: the
/// stand-in crane's shell exits on it, as a crane exits on Browser.close.
fn closeWhenClosed(fake: *crane_cdp.FakeCrane, path: []const u8) void {
    while (!fake.closed.load(.acquire)) Io.sleep(testing.io, .fromMilliseconds(10), .awake) catch {};
    Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = path, .data = "" }) catch {};
}

test "a crane run: its banner and log to .err, the page's output over CDP to .out, the wait and the read evaluated, Browser.close and a clean exit" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const out = try std.fmt.allocPrint(a, "{s}/k.out", .{dir});
    const err = try std.fmt.allocPrint(a, "{s}/k.err", .{dir});
    const closed = try std.fmt.allocPrint(a, "{s}/CLOSED", .{dir});

    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var fake: crane_cdp.FakeCrane = .{ .io = io, .listener = try address.listen(io, .{ .reuse_address = true }), .result_line = "CRANE-FW-RESULT {\"summary\":\"1 tests completed in 5 milliseconds\"}" };
    try fake.start();
    const closer = try std.Thread.spawn(.{}, closeWhenClosed, .{ &fake, closed });
    // A crane on the fake endpoint: its banner on stderr, then it runs
    // until the browser is closed.
    var banner_buf: [256]u8 = undefined;
    const script = try std.fmt.allocPrint(a, "printf '%s' '{s}' >&2; while [ ! -e '{s}' ]; do sleep 0.05; done; echo 'Browser closed, shutting down...' >&2", .{ try fake.banner(&banner_buf), closed });
    const e = try runConsole(testing.allocator, a, io, &.{ "/bin/sh", "-c", script }, out, err, 30_000, null, .exit, 60_000, .{
        .url = "http://127.0.0.1:1/test/?module=basic",
        .timeout_ms = 10_000,
        .expressions = &.{ "await new Promise((resolve) => setTimeout(resolve, 1))", "(() => {})()" },
    });
    closer.join();
    fake.join();
    try testing.expect(e.problem == null);
    try testing.expect(e.clean());
    try testing.expect(!e.killed);
    const got = try Io.Dir.cwd().readFileAlloc(io, out, a, .limited(1 << 20));
    try testing.expectEqualStrings("{\"summary\":\"1 tests completed in 5 milliseconds\"}", readers.findResult(got) orelse return error.TestNoResult);
    // The page's uncaught error, as the console printed it.
    var errors: std.ArrayList([]const u8) = .empty;
    try uncaughtLines(a, got, &errors);
    try testing.expectEqual(@as(usize, 2), errors.items.len);
    try testing.expectEqualStrings("Uncaught TypeError: thrown later", errors.items[0]);
    try testing.expectEqualStrings("Uncaught 1", errors.items[1]);
    const log = try Io.Dir.cwd().readFileAlloc(io, err, a, .limited(1 << 20));
    try testing.expect(std.mem.indexOf(u8, log, crane_cdp.listening_line) != null);
    try testing.expectEqualStrings("http://127.0.0.1:1/test/?module=basic", fake.navigated[0..fake.navigated_len]);
}

test "a crane that never prints its endpoint: the conversation's end is a problem, and the crane is ended" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const out = try std.fmt.allocPrint(a, "{s}/n.out", .{dir});
    const err = try std.fmt.allocPrint(a, "{s}/n.err", .{dir});
    // It exits at once, saying why.
    const e = try runConsole(testing.allocator, a, io, &.{ "/bin/sh", "-c", "echo 'crane: remote debugging could not start: Busy' >&2; exit 1" }, out, err, 30_000, null, .exit, 60_000, .{
        .url = "http://127.0.0.1:1/",
        .timeout_ms = 1000,
        .expressions = &.{"1"},
    });
    try testing.expect(!e.clean());
    try testing.expect(e.wall_ms < 10_000);
    try testing.expectEqualStrings("the harness's CDP conversation with the crane ended at start: CraneExited", e.problem.?);
}

test "a browser that never exits: ended once its stderr holds the end of QUnit's TAP, a clean end" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    const out = try std.fmt.allocPrint(testing.allocator, "{s}/b.out", .{dir});
    defer testing.allocator.free(out);
    const err = try std.fmt.allocPrint(testing.allocator, "{s}/b.err", .{dir});
    defer testing.allocator.free(err);
    // Prints the TAP end, then keeps running as Chrome does.
    const script = "printf '[1:INFO:CONSOLE:1] \"1..1\", source: x (1)\\n[1:INFO:CONSOLE:1] \"# fail 0\", source: x (1)\\n' >&2; while :; do sleep 0.1; done";
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const e = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sh", "-c", script }, out, err, 30_000, null, .tap_on_stderr, 60_000, null);
    try testing.expect(e.at_end);
    try testing.expect(e.clean());
    try testing.expect(e.wall_ms < 15_000);
    // Without the end it runs to its deadline, and that is not clean.
    const cut = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sh", "-c", "while :; do sleep 0.1; done" }, out, err, 1500, null, .tap_on_stderr, 60_000, null);
    try testing.expect(!cut.at_end and !cut.clean());
    // Output that stops growing ends it at the stall time, before its
    // deadline.
    const quiet = try runConsole(testing.allocator, a, testing.io, &.{ "/bin/sh", "-c", "echo started >&2; while :; do sleep 0.1; done" }, out, err, 30_000, null, .tap_on_stderr, 2000, null);
    try testing.expect(quiet.stalled and !quiet.clean());
    try testing.expect(quiet.wall_ms < 15_000);
}

test "firstErrorLine: the first error a page's framework logged" {
    try testing.expectEqualStrings("Error: describe with no children (describe() or it()): Notification API", firstErrorLine("> DEPRECATION: x\n  WARNING: skipping\n  Error: describe with no children (describe() or it()): Notification API\n    at SuiteBuilder").?);
    try testing.expectEqualStrings("TypeError: x is not a function", firstErrorLine("  TypeError: x is not a function").?);
    try testing.expectEqual(@as(?[]const u8, null), firstErrorLine("an Error: inside text\nno errors"));
}
