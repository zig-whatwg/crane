//! The runner: every engine on every page of the suite, `runs` times, in
//! alternating order, each launch a fresh process with a fresh profile;
//! the server answers the pages, the collector turns their marks into
//! records, and every record goes to the journal as its launch ends.
//!
//! Order (the user's rule: alternating pairs): for run r, the engines go in
//! the order given rotated by r, page by page, so no engine always runs
//! first or last. Rotation keeps the order's cycle - with three engines the
//! third always runs right after the second unless it is first - so a shared
//! cost window ([ruling tools3-1]), whose tips must not steer one another,
//! runs a balanced order instead (`Order.balanced`, a Williams design): every
//! engine in every position, and right after every other, equally often.
//!
//! A STOP file (`--stop-file`), checked before every launch, ends the run
//! between launches; the window watcher creates it on a CLOSING NOTICE.
//!
//! A collected pass (`--collected`, the memory pass of a lane's cost pair)
//! is what it always was: the consoles as published, and after each timed
//! workload's settled mark a forced collection and its `collected` mark.
//! The pressure pass (`--pressure`, a collected pass of its own: [ruling
//! perf-2] and [ruling mempress1-3], 2026-11-30) runs Crane's consoles in
//! their remote-debugging mode and answers each workload's `pressure` mark
//! only after it has sent the console the critical memory-pressure notice
//! over CDP (`PressureLink`), as Chromium's memory_extras benchmark reads
//! after ForceGarbageCollection and SimulateMemoryPressureNotification
//! ('critical'). Only its collected figure is read (`perf_bench cost
//! --pressure`): a notice relieves the heap the next workload starts from,
//! so no steady or peak figure is ever read in a launch that got one. Each
//! of its collected figures' records says whether the notice was answered
//! before it (`annotatePressure`).
//!
//! An `mcp` page (suite.zig `Page.mcp`, GitHub #557) is timed like any other,
//! but each of its runs is an MCP tool called so many times on the page: the
//! page posts a `mcp` mark (harness.js `perf.mcp`) and the runner answers it
//! only after the calls, over the crane's Streamable HTTP MCP server
//! (`McpLink`) - the path an agent's get_page_markdown takes, so the run's
//! instructions are the tool's. A Crane build (`crane`) is launched with its
//! MCP listener on and a bearer token of the runner's, made per launch from
//! the operating system's entropy and handed over in CRANE_MCP_TOKEN: never
//! on a command line, in a log or in the journal. Every other engine's
//! workloads on such a page are recorded unsupported, without a launch.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const journal = @import("journal.zig");
const suite_mod = @import("suite.zig");
const proc = @import("proc.zig");
/// Linux: a launch's instructions and cycles, counted from the engine's first
/// instruction (lane icount1).
const counting = @import("perf_event_linux.zig");
const engines = @import("engines.zig");
const server_mod = @import("server.zig");
const collector_mod = @import("collector.zig");
const cdp = @import("cdp.zig");
const mcp = @import("mcp.zig");
const webdriver = @import("webdriver.zig");

const Collector = collector_mod.Collector;

pub const Config = struct {
    suite: suite_mod.Suite,
    /// tests/perf, served.
    root: []const u8,
    /// Where journal.jsonl, logs/ and run.txt go (created; must not hold a
    /// journal already).
    out_dir: []const u8,
    /// Fresh profiles are made below it, one per launch, and deleted after.
    profile_root: []const u8,
    round: u32,
    runs: u32,
    /// The first run's index (`--first-run`): an adaptive pass's extension
    /// runs `first_run` to `runs - 1` (lane costfast1), each run ordered as
    /// it would be in one pass of `runs` (`launchOrder` takes the index).
    first_run: u32 = 0,
    pins: []const engines.Pin,
    host: journal.Host,
    environ: *const std.process.Environ.Map,
    /// STOP files (`--stop-file`, repeated): any one present stops the run.
    stop_files: []const []const u8 = &.{},
    /// Only the pages or workloads whose name contains this.
    only: ?[]const u8 = null,
    /// Pages an engine is not launched on (`--skip=<engine>:<page>`).
    skips: []const Skip = &.{},
    iterations: u32 = 10,
    warmup: u32 = 3,
    /// The least time a timed workload's warm-up runs, beside its `warmup`
    /// runs (`--warmup-ms`): the harness keeps warming up until both are
    /// met (GitHub #76: after the settle time the CPU's clock is still
    /// rising, and a workload whose runs are short was timed on the rise).
    /// The default pass's only: the memory and pressure passes keep the
    /// runs alone (`warmupMsOfPass`, [ruling netthread1-13]).
    warmup_ms: u32 = 200,
    /// How long a page is left alone after each timed workload (and before
    /// its done mark) for the steady footprint (`footprint_settled`).
    settle_ms: u32 = 500,
    sample_ms: u32 = 50,
    /// The server's port (0: any).
    port: u16 = 0,
    /// A memory-only pass of a lane's cost pair (`--collected`): after each
    /// timed workload's settled mark the page asks for a full collection,
    /// stays idle for the settle time again and posts a `collected` mark
    /// (collector.zig). The page then runs at another pace, so such a
    /// pass's times are not a round's, and no published round is run so.
    collected: bool = false,
    /// The pressure pass (`--pressure`, [ruling mempress1-3]): a collected
    /// pass whose Crane consoles run in their remote-debugging mode and get
    /// the critical memory-pressure notice at each `pressure` mark; its only
    /// figure is the collected one (`collected` is set with it).
    pressure: bool = false,
    /// `--max-timeouts`: the run stops when this many launches of one
    /// engine IN A ROW ended without the page finishing - the time ran out,
    /// or the engine exited first (`FailureGuard`). 0: never.
    max_failed_in_a_row: u32 = 3,
    /// `--order`: how each run orders the engines (`launchOrder`).
    order: Order = .rotate,
};

/// The order of a run's launches on a page (`launchOrder`).
pub const Order = enum {
    /// The order given, rotated by the run: what every run has done.
    rotate,
    /// A Williams design ([ruling tools3-1], lane tools3): run r of page p
    /// takes row (r + p) mod R; row 0 is 0, 1, n-1, 2, n-2, ..., row i adds
    /// i to each place mod n, and for an odd n the rows reversed follow
    /// (R = 2n; R = n for an even n). Over R runs every engine is in every
    /// position equally often and runs right after every other equally
    /// often - first-order carryover balanced. For two engines it is the
    /// rotation itself.
    balanced,
};

/// The most engines one run pins (a shared window's base and its tips, or a
/// round's browsers).
pub const max_pins = 16;

/// Run `run`'s order of `out.len` engines (indices into the pins) on the page
/// at `page` of the suite.
pub fn launchOrder(order: Order, run: u32, page: u32, out: []usize) void {
    const n = out.len;
    if (n == 0) return;
    if (order == .rotate or n <= 2) {
        for (out, 0..) |*o, k| o.* = (k + run) % n;
        return;
    }
    const rows: u64 = if (n % 2 == 0) n else 2 * n;
    const row: usize = @intCast((@as(u64, run) + page) % rows);
    const shift = row % n;
    for (out, 0..) |*o, k| {
        // Row 0's place k: 0, 1, n-1, 2, n-2, ...
        const first = if (k == 0) 0 else if (k % 2 == 1) (k + 1) / 2 else n - k / 2;
        o.* = (first + shift) % n;
    }
    if (row >= n) std.mem.reverse(usize, out);
}

/// The pin a record is of: by its engine where the set has one pin of it,
/// and by its binary where a shared set has several (the tips).
pub fn pinOf(pins: []const engines.Pin, r: journal.Record) ?usize {
    var found: ?usize = null;
    var named: usize = 0;
    for (pins, 0..) |p, i| if (p.name == r.engine.name) {
        named += 1;
        if (found == null) found = i;
    };
    if (named <= 1) return found;
    for (pins, 0..) |p, i| if (p.name == r.engine.name and std.mem.eql(u8, p.binary, r.engine.binary)) return i;
    return null;
}

/// How one launch ended, as the run's guard reads it.
pub const LaunchEnd = enum {
    /// The page finished (whatever its records say).
    done,
    /// The page's time ran out.
    timeout,
    /// The engine's process ended before the page did.
    crash,
    /// Anything else: the engine could not be driven, the launch was
    /// refused or is unsupported. Neither a failure in a row nor a success.
    other,
    /// A STOP file ended it.
    stopped,

    pub fn of(ending: collector_mod.Ending) LaunchEnd {
        return switch (ending) {
            .done => .done,
            .timeout => .timeout,
            .exited => .crash,
            .driver => .other,
            .stopped => .stopped,
        };
    }
};

/// Launches in a row, per pinned engine (a shared window's tips each their
/// own), that ended in a timeout or a crash
/// (perf1-guard, 2026-11-24: a release console whose every script threw
/// made perf_bench record "no result in 600 s" on every workload of both
/// sides, and two windows ran 7 h and 5 h before anyone looked). A launch
/// whose page finished starts the count again; any other ending leaves it.
pub const FailureGuard = struct {
    /// 0: the guard never stops a run.
    max: u32,
    /// By the pin's index in the run.
    in_a_row: [max_pins]Streak = @splat(.{}),

    /// One engine's failed launches since its last finished page.
    pub const Streak = struct {
        timeouts: u32 = 0,
        crashes: u32 = 0,

        pub fn count(s: Streak) u32 {
            return s.timeouts + s.crashes;
        }
    };

    /// Notes one launch of the pin at `pin`; its streak when that reached
    /// `max` (the run stops), else null.
    pub fn note(g: *FailureGuard, pin: usize, end: LaunchEnd) ?Streak {
        const s = &g.in_a_row[pin];
        switch (end) {
            .done => s.* = .{},
            .timeout => s.timeouts += 1,
            .crash => s.crashes += 1,
            .other, .stopped => {},
        }
        if (g.max > 0 and s.count() >= g.max) return s.*;
        return null;
    }
};

/// The page `perf_bench check` launches once in every pinned engine
/// (perf1-guard): the suite's own floor, `overhead.empty`, which every
/// engine runs and which needs only the harness's script to post its marks.
/// A console whose every script throws, or that cannot load a page, has no
/// result for it. Its own time limit: a working engine answers in seconds.
pub const check_page: suite_mod.Page = .{ .page = "workloads/overhead.html", .kind = .timed, .timeout_s = 60, .workloads = &.{"overhead.empty"} };

/// What `perf_bench check`'s launches say of each pin: one line per pin
/// with no ok record of the check page's workload (none when every engine
/// answered).
pub fn checkProblems(arena: Allocator, records: []const journal.Record, pins: []const engines.Pin) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (pins, 0..) |_, i| {
        const label = try engines.pinLabel(arena, pins, i);
        const rec = for (records) |r| {
            if (pinOf(pins, r) == i and std.mem.eql(u8, r.workload, check_page.workloads[0])) break r;
        } else {
            try out.append(arena, try std.fmt.allocPrint(arena, "{s}: no record of {s} (the launch made none)", .{ label, check_page.workloads[0] }));
            continue;
        };
        if (rec.status == .ok) continue;
        try out.append(arena, try std.fmt.allocPrint(arena, "{s}: {s} on {s}: {s}", .{ label, @tagName(rec.status), check_page.page, rec.message orelse "(no message)" }));
    }
    return out.items;
}

/// What a Crane console prints when it starts without a snapshot (browser
/// process.zig: "starting without a snapshot: <why>"; a console from before
/// GitHub #211 printed it when no snapshot file was beside it). Such a
/// console measures a smaller heap and a slower start than the one it
/// stands for (docs/lessons/
/// testing-a-benchmark-frozen-without-its-snapshot-measures-a-smaller-heap.md),
/// so `perf_bench check` refuses it: since the snapshot is built into the
/// console, no file list can say a console is whole.
pub const without_snapshot = "starting without a snapshot";

/// What `perf_bench check`'s launch of the Crane pin `label` says of its
/// snapshot, from the launch's own output `log`: a line when the console
/// started without one, null otherwise.
pub fn snapshotProblem(arena: Allocator, label: []const u8, log: []const u8) Allocator.Error!?[]const u8 {
    const at = std.mem.indexOf(u8, log, without_snapshot) orelse return null;
    const start = if (std.mem.lastIndexOfScalar(u8, log[0..at], '\n')) |nl| nl + 1 else 0;
    const end = std.mem.indexOfScalarPos(u8, log, at, '\n') orelse log.len;
    return try std.fmt.allocPrint(arena, "{s}: started without its snapshot: {s}", .{ label, log[start..end] });
}

/// How a run ended: every launch made, a STOP file, or the guard.
pub const Outcome = union(enum) {
    complete,
    stopped,
    /// `streak` launches of `engine` in a row ended in a timeout or a
    /// crash; the last was `last` (its page, run and ending, as text).
    /// `label`: the pin's (`engines.pinLabel`), "crane-2" for a shared
    /// window's second tip.
    failing: struct { engine: journal.EngineName, label: []const u8, streak: FailureGuard.Streak, last: []const u8 },

    /// The process's exit status for it: 0, 3 (a STOP file: the journal
    /// is not the whole run) or 4 (the guard).
    pub fn exitCode(o: Outcome) u8 {
        return switch (o) {
            .complete => 0,
            .stopped => 3,
            .failing => 4,
        };
    }

    /// The line that says why a run ended early.
    pub fn line(o: Outcome, w: *Io.Writer) Io.Writer.Error!void {
        switch (o) {
            .complete => try w.writeAll("perf_bench: run complete\n"),
            .stopped => try w.writeAll("perf_bench: STOPPED by a STOP file: the journal is not the whole run\n"),
            .failing => |f| try w.print("perf_bench: STOPPED: {d} launches of {s} in a row ended without the page finishing ({d} timed out, {d} crashed); the last: {s}\n", .{ f.streak.count(), f.label, f.streak.timeouts, f.streak.crashes, f.last }),
        }
    }
};

/// The launch in progress, shared with the server's threads (marks) and the
/// sampler: everything below `mutex`.
const Live = struct {
    mutex: Io.Mutex = .init,
    collector: ?*Collector = null,
    token: []const u8 = "",
    selectors: [max_instances]proc.Selector = undefined,
    selector_count: usize = 0,
    started: Io.Timestamp = .zero,
    io: Io,
    /// Set when the sampler should stop.
    sampling: std.atomic.Value(bool) = .init(false),
    /// The launch's CDP link for its `pressure` marks (a collected pass's
    /// Crane console), or null; the launch it belongs to (`launch_seq`), and
    /// how many marks are using it now (the launch's end waits for none).
    pressure: ?*PressureLink = null,
    pressure_users: u32 = 0,
    /// Each launch's number: a mark that left the lock during its notice
    /// finds whether its launch is still the live one.
    launch_seq: u64 = 0,
    /// What the launch's `pressure` marks got (in its collector's arena).
    notices: Notices = .{},
    /// The launch's MCP link for its `mcp` marks (an `mcp` page's Crane
    /// build), or null, and how many marks are using it now (the launch's
    /// end waits for none).
    mcp: ?*McpLink = null,
    mcp_users: u32 = 0,

    fn reading(self: *Live) proc.Reading {
        return self.readingOf(true, true);
    }

    /// The launched trees alone (no process matched by name): what the
    /// runner may kill at a launch's end - a WebKit process matched by name
    /// could still be another app's.
    fn treeReading(self: *Live) proc.Reading {
        return self.readingOf(false, false);
    }

    /// The set's memory, its counters left unread: the sampler's (a read of
    /// a launch's inherited counter reaches every thread of the engine).
    fn memoryReading(self: *Live) proc.Reading {
        return self.readingOf(true, false);
    }

    fn readingOf(self: *Live, with_names: bool, with_counters: bool) proc.Reading {
        // One set, or the sum of an instances row's sets (their pids differ).
        var total: proc.Reading = .{};
        for (self.selectors[0..self.selector_count]) |sel| {
            var s = sel;
            if (!with_names) s.names = &.{};
            if (!with_counters) s.counters = null;
            const r = proc.Reading.take(s);
            for (r.all()) |u| {
                if (total.count >= proc.max_processes) break;
                total.usages[total.count] = u;
                total.count += 1;
            }
            total.counted = total.counted.add(r.counted);
        }
        return total;
    }

    fn sinceStart(self: *Live) f64 {
        const d = self.started.untilNow(self.io, .awake);
        return @as(f64, @floatFromInt(d.nanoseconds)) / 1e6;
    }

    fn onMark(ctx: *anyopaque, body: []const u8) void {
        const self: *Live = @ptrCast(@alignCast(ctx));
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        const c = self.collector orelse return;
        const mark = collector_mod.parseMark(c.arena, body) catch {
            c.log.print(c.arena, "unreadable mark: {s}\n", .{body[0..@min(body.len, 200)]}) catch {};
            return;
        };
        // A mark from another launch (a browser still closing) is not this one's.
        // Each instance's token is "<launch token>.<k>".
        const t = mark.token;
        if (t.len <= self.token.len or !std.mem.startsWith(u8, t, self.token) or t[self.token.len] != '.') return;
        if (std.mem.eql(u8, mark.type, "pressure")) return self.onPressure(c, mark.workload);
        if (std.mem.eql(u8, mark.type, "mcp")) return self.onMcp(c, mark);
        const r = self.reading();
        // A timed workload begins: each process's footprint high-water
        // interval starts again here, so the end mark reads this workload's
        // own mark ([ruling tools3-2]). The page waits for this answer.
        if (std.mem.eql(u8, mark.type, "begin")) c.hw_armed = resetPeaks(&r);
        c.onMark(mark, self.sinceStart(), &r) catch {};
    }

    /// A `pressure` mark (tests/perf/harness.js: a collected pass, after a
    /// workload's collection): the critical memory-pressure notice, sent to
    /// the engine over the launch's CDP link before the mark is answered -
    /// the server answers it when this returns. The round trip is made
    /// outside the lock (the sampler and the page's next marks wait for
    /// nothing); what it got is recorded under it, for the launch it was
    /// made in. Called and returns with the lock held.
    fn onPressure(self: *Live, c: *Collector, workload_text: []const u8) void {
        const workload = c.arena.dupe(u8, workload_text) catch "";
        const seq = self.launch_seq;
        const link = self.pressure;
        if (link != null) self.pressure_users += 1;
        self.mutex.unlock(self.io);
        var failure: ?anyerror = null;
        const notice: Notice = if (link) |l| (if (l.notify()) .answered else |err| blk: {
            failure = err;
            break :blk .failed;
        }) else .none;
        self.mutex.lockUncancelable(self.io);
        if (link != null) self.pressure_users -= 1;
        if (self.launch_seq != seq or self.collector != c) return;
        self.notices.by_workload.put(c.arena, workload, notice) catch {};
        self.notices.last = notice;
        if (failure) |err| c.log.print(c.arena, "pressure: Memory.simulatePressureNotification after {s}'s collection failed: {t}\n", .{ workload, err }) catch {};
    }

    /// An `mcp` mark (tests/perf/harness.js `perf.mcp`, one run of an
    /// `mcp` page's workload): the tool called `mark.ops` times over the
    /// launch's MCP link before the mark is answered - the server answers it
    /// when this returns. The calls are made outside the lock, as a
    /// `pressure` mark's notice is; a failure is recorded under it, on the
    /// workload (Collector.mcpFailed), for the launch it was made in. The
    /// mark's strings are in the collector's arena, which outlives the
    /// launch's marks. Called and returns with the lock held.
    fn onMcp(self: *Live, c: *Collector, mark: collector_mod.Mark) void {
        const seq = self.launch_seq;
        const link = self.mcp orelse {
            c.mcpFailed(mark.workload, "an mcp mark, but the launch has no MCP link (not an mcp page, or not a Crane build)") catch {};
            return;
        };
        self.mcp_users += 1;
        self.mutex.unlock(self.io);
        const result = link.call(mark.tool, mark.arguments, mark.ops);
        self.mutex.lockUncancelable(self.io);
        self.mcp_users -= 1;
        if (self.launch_seq != seq or self.collector != c) return;
        result catch |err| {
            const why = if (err == error.ToolFailed)
                std.fmt.allocPrint(c.arena, "{s}: {t}: {s}", .{ mark.tool, err, link.detail() }) catch return
            else
                std.fmt.allocPrint(c.arena, "{s}: {t}", .{ mark.tool, err }) catch return;
            c.mcpFailed(mark.workload, why) catch {};
        };
    }

    fn sampler(self: *Live, every_ms: u32) void {
        while (self.sampling.load(.acquire)) {
            Io.sleep(self.io, .fromMilliseconds(every_ms), .awake) catch {};
            self.mutex.lockUncancelable(self.io);
            defer self.mutex.unlock(self.io);
            const c = self.collector orelse continue;
            const r = self.memoryReading();
            c.notePeak(r.footprint());
        }
    }
};

pub const max_instances = 8;

/// Starts the high-water interval of every process `r` read again; whether
/// each one's did (false where the host keeps no such mark: macOS's call
/// missing, or Linux).
pub fn resetPeaks(r: *const proc.Reading) bool {
    if (!proc.tracks_peak or r.count == 0) return false;
    var all = true;
    for (r.all()) |u| {
        if (!proc.resetPeak(u.pid)) all = false;
    }
    return all;
}

/// A collected pass's CDP link to a Crane build's browser target ([ruling
/// perf-2]): opened at the page's first `pressure` mark, on the server's
/// thread that answers it, and used by each one after. The launch's end
/// shuts it down first - a notice waiting on the console's reply returns -
/// and closes it once no mark uses it.
pub const PressureLink = struct {
    io: Io,
    gpa: Allocator,
    port: u16,
    /// Held by a notice and by the close, never both at once: a mark's
    /// notices come one after another, as the page posts them.
    mutex: Io.Mutex = .init,
    ws: cdp.WebSocket = undefined,
    /// Set (release) once `ws` is connected; read by `beginStop` from the
    /// launch's thread.
    open: std.atomic.Value(bool) = .init(false),
    /// The launch is ending: no notice starts after it.
    ending: std.atomic.Value(bool) = .init(false),
    next_id: u32 = 1,

    /// Connect (the first time) and send the critical notice; the error
    /// that ended it.
    pub fn notify(self: *PressureLink) !void {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        if (self.ending.load(.acquire)) return error.LaunchEnding;
        if (!self.open.load(.acquire)) try self.connect();
        var session: cdp.Session = .{ .ws = &self.ws, .gpa = self.gpa, .next_id = self.next_id };
        defer self.next_id = session.next_id;
        try cdp.simulatePressure(&session, "critical");
    }

    /// A Crane build serves CDP once its DevTools server has started
    /// (tools/crane.zig serveDaemon; the retired console once its first window
    /// had opened), long before the page's first workload ends; a few
    /// seconds of retries cover a loaded host.
    fn connect(self: *PressureLink) !void {
        var arena: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena.deinit();
        var tries: u32 = 0;
        const path = while (true) : (tries += 1) {
            break cdp.browserPath(arena.allocator(), self.io, self.port) catch |err| {
                if (tries >= 50 or self.ending.load(.acquire)) return err;
                Io.sleep(self.io, .fromMilliseconds(100), .awake) catch {};
                continue;
            };
        };
        try self.ws.connect(self.io, self.port, path);
        self.open.store(true, .release);
    }

    /// The launch's end, before its processes end: no notice starts, and
    /// one in progress returns (shutdown, not close: closing a socket
    /// another thread reads is a race on its descriptor; `Driver.beginStop`).
    pub fn beginStop(self: *PressureLink) void {
        self.ending.store(true, .release);
        if (self.open.load(.acquire)) self.ws.stream.shutdown(self.io, .both) catch {};
    }

    /// After the processes ended and no mark uses the link.
    pub fn close(self: *PressureLink) void {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        if (self.open.load(.acquire)) self.ws.close();
        self.open.store(false, .release);
    }
};

/// An `mcp` page's link to a Crane build's MCP server (GitHub #557): the
/// port the launch put its listener on and the bearer token the runner
/// handed it in CRANE_MCP_TOKEN. Each call is one stateless request
/// (mcp.zig); the calls of a mark come one after another, as the page posts
/// them. The token is written nowhere but each request's Authorization
/// header.
pub const McpLink = struct {
    io: Io,
    gpa: Allocator,
    port: u16,
    token: mcp.Token,
    mutex: Io.Mutex = .init,
    next_id: u32 = 1,
    /// A call has reached the listener: from then on a refused connection
    /// is an error, not a listener still starting.
    reached: bool = false,
    /// The launch is ending: no call starts after it.
    ending: std.atomic.Value(bool) = .init(false),
    /// The start of the last tool error's text (a refused argument, a page
    /// it could not reach), for the failure the runner records: what the
    /// tool said, never the token.
    detail_buf: [160]u8 = undefined,
    detail_len: usize = 0,

    /// Each call's answer must hold at least this much text: a page's tool
    /// answer that is empty is no measurement of the tool.
    pub const min_answer = 1;

    pub const CallError = error{ LaunchEnding, EmptyAnswer, BadToolName, BadArguments, ToolFailed };

    /// The last tool error's text, as `call` kept it.
    pub fn detail(self: *const McpLink) []const u8 {
        return self.detail_buf[0..self.detail_len];
    }

    /// `tool` called `count` times with `arguments` (a JSON object's text);
    /// the error that ended them.
    pub fn call(self: *McpLink, tool: []const u8, arguments: []const u8, count: u64) !void {
        if (!mcp.isToolName(tool)) return error.BadToolName;
        if (!isJsonObject(self.gpa, arguments)) return error.BadArguments;
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        var done: u64 = 0;
        var refused: u32 = 0;
        while (done < count) {
            if (self.ending.load(.acquire)) return error.LaunchEnding;
            var arena: std.heap.ArenaAllocator = .init(self.gpa);
            defer arena.deinit();
            const id = self.next_id;
            self.next_id +%= 1;
            const answer = mcp.callTool(arena.allocator(), self.io, self.port, &self.token, id, tool, arguments) catch |err| {
                // The crane starts its MCP listener before it opens the
                // page (tools/crane.zig serveDaemon), so the first mark
                // finds it listening; a few seconds of retries cover a
                // loaded host, until the first call gets through.
                if (!self.reached and err == error.ConnectionRefused and refused < 50) {
                    refused += 1;
                    Io.sleep(self.io, .fromMilliseconds(100), .awake) catch {};
                    continue;
                }
                return err;
            };
            self.reached = true;
            if (answer.tool_error) {
                self.detail_len = @min(answer.text.len, self.detail_buf.len);
                @memcpy(self.detail_buf[0..self.detail_len], answer.text[0..self.detail_len]);
                return error.ToolFailed;
            }
            if (answer.text.len < min_answer) return error.EmptyAnswer;
            done += 1;
        }
    }

    /// The launch's end, before its processes end: no call starts after
    /// it, and one in progress ends with the crane's connection.
    pub fn beginStop(self: *McpLink) void {
        self.ending.store(true, .release);
    }
};

fn isJsonObject(gpa: Allocator, text: []const u8) bool {
    const parsed = std.json.parseFromSlice(std.json.Value, gpa, text, .{}) catch return false;
    defer parsed.deinit();
    return parsed.value == .object;
}

/// One engine process the runner started.
const Process = struct {
    child: std.process.Child,
    pid: i32,
    /// The launch's counters (Linux; `counting.spawn`), closed at its end.
    counted: counting.Launch = .{},
    stdin: ?Io.File = null,
    exited: std.atomic.Value(bool) = .init(false),
    term_text: [64]u8 = undefined,
    term_len: usize = 0,
    waiter: ?std.Thread = null,
    io: Io,

    fn wait(self: *Process) void {
        const term = self.child.wait(self.io) catch {
            self.exited.store(true, .release);
            return;
        };
        const text = std.fmt.bufPrint(&self.term_text, "{f}", .{term}) catch "";
        self.term_len = text.len;
        self.exited.store(true, .release);
    }

    fn termText(self: *const Process) []const u8 {
        return self.term_text[0..self.term_len];
    }

    fn hasExited(self: *const Process) bool {
        return self.exited.load(.acquire);
    }

    /// Ask it to end, then make it: stdin closed where the runner holds it
    /// (the retired console ends on end of input, as Ctrl+D), then SIGTERM to
    /// its process group - which the crane, and every browser, takes as its
    /// clean shutdown (tools/crane.zig serveDaemon) - then SIGKILL.
    fn end(self: *Process) void {
        if (self.stdin) |f| {
            f.close(self.io);
            self.stdin = null;
            self.waitFor(5000);
        }
        if (!self.hasExited()) {
            signalGroup(self.pid, .TERM);
            self.waitFor(5000);
        }
        if (!self.hasExited()) {
            signalGroup(self.pid, .KILL);
            self.waitFor(5000);
        }
        if (self.waiter) |t| t.join();
        self.waiter = null;
        self.counted.finish();
    }

    fn waitFor(self: *Process, ms: u32) void {
        var waited: u32 = 0;
        while (!self.hasExited() and waited < ms) : (waited += 20) Io.sleep(self.io, .fromMilliseconds(20), .awake) catch {};
    }
};

fn signalGroup(pid: i32, sig: std.posix.SIG) void {
    std.posix.kill(-pid, sig) catch {};
    std.posix.kill(pid, sig) catch {};
}

/// A port nothing listens on now (bound, read, closed): for the protocol
/// servers Lightpanda and safaridriver start.
fn freePort(io: Io) !u16 {
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var s = try address.listen(io, .{ .reuse_address = true });
    defer s.deinit(io);
    return s.socket.address.getPort();
}

pub const Runner = struct {
    gpa: Allocator,
    io: Io,
    config: Config,
    server: *server_mod.Server = undefined,
    live: Live,
    journal_file: Io.File = undefined,
    journal_buf: [64 * 1024]u8 = undefined,
    journal_writer: Io.File.Writer = undefined,
    out: Io.Dir = undefined,
    launches: u32 = 0,
    records: u32 = 0,
    /// How the last launch ended, as text (`noteEnd`).
    last_end_buf: [256]u8 = undefined,
    last_end_len: usize = 0,
    /// Each pin's label (`engines.pinLabel`), held as long as the Runner:
    /// an Outcome names it.
    label_bufs: [max_pins][32]u8 = undefined,
    /// The profile root, absolute: what `launchNames` builds on.
    profile_abs: []const u8 = "",

    pub fn init(gpa: Allocator, io: Io, config: Config) Runner {
        return .{ .gpa = gpa, .io = io, .config = config, .live = .{ .io = io } };
    }

    /// Every launch of the run, until a STOP file or the guard
    /// (`max_failed_in_a_row`) ends it; how it ended. The Outcome's text
    /// lives as long as the Runner.
    pub fn run(self: *Runner) !Outcome {
        const cwd = Io.Dir.cwd();
        try cwd.createDirPath(self.io, self.config.out_dir);
        self.out = try cwd.openDir(self.io, self.config.out_dir, .{});
        defer self.out.close(self.io);
        try self.out.createDirPath(self.io, "logs");
        self.journal_file = self.out.createFile(self.io, "journal.jsonl", .{ .exclusive = true }) catch |err| switch (err) {
            error.PathAlreadyExists => {
                std.debug.print("perf_bench: {s}/journal.jsonl exists: a run writes a fresh directory\n", .{self.config.out_dir});
                return err;
            },
            else => return err,
        };
        defer self.journal_file.close(self.io);
        self.journal_writer = self.journal_file.writer(self.io, &self.journal_buf);
        try cwd.createDirPath(self.io, self.config.profile_root);
        // What a launch shows its engine is one length for every pin (`launchNames`).
        var names_arena: std.heap.ArenaAllocator = .init(self.gpa);
        defer names_arena.deinit();
        self.profile_abs = try cwd.realPathFileAlloc(self.io, self.config.profile_root, names_arena.allocator());
        try linkConsoles(self.io, names_arena.allocator(), self.profile_abs, self.config.pins);
        defer unlinkConsoles(self.io, names_arena.allocator(), self.profile_abs, self.config.pins);

        self.server = try server_mod.Server.start(self.gpa, self.io, .{
            .root = self.config.root,
            .port = self.config.port,
            .sink = .{ .ctx = &self.live, .onMark = Live.onMark },
        });
        defer self.server.stop();
        std.debug.print("perf_bench: serving {s} on http://127.0.0.1:{d}/\n", .{ self.config.root, self.server.port() });

        const pins = self.config.pins;
        if (pins.len > max_pins) return error.TooManyPins;
        var labels: [max_pins][]const u8 = undefined;
        for (pins, 0..) |_, i| {
            var w: Io.Writer = .fixed(&self.label_bufs[i]);
            try engines.writePinLabel(&w, pins, i);
            labels[i] = w.buffered();
        }
        var guard: FailureGuard = .{ .max = self.config.max_failed_in_a_row };
        var outcome: Outcome = .complete;
        var order_buf: [max_pins]usize = undefined;
        const order = order_buf[0..pins.len];
        var r: u32 = self.config.first_run;
        outer: while (r < self.config.runs) : (r += 1) {
            for (self.config.suite.pages, 0..) |page, pi| {
                if (!self.selected(page)) continue;
                launchOrder(self.config.order, r, @intCast(pi), order);
                for (order) |k| {
                    const pin = pins[k];
                    if (self.stopped()) {
                        outcome = .stopped;
                        break :outer;
                    }
                    if (isSkipped(self.config.skips, pin.name, page.page)) {
                        try self.writeSkipped(pin, page, r);
                        continue;
                    }
                    const end = try self.launchOne(pin, labels[k], k, page, @intCast(pi), r);
                    if (end == .stopped) {
                        outcome = .stopped;
                        break :outer;
                    }
                    if (guard.note(k, end)) |streak| {
                        outcome = .{ .failing = .{ .engine = pin.name, .label = labels[k], .streak = streak, .last = self.last_end_buf[0..self.last_end_len] } };
                        break :outer;
                    }
                }
            }
        }
        try self.journal_writer.interface.flush();
        std.debug.print("perf_bench: {d} launches, {d} records -> {s}/journal.jsonl\n", .{ self.launches, self.records, self.config.out_dir });
        return outcome;
    }

    fn selected(self: *const Runner, page: suite_mod.Page) bool {
        return pageSelected(page, self.config.only);
    }

    /// "<page> run <r>: <why it ended>" of the last launch, for the
    /// guard's line.
    fn noteEnd(self: *Runner, page: suite_mod.Page, run_index: u32, ending: collector_mod.Ending) void {
        const text = switch (ending) {
            .done => std.fmt.bufPrint(&self.last_end_buf, "{s} run {d}: finished", .{ page.page, run_index }),
            .timeout => |s| std.fmt.bufPrint(&self.last_end_buf, "{s} run {d}: no result in {d} s", .{ page.page, run_index, s }),
            .exited => |e| std.fmt.bufPrint(&self.last_end_buf, "{s} run {d}: the engine exited before the page finished: {s}", .{ page.page, run_index, e }),
            .driver => |e| std.fmt.bufPrint(&self.last_end_buf, "{s} run {d}: the engine could not be driven to the page: {s}", .{ page.page, run_index, e }),
            .stopped => std.fmt.bufPrint(&self.last_end_buf, "{s} run {d}: stopped (STOP file)", .{ page.page, run_index }),
        } catch self.last_end_buf[0..];
        self.last_end_len = text.len;
    }

    fn stopped(self: *const Runner) bool {
        for (self.config.stop_files) |f| {
            Io.Dir.cwd().access(self.io, f, .{}) catch continue;
            std.debug.print("perf_bench: STOP file {s} present: stopping before the next launch\n", .{f});
            return true;
        }
        return false;
    }

    fn nowRfc3339(self: *const Runner, arena: Allocator) ![]const u8 {
        const ts = Io.Clock.real.now(self.io);
        const secs: u64 = @intCast(@divFloor(ts.nanoseconds, std.time.ns_per_s));
        const es: std.time.epoch.EpochSeconds = .{ .secs = secs };
        const yd = es.getEpochDay().calculateYearDay();
        const md = yd.calculateMonthDay();
        const ds = es.getDaySeconds();
        return std.fmt.allocPrint(arena, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
            yd.year, md.month.numeric(), md.day_index + 1, ds.getHoursIntoDay(), ds.getMinutesIntoHour(), ds.getSecondsIntoMinute(),
        });
    }

    fn launchOne(self: *Runner, pin: engines.Pin, label: []const u8, pin_index: usize, page: suite_mod.Page, page_index: u32, run_index: u32) !LaunchEnd {
        // Two arenas: the collector's, used only under the live mutex (the
        // server's threads add marks to it), and this thread's own.
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        var collector_arena: std.heap.ArenaAllocator = .init(self.gpa);
        defer collector_arena.deinit();
        self.launches += 1;

        const token = (try launchNames(arena, self.profile_abs, pin_index, pin, page_index, run_index, 0)).token;
        const time = try self.nowRfc3339(arena);
        const n_instances: u32 = if (page.kind == .instances) @min(page.instances, max_instances) else 1;

        // The floor the collector holds a timed page's warm-up to.
        const floor = warmupFloorFor(page, self.config.warmup, warmupMsOfPass(self.pass(), self.config.warmup_ms));
        // The flags the journal records are the first instance's.
        var collector: Collector = .{
            .arena = collector_arena.allocator(),
            .base = .{
                .round = self.config.round,
                .time = time,
                .host = self.config.host,
                .engine = .{
                    .name = pin.name,
                    .version = pin.version,
                    .build = pin.build,
                    .commit = pin.commit,
                    .optimize = pin.optimize,
                    .target_cpu = pin.target_cpu,
                    .v8 = pin.v8,
                    .binary = pin.binary,
                    .binary_sha256 = pin.sha256,
                    .flags = &.{},
                },
                .page = page.page,
                .run = run_index,
            },
            .page = page,
            .warmup_min_runs = floor.runs,
            .warmup_min_ms = floor.ms,
        };

        // The log keeps the role's name: a person reads it, the engine never does.
        var log_file = try self.out.createFile(self.io, try std.fmt.allocPrint(arena, "logs/{s}.{d}.{d}.log", .{ label, page_index, run_index }), .{});
        defer log_file.close(self.io);

        // An `mcp` page drives the engine's MCP server, which only a Crane
        // build serves: every other engine's workloads are unsupported, and
        // it is not launched.
        if (page.mcp and !engines.mcpServes(pin)) {
            for (page.workloads) |w| collector.failed.put(collector.arena, w, .{ .message = "an mcp page: only a Crane build serves the MCP its workloads call (GitHub #557)", .unsupported = true }) catch {};
            try self.writeRecords(try collector.finish(.done));
            return .other;
        }
        if (pin.name == .safari and n_instances > 1) {
            collector.failed.put(collector.arena, page.workloads[0], .{ .message = "safaridriver allows one session at a time: no second instance", .unsupported = true }) catch {};
            try self.writeRecords(try collector.finish(.done));
            return .other;
        }
        // The engine's app must be this launch's own: one already running
        // (a session's left over, or another's) would serve the page with
        // processes started before the launch, outside the set.
        const app_names = engines.appNames(pin.name);
        if (appRunning(app_names)) |pid| {
            const text = try std.fmt.allocPrint(collector.arena, "{s} is already running (pid {d}): its processes would not be this launch's - end it first", .{ app_names[0], pid });
            try self.writeRecords(try collector.finish(.{ .driver = text }));
            std.debug.print("perf_bench: {s} {s} run {d}: refused, {s}\n", .{ @tagName(pin.name), page.page, run_index, text });
            return .other;
        }
        const launch_abs = proc.absoluteNow();

        var processes: [max_instances]Process = undefined;
        var started: usize = 0;
        var series: std.ArrayList(u64) = .empty;
        var ending: collector_mod.Ending = .done;
        var drivers: [max_instances]?Driver = @splat(null);
        // The pressure pass's Crane console runs in its remote-debugging mode
        // and gets the critical notice over CDP at each `pressure` mark
        // ([ruling mempress1-3]); one console a launch (an instances row has
        // no collected reading).
        const remote_debugging = remoteDebugging(self.config, pin);
        var pressure_link: PressureLink = .{ .io = self.io, .gpa = self.gpa, .port = 0 };
        // An `mcp` page's link: its port and the bearer token handed to the
        // crane in its environment, a new one per launch.
        var mcp_link: McpLink = .{ .io = self.io, .gpa = self.gpa, .port = 0, .token = undefined };
        if (page.mcp) {
            mcp_link.port = try freePort(self.io);
            mcp_link.token = try mcp.newToken(self.io);
        }
        defer std.crypto.secureZero(u8, &mcp_link.token);

        // The launch is live from here: marks and samples reach the collector.
        {
            self.live.mutex.lockUncancelable(self.io);
            defer self.live.mutex.unlock(self.io);
            self.live.collector = &collector;
            self.live.token = token;
            self.live.selector_count = 0;
            self.live.started = Io.Timestamp.now(self.io, .awake);
            self.live.launch_seq += 1;
            self.live.notices = .{};
            self.live.pressure = null;
            self.live.mcp = if (page.mcp) &mcp_link else null;
        }
        self.live.sampling.store(true, .release);
        const sampler = try std.Thread.spawn(.{}, Live.sampler, .{ &self.live, self.config.sample_ms });

        defer {
            self.live.sampling.store(false, .release);
            sampler.join();
            // The set as it is before the end, so that what outlives its
            // parent (a helper reparented to launchd) is still found.
            self.live.mutex.lockUncancelable(self.io);
            const before_end = self.live.treeReading();
            self.live.collector = null;
            self.live.selector_count = 0;
            self.live.pressure = null;
            self.live.mcp = null;
            self.live.mutex.unlock(self.io);
            // The protocol sessions first (Safari closes its window), then
            // the processes, then the driver threads (whose reads the ended
            // processes have closed).
            for (&drivers) |*d| if (d.*) |*dr| dr.beginStop();
            pressure_link.beginStop();
            mcp_link.beginStop();
            for (processes[0..started]) |*p| p.end();
            for (&drivers) |*d| if (d.*) |*dr| dr.join();
            // A mark still using the link has returned (the shutdown above);
            // then it is closed, before this frame - the link's - ends.
            while (true) {
                self.live.mutex.lockUncancelable(self.io);
                const users = self.live.pressure_users + self.live.mcp_users;
                self.live.mutex.unlock(self.io);
                if (users == 0) break;
                Io.sleep(self.io, .fromMilliseconds(5), .awake) catch {};
            }
            pressure_link.close();
            // The app the launch started (Safari stays after Delete Session),
            // by exact pid: started at or after the launch.
            var app_pids: [8]i32 = undefined;
            const n_app = proc.named(app_names, launch_abs, &app_pids);
            if (n_app > 0) {
                const killed = endProcesses(self.io, app_pids[0..n_app], 5000);
                // Its WebKit processes end with it; the next launch's set
                // counts only processes started after that launch.
                var rest: [max_rest]i32 = undefined;
                var waited: u32 = 0;
                while (waited < 5000 and proc.named(engines.setNames(pin.name), launch_abs, &rest) > 0) : (waited += 50) {
                    Io.sleep(self.io, .fromMilliseconds(50), .awake) catch {};
                }
                const left = proc.named(engines.setNames(pin.name), launch_abs, &rest);
                log_file.writeStreamingAll(self.io, std.fmt.allocPrint(arena, "perf_bench: ended {d} app process(es) of the launch ({d} by SIGKILL); {d} of its named processes still running {d} ms after\n", .{ n_app, killed, left, waited }) catch "") catch {};
            }
            for (before_end.all()) |u| if (proc.usageOf(u.pid) != null) {
                std.posix.kill(u.pid, .KILL) catch {};
            };
            for (0..started) |i| {
                const dir = (launchNames(arena, self.profile_abs, pin_index, pin, page_index, run_index, i) catch continue).profile;
                Io.Dir.cwd().deleteTree(self.io, dir) catch {};
            }
        }

        var k: usize = 0;
        while (k < n_instances) : (k += 1) {
            const names = try launchNames(arena, self.profile_abs, pin_index, pin, page_index, run_index, k);
            const inst_token = names.instance_token;
            const profile = names.profile;
            try Io.Dir.cwd().createDirPath(self.io, profile);
            if (pin.name == .firefox) {
                var pdir = try Io.Dir.cwd().openDir(self.io, profile, .{});
                defer pdir.close(self.io);
                try pdir.writeFile(self.io, .{ .sub_path = "user.js", .data = engines.firefox_user_js });
            } else if (pin.name == .ladybird) {
                const cfg_dir = try std.fmt.allocPrint(arena, "{s}/config", .{profile});
                try Io.Dir.cwd().createDirPath(self.io, cfg_dir);
                var cdir = try Io.Dir.cwd().openDir(self.io, cfg_dir, .{});
                defer cdir.close(self.io);
                try cdir.writeFile(self.io, .{ .sub_path = "Settings.json", .data = engines.ladybird_settings_json });
            }
            const url = try self.pageUrl(arena, page, inst_token);
            const protocol_port: u16 = switch (engines.driveOf(pin.name)) {
                .argv => if (remote_debugging) try freePort(self.io) else 0,
                else => try freePort(self.io),
            };
            var launched = pin;
            launched.binary = names.binary;
            const l = try engines.launchWith(arena, launched, url, profile, protocol_port, .{
                .collect = page.kind == .retained or (self.config.collected and page.kind == .timed),
                .remote_debugging = remote_debugging,
                .mcp_port = if (k == 0) mcp_link.port else 0,
            });
            if (remote_debugging and k == 0) {
                pressure_link.port = protocol_port;
                self.live.mutex.lockUncancelable(self.io);
                defer self.live.mutex.unlock(self.io);
                self.live.pressure = &pressure_link;
            }
            if (k == 0) collector.base.engine.flags = l.flags;

            var env = try self.config.environ.clone(arena);
            for (l.env) |kv| try env.put(kv[0], kv[1]);
            // The MCP listener's bearer token, in the environment alone: the
            // crane then prints only where it came from ("MCP bearer token:
            // from CRANE_MCP_TOKEN"), so it reaches no log.
            if (k == 0 and mcp_link.port != 0) try env.put(mcp.token_variable, &mcp_link.token);

            processes[started] = .{ .child = undefined, .pid = 0, .io = self.io };
            const launched_abs = proc.absoluteNow();
            const p = &processes[started];
            const spawn_options: std.process.SpawnOptions = .{
                .argv = l.argv,
                .environ_map = &env,
                .stdin = if (l.stdin_pipe) .pipe else .ignore,
                .cwd = if (l.cwd) |dir| .{ .path = dir } else .inherit,
                .stdout = .{ .file = log_file },
                .stderr = .{ .file = log_file },
                .pgid = 0,
            };
            // Linux: through a launcher thread whose counters every process
            // and thread of the engine inherits (lane icount1).
            const spawned = if (comptime counting.supported)
                counting.spawn(&p.counted, self.io, spawn_options)
            else
                std.process.spawn(self.io, spawn_options);
            p.child = spawned catch |err| {
                ending = .{ .driver = try std.fmt.allocPrint(arena, "spawn {s}: {t}", .{ l.argv[0], err }) };
                break;
            };
            if (p.counted.open_error) |err| log_file.writeStreamingAll(self.io, std.fmt.allocPrint(arena, "perf_bench: instructions not counted: perf_event_open: {t} (kernel.perf_event_paranoid must be 2 or less)\n", .{err}) catch "") catch {};
            p.pid = p.child.id.?;
            p.stdin = p.child.stdin;
            p.child.stdin = null;
            started += 1;
            p.waiter = try std.Thread.spawn(.{}, Process.wait, .{p});
            {
                self.live.mutex.lockUncancelable(self.io);
                defer self.live.mutex.unlock(self.io);
                self.live.selectors[self.live.selector_count] = .{
                    .root = p.pid,
                    .names = l.names,
                    .started_after = launched_abs,
                    .counters = if (p.counted.instructions != null) p.counted.source() else null,
                };
                self.live.selector_count += 1;
            }
            switch (l.drive) {
                .argv => {},
                .cdp, .webdriver => {
                    drivers[k] = .{ .io = self.io, .gpa = self.gpa, .drive = l.drive, .browser_name = @tagName(pin.name), .port = protocol_port, .url = url };
                    try drivers[k].?.start();
                },
            }
            if (page.kind == .instances) {
                // Each instance loads and settles before the next starts.
                ending = self.waitFor(&collector, p, &drivers[k], page, .loaded_count, k + 1);
                if (ending != .done) break;
                Io.sleep(self.io, .fromMilliseconds(page.settle_ms), .awake) catch {};
                self.live.mutex.lockUncancelable(self.io);
                const r = self.live.reading();
                self.live.mutex.unlock(self.io);
                try series.append(arena, r.footprint());
            }
        }

        if (started > 0 and ending == .done) switch (page.kind) {
            .timed, .chain, .retained => ending = self.waitFor(&collector, &processes[0], &drivers[0], page, .done, 0),
            .idle => {
                ending = self.waitFor(&collector, &processes[0], &drivers[0], page, .loaded_count, 1);
                if (ending == .done) {
                    Io.sleep(self.io, .fromMilliseconds(page.settle_ms), .awake) catch {};
                    self.live.mutex.lockUncancelable(self.io);
                    defer self.live.mutex.unlock(self.io);
                    const r = self.live.reading();
                    try collector.idle(&r);
                }
            },
            .instances => {
                self.live.mutex.lockUncancelable(self.io);
                defer self.live.mutex.unlock(self.io);
                const r = self.live.reading();
                if (series.items.len >= 2) try collector.instances(series.items, &r);
            },
        };

        // Records are made with the launch still live (the collector is
        // shared), then the engine is ended by the defer above.
        self.live.mutex.lockUncancelable(self.io);
        const records = collector.finish(ending) catch |err| {
            self.live.mutex.unlock(self.io);
            return err;
        };
        if (self.config.pressure) annotatePressure(collector.arena, collector.records.items, &self.live.notices) catch |err| {
            self.live.mutex.unlock(self.io);
            return err;
        };
        if (collector.log.items.len > 0) log_file.writeStreamingAll(self.io, collector.log.items) catch {};
        self.live.mutex.unlock(self.io);
        try self.writeRecords(records);
        std.debug.print("perf_bench: {s} {s} run {d}: {d} records ({s})\n", .{ @tagName(pin.name), page.page, run_index, records.len, @tagName(ending) });
        // Its text before the arenas go (the guard's line reads it).
        self.noteEnd(page, run_index, ending);
        return LaunchEnd.of(ending);
    }

    const WaitFor = enum { done, loaded_count };

    /// Until the page is done (or `n` instances have loaded), the engine
    /// exits, its driver fails, the page's time runs out, or a STOP file.
    fn waitFor(self: *Runner, c: *Collector, p: *Process, driver: *?Driver, page: suite_mod.Page, what: WaitFor, n: usize) collector_mod.Ending {
        const deadline_ms: f64 = @floatFromInt(@as(u64, page.timeout_s) * 1000);
        while (true) {
            {
                self.live.mutex.lockUncancelable(self.io);
                defer self.live.mutex.unlock(self.io);
                switch (what) {
                    .done => if (c.done) return .done,
                    .loaded_count => if (c.loads >= n) return .done,
                }
                if (self.live.sinceStart() > deadline_ms) return .{ .timeout = page.timeout_s };
            }
            if (p.hasExited()) return .{ .exited = self.copyUnderLock(c, p.termText()) };
            if (driver.*) |*d| if (d.failed()) |msg| return .{ .driver = self.copyUnderLock(c, msg) };
            if (self.stopped()) return .stopped;
            Io.sleep(self.io, .fromMilliseconds(20), .awake) catch {};
        }
    }

    /// `text` in the collector's arena (the server's threads use it too).
    fn copyUnderLock(self: *Runner, c: *Collector, text: []const u8) []const u8 {
        self.live.mutex.lockUncancelable(self.io);
        defer self.live.mutex.unlock(self.io);
        return c.arena.dupe(u8, text) catch "(out of memory)";
    }

    fn pageUrl(self: *const Runner, arena: Allocator, page: suite_mod.Page, token: []const u8) ![]const u8 {
        return passUrl(arena, self.server.port(), page, token, self.config.iterations, self.config.warmup, self.config.warmup_ms, self.config.settle_ms, self.pass());
    }

    fn pass(self: *const Runner) Pass {
        return passOf(self.config.collected, self.config.pressure);
    }

    /// A skipped launch (`Config.skips`): its records, no launch.
    fn writeSkipped(self: *Runner, pin: engines.Pin, page: suite_mod.Page, run_index: u32) !void {
        var arena_state: std.heap.ArenaAllocator = .init(self.gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const base: collector_mod.Base = .{
            .round = self.config.round,
            .time = try self.nowRfc3339(arena),
            .host = self.config.host,
            .engine = .{
                .name = pin.name,
                .version = pin.version,
                .build = pin.build,
                .commit = pin.commit,
                .optimize = pin.optimize,
                .target_cpu = pin.target_cpu,
                .v8 = pin.v8,
                .binary = pin.binary,
                .binary_sha256 = pin.sha256,
                .flags = &.{},
            },
            .page = page.page,
            .run = run_index,
        };
        try self.writeRecords(try skippedRecords(arena, base, page));
    }

    fn writeRecords(self: *Runner, records: []const journal.Record) !void {
        for (records) |r| {
            journal.validate(r) catch |err| {
                std.debug.print("perf_bench: a record of {s} failed validation ({t}); written anyway\n", .{ r.workload, err });
            };
            try journal.writeLine(&self.journal_writer.interface, r);
            self.records += 1;
        }
        try self.journal_writer.interface.flush();
    }
};

/// Whether `--only=<text>` runs `page`: its name or one of its workloads'
/// contains the text - or one of the texts, comma-separated (the on-demand
/// pressure pass's pages, window.zig `onlyOf`). A selected page runs all
/// its workloads.
/// A page an engine is not launched on (`perf_bench run --skip=<engine>:<page>`,
/// lane linperf1): the Linux report's Lightpanda, which hangs to the page's
/// timeout on frames.html, storage.html and observers-mutation-deliver.html
/// (rounds 13 and 14 left those launches out by hand). The other engines
/// run the page in the same pass, in their order; each of the engine's
/// workloads on it gets an `unsupported` record that says so, so the page's
/// rows read "not run" and never count in a comparison.
pub const Skip = struct {
    engine: journal.EngineName,
    page: []const u8,
};

/// `<engine>:<page>`; null where either part is not one.
pub fn parseSkip(text: []const u8) ?Skip {
    const colon = std.mem.indexOfScalar(u8, text, ':') orelse return null;
    if (colon + 1 >= text.len) return null;
    return .{ .engine = std.meta.stringToEnum(journal.EngineName, text[0..colon]) orelse return null, .page = text[colon + 1 ..] };
}

/// Whether `engine` skips `page`.
pub fn isSkipped(list: []const Skip, engine: journal.EngineName, page: []const u8) bool {
    for (list) |sk| if (sk.engine == engine and std.mem.eql(u8, sk.page, page)) return true;
    return false;
}

/// A skipped launch's records: every workload of the page `unsupported`,
/// with why.
pub fn skippedRecords(arena: Allocator, base: collector_mod.Base, page: suite_mod.Page) ![]const journal.Record {
    var c: Collector = .{ .arena = arena, .base = base, .page = page };
    const message = try std.fmt.allocPrint(arena, "not run: {s} is left out of {s} (perf_bench run --skip)", .{ base.engine.name.label(), page.page });
    for (page.workloads) |w| try c.failed.put(arena, w, .{ .message = message, .unsupported = true });
    return c.finish(.done);
}

pub fn pageSelected(page: suite_mod.Page, only: ?[]const u8) bool {
    const text = only orelse return true;
    if (text.len == 0) return true;
    var it = std.mem.tokenizeScalar(u8, text, ',');
    while (it.next()) |t| {
        if (std.mem.indexOf(u8, page.page, t) != null) return true;
        for (page.workloads) |w| if (std.mem.indexOf(u8, w, t) != null) return true;
    }
    return false;
}

/// The URL a launch opens: the page, with the harness's query
/// (tests/perf/harness.js). A retained page's settle time is its own (the
/// suite's `settle_ms`, the idle time before each reading) and it adds the
/// number of objects to make, `count`, so every engine makes the same
/// number; a timed page's adds its warm-up's floor in time, `warmup_ms`;
/// every other page's URL is what it always was.
pub fn pageUrlFor(arena: Allocator, port: u16, page: suite_mod.Page, token: []const u8, iterations: u32, warmup: u32, warmup_ms: u32, settle_ms: u32) ![]const u8 {
    // A timed page's warm-up has a floor in time too (`Config.warmup_ms`).
    if (page.kind == .timed) return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/{s}?perf={s}&iterations={d}&warmup={d}&warmup_ms={d}&steps={d}&settle={d}", .{
        port, page.page, token, iterations, warmup, warmup_ms, page.steps, settle_ms,
    });
    if (page.kind == .retained) return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/{s}?perf={s}&iterations={d}&warmup={d}&steps={d}&settle={d}&count={d}", .{
        port, page.page, token, iterations, warmup, page.steps, page.settle_ms, page.count,
    });
    return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/{s}?perf={s}&iterations={d}&warmup={d}&steps={d}&settle={d}", .{
        port, page.page, token, iterations, warmup, page.steps, settle_ms,
    });
}

/// The warm-up floor a launch's collector holds the page to: the run's
/// `warmup` runs and `warmup_ms` for a timed page, whose harness warms up
/// before each workload; none for any other page, which has no warm-up.
pub const WarmupFloor = struct { runs: u32 = 0, ms: u32 = 0 };

pub fn warmupFloorFor(page: suite_mod.Page, warmup: u32, warmup_ms: u32) WarmupFloor {
    if (page.kind != .timed) return .{};
    return .{ .runs = warmup, .ms = warmup_ms };
}

/// Which pass of a run a launch belongs to: the default pass (time,
/// instructions; a published round's only pass), the memory pass of a
/// lane's cost pair (`--collected`) or its pressure pass (`--pressure`).
/// The names one launch shows its engine: the token the page's URL carries
/// (`?perf=<token>`, and an instance's `<token>.<k>`), the profile directory,
/// and the binary the engine is started as (argv[0], and its directory the
/// working directory a Crane console runs in).
///
/// None of them names the engine's role, and each is one length for every
/// pin: they come from the pin's INDEX ("e00", "e01", ... - up to max_pins,
/// two digits), never its name. The role's name stays in the journal, the
/// logs and the reports, which a person reads and the engine never does.
/// Lane perfmove1 (2026-12-03, GitHub #27): with the token "<engine name>.
/// <page>.<run>", a base-vs-base pair of one console read dom.dialog-modal
/// 1.045 and url.anchor-search-get 1.242 with the launches apart, and the same
/// with the two copies swapped - the gap followed the role, because the
/// base's document URL ("crane_base") was 5 bytes longer than the tip's
/// ("crane"), and those rows' cost moves with the document URL's length (the
/// same pages with the URL set to one length read 0.993 and 1.004). A Crane
/// console is started through `<profile root>/bin/e<NN>/<its file name>`, a
/// link to its own directory (`linkConsoles`), so that its path - "tip-<sha>"
/// against "main-<sha>" - is one length too: the path an engine is started as
/// is on its initial stack (argv[0], the executable path), which moves where
/// its stack starts. `profile_root` is absolute (Runner.run resolves it).
pub const LaunchNames = struct {
    token: []const u8,
    instance_token: []const u8,
    profile: []const u8,
    binary: []const u8,
};

pub fn launchNames(arena: Allocator, profile_root: []const u8, pin_index: usize, pin: engines.Pin, page_index: u32, run_index: u32, instance: usize) Allocator.Error!LaunchNames {
    const token = try std.fmt.allocPrint(arena, "e{d:0>2}.{d}.{d}", .{ pin_index, page_index, run_index });
    return .{
        .token = token,
        .instance_token = try std.fmt.allocPrint(arena, "{s}.{d}", .{ token, instance }),
        .profile = try std.fmt.allocPrint(arena, "{s}/{s}.{d}", .{ profile_root, token, instance }),
        .binary = if (startedThroughLink(pin.name)) try consoleLink(arena, profile_root, pin_index, pin.binary) else pin.binary,
    };
}

/// Crane's consoles are the pins a pair compares (tip and base, a shared
/// window's tips): each is started through a link of one length. A browser
/// is started as itself - an app bundle finds its frameworks from its own path.
fn startedThroughLink(name: engines.Name) bool {
    return switch (name) {
        .crane, .crane_fast, .crane_base, .crane_control => true,
        else => false,
    };
}

/// `<profile root>/bin/e<NN>/<the binary's file name>`.
fn consoleLink(arena: Allocator, profile_root: []const u8, pin_index: usize, binary: []const u8) Allocator.Error![]const u8 {
    return std.fmt.allocPrint(arena, "{s}/bin/e{d:0>2}/{s}", .{ profile_root, pin_index, std.fs.path.basename(binary) });
}

/// The links `launchNames` starts each Crane console through: `<profile
/// root>/bin/e<NN>` to the directory its binary is in (the console reads its
/// snapshot from its working directory, which is that link).
fn linkConsoles(io: Io, arena: Allocator, profile_root: []const u8, pins: []const engines.Pin) !void {
    const bin_dir = try std.fmt.allocPrint(arena, "{s}/bin", .{profile_root});
    try Io.Dir.cwd().createDirPath(io, bin_dir);
    var dir = try Io.Dir.cwd().openDir(io, bin_dir, .{});
    defer dir.close(io);
    for (pins, 0..) |pin, i| {
        if (!startedThroughLink(pin.name)) continue;
        const target = try Io.Dir.cwd().realPathFileAlloc(io, std.fs.path.dirname(pin.binary) orelse ".", arena);
        const name = try std.fmt.allocPrint(arena, "e{d:0>2}", .{i});
        dir.deleteFile(io, name) catch |err| switch (err) {
            error.FileNotFound => {},
            else => return err,
        };
        try dir.symLink(io, target, name, .{ .is_directory = true });
    }
}

/// Removes the links `linkConsoles` made (the links alone: never what they point at).
fn unlinkConsoles(io: Io, arena: Allocator, profile_root: []const u8, pins: []const engines.Pin) void {
    const bin_dir = std.fmt.allocPrint(arena, "{s}/bin", .{profile_root}) catch return;
    var dir = Io.Dir.cwd().openDir(io, bin_dir, .{}) catch return;
    for (pins, 0..) |pin, i| {
        if (!startedThroughLink(pin.name)) continue;
        const name = std.fmt.allocPrint(arena, "e{d:0>2}", .{i}) catch continue;
        dir.deleteFile(io, name) catch {};
    }
    dir.close(io);
    Io.Dir.cwd().deleteDir(io, bin_dir) catch {};
}

pub const Pass = enum { default, memory, pressure };

pub fn passOf(collected: bool, pressure: bool) Pass {
    if (pressure) return .pressure;
    return if (collected) .memory else .default;
}

/// The warm-up floor in time a pass asks a timed page for: `--warmup-ms` on
/// the default pass, where time is read on a clock that has to be up
/// (GitHub #76); none on the memory and pressure passes, which keep the
/// warm-up of runs alone, so that what the memory bar reads is not the
/// garbage a longer warm-up leaves ([ruling netthread1-13]: lane
/// netthread1's method run read 0.35x to 1.87x steady figures with the
/// floor).
pub fn warmupMsOfPass(pass: Pass, warmup_ms: u32) u32 {
    return switch (pass) {
        .default => warmup_ms,
        .memory, .pressure => 0,
    };
}

/// The URL a launch of `pass` opens (`pageUrlFor`, with the pass's warm-up
/// floor and, on the memory and pressure passes, their marks).
pub fn passUrl(arena: Allocator, port: u16, page: suite_mod.Page, token: []const u8, iterations: u32, warmup: u32, warmup_ms: u32, settle_ms: u32, pass: Pass) ![]const u8 {
    const url = try pageUrlFor(arena, port, page, token, iterations, warmup, warmupMsOfPass(pass, warmup_ms), settle_ms);
    return switch (pass) {
        .default => url,
        .memory => collectedUrl(arena, page, url),
        .pressure => pressureUrl(arena, page, url),
    };
}

/// A timed page's URL in the pressure pass (`Config.pressure`): its collected
/// URL with `pressure=1`, which tells the harness to post the `pressure` mark
/// after each collection. Every other kind of page keeps its URL.
pub fn pressureUrl(arena: Allocator, page: suite_mod.Page, url: []const u8) ![]const u8 {
    if (page.kind != .timed) return url;
    return std.fmt.allocPrint(arena, "{s}&collect=1&pressure=1", .{url});
}

/// Whether a launch of `pin` in a run of `config` is Crane in its
/// remote-debugging mode: the pressure pass's consoles, and nothing else -
/// the memory pass launches them as published ([ruling mempress1-3]).
pub fn remoteDebugging(config: Config, pin: engines.Pin) bool {
    return config.pressure and pin.name.isCrane();
}

/// A timed page's URL in a collected pass (`Config.collected`): the page's
/// own URL with `collect=1`, which tells the harness to ask for a
/// collection after each workload's settled mark. Every other kind of page
/// keeps its URL: a retained page collects by itself, and a chain, an idle
/// page and an instances row have no settled mark.
pub fn collectedUrl(arena: Allocator, page: suite_mod.Page, url: []const u8) ![]const u8 {
    if (page.kind != .timed) return url;
    return std.fmt.allocPrint(arena, "{s}&collect=1", .{url});
}

/// What a collected pass's `pressure` mark got (tests/perf/harness.js):
/// after a workload's collection the page posts it, and the runner sends
/// the engine the critical memory-pressure notice over CDP before it
/// answers ([ruling perf-2]).
pub const Notice = enum {
    /// Memory.simulatePressureNotification{level: "critical"} was answered
    /// with a result.
    answered,
    /// The launch has no CDP link: the engine is not one the runner drives
    /// over CDP in this pass.
    none,
    /// The link or the command failed (a console from before the command
    /// answers "wasn't found"); the launch's log says why.
    failed,
};

/// A launch's notices: per workload, and the last one (the page's own row
/// is read after the last workload's).
pub const Notices = struct {
    by_workload: std.StringArrayHashMapUnmanaged(Notice) = .empty,
    last: ?Notice = null,
};

/// The journal's record of how a collected figure was read: the counter
/// `pressure_notice` on every record that has one - 1 when the critical
/// notice was answered before it, 0 when it was not (`cost` compares rule
/// (b)'s figures only between sides read the same way). A workload's figure
/// follows its own mark; the page's own row (`page.<file>`, read at the done
/// mark after the last workload's collection) follows the last.
pub fn annotatePressure(arena: Allocator, records: []journal.Record, notices: *const Notices) Allocator.Error!void {
    for (records) |*r| {
        const mem = r.memory orelse continue;
        if (mem.footprint_collected == null) continue;
        const notice: Notice = if (std.mem.startsWith(u8, r.workload, "page."))
            notices.last orelse .none
        else
            notices.by_workload.get(r.workload) orelse .none;
        const counters = try arena.alloc(journal.Counter, r.counters.len + 1);
        @memcpy(counters[0..r.counters.len], r.counters);
        counters[r.counters.len] = .{ .name = "pressure_notice", .value = if (notice == .answered) 1 else 0 };
        r.counters = counters;
    }
}

/// Ends `pids` by exact pid: SIGTERM to each, then SIGKILL to any still
/// there after `grace_ms`. How many needed SIGKILL. Never by name: a name
/// is not a process (crane_guard's rule, and Safari's WebKit processes may
/// be another app's).
pub fn endProcesses(io: Io, pids: []const i32, grace_ms: u32) usize {
    for (pids) |p| std.posix.kill(p, .TERM) catch {};
    var waited: u32 = 0;
    while (waited < grace_ms) : (waited += 20) {
        const left = for (pids) |p| {
            if (proc.usageOf(p) != null) break true;
        } else false;
        if (!left) return 0;
        Io.sleep(io, .fromMilliseconds(20), .awake) catch {};
    }
    var killed: usize = 0;
    for (pids) |p| if (proc.usageOf(p) != null) {
        std.posix.kill(p, .KILL) catch continue;
        killed += 1;
    };
    // Until the kernel has taken them (a KILLed process is gone at once
    // unless it is a zombie its parent has not reaped).
    var after: u32 = 0;
    while (after < 2000) : (after += 20) {
        const left = for (pids) |p| {
            if (proc.usageOf(p) != null) break true;
        } else false;
        if (!left) break;
        Io.sleep(io, .fromMilliseconds(20), .awake) catch {};
    }
    return killed;
}

const max_rest = 32;

/// The pid of a running process of the engine's app, if any: a launch
/// would not be the only one using it.
pub fn appRunning(names: []const []const u8) ?i32 {
    var pids: [8]i32 = undefined;
    const n = proc.named(names, 0, &pids);
    return if (n > 0) pids[0] else null;
}

/// The protocol side of a launch: Lightpanda's CDP session, Safari's or
/// Ladybird's WebDriver session, on a thread of their own (each blocks while
/// the page runs), with the error that ended it if one did.
const Driver = struct {
    io: Io,
    gpa: Allocator,
    drive: engines.Drive,
    browser_name: []const u8,
    port: u16,
    url: []const u8,
    thread: ?std.Thread = null,
    stop: std.atomic.Value(bool) = .init(false),
    err_buf: [256]u8 = undefined,
    err_len: std.atomic.Value(usize) = .init(0),
    ws: cdp.WebSocket = undefined,
    ws_open: std.atomic.Value(bool) = .init(false),
    wd: ?webdriver.Session = null,
    /// Set (release) once `wd` is written by the driver thread.
    wd_ready: std.atomic.Value(bool) = .init(false),
    arena: std.heap.ArenaAllocator = undefined,

    fn start(self: *Driver) !void {
        self.arena = .init(self.gpa);
        self.thread = try std.Thread.spawn(.{}, body, .{self});
    }

    fn fail(self: *Driver, comptime fmt: []const u8, args: anytype) void {
        const text = std.fmt.bufPrint(&self.err_buf, fmt, args) catch "driver failed";
        self.err_len.store(text.len, .release);
    }

    fn failed(self: *Driver) ?[]const u8 {
        const n = self.err_len.load(.acquire);
        return if (n == 0) null else self.err_buf[0..n];
    }

    fn body(self: *Driver) void {
        const arena = self.arena.allocator();
        switch (self.drive) {
            .argv => {},
            .cdp => {
                // Lightpanda's CDP server takes a moment to listen.
                var tries: u32 = 0;
                while (true) : (tries += 1) {
                    self.ws.connect(self.io, self.port, "/") catch |err| {
                        if (tries >= 100 or self.stop.load(.acquire)) return self.fail("CDP connect: {t}", .{err});
                        Io.sleep(self.io, .fromMilliseconds(100), .awake) catch {};
                        continue;
                    };
                    break;
                }
                self.ws_open.store(true, .release);
                var session: cdp.Session = .{ .ws = &self.ws, .gpa = arena };
                cdp.openPage(arena, &session, self.url) catch |err| return self.fail("CDP: {t}", .{err});
                // Keep the connection: read (and drop) events until it closes.
                while (!self.stop.load(.acquire)) {
                    const msg = self.ws.readText(self.gpa) catch return;
                    self.gpa.free(msg);
                }
            },
            .webdriver => {
                const s = webdriver.Session.create(arena, self.io, self.port, self.browser_name, 15_000) catch |err| return self.fail("WebDriver New Session: {t}", .{err});
                self.wd = s;
                self.wd_ready.store(true, .release);
                s.navigate(self.url) catch |err| return self.fail("WebDriver Navigate To: {t}", .{err});
            },
        }
    }

    /// Before the engine's processes end: the WebDriver session is deleted
    /// (Safari closes the window it opened; Ladybird exits its browser tree),
    /// and the CDP connection shut down, which ends its read loop (shutdown,
    /// not close: closing a socket another thread reads is a race on its
    /// descriptor).
    fn beginStop(self: *Driver) void {
        self.stop.store(true, .release);
        if (self.wd_ready.load(.acquire)) {
            // Not the driver thread's arena: that thread may be in Navigate To.
            var buf: [64 * 1024]u8 = undefined;
            var fba = std.heap.FixedBufferAllocator.init(&buf);
            self.wd.?.delete(fba.allocator());
        }
        if (self.ws_open.load(.acquire)) self.ws.stream.shutdown(self.io, .both) catch {};
    }

    /// After the engine's processes ended: join the thread, close.
    fn join(self: *Driver) void {
        self.stop.store(true, .release);
        if (self.thread) |t| t.join();
        if (self.ws_open.load(.acquire)) self.ws.close();
        self.ws_open.store(false, .release);
        self.thread = null;
        self.arena.deinit();
    }
};

const testing = std.testing;

test {
    _ = counting;
}

test "ending processes by exact pid: TERM first, KILL after the grace time" {
    if (!proc.supported) return error.SkipZigTest;
    const io = testing.io;
    // One that ends on TERM, one that ignores it.
    var polite = try std.process.spawn(io, .{ .argv = &.{ "/bin/sleep", "30" }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    var stubborn = try std.process.spawn(io, .{ .argv = &.{ "/bin/sh", "-c", "trap '' TERM; while :; do sleep 0.1; done" }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    // The pids, read BEFORE the reapers own the Child values: Child.wait
    // ends in Io.Threaded.childCleanupPosix, which writes `child.id = null`
    // on the reaper's thread, so a read of `id` here after the spawn raced
    // with it (ThreadSanitizer, -Dsanitize-thread: the reaper's write at
    // Threaded.zig childCleanupPosix against this thread's read of
    // `polite.id`; the runner itself copies the pid before it starts its
    // waiter, `Process.pid`).
    const pids = [_]i32{ polite.id.?, stubborn.id.? };
    // Reap each as it ends, as launchd does for Safari: a zombie still reads.
    const Reaper = struct {
        fn run(c: *std.process.Child, i: Io) void {
            _ = c.wait(i) catch {};
        }
    };
    const t1 = try std.Thread.spawn(.{}, Reaper.run, .{ &polite, io });
    const t2 = try std.Thread.spawn(.{}, Reaper.run, .{ &stubborn, io });
    // Let the shell install its trap.
    Io.sleep(io, .fromMilliseconds(300), .awake) catch {};
    const killed = endProcesses(io, &pids, 1000);
    const gone = [2]bool{ proc.usageOf(pids[0]) == null, proc.usageOf(pids[1]) == null };
    // Whatever endProcesses did, the test leaves nothing behind (a failing
    // version must fail, not hang on a child that ignores TERM).
    for (pids) |p| std.posix.kill(p, .KILL) catch {};
    t1.join();
    t2.join();
    // Only the one that ignored TERM needed KILL; both were gone when it returned.
    try testing.expectEqual(@as(usize, 1), killed);
    try testing.expect(gone[0] and gone[1]);
}

test "a run's guard: N launches of one engine in a row that time out or crash stop it; a finished page starts the count again" {
    const none: ?FailureGuard.Streak = null;
    var g: FailureGuard = .{ .max = 3 };
    // The two sides alternate; only one of them is failing.
    try testing.expectEqual(none, g.note(0, .timeout));
    try testing.expectEqual(none, g.note(1, .done));
    try testing.expectEqual(none, g.note(0, .crash));
    // A finished page starts the count again.
    try testing.expectEqual(none, g.note(0, .done));
    try testing.expectEqual(none, g.note(0, .timeout));
    try testing.expectEqual(none, g.note(0, .timeout));
    // A launch that could not be driven is neither: the count stands.
    try testing.expectEqual(none, g.note(0, .other));
    const streak = g.note(0, .crash).?;
    try testing.expectEqual(@as(u32, 2), streak.timeouts);
    try testing.expectEqual(@as(u32, 1), streak.crashes);
    // The other side's count is its own.
    try testing.expectEqual(none, g.note(1, .timeout));
    try testing.expectEqual(none, g.note(1, .timeout));
    try testing.expectEqual(@as(u32, 3), g.note(1, .timeout).?.timeouts);
    // 0: never.
    var off: FailureGuard = .{ .max = 0 };
    for (0..10) |_| try testing.expectEqual(none, off.note(0, .timeout));

    // The line a stopped run ends with names the engine, the crashes and the
    // last launch; the exit status says which ending it was.
    var buf: [512]u8 = undefined;
    var w: Io.Writer = .fixed(&buf);
    const failing: Outcome = .{ .failing = .{ .engine = .crane, .label = "crane", .streak = streak, .last = "workloads/attributes.html run 0: the engine exited before the page finished: signal 6" } };
    try failing.line(&w);
    try testing.expectEqualStrings("perf_bench: STOPPED: 3 launches of crane in a row ended without the page finishing (2 timed out, 1 crashed); the last: workloads/attributes.html run 0: the engine exited before the page finished: signal 6\n", w.buffered());
    try testing.expectEqual(@as(u8, 4), failing.exitCode());
    try testing.expectEqual(@as(u8, 3), (Outcome{ .stopped = {} }).exitCode());
    try testing.expectEqual(@as(u8, 0), (Outcome{ .complete = {} }).exitCode());
    // The endings of a launch, as the guard reads them.
    try testing.expectEqual(LaunchEnd.timeout, LaunchEnd.of(.{ .timeout = 600 }));
    try testing.expectEqual(LaunchEnd.crash, LaunchEnd.of(.{ .exited = "signal 11" }));
    try testing.expectEqual(LaunchEnd.other, LaunchEnd.of(.{ .driver = "CDP connect" }));
    try testing.expectEqual(LaunchEnd.done, LaunchEnd.of(.done));
    try testing.expectEqual(LaunchEnd.stopped, LaunchEnd.of(.stopped));
}

test "perf_bench check refuses a Crane build that says it started without its snapshot (GitHub #211)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // A build with its snapshot inside it says nothing of it: the crane's
    // banner and log (GitHub #549), or the retired console's.
    try testing.expectEqual(@as(?[]const u8, null), try snapshotProblem(a, "crane", "Crane 0.1.0-dev (7636f14a2)\nPress Ctrl-C to stop.\n[nav] tab 1 -> http://127.0.0.1:8000/workloads/dom.html?perf=e00.0.0\n"));
    try testing.expectEqual(@as(?[]const u8, null), try snapshotProblem(a, "crane_control", "repl: the browser console\nran 42\n"));
    // Today's process says why it has none.
    try testing.expectEqualStrings(
        "crane_base: started without its snapshot: warning(process): starting without a snapshot: why (each page's realm is built from scratch: a slower start)",
        (try snapshotProblem(a, "crane_base", "banner\nwarning(process): starting without a snapshot: why (each page's realm is built from scratch: a slower start)\nran 42\n")).?,
    );
    // A console from before #211, frozen without the file beside it.
    try testing.expect((try snapshotProblem(a, "crane_control", "warning: no snapshot file beside this executable; starting without a snapshot (each page's realm is built from scratch: a slower start)")) != null);
}

test "perf_bench check's launches: every pinned engine needs an ok record of the check page, and each that has none is named" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const pins = [_]engines.Pin{
        .{ .name = .crane, .version = "tip", .build = "release", .binary = "/t/crane", .sha256 = sha },
        .{ .name = .crane_base, .version = "main", .build = "release", .binary = "/m/crane", .sha256 = sha },
        .{ .name = .chrome, .version = "157", .build = "stable", .binary = "/c/chrome", .sha256 = sha },
    };
    const record: journal.Record = .{
        .format = journal.format_name,
        .round = 0,
        .time = "2026-11-24T22:00:00Z",
        .host = .{ .name = "h", .os = "macOS", .arch = "aarch64", .cpu = "M", .cores = 8, .memory_bytes = 1 },
        .engine = .{ .name = .crane, .version = "tip", .build = "release", .binary = "/t/crane", .binary_sha256 = sha, .flags = &.{} },
        .page = check_page.page,
        .workload = "overhead.empty",
        .kind = .timed,
        .run = 0,
        .status = .ok,
    };
    // 2026-11-23's console: every script threw, so no result in the time.
    var broken = record;
    broken.engine.name = .crane_base;
    broken.status = .timeout;
    broken.message = "no result in 60 s";
    // The page's own row is not the workload's.
    var page_row = record;
    page_row.engine.name = .chrome;
    page_row.workload = "page.overhead";
    const problems = try checkProblems(a, &.{ record, broken, page_row }, &pins);
    try testing.expectEqual(@as(usize, 2), problems.len);
    try testing.expectEqualStrings("crane_base: timeout on workloads/overhead.html: no result in 60 s", problems[0]);
    try testing.expectEqualStrings("chrome: no record of overhead.empty (the launch made none)", problems[1]);
    // Every engine answered: nothing to say.
    var chrome_ok = record;
    chrome_ok.engine.name = .chrome;
    var base_ok = record;
    base_ok.engine.name = .crane_base;
    try testing.expectEqual(@as(usize, 0), (try checkProblems(a, &.{ record, base_ok, chrome_ok }, &pins)).len);
}

test "a shared run's check: each tip is its own console, found by its binary ([ruling tools3-1])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const pins = [_]engines.Pin{
        .{ .name = .crane_base, .version = "main", .build = "release", .binary = "/m/crane", .sha256 = sha },
        .{ .name = .crane, .version = "tip1", .build = "release", .binary = "/t1/crane", .sha256 = sha },
        .{ .name = .crane, .version = "tip2", .build = "release", .binary = "/t2/crane", .sha256 = sha },
    };
    const ok: journal.Record = .{
        .format = journal.format_name,
        .round = 0,
        .time = "2026-11-30T22:00:00Z",
        .host = .{ .name = "h", .os = "macOS", .arch = "aarch64", .cpu = "M", .cores = 8, .memory_bytes = 1 },
        .engine = .{ .name = .crane_base, .version = "main", .build = "release", .binary = "/m/crane", .binary_sha256 = sha, .flags = &.{} },
        .page = check_page.page,
        .workload = "overhead.empty",
        .kind = .timed,
        .run = 0,
        .status = .ok,
    };
    var tip1 = ok;
    tip1.engine.name = .crane;
    tip1.engine.binary = "/t1/crane";
    // The second tip's console made no record: the first tip's does not
    // stand for it.
    const problems = try checkProblems(a, &.{ ok, tip1 }, &pins);
    try testing.expectEqual(@as(usize, 1), problems.len);
    try testing.expectEqualStrings("crane-2: no record of overhead.empty (the launch made none)", problems[0]);
    var tip2 = tip1;
    tip2.engine.binary = "/t2/crane";
    try testing.expectEqual(@as(usize, 0), (try checkProblems(a, &.{ ok, tip1, tip2 }, &pins)).len);
    // A record's pin: by name where the name is the set's only one, by
    // binary where a shared set repeats it.
    try testing.expectEqual(@as(?usize, 0), pinOf(&pins, ok));
    try testing.expectEqual(@as(?usize, 1), pinOf(&pins, tip1));
    try testing.expectEqual(@as(?usize, 2), pinOf(&pins, tip2));
    var stray = tip1;
    stray.engine.binary = "/t3/crane";
    try testing.expectEqual(@as(?usize, null), pinOf(&pins, stray));
}

test "a shared run's guard counts each console's failed launches apart: a broken tip between working ones still stops the run" {
    const none: ?FailureGuard.Streak = null;
    var g: FailureGuard = .{ .max = 3 };
    // Base, tip 1 (broken), tip 2, interleaved.
    for (0..2) |_| {
        try testing.expectEqual(none, g.note(0, .done));
        try testing.expectEqual(none, g.note(1, .timeout));
        try testing.expectEqual(none, g.note(2, .done));
    }
    try testing.expectEqual(none, g.note(0, .done));
    try testing.expectEqual(@as(u32, 3), g.note(1, .timeout).?.timeouts);
}

/// Every ordered pair of different consoles that run one right after the
/// other in `rows` runs of one page, counted; and each console's count in
/// each position.
fn orderCounts(order: Order, n: usize, rows: usize, page: u32, adjacent: []u32, position: []u32) void {
    @memset(adjacent, 0);
    @memset(position, 0);
    var buf: [16]usize = undefined;
    for (0..rows) |r| {
        const row = buf[0..n];
        launchOrder(order, @intCast(r), page, row);
        for (row, 0..) |c, pos| position[c * n + pos] += 1;
        for (row[0 .. n - 1], row[1..]) |x, y| adjacent[x * n + y] += 1;
    }
}

test "the launch order: rotation for a run, and a balanced (Williams) order for a shared window - every position and every predecessor equally often; for two consoles, the rotation itself" {
    var buf: [16]usize = undefined;
    var rot: [16]usize = undefined;
    // Rotation: the order given, rotated by the run, whatever the page.
    for (0..7) |r| for (0..3) |p| {
        launchOrder(.rotate, @intCast(r), @intCast(p), buf[0..3]);
        for (0..3) |k| try testing.expectEqual((k + r) % 3, buf[k]);
    };
    // Two consoles: the balanced order IS the rotation, so a pair runs as
    // it always has.
    for (0..9) |r| for (0..40) |p| {
        launchOrder(.rotate, @intCast(r), @intCast(p), rot[0..2]);
        launchOrder(.balanced, @intCast(r), @intCast(p), buf[0..2]);
        try testing.expectEqualSlices(usize, rot[0..2], buf[0..2]);
    };
    // Rotation keeps the cycle: with three consoles, console 2 runs right
    // after console 1 in every run but those where it is first - the
    // carryover a shared window must not have.
    var adjacent: [256]u32 = undefined;
    var position: [256]u32 = undefined;
    orderCounts(.rotate, 3, 6, 0, adjacent[0..9], position[0..9]);
    try testing.expectEqual(@as(u32, 4), adjacent[1 * 3 + 2]);
    try testing.expectEqual(@as(u32, 0), adjacent[2 * 3 + 1]);
    // Balanced: over R runs (n for an even n, 2n for an odd one), every
    // console in every position R/n times, and every ordered pair of
    // consoles adjacent R/n times... once (even n) or twice (odd n).
    for ([_]usize{ 3, 4, 5, 6, 7 }) |n| {
        const rows = if (n % 2 == 0) n else 2 * n;
        for ([_]u32{ 0, 1, 5 }) |page| {
            orderCounts(.balanced, n, rows, page, adjacent[0 .. n * n], position[0 .. n * n]);
            for (0..n) |c| for (0..n) |pos| try testing.expectEqual(@as(u32, @intCast(rows / n)), position[c * n + pos]);
            for (0..n) |x| for (0..n) |y| {
                const want: u32 = if (x == y) 0 else if (n % 2 == 0) 1 else 2;
                try testing.expectEqual(want, adjacent[x * n + y]);
            };
        }
        // Each run's order is a permutation of the consoles.
        for (0..rows) |r| {
            launchOrder(.balanced, @intCast(r), 0, buf[0..n]);
            var seen: [16]bool = @splat(false);
            for (buf[0..n]) |c| {
                try testing.expect(!seen[c]);
                seen[c] = true;
            }
        }
    }
    // The page moves the row, so the runs left over past a multiple of R
    // fall on different rows on different pages.
    launchOrder(.balanced, 6, 0, buf[0..3]);
    launchOrder(.balanced, 6, 1, rot[0..3]);
    try testing.expect(!std.mem.eql(usize, buf[0..3], rot[0..3]));
}

test "a page's URL: a timed page's warm-up floor in time; a retained page's count and settle time; every other page's as it was" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The URL every page had before retained pages existed, byte for byte.
    const timed: suite_mod.Page = .{ .page = "workloads/attributes.html", .kind = .timed, .workloads = &.{"dom.getter-loop"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/attributes.html?perf=chrome.2.0.0&iterations=10&warmup=3&warmup_ms=200&steps=0&settle=500", try pageUrlFor(a, 8123, timed, "chrome.2.0.0", 10, 3, 200, 500));
    const chain: suite_mod.Page = .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/load/news.html?perf=t.0&iterations=10&warmup=3&steps=10&settle=500", try pageUrlFor(a, 8123, chain, "t.0", 10, 3, 200, 500));
    const idle: suite_mod.Page = .{ .page = "memory/idle.html", .kind = .idle, .settle_ms = 3000, .workloads = &.{"memory.idle-page"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/memory/idle.html?perf=t.0&iterations=10&warmup=3&steps=0&settle=500", try pageUrlFor(a, 8123, idle, "t.0", 10, 3, 200, 500));
    // A retained page: its own settle time and its count.
    const retained: suite_mod.Page = .{ .page = "memory/elements-detached-div.html", .kind = .retained, .count = 100000, .settle_ms = 3000, .workloads = &.{"elements.detached-div"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/memory/elements-detached-div.html?perf=crane.17.0.0&iterations=10&warmup=3&steps=0&settle=3000&count=100000", try pageUrlFor(a, 8123, retained, "crane.17.0.0", 10, 3, 200, 500));
}

test "the warm-up floor a launch holds its page to: the run's for a timed page, none for any other" {
    const timed: suite_mod.Page = .{ .page = "workloads/fetch.html", .kind = .timed, .workloads = &.{"fetch.loopback-stream"} };
    try testing.expectEqual(WarmupFloor{ .runs = 3, .ms = 200 }, warmupFloorFor(timed, 3, 200));
    try testing.expectEqual(WarmupFloor{ .runs = 0, .ms = 0 }, warmupFloorFor(timed, 0, 0));
    for ([_]suite_mod.Page{
        .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} },
        .{ .page = "memory/idle.html", .kind = .idle, .settle_ms = 3000, .workloads = &.{"memory.idle-page"} },
        .{ .page = "memory/elements-detached-div.html", .kind = .retained, .count = 100000, .settle_ms = 3000, .workloads = &.{"elements.detached-div"} },
    }) |page| try testing.expectEqual(WarmupFloor{}, warmupFloorFor(page, 3, 200));
}

test "each pass asks for its own warm-up: the default pass the floor in time, the memory and pressure passes the runs alone ([ruling netthread1-13])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(Pass.default, passOf(false, false));
    try testing.expectEqual(Pass.memory, passOf(true, false));
    // `--pressure` sets `collected` with it (main.zig).
    try testing.expectEqual(Pass.pressure, passOf(true, true));
    try testing.expectEqual(@as(u32, 200), warmupMsOfPass(.default, 200));
    try testing.expectEqual(@as(u32, 0), warmupMsOfPass(.memory, 200));
    try testing.expectEqual(@as(u32, 0), warmupMsOfPass(.pressure, 200));
    const timed: suite_mod.Page = .{ .page = "workloads/fetch.html", .kind = .timed, .workloads = &.{"fetch.loopback-stream"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/fetch.html?perf=crane.4.0.0&iterations=10&warmup=3&warmup_ms=200&steps=0&settle=500", try passUrl(a, 8123, timed, "crane.4.0.0", 10, 3, 200, 500, .default));
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/fetch.html?perf=crane.4.0.0&iterations=10&warmup=3&warmup_ms=0&steps=0&settle=500&collect=1", try passUrl(a, 8123, timed, "crane.4.0.0", 10, 3, 200, 500, .memory));
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/fetch.html?perf=crane.4.0.0&iterations=10&warmup=3&warmup_ms=0&steps=0&settle=500&collect=1&pressure=1", try passUrl(a, 8123, timed, "crane.4.0.0", 10, 3, 200, 500, .pressure));
    // The collector holds each pass's page to that pass's floor.
    try testing.expectEqual(WarmupFloor{ .runs = 3, .ms = 200 }, warmupFloorFor(timed, 3, warmupMsOfPass(.default, 200)));
    try testing.expectEqual(WarmupFloor{ .runs = 3, .ms = 0 }, warmupFloorFor(timed, 3, warmupMsOfPass(.memory, 200)));
    // A page that is not timed has no warm-up in any pass.
    const chain: suite_mod.Page = .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} };
    try testing.expectEqualStrings("http://127.0.0.1:8123/load/news.html?perf=t.0&iterations=10&warmup=3&steps=10&settle=500", try passUrl(a, 8123, chain, "t.0", 10, 3, 200, 500, .memory));
}

test "a collected pass: a timed page's URL asks for it, and no other page's URL changes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const timed: suite_mod.Page = .{ .page = "workloads/streams.html", .kind = .timed, .workloads = &.{"streams.reader"} };
    const plain = try pageUrlFor(a, 8123, timed, "crane.2.0.0", 10, 3, 200, 500);
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/streams.html?perf=crane.2.0.0&iterations=10&warmup=3&warmup_ms=200&steps=0&settle=500&collect=1", try collectedUrl(a, timed, plain));
    for ([_]suite_mod.Page{
        .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} },
        .{ .page = "memory/idle.html", .kind = .idle, .settle_ms = 3000, .workloads = &.{"memory.idle-page"} },
        .{ .page = "memory/instance.html", .kind = .instances, .instances = 4, .workloads = &.{"memory.instances"} },
        .{ .page = "memory/elements-detached-div.html", .kind = .retained, .count = 100000, .settle_ms = 3000, .workloads = &.{"elements.detached-div"} },
    }) |page| {
        const url = try pageUrlFor(a, 8123, page, "t.0", 10, 3, 200, 500);
        try testing.expectEqualStrings(url, try collectedUrl(a, page, url));
    }
}

test "a launch is refused while its engine's app is already running" {
    if (!proc.supported) return error.SkipZigTest;
    // This test's own process stands in for a Safari left running.
    const me: i32 = @intCast(std.c.getpid());
    var name_buf: [256]u8 = undefined;
    const name = try proc.nameOf(me, &name_buf);
    try testing.expect(appRunning(&.{name}) != null);
    try testing.expectEqual(@as(?i32, null), appRunning(&.{"no-such-process-perf0b"}));
    try testing.expectEqual(@as(?i32, null), appRunning(&.{}));
}

test "a collected pass's records say how each collected figure was read: after the critical notice, or not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sha = "abababababababababababababababababababababababababababababababab";
    const base: journal.Record = .{
        .format = journal.format_name,
        .round = 0,
        .time = "2026-11-30T10:00:00Z",
        .host = .{ .name = "h", .os = "macOS", .arch = "aarch64", .cpu = "M", .cores = 8, .memory_bytes = 1 },
        .engine = .{ .name = .crane, .version = "tip", .build = "release", .binary = "/t/crane", .binary_sha256 = sha, .flags = &.{} },
        .page = "workloads/timers.html",
        .workload = "",
        .kind = .timed,
        .run = 0,
        .status = .ok,
    };
    const mem: journal.Memory = .{ .footprint_start = 1, .footprint_end = 1, .footprint_peak = 1, .resident_end = 1, .processes = 1, .footprint_settled = 1, .footprint_collected = 1 };
    var records = [_]journal.Record{ base, base, base, base, base, base };
    records[0].workload = "timers.set-timeout-batch";
    records[0].memory = mem;
    records[1].workload = "timers.promise-chain";
    records[1].memory = mem;
    // A record that already has a counter keeps it.
    records[1].counters = &.{.{ .name = "forced_gc", .value = 1 }};
    records[2].workload = "timers.queue-microtask";
    records[2].memory = mem;
    // No collected figure (its collection could not be asked for): nothing to say.
    records[3].workload = "timers.message-channel";
    records[3].memory = mem;
    records[3].memory.?.footprint_collected = null;
    // A collected figure with no pressure mark before it (a page from before the mark).
    records[4].workload = "timers.unmarked";
    records[4].memory = mem;
    // The page's own row: read after the last workload's.
    records[5].workload = "page.timers";
    records[5].kind = .idle;
    records[5].memory = mem;
    var notices: Notices = .{};
    try notices.by_workload.put(a, "timers.set-timeout-batch", .answered);
    try notices.by_workload.put(a, "timers.promise-chain", .failed);
    try notices.by_workload.put(a, "timers.queue-microtask", .none);
    notices.last = .answered;
    try annotatePressure(a, &records, &notices);
    const want = [_]?f64{ 1, 0, 0, null, 0, 1 };
    for (records, want) |r, w| {
        var found: ?f64 = null;
        for (r.counters) |c| if (std.mem.eql(u8, c.name, "pressure_notice")) {
            found = c.value;
        };
        try testing.expectEqual(w, found);
    }
    try testing.expectEqualStrings("forced_gc", records[1].counters[0].name);
    try testing.expectEqual(@as(usize, 2), records[1].counters.len);
}

test "the pressure pass alone runs Crane in its remote-debugging mode and asks the page for the pressure mark; the memory pass is exactly as before" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const timed: suite_mod.Page = .{ .page = "workloads/timers.html", .kind = .timed, .workloads = &.{"timers.message-channel"} };
    const plain = try pageUrlFor(a, 8123, timed, "crane.3.0.0", 10, 3, 200, 500);
    const collected = try collectedUrl(a, timed, plain);
    // The memory pass's URL: collect=1 and nothing else, as before lane mempress1.
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/timers.html?perf=crane.3.0.0&iterations=10&warmup=3&warmup_ms=200&steps=0&settle=500&collect=1", collected);
    // The pressure pass's: the same, and pressure=1.
    try testing.expectEqualStrings("http://127.0.0.1:8123/workloads/timers.html?perf=crane.3.0.0&iterations=10&warmup=3&warmup_ms=200&steps=0&settle=500&collect=1&pressure=1", try pressureUrl(a, timed, plain));
    // No other kind of page is asked for it.
    const chain: suite_mod.Page = .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} };
    const chain_url = try pageUrlFor(a, 8123, chain, "t.0", 10, 3, 200, 500);
    try testing.expectEqualStrings(chain_url, try pressureUrl(a, chain, chain_url));
    const sha = "abababababababababababababababababababababababababababababababab";
    const crane: engines.Pin = .{ .name = .crane, .version = "v", .build = "b", .binary = "/b/crane", .sha256 = sha };
    const base: engines.Pin = .{ .name = .crane_base, .version = "v", .build = "b", .binary = "/m/crane", .sha256 = sha };
    const chrome: engines.Pin = .{ .name = .chrome, .version = "157", .build = "b", .binary = "/c/chrome", .sha256 = sha };
    const cfg = struct {
        fn of(collected_pass: bool, pressure_pass: bool) Config {
            return .{ .suite = .{ .format = "crane-perf-suite/1", .pages = &.{} }, .root = "", .out_dir = "", .profile_root = "", .round = 0, .runs = 1, .pins = &.{}, .host = undefined, .environ = undefined, .collected = collected_pass, .pressure = pressure_pass };
        }
    }.of;
    // The memory pass (--collected): the console, as before.
    try testing.expect(!remoteDebugging(cfg(true, false), crane));
    try testing.expect(!remoteDebugging(cfg(true, false), base));
    try testing.expect(!remoteDebugging(cfg(false, false), crane));
    // The pressure pass: both Crane sides, no browser.
    try testing.expect(remoteDebugging(cfg(true, true), crane));
    try testing.expect(remoteDebugging(cfg(true, true), base));
    try testing.expect(!remoteDebugging(cfg(true, true), chrome));
}

test "--only takes several pages, comma-separated: the on-demand pressure pass's pages" {
    const blob: suite_mod.Page = .{ .page = "workloads/blob.html", .kind = .timed, .workloads = &.{"blob.slice"} };
    const events: suite_mod.Page = .{ .page = "workloads/events.html", .kind = .timed, .workloads = &.{"events.custom-event"} };
    const timers: suite_mod.Page = .{ .page = "workloads/timers.html", .kind = .timed, .workloads = &.{"timers.message-channel"} };
    try testing.expect(pageSelected(blob, "workloads/blob.html,workloads/events.html"));
    try testing.expect(pageSelected(events, "workloads/blob.html,workloads/events.html"));
    try testing.expect(!pageSelected(timers, "workloads/blob.html,workloads/events.html"));
    // One text, as before.
    try testing.expect(pageSelected(timers, "timers"));
    try testing.expect(!pageSelected(timers, "blob"));
}

test "a launch shows its engine nothing of its role: a tip's and a base's page URLs, profile paths and argv are byte-length-equal on every page and pass (lane perfmove1)" {
    // A base-vs-base pair of one console (two copies) read dom.dialog-modal
    // 1.045 and url.anchor-search-get 1.242 with the launches apart, and the
    // same with the copies swapped: the gap followed the role. The token in
    // the page's URL was the engine's name, "crane" or "crane_base", so the
    // base's document URL was 5 bytes longer, and those rows' cost moves with
    // it (the same pages with the URL set to one length read 0.993 and 1.004).
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const tip: engines.Pin = .{ .name = .crane, .version = "7396e9891", .build = "b", .binary = "/w/bins/tip-7396e9891/crane", .sha256 = "" };
    const base: engines.Pin = .{ .name = .crane_base, .version = "1020309005", .build = "b", .binary = "/w/bins/main-1020309005/crane", .sha256 = "" };
    const pins = [_]engines.Pin{ tip, base };
    const pages = [_]suite_mod.Page{
        .{ .page = "workloads/dialog.html", .kind = .timed, .workloads = &.{"dom.dialog-modal"} },
        .{ .page = "load/news.html", .kind = .chain, .steps = 10, .workloads = &.{"load.news"} },
        .{ .page = "memory/idle.html", .kind = .idle, .settle_ms = 3000, .workloads = &.{"memory.idle-page"} },
        .{ .page = "memory/elements-detached-div.html", .kind = .retained, .count = 100000, .settle_ms = 3000, .workloads = &.{"elements.detached-div"} },
        .{ .page = "memory/instance.html", .kind = .instances, .instances = 4, .settle_ms = 3000, .workloads = &.{"memory.instances"} },
        .{ .page = "workloads/dump.html", .kind = .timed, .mcp = true, .workloads = &.{"dump.markdown-docs"} },
    };
    for (pages, 0..) |page, page_index| for ([_]Pass{ .default, .memory, .pressure }) |pass| for (0..3) |run| for (0..2) |instance| {
        var names: [2]LaunchNames = undefined;
        var urls: [2][]const u8 = undefined;
        var launches: [2]engines.Launch = undefined;
        for (pins, 0..) |pin, i| {
            names[i] = try launchNames(a, "/w/out/profiles", i, pin, @intCast(page_index), @intCast(run), instance);
            urls[i] = try passUrl(a, 8123, page, names[i].instance_token, 10, 3, 200, 500, pass);
            var launched = pin;
            launched.binary = names[i].binary;
            // An mcp page's listener, on each launch's own port (a free one).
            const mcp_port: u16 = if (page.mcp) @intCast(9444 + 1000 * i) else 0;
            launches[i] = try engines.launchWith(a, launched, urls[i], names[i].profile, 0, .{ .remote_debugging = pass == .pressure, .mcp_port = mcp_port });
            // The role's name is nowhere the engine can read it.
            try testing.expect(std.mem.indexOf(u8, urls[i], "crane") == null);
            try testing.expect(std.mem.indexOf(u8, names[i].profile, "crane") == null);
        }
        try testing.expectEqual(urls[0].len, urls[1].len);
        try testing.expectEqual(names[0].profile.len, names[1].profile.len);
        try testing.expectEqual(launches[0].argv.len, launches[1].argv.len);
        for (launches[0].argv, launches[1].argv) |x, y| if (!std.mem.startsWith(u8, x, "--remote-debugging-port=") and !std.mem.startsWith(u8, x, "--mcp-port=")) try testing.expectEqual(x.len, y.len);
        try testing.expectEqual(launches[0].cwd.?.len, launches[1].cwd.?.len);
        try testing.expectEqual(launches[0].env.len, launches[1].env.len);
    };
    // Up to max_pins consoles (a shared window's tips): every index one length.
    const first = try launchNames(a, "/p", 0, tip, 0, 0, 0);
    const last = try launchNames(a, "/p", max_pins - 1, tip, 0, 0, 0);
    try testing.expectEqual(first.token.len, last.token.len);
}

test "a Crane console is started through a link of one length to its own directory; the run removes the link, never the console" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "bins/tip-7396e9891");
    try tmp.dir.createDirPath(io, "bins/main-1020309005");
    try tmp.dir.writeFile(io, .{ .sub_path = "bins/tip-7396e9891/crane", .data = "tip" });
    try tmp.dir.writeFile(io, .{ .sub_path = "bins/main-1020309005/crane", .data = "base" });
    try tmp.dir.createDirPath(io, "out/profiles");
    const root = try tmp.dir.realPathFileAlloc(io, ".", a);
    const profile_root = try std.fmt.allocPrint(a, "{s}/out/profiles", .{root});
    const pins = [_]engines.Pin{
        .{ .name = .crane, .version = "t", .build = "b", .binary = try std.fmt.allocPrint(a, "{s}/bins/tip-7396e9891/crane", .{root}), .sha256 = "" },
        .{ .name = .crane_base, .version = "b", .build = "b", .binary = try std.fmt.allocPrint(a, "{s}/bins/main-1020309005/crane", .{root}), .sha256 = "" },
        .{ .name = .chrome, .version = "c", .build = "b", .binary = "/Applications/Chrome.app/Contents/MacOS/Chrome", .sha256 = "" },
    };
    try linkConsoles(io, a, profile_root, &pins);
    const tip = try launchNames(a, profile_root, 0, pins[0], 0, 0, 0);
    const base = try launchNames(a, profile_root, 1, pins[1], 0, 0, 0);
    try testing.expectEqual(tip.binary.len, base.binary.len);
    // Each link reaches its own console.
    var buf: [8]u8 = undefined;
    try testing.expectEqualStrings("tip", try Io.Dir.cwd().readFile(io, tip.binary, &buf));
    try testing.expectEqualStrings("base", try Io.Dir.cwd().readFile(io, base.binary, &buf));
    // A browser is started as itself.
    try testing.expectEqualStrings(pins[2].binary, (try launchNames(a, profile_root, 2, pins[2], 0, 0, 0)).binary);
    unlinkConsoles(io, a, profile_root, &pins);
    try testing.expectError(error.FileNotFound, tmp.dir.access(io, "out/profiles/bin", .{}));
    try testing.expectEqualStrings("tip", try tmp.dir.readFile(io, "bins/tip-7396e9891/crane", &buf));
    try testing.expectEqualStrings("base", try tmp.dir.readFile(io, "bins/main-1020309005/crane", &buf));
}

test "--skip: an engine left out of a page by name; its workloads there recorded as not run, every other engine's untouched" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const sk = parseSkip("lightpanda:workloads/frames.html").?;
    try testing.expectEqual(journal.EngineName.lightpanda, sk.engine);
    try testing.expectEqualStrings("workloads/frames.html", sk.page);
    try testing.expect(parseSkip("lightpanda") == null);
    try testing.expect(parseSkip("nobody:workloads/frames.html") == null);
    try testing.expect(parseSkip("lightpanda:") == null);
    const list = [_]Skip{ sk, .{ .engine = .lightpanda, .page = "workloads/storage.html" } };
    try testing.expect(isSkipped(&list, .lightpanda, "workloads/frames.html"));
    try testing.expect(isSkipped(&list, .lightpanda, "workloads/storage.html"));
    try testing.expect(!isSkipped(&list, .lightpanda, "workloads/dom.html"));
    try testing.expect(!isSkipped(&list, .chrome, "workloads/frames.html"));
    const page: suite_mod.Page = .{ .page = "workloads/frames.html", .kind = .timed, .workloads = &.{ "frames.srcdoc-load", "frames.blank-load" } };
    const base: collector_mod.Base = .{
        .round = 15,
        .time = "2026-12-11T09:00:00Z",
        .host = .{ .name = "h", .os = "Linux", .arch = "x86_64", .cpu = "c", .cores = 32, .memory_bytes = 1 },
        .engine = .{ .name = .lightpanda, .version = "1.1.0", .build = "nightly", .binary = "/b/lightpanda", .binary_sha256 = "abababababababababababababababababababababababababababababababab", .flags = &.{} },
        .page = page.page,
        .run = 2,
    };
    const records = try skippedRecords(a, base, page);
    try testing.expectEqual(@as(usize, 2), records.len);
    for (records, page.workloads) |r, w| {
        try testing.expectEqualStrings(w, r.workload);
        try testing.expectEqual(journal.Status.unsupported, r.status);
        try testing.expect(std.mem.indexOf(u8, r.message.?, "--skip") != null);
        try testing.expectEqual(@as(u32, 2), r.run);
        try journal.validate(r);
    }
}

test "an mcp link refuses a tool name that is not one and arguments that are no JSON object, before any request" {
    var link: McpLink = .{ .io = testing.io, .gpa = testing.allocator, .port = 1, .token = @splat('a') };
    try testing.expectError(error.BadToolName, link.call("get_page_markdown\r\nX: y", "{}", 1));
    try testing.expectError(error.BadArguments, link.call("get_page_markdown", "[1]", 1));
    try testing.expectError(error.BadArguments, link.call("get_page_markdown", "{", 1));
    // A launch that is ending starts no call.
    link.beginStop();
    try testing.expectError(error.LaunchEnding, link.call("get_page_markdown", "{}", 1));
    // Zero calls is nothing to do.
    var idle: McpLink = .{ .io = testing.io, .gpa = testing.allocator, .port = 1, .token = @splat('a') };
    try idle.call("get_page_markdown", "{}", 0);
}

test "an mcp link whose listener went away fails at once once it was reached; the error names the tool, never the token" {
    const port = try freePort(testing.io);
    var link: McpLink = .{ .io = testing.io, .gpa = testing.allocator, .port = port, .token = @splat('t'), .reached = true };
    const err = link.call("get_page_markdown", "{}", 3);
    try testing.expectError(error.ConnectionRefused, err);
    // What the runner records for it (Live.onMcp).
    const why = try std.fmt.allocPrint(testing.allocator, "{s}: {t}", .{ "get_page_markdown", error.ConnectionRefused });
    defer testing.allocator.free(why);
    try testing.expectEqualStrings("get_page_markdown: ConnectionRefused", why);
    try testing.expect(std.mem.indexOf(u8, why, &link.token) == null);
}
