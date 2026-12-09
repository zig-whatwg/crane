//! A pool build slot on this host, for the release tool's builds (the
//! nightly's targets and package check, on server1 and on the macOS host).
//! A build on a pool host shares it with the pool's other builds and with
//! its timed windows (WPT A/Bs, cost pairs), so it holds a slot the way a
//! crane-remote.sh job does (main's ruling, 2026-11-28: "2:00 AM ET builds
//! during an overnight sweep or cost window"). The host state, as
//! crane-remote.sh's host side reads and writes it:
//!
//! - ~/crane-slots/<i> for i in 1..$(cat ~/crane-max-jobs) (default 5): a
//!   slot is taken by creating its directory (atomic), and its `holder`
//!   file says "<pid> <name> ..."; a slot whose holder pid is dead is
//!   reclaimed by whoever looks next.
//! - ~/crane-slotq/<epoch>.<pid>: FIFO tickets. A waiter takes a free slot
//!   only while fewer live older tickets wait than slots are free.
//! - ~/crane-pool-closed: a timed window holds the host; no slot is taken
//!   while it exists, and the window's drain waits for the slots held - and
//!   for the live tickets, so a waiter holds none while the host is closed
//!   (`waitStep`).
//! - ~/crane-slots/ci: the RESERVED CI slot (queue 282, GitHub #13,
//!   [ruling infra1-10]), outside ~/crane-max-jobs: a CI job's claim
//!   (holder `ci-<run id>`, `ciName`) takes it and no other, so the runner
//!   neither takes one of the lanes' build slots nor waits behind their
//!   builds, and it holds no FIFO ticket (a lane waiter never counts it as
//!   ahead). It still waits out a timed window, and a window's drain still
//!   waits for it (crane-wq.sh reads every ~/crane-slots entry), as does
//!   the zig shim's -j budget.
//! - ~/crane-waits.log: one line per slot taken and given back.
//!
//! A build already inside a slot or a window takes none: a second slot
//! would deadlock when a window closes the host between the two (the inner
//! claim waits for the window, the window's drain waits for the outer
//! slot). See `inherited`.
//!
//! main is extracting one host script for crane-remote.sh, CI and this
//! tool (2026-11-28); until then the protocol lives here, in CI's
//! .github/workflows/test.yml, and in crane-remote.sh, and they must agree.
//! std and libc (getpid) only.

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

pub const default_max_jobs: u32 = 5;
/// How often a waiter looks again (crane-remote.sh's 10 s).
pub const poll_seconds = 10;
/// After how long a wait, and how often after, a claim whose log can raise
/// an ALERT raises one (lane infra1, queue 238, [ruling infra1-1]). On
/// 2026-12-05 the nightly waited 3.8 h behind lane windows and nobody heard
/// until systemd killed it.
pub const wait_alert_every_s: i64 = 60 * 60;

/// Whether a wait of `waited_s` raises the wait alert: once it reaches
/// `every_s`, then each `every_s` after the last one (`last_s`, the wait's
/// length when that one was raised).
pub fn alertDue(waited_s: i64, last_s: ?i64, every_s: i64) bool {
    return if (last_s) |last| waited_s - last >= every_s else waited_s >= every_s;
}

/// The wait alert: the build's holder name, its wait in whole minutes and
/// the reason it waits (`Attempt.wait`, a timed window's close line among
/// them, which names the window to cancel by hand).
pub fn waitAlertText(arena: Allocator, name: []const u8, waited_s: i64, why: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s} has waited {d} min for a build slot here: {s}", .{ name, @divFloor(waited_s, 60), why });
}

/// The environment a build inherits a slot or a window through.
pub const env_slot = "CRANE_POOL_SLOT";
pub const env_window = "CRANE_WQ_JID";
pub const env_cache = "ZIG_LOCAL_CACHE_DIR";
pub const env_run = "GITHUB_RUN_ID";

/// The reserved CI slot, ~/crane-slots/ci: its number in `Attempt.took`
/// and `Held.slot`. The numbered slots start at 1, so 0 is free for it.
pub const ci_slot: u32 = 0;
const ci_slot_dir = "ci";
const ci_prefix = "ci-";

/// Whether `name` is a CI job's holder name (`ciName`): its claim takes the
/// reserved slot.
pub fn isCiName(name: []const u8) bool {
    return std.mem.startsWith(u8, name, ci_prefix);
}

/// A slot's directory under ~/crane-slots, and how logs, ~/crane-waits.log
/// and CRANE_POOL_SLOT name it: `ci` for the reserved CI slot, else its
/// number.
pub fn slotName(arena: Allocator, slot: u32) ![]const u8 {
    if (slot == ci_slot) return ci_slot_dir;
    return std.fmt.allocPrint(arena, "{d}", .{slot});
}

pub const Host = struct {
    /// The home whose ~/crane-slots, ~/crane-slotq and ~/crane-pool-closed
    /// are the pool's on this host.
    home: []const u8,

    fn path(h: Host, arena: Allocator, parts: []const []const u8) ![]const u8 {
        var all: std.ArrayList([]const u8) = .empty;
        try all.append(arena, h.home);
        try all.appendSlice(arena, parts);
        return std.fs.path.join(arena, all.items);
    }

    /// ~/crane-max-jobs, else the default.
    pub fn maxJobs(h: Host, arena: Allocator, io: Io) !u32 {
        const text = Io.Dir.cwd().readFileAlloc(io, try h.path(arena, &.{"crane-max-jobs"}), arena, .limited(64)) catch return default_max_jobs;
        const n = std.fmt.parseInt(u32, std.mem.trim(u8, text, " \t\r\n"), 10) catch return default_max_jobs;
        return if (n == 0) default_max_jobs else n;
    }

    /// The first line of ~/crane-pool-closed, when a window holds the host.
    pub fn closedBy(h: Host, arena: Allocator, io: Io) !?[]const u8 {
        const text = Io.Dir.cwd().readFileAlloc(io, try h.path(arena, &.{"crane-pool-closed"}), arena, .limited(4096)) catch |err| switch (err) {
            error.FileNotFound => return null,
            else => return "(unreadable)",
        };
        var lines = std.mem.splitScalar(u8, text, '\n');
        return std.mem.trim(u8, lines.first(), " \t\r");
    }
};

/// Whether `pid` names a live process (one of another user's counts).
pub fn alive(pid: i64) bool {
    if (pid <= 0 or pid > std.math.maxInt(i32)) return false;
    std.posix.kill(@intCast(pid), @fromBackingInt(@intCast(0))) catch |err| return err == error.PermissionDenied;
    return true;
}

pub fn ownPid() i64 {
    return std.c.getpid();
}

fn holderOf(arena: Allocator, io: Io, holder_path: []const u8) !?struct { pid: i64, name: []const u8 } {
    const text = Io.Dir.cwd().readFileAlloc(io, holder_path, arena, .limited(4096)) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
    var fields = std.mem.tokenizeAny(u8, text, " \t\r\n");
    const pid = std.fmt.parseInt(i64, fields.next() orelse return null, 10) catch return null;
    return .{ .pid = pid, .name = fields.next() orelse "" };
}

/// Why this process already runs inside a slot or a window, or null:
/// - `CRANE_POOL_SLOT` is set (a `slot-exec` parent, the CI job);
/// - `CRANE_WQ_JID` is set (a timed window's own command: it owns the host);
/// - `ZIG_LOCAL_CACHE_DIR` names a crane-remote mirror (~/crane-caches/<m>)
///   whose slot a live holder holds: the crane-remote job this runs in;
/// - `GITHUB_RUN_ID` names a run whose slot a live holder `ci-<run id>`
///   holds: the CI runner's job hook took it for this job (`ci-hook`).
pub fn inherited(arena: Allocator, io: Io, host: Host, env: *const std.process.Environ.Map) !?[]const u8 {
    if (env.get(env_slot)) |s| if (s.len > 0) return try std.fmt.allocPrint(arena, "{s}={s}", .{ env_slot, s });
    if (env.get(env_window)) |j| if (j.len > 0) return try std.fmt.allocPrint(arena, "inside timed window {s}", .{j});
    if (env.get(env_cache)) |cache| {
        const mirror = std.fs.path.basename(cache);
        if (try liveSlotNamed(arena, io, host, mirror)) |i| return try std.fmt.allocPrint(arena, "crane-remote job {s} (slot {d})", .{ mirror, i });
    }
    if (env.get(env_run)) |run| if (run.len > 0) {
        if (try liveSlotNamed(arena, io, host, try ciName(arena, run))) |i| return try std.fmt.allocPrint(arena, "the CI runner's job hook (slot {s})", .{try slotName(arena, i)});
    };
    return null;
}

/// The holder name a CI job's slot has: `ci-<GITHUB_RUN_ID>` (the job hook's
/// and the workflow's own claim step's).
pub fn ciName(arena: Allocator, run_id: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, ci_prefix ++ "{s}", .{run_id});
}

/// The slot a live holder named `name` holds: the reserved CI slot for a
/// CI job, else a numbered one (a CI job an older hook placed in one too).
pub fn liveSlotNamed(arena: Allocator, io: Io, host: Host, name: []const u8) !?u32 {
    if (isCiName(name)) {
        if (try holderOf(arena, io, try host.path(arena, &.{ "crane-slots", ci_slot_dir, "holder" }))) |h| {
            if (std.mem.eql(u8, h.name, name) and alive(h.pid)) return ci_slot;
        }
    }
    const max = try host.maxJobs(arena, io);
    var i: u32 = 1;
    while (i <= max) : (i += 1) {
        const holder = try host.path(arena, &.{ "crane-slots", try std.fmt.allocPrint(arena, "{d}", .{i}), "holder" });
        const h = try holderOf(arena, io, holder) orelse continue;
        if (std.mem.eql(u8, h.name, name) and alive(h.pid)) return i;
    }
    return null;
}

/// The slot `pid` holds as `name`, as a release needs it (its holder's
/// `epoch=` as the time it was taken).
pub fn heldBy(arena: Allocator, io: Io, host: Host, name: []const u8, pid: i64) !?Held {
    const max = try host.maxJobs(arena, io);
    // The reserved CI slot (0), then the numbered ones.
    var i: u32 = if (isCiName(name)) ci_slot else 1;
    while (i <= max) : (i += 1) {
        const holder = try host.path(arena, &.{ "crane-slots", try slotName(arena, i), "holder" });
        const text = Io.Dir.cwd().readFileAlloc(io, holder, arena, .limited(4096)) catch continue;
        var fields = std.mem.tokenizeAny(u8, text, " \t\r\n");
        const p = std.fmt.parseInt(i64, fields.next() orelse continue, 10) catch continue;
        if (p != pid or !std.mem.eql(u8, fields.next() orelse "", name)) continue;
        var t1: i64 = 0;
        while (fields.next()) |f| if (std.mem.startsWith(u8, f, "epoch=")) {
            t1 = std.fmt.parseInt(i64, f["epoch=".len..], 10) catch 0;
        };
        return .{ .slot = i, .name = name, .holder_pid = pid, .t1 = t1 };
    }
    return null;
}

/// What /proc/<pid>/stat says of a process: its command name (between the
/// first `(` and the LAST `)`, which may hold spaces and parentheses) and
/// its parent's pid (the field after the state).
pub fn parseProcStat(text: []const u8) ?ProcStat {
    const open = std.mem.indexOfScalar(u8, text, '(') orelse return null;
    const close = std.mem.lastIndexOfScalar(u8, text, ')') orelse return null;
    if (close < open) return null;
    var rest = std.mem.tokenizeScalar(u8, text[close + 1 ..], ' ');
    _ = rest.next() orelse return null; // state
    const ppid = std.fmt.parseInt(i64, rest.next() orelse return null, 10) catch return null;
    return .{ .comm = text[open + 1 .. close], .ppid = ppid };
}

/// What /proc/<pid>/stat says of `pid`, or null when it has none. Read
/// with plain reads into a buffer: a /proc file's stat size is 0, and a
/// reader that sizes its read from it (readFileAlloc, through sendFile)
/// reads nothing - the job hook found no Runner.Worker on its first live
/// run (run 46161194646 attempt 2, 1:43 PM ET 2026-11-28).
pub fn procStat(arena: Allocator, io: Io, pid: i64) !?ProcStat {
    const path = try std.fmt.allocPrint(arena, "/proc/{d}/stat", .{pid});
    var file = Io.Dir.cwd().openFile(io, path, .{}) catch return null;
    defer file.close(io);
    var buffer: [4096]u8 = undefined;
    const n = file.readPositionalAll(io, &buffer, 0) catch return null;
    return parseProcStat(try arena.dupe(u8, buffer[0..n]));
}

pub const ProcStat = struct { comm: []const u8, ppid: i64 };

/// The GitHub Actions runner's per-job process among `pid`'s ancestors
/// (Linux /proc): it lives exactly as long as the job, so it holds the job's
/// slot, and a killed runner leaves a dead holder that is reclaimed.
pub fn runnerWorkerPid(arena: Allocator, io: Io, pid: i64) !?i64 {
    var p = pid;
    var hops: usize = 0;
    while (p > 1 and hops < 64) : (hops += 1) {
        const stat = try procStat(arena, io, p) orelse return null;
        if (std.mem.eql(u8, stat.comm, "Runner.Worker")) return p;
        p = stat.ppid;
    }
    return null;
}

pub const Attempt = union(enum) {
    /// The slot this process took.
    took: u32,
    /// Why it must wait.
    wait: []const u8,
};

const Ticket = struct { epoch: i64, pid: i64, name: []const u8 };

fn parseTicket(name: []const u8) ?Ticket {
    const dot = std.mem.indexOfScalar(u8, name, '.') orelse return null;
    return .{
        .epoch = std.fmt.parseInt(i64, name[0..dot], 10) catch return null,
        .pid = std.fmt.parseInt(i64, name[dot + 1 ..], 10) catch return null,
        .name = name,
    };
}

fn ticketBefore(_: void, a: Ticket, b: Ticket) bool {
    return if (a.epoch != b.epoch) a.epoch < b.epoch else a.pid < b.pid;
}

/// One look, as crane-remote.sh's wait loop takes it: reclaim dead holders'
/// slots, drop dead waiters' tickets, and take a free slot (its holder
/// "<pid> <name> epoch=<s>") when the host is open and fewer live tickets
/// older than `ticket` wait than slots are free.
pub fn attempt(arena: Allocator, io: Io, host: Host, name: []const u8, ticket: []const u8, pid: i64, now_s: i64) !Attempt {
    if (isCiName(name)) return attemptCi(arena, io, host, name, pid, now_s);
    const max = try host.maxJobs(arena, io);
    const slots = try host.path(arena, &.{"crane-slots"});
    const queue = try host.path(arena, &.{"crane-slotq"});
    try Io.Dir.cwd().createDirPath(io, slots);
    try Io.Dir.cwd().createDirPath(io, queue);
    var free: u32 = 0;
    var i: u32 = 1;
    while (i <= max) : (i += 1) {
        const dir = try std.fs.path.join(arena, &.{ slots, try std.fmt.allocPrint(arena, "{d}", .{i}) });
        if (try holderOf(arena, io, try std.fs.path.join(arena, &.{ dir, "holder" }))) |h| {
            if (!alive(h.pid)) Io.Dir.cwd().deleteTree(io, dir) catch {};
        }
        Io.Dir.cwd().access(io, dir, .{}) catch {
            free += 1;
        };
    }
    var tickets: std.ArrayList(Ticket) = .empty;
    var qdir = try Io.Dir.cwd().openDir(io, queue, .{ .iterate = true });
    defer qdir.close(io);
    var it = qdir.iterate();
    while (try it.next(io)) |entry| {
        const t = parseTicket(entry.name) orelse {
            qdir.deleteFile(io, entry.name) catch {};
            continue;
        };
        try tickets.append(arena, .{ .epoch = t.epoch, .pid = t.pid, .name = try arena.dupe(u8, entry.name) });
    }
    std.mem.sort(Ticket, tickets.items, {}, ticketBefore);
    var ahead: u32 = 0;
    for (tickets.items) |t| {
        if (std.mem.eql(u8, t.name, ticket)) break;
        if (!alive(t.pid)) {
            qdir.deleteFile(io, t.name) catch {};
            continue;
        }
        ahead += 1;
    }
    if (try host.closedBy(arena, io)) |by| return .{ .wait = try std.fmt.allocPrint(arena, "the host is closed for a timed window: {s}", .{by}) };
    if (ahead < free) {
        i = 1;
        while (i <= max) : (i += 1) {
            const dir = try std.fs.path.join(arena, &.{ slots, try std.fmt.allocPrint(arena, "{d}", .{i}) });
            Io.Dir.cwd().createDir(io, dir, .default_dir) catch |err| switch (err) {
                error.PathAlreadyExists => continue,
                else => return err,
            };
            const line = try std.fmt.allocPrint(arena, "{d} {s} epoch={d}\n", .{ pid, name, now_s });
            try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ dir, "holder" }), .data = line });
            return .{ .took = i };
        }
    }
    return .{ .wait = try std.fmt.allocPrint(arena, "{d} of {d} build slots busy, {d} waiting ahead", .{ max - free, max, ahead }) };
}

/// A CI job's look: the reserved slot, taken when the host is open and no
/// live holder has it (a dead one's is reclaimed). No ticket, no numbered
/// slot.
fn attemptCi(arena: Allocator, io: Io, host: Host, name: []const u8, pid: i64, now_s: i64) !Attempt {
    const dir = try host.path(arena, &.{ "crane-slots", ci_slot_dir });
    const holder_path = try std.fs.path.join(arena, &.{ dir, "holder" });
    if (try holderOf(arena, io, holder_path)) |h| {
        if (!alive(h.pid)) Io.Dir.cwd().deleteTree(io, dir) catch {};
    }
    if (try host.closedBy(arena, io)) |by| return .{ .wait = try std.fmt.allocPrint(arena, "the host is closed for a timed window: {s}", .{by}) };
    try Io.Dir.cwd().createDirPath(io, try host.path(arena, &.{"crane-slots"}));
    Io.Dir.cwd().createDir(io, dir, .default_dir) catch |err| switch (err) {
        error.PathAlreadyExists => {
            const who = if (try holderOf(arena, io, holder_path)) |h| h.name else "a holder that is still writing its line";
            return .{ .wait = try std.fmt.allocPrint(arena, "the reserved CI slot is held by {s}", .{who}) };
        },
        else => return err,
    };
    const line = try std.fmt.allocPrint(arena, "{d} {s} epoch={d}\n", .{ pid, name, now_s });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = holder_path, .data = line });
    return .{ .took = ci_slot };
}

/// One turn of a waiter's loop. While a timed window holds the host
/// (~/crane-pool-closed), the waiter holds NO ticket: the keeper's drain
/// counts every live ticket in ~/crane-slotq as a build about to run and
/// waits for it, while the ticket's waiter waits for the window, so a
/// waiter that kept its ticket through a drain deadlocked server1 for 1 h
/// 53 min (the CI job hook of run 46191589666, 4:18-6:11 PM ET
/// 2026-11-28). A crane-remote job waits the same way, off the host, until
/// it is placed. When the host opens, the waiter takes the SAME ticket
/// name back, `<epoch>.<pid>` from when it first asked: its FIFO place.
pub fn waitStep(arena: Allocator, io: Io, host: Host, name: []const u8, ticket: []const u8, holder_pid: i64, now_s: i64) !Attempt {
    const ticket_path = try host.path(arena, &.{ "crane-slotq", ticket });
    if (try host.closedBy(arena, io)) |by| {
        Io.Dir.cwd().deleteFile(io, ticket_path) catch {};
        return .{ .wait = try std.fmt.allocPrint(arena, "the host is closed for a timed window: {s} (holding no place in the queue, so its drain does not wait for this)", .{by}) };
    }
    // A CI job holds no ticket: its slot is its own (`attemptCi`).
    if (isCiName(name)) return attempt(arena, io, host, name, ticket, holder_pid, now_s);
    try Io.Dir.cwd().createDirPath(io, try host.path(arena, &.{"crane-slotq"}));
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = ticket_path, .data = "" });
    return attempt(arena, io, host, name, ticket, holder_pid, now_s);
}

/// A slot this process holds, or the one it inherited.
pub const Held = struct {
    /// The slot taken here; null when inherited (nothing to give back).
    slot: ?u32,
    /// Why no slot was taken, when inherited.
    inherited: ?[]const u8 = null,
    name: []const u8,
    /// The process whose life the slot lasts: this one, or (a CI job's) its
    /// Runner.Worker.
    holder_pid: i64 = 0,
    t1: i64 = 0,
};

fn appendWaits(arena: Allocator, io: Io, host: Host, line: []const u8) void {
    const p = host.path(arena, &.{"crane-waits.log"}) catch return;
    var file = Io.Dir.cwd().createFile(io, p, .{ .truncate = false }) catch return;
    defer file.close(io);
    const end = file.length(io) catch return;
    file.writePositionalAll(io, line, end) catch {};
}

fn stamp(arena: Allocator, s: i64) ![]const u8 {
    const es: std.time.epoch.EpochSeconds = .{ .secs = @intCast(s) };
    const day = es.getDaySeconds();
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    return std.fmt.allocPrint(arena, "{d}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}", .{ yd.year, md.month.numeric(), md.day_index + 1, day.getHoursIntoDay(), day.getMinutesIntoHour(), day.getSecondsIntoMinute() });
}

fn nowSeconds(io: Io) i64 {
    return @intCast(@divFloor(Io.Clock.real.now(io).nanoseconds, std.time.ns_per_s));
}

/// Wait for and take a build slot named `name` (the holder's name, as a
/// crane-remote job's mirror), unless one is inherited. `log` has
/// `line(fmt, args)`; each change of the reason to wait is written there.
/// A log that also has `waitAlert(text)` gets the wait alert
/// (`wait_alert_every_s`); its type may declare `wait_alert_every_s` and
/// `poll_seconds` of its own (the tests do).
pub fn claim(arena: Allocator, io: Io, host: Host, env: *const std.process.Environ.Map, name: []const u8, log: anytype) !Held {
    return claimAs(arena, io, host, env, name, ownPid(), log);
}

/// `claim`, with `holder_pid` as the slot's holder: the slot lasts as long
/// as that process (the CI job hook's Runner.Worker). This process waits;
/// its own pid is the FIFO ticket's.
pub fn claimAs(arena: Allocator, io: Io, host: Host, env: *const std.process.Environ.Map, name: []const u8, holder_pid: i64, log: anytype) !Held {
    if (try inherited(arena, io, host, env)) |why| {
        log.line("pool slot: {s} already holds this host's build slot ({s}): taking none", .{ name, why });
        return .{ .slot = null, .inherited = why, .name = name };
    }
    const pid = ownPid();
    const t0 = nowSeconds(io);
    const ticket = try std.fmt.allocPrint(arena, "{d}.{d}", .{ t0, pid });
    const ticket_path = try host.path(arena, &.{ "crane-slotq", ticket });
    defer Io.Dir.cwd().deleteFile(io, ticket_path) catch {};
    const L = std.meta.Child(@TypeOf(log));
    // hasdecl: L is the log's type - main.zig's SlotLog (pub waitAlert),
    // its Log and the tests' logs (pub line; AlertingLog's pub
    // wait_alert_every_s, poll_seconds and waitAlert): each optional member
    // is declared pub where it is declared at all.
    const alert_every: i64 = if (@hasDecl(L, "wait_alert_every_s")) L.wait_alert_every_s else wait_alert_every_s;
    // hasdecl: as above - SlotLog, Log and the tests' logs; poll_seconds is pub in AlertingLog.
    const poll: i64 = if (@hasDecl(L, "poll_seconds")) L.poll_seconds else poll_seconds;
    var said: []const u8 = "";
    var alerted: ?i64 = null;
    while (true) {
        switch (try waitStep(arena, io, host, name, ticket, holder_pid, nowSeconds(io))) {
            .took => |slot| {
                const t1 = nowSeconds(io);
                appendWaits(arena, io, host, try std.fmt.allocPrint(arena, "{s} slot mirror={s} slot={s} waited={d}s\n", .{ try stamp(arena, t1), name, try slotName(arena, slot), t1 - t0 }));
                log.line("pool slot: {s} holds build slot {s} (pid {d}), waited {d} s", .{ name, try slotName(arena, slot), holder_pid, t1 - t0 });
                return .{ .slot = slot, .name = name, .holder_pid = holder_pid, .t1 = t1 };
            },
            .wait => |why| {
                if (!std.mem.eql(u8, why, said)) {
                    log.line("pool slot: {s} waits for a build slot - {s}", .{ name, why });
                    said = why;
                }
                // hasdecl: as above - waitAlert is pub in SlotLog and AlertingLog.
                if (@hasDecl(L, "waitAlert")) {
                    const waited = nowSeconds(io) - t0;
                    if (alertDue(waited, alerted, alert_every)) {
                        alerted = waited;
                        log.waitAlert(try waitAlertText(arena, name, waited, why));
                    }
                }
                if (poll > 0) try io.sleep(.fromSeconds(poll), .awake);
            },
        }
    }
}

/// Give a slot back, only while it is still this process's.
pub fn release(arena: Allocator, io: Io, host: Host, held: Held, log: anytype) void {
    const slot = held.slot orelse return;
    const name = slotName(arena, slot) catch return;
    const dir = host.path(arena, &.{ "crane-slots", name }) catch return;
    const h = (holderOf(arena, io, std.fs.path.join(arena, &.{ dir, "holder" }) catch return) catch return) orelse return;
    if (h.pid != held.holder_pid) return;
    Io.Dir.cwd().deleteTree(io, dir) catch return;
    const now = nowSeconds(io);
    appendWaits(arena, io, host, std.fmt.allocPrint(arena, "{s} slot-release mirror={s} slot={s} held={d}s\n", .{ stamp(arena, now) catch "", held.name, name, now - held.t1 }) catch return);
    log.line("pool slot: {s} gave back build slot {s}", .{ held.name, name });
}
