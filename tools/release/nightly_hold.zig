//! The nightly holds its place (lane infra1, queue 238, [ruling infra1-1]).
//!
//! On 2026-12-05 the 2:00 AM ET nightly published nothing. Its build slots
//! waited 3.8 h behind lane windows: a slot waiter holds no place in a
//! host's window queue (tmp/remote/crane-wq.sh), so each window that ended
//! handed the host to the next window's drain before the nightly got a slot.
//! systemd's TimeoutStartSec killed it at 8:14 AM ET, and nobody was told.
//!
//! The fix has three parts:
//! - The nightly HOLDS the window queue of each host it builds on (linux-1
//!   for Linux, the macOS host for macOS) through the keeper's own command,
//!   `crane-wq.sh hold nightly <minutes> <reason>`. Holds start at the unit's
//!   first ExecStartPre, `crane_release nightly-hold`, and are taken again
//!   when `nightly` starts.
//! - While a hold stands, the keeper behaves as when paused. A drain stops
//!   and its window goes back to the head of the queue, and no new window
//!   drains or starts. The host stays open for builds. A window already
//!   running runs on, and the nightly waits for it ([ruling infra1-1]:
//!   wait, no automatic preemption). Each hold is released as soon as the
//!   nightly's last build on that host ends.
//! - The unit's ExecStopPost, `crane_release nightly-end`, runs after every
//!   end systemd sees: success, a failed step, a timeout, a signal. It
//!   releases the holds and writes ONE line to linux-1's window-queue
//!   events, which the relay copies into held-files.md: a note when the
//!   nightly published, an ALERT for every other end.
//!
//! A hold is leased past the unit's timeout, so a live nightly never loses
//! it. A hold whose owner died with its host lapses at its end, and the
//! keeper raises an ALERT when it lapses.
//!
//! This file holds the pure parts: the keeper's arguments, where they run,
//! and the outcome line. tools/release/main.zig runs them. std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// The holder's name in each host's ~/crane-wq/holds/.
pub const who = "nightly";

/// The unit's TimeoutStartSec (tools/release/systemd/crane-nightly.service),
/// in hours. A worst case is a window already running at 2:00 AM ET (the
/// longest in the 16 nights before 2026-12-06 ended 285 min after it), plus
/// the nightly itself (about 1-1.5 h warm), plus waits behind running
/// builds. tests/release/nightly_hold_test.zig reads the unit to keep the
/// two equal.
pub const unit_timeout_hours = 12;

/// The hold's lease: the unit's timeout and one more hour, so a live nightly
/// never loses it and no renewal is needed.
pub const lease_minutes: u32 = (unit_timeout_hours + 1) * 60;

/// Whether the unit's first step (`crane_release nightly-hold`) holds the
/// macOS build host's window queue too, or only this host's.
pub const hold_mac_at_start = false;

/// Where a keeper command runs: on this host, or on another host over ssh.
pub const Where = union(enum) {
    here,
    host: []const u8,
};

// A dry run (`crane_release nightly --dry-run`, [ruling infra2-8]) holds the
// same hosts under its own name, `dry_run_who`, so neither run's unhold
// clears the other's hold, and its reason names its dry-run tag
// (dryrun/<tag>), so nobody reads tonight's nightly into it. It runs outside
// the unit - no ExecStopPost releases its holds if it dies - so its lease is
// its own, `dry_run_lease_minutes`, and it is not renewed: a dry run that
// outlives it loses the hold, and the keeper raises an ALERT as it lapses.

/// A dry run's holder name in each host's ~/crane-wq/holds/.
pub const dry_run_who = "nightly-dryrun";

/// A dry run's hold lease: 4 h (a warm dry run takes about 1-1.5 h).
pub const dry_run_lease_minutes: u32 = 4 * 60;

/// The holder name of a nightly, or of a dry run.
pub fn whoOf(dry_run: bool) []const u8 {
    return if (dry_run) dry_run_who else who;
}

/// `hold nightly <lease> "<tag>: the nightly builds here"`, or a dry run's
/// `hold nightly-dryrun <lease> "dryrun/<tag>: a dry run builds here
/// (nothing is published)"`.
pub fn holdArgs(arena: Allocator, tag: []const u8, dry_run: bool) ![]const []const u8 {
    const args = try arena.alloc([]const u8, 4);
    args[0] = "hold";
    args[1] = whoOf(dry_run);
    args[2] = try std.fmt.allocPrint(arena, "{d}", .{if (dry_run) dry_run_lease_minutes else lease_minutes});
    args[3] = if (dry_run)
        try std.fmt.allocPrint(arena, "dryrun/{s}: a dry run builds here (nothing is published)", .{tag})
    else
        try std.fmt.allocPrint(arena, "{s}: the nightly builds here", .{tag});
    return args;
}

/// The unhold note once a host's last build is done.
pub fn doneNote(arena: Allocator, tag: []const u8, dry_run: bool) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}{s}: done with this host", .{ if (dry_run) "dryrun/" else "", tag });
}

/// `unhold nightly <note>` (a dry run's: `unhold nightly-dryrun <note>`):
/// idempotent on the keeper's side.
pub fn unholdArgs(note: []const u8, dry_run: bool) [3][]const u8 {
    return .{ "unhold", whoOf(dry_run), note };
}

/// `alert nightly <text>`: an ALERT line in the host's window-queue events.
pub fn alertArgs(text: []const u8) [3][]const u8 {
    return .{ "alert", who, text };
}

/// `note <text>`: a plain "- <time> wq <host>: <text>" event.
pub fn noteArgs(text: []const u8) [2][]const u8 {
    return .{ "note", text };
}

/// The argv that runs `bash ~/crane-wq.sh <args...>` at `where`. On this
/// host, `home` is this host's home. On another host the command goes over
/// ssh in batch mode, with a bounded connect. `quote` makes one
/// single-quoted shell word (tools/release/remote.zig `shellQuote`). ssh
/// hands its command to the remote LOGIN shell, zsh on the macOS hosts, so
/// the keeper runs under a named bash, as the nightly's other remote
/// scripts do (tools/release/remote.zig).
pub fn keeperArgv(arena: Allocator, home: []const u8, where: Where, args: []const []const u8, comptime quote: anytype) ![]const []const u8 {
    var argv: std.ArrayList([]const u8) = .empty;
    switch (where) {
        .here => {
            try argv.appendSlice(arena, &.{ "bash", try std.fs.path.join(arena, &.{ home, "crane-wq.sh" }) });
            try argv.appendSlice(arena, args);
        },
        .host => |h| {
            var script: std.ArrayList(u8) = .empty;
            try script.appendSlice(arena, "exec bash ~/crane-wq.sh");
            for (args) |arg| {
                try script.append(arena, ' ');
                try script.appendSlice(arena, try quote(arena, arg));
            }
            const command = try std.fmt.allocPrint(arena, "bash -c {s}", .{try quote(arena, script.items)});
            try argv.appendSlice(arena, &.{ "ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=15", h, command });
        },
    }
    return argv.toOwnedSlice(arena);
}

/// A log line without its "[<time> ET] " stamp (tools/release/main.zig `Log`).
fn unstamped(line: []const u8) []const u8 {
    const t = std.mem.trim(u8, line, " \t\r");
    if (t.len > 0 and t[0] == '[') {
        if (std.mem.indexOf(u8, t, "] ")) |end| return t[end + 2 ..];
    }
    return t;
}

/// The tag a nightly's log names in its header, "=== Crane nightly <tag> (".
pub fn tagOf(log: []const u8) ?[]const u8 {
    const marker = "=== Crane nightly ";
    const at = std.mem.indexOf(u8, log, marker) orelse return null;
    const rest = log[at + marker.len ..];
    const end = std.mem.indexOfAny(u8, rest, " \n") orelse rest.len;
    if (end == 0) return null;
    return rest[0..end];
}

/// The log's last summary line, an "=== ... ===" line after its header,
/// with its markers off; else its last line. A run killed mid-build has no
/// summary line, and its last line says what it was doing. The stamp is off
/// either way.
pub fn lastSummary(log: []const u8) ?[]const u8 {
    var last: ?[]const u8 = null;
    var summary: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, log, '\n');
    while (lines.next()) |raw| {
        const line = unstamped(raw);
        if (line.len == 0) continue;
        last = line;
        if (std.mem.startsWith(u8, line, "=== ") and !std.mem.startsWith(u8, line, "=== Crane nightly ")) {
            var s = line["=== ".len..];
            if (std.mem.endsWith(u8, s, " ===")) s = s[0 .. s.len - " ===".len];
            summary = s;
        }
    }
    if (summary) |s| {
        // A summary is the run's end only when nothing but it follows; a
        // later line (an error after it) is the better word.
        if (last != null and std.mem.endsWith(u8, last.?, " ===")) return s;
    }
    return last;
}

/// How systemd says the service ended. systemd passes these to ExecStop= and
/// ExecStopPost=: $SERVICE_RESULT (success, exit-code, signal, timeout,
/// core-dump, watchdog, oom-kill, ...), $EXIT_CODE (exited, killed, dumped)
/// and $EXIT_STATUS (a number, or a signal's name).
pub const Ending = struct {
    service_result: ?[]const u8 = null,
    exit_code: ?[]const u8 = null,
    exit_status: ?[]const u8 = null,

    pub fn fromEnv(env: *const std.process.Environ.Map) Ending {
        return .{
            .service_result = env.get("SERVICE_RESULT"),
            .exit_code = env.get("EXIT_CODE"),
            .exit_status = env.get("EXIT_STATUS"),
        };
    }

    fn published(e: Ending) bool {
        return if (e.service_result) |r| std.mem.eql(u8, r, "success") else false;
    }
};

/// This run's log: its text and its path from the home.
pub const LogSeen = struct {
    text: []const u8,
    path_from_home: []const u8,
};

/// The line `nightly-end` writes to the window queue's events.
pub const Line = struct {
    /// An ALERT line (`crane-wq.sh alert`), else a note.
    alert: bool,
    text: []const u8,
};

/// The nightly's outcome, as one line: a note when it published, an ALERT
/// for every other end. `log` is null when the run ended before
/// `crane_release nightly` wrote a log (the git fetch, the tool's own
/// build).
pub fn outcome(arena: Allocator, ending: Ending, log: ?LogSeen) !Line {
    const result = ending.service_result orelse "unknown";
    const how = try std.fmt.allocPrint(arena, "{s}{s}{s}", .{ ending.exit_code orelse "", if (ending.exit_code != null and ending.exit_status != null) " " else "", ending.exit_status orelse "" });
    const seen = log orelse return .{ .alert = true, .text = try std.fmt.allocPrint(arena, "the nightly did not publish: systemd result {s}{s}{s}{s}, before `crane_release nightly` wrote a log: journalctl --user -u crane-nightly.service says why", .{ result, if (how.len > 0) " (" else "", how, if (how.len > 0) ")" else "" }) };
    const tag = tagOf(seen.text) orelse "the nightly";
    const summary = lastSummary(seen.text) orelse "(an empty log)";
    if (ending.published()) return .{ .alert = false, .text = try std.fmt.allocPrint(arena, "the nightly {s} published ({s}); its window-queue holds are released. Log ~/{s}", .{ tag, summary, seen.path_from_home }) };
    const why: []const u8 = if (std.mem.eql(u8, result, "timeout")) ": it ran past the unit's TimeoutStartSec" else "";
    return .{ .alert = true, .text = try std.fmt.allocPrint(arena, "{s} did not publish: systemd result {s}{s}{s}{s}{s}; last: '{s}'. Log ~/{s}", .{ tag, result, if (how.len > 0) " (" else "", how, if (how.len > 0) ")" else "", why, summary, seen.path_from_home }) };
}

// A dry run's macOS host (lane drain1; the user, 2026-12-09 8:02 AM ET: "go
// 1+2", [ruling drain1-5]). A dry run held linux-1 and macos-1.local, and on
// 12-09 snap1's waited about 5 h behind the nightly and other windows. It
// may now take any macOS pool host that has what the Mac targets need:
// `crane-pool.sh dryrun` queues it on the Linux host with the shortest queue
// and names the macOS hosts in CRANE_MAC_HOSTS; at its start
// `nightly --dry-run` probes each (`macProbeScript`) and builds the Mac
// targets on the ready one that no nightly or other dry run holds and whose
// running window ends first (`chooseMac`), and holds only that one beside
// its own. The nightly keeps its macOS host (CRANE_MAC_HOST, default
// macos-1.local): CRANE_MAC_HOSTS is read by a dry run only.

/// The environment variable naming the macOS hosts a dry run may take.
pub const mac_hosts_env = "CRANE_MAC_HOSTS";

/// The hosts in CRANE_MAC_HOSTS: split on spaces and commas, each once, in
/// the order given.
pub fn macCandidates(arena: Allocator, text: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var it = std.mem.tokenizeAny(u8, text, ", \t\r\n");
    next: while (it.next()) |h| {
        for (out.items) |seen| if (std.mem.eql(u8, seen, h)) continue :next;
        try out.append(arena, h);
    }
    return out.items;
}

/// One macOS host's answer to `macProbeScript`.
pub const MacProbe = struct {
    host: []const u8,
    /// It has the release root, the pinned Zig, the DSN, both macOS V8
    /// archives, a C compiler, Rosetta 2 and a window queue.
    ready: bool,
    /// Minutes the window running there has left by its estimate (0 at
    /// least; 0 with none). A dry run's hold stops a drain and starts no
    /// window, so its builds wait for the running window only.
    run_left: u32,
    /// The live holds of its window queue, comma-separated, or "-".
    holds: []const u8,
    /// Why it cannot take the dry run ("-" when it can).
    why: []const u8,

    /// A nightly or another dry run builds there now: both use its release
    /// root's checkout and dist, so it is not taken.
    pub fn heldByRelease(p: MacProbe) bool {
        var it = std.mem.tokenizeScalar(u8, p.holds, ',');
        while (it.next()) |w| {
            if (std.mem.eql(u8, w, who) or std.mem.eql(u8, w, dry_run_who)) return true;
        }
        return false;
    }
};

/// The probe's answer: its last line that starts "ready=" ("ready=<0|1>
/// run_left=<min> queued_min=<min> queued=<n> holds=<who,...|-> why=<text>",
/// `why` running to the line's end). No such line: not ready, "no answer".
pub fn parseMacProbe(host: []const u8, output: []const u8) MacProbe {
    var probe: MacProbe = .{ .host = host, .ready = false, .run_left = 0, .holds = "-", .why = "no answer" };
    var line: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \t\r");
        if (std.mem.startsWith(u8, l, "ready=")) line = l;
    }
    const l = line orelse return probe;
    const why_at = std.mem.indexOf(u8, l, " why=");
    const head = if (why_at) |w| l[0..w] else l;
    var fields = std.mem.tokenizeScalar(u8, head, ' ');
    var ready_seen = false;
    while (fields.next()) |f| {
        const eq = std.mem.indexOfScalar(u8, f, '=') orelse continue;
        const key = f[0..eq];
        const value = f[eq + 1 ..];
        if (std.mem.eql(u8, key, "ready")) {
            ready_seen = true;
            probe.ready = std.mem.eql(u8, value, "1");
        } else if (std.mem.eql(u8, key, "run_left")) {
            probe.run_left = std.fmt.parseUnsigned(u32, value, 10) catch 0;
        } else if (std.mem.eql(u8, key, "holds")) {
            probe.holds = if (value.len == 0) "-" else value;
        }
    }
    probe.why = if (why_at) |w| std.mem.trim(u8, l[w + " why=".len ..], " ") else "-";
    if (!ready_seen) {
        probe.ready = false;
        probe.why = "no answer";
    }
    return probe;
}

/// The macOS host a dry run builds on: of the ready hosts that no nightly
/// or other dry run holds, the one whose running window ends first; a tie
/// goes to a host that is not the nightly's own (`nightly_mac`), then to the
/// earlier in CRANE_MAC_HOSTS. Null when none can take it: the dry run then
/// stops at once and says why (`macSummary`), rather than build beside
/// another release's checkout.
pub fn chooseMac(probes: []const MacProbe, nightly_mac: []const u8) ?[]const u8 {
    var best: ?MacProbe = null;
    for (probes) |p| {
        if (!p.ready or p.heldByRelease()) continue;
        if (best) |b| {
            const p_nightly = std.mem.eql(u8, p.host, nightly_mac);
            const b_nightly = std.mem.eql(u8, b.host, nightly_mac);
            if (p.run_left < b.run_left or (p.run_left == b.run_left and b_nightly and !p_nightly)) best = p;
        } else best = p;
    }
    return if (best) |b| b.host else null;
}

/// One line for the log: each probed host and what it said.
pub fn macSummary(arena: Allocator, probes: []const MacProbe) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (probes, 0..) |p, i| {
        if (i > 0) try out.appendSlice(arena, "; ");
        if (!p.ready) {
            try out.print(arena, "{s}: not ready ({s})", .{ p.host, p.why });
        } else if (p.heldByRelease()) {
            try out.print(arena, "{s}: held by {s}", .{ p.host, p.holds });
        } else {
            try out.print(arena, "{s}: ready, its running window has {d} min left", .{ p.host, p.run_left });
        }
    }
    return out.items;
}

/// A release's macOS host (CRANE_MAC_HOST, the signing host; GitHub #494):
/// what keeps it from building the release's macOS targets, or null. Its
/// probe must say ready - a release builds both Mac targets there, so the
/// same checks hold - and no nightly or dry run may hold it: they build in
/// the same release root's checkout, and a release started beside one
/// would build and sign whatever commit that checkout holds then. A dry
/// run skips such a Mac (`chooseMac`); a release has only the one.
pub fn releaseMacProblem(arena: Allocator, p: MacProbe) Allocator.Error!?[]const u8 {
    if (!p.ready) return try std.fmt.allocPrint(arena, "{s} cannot build the macOS targets: {s}", .{ p.host, p.why });
    if (p.heldByRelease()) {
        var it = std.mem.tokenizeScalar(u8, p.holds, ',');
        const holder = while (it.next()) |w| {
            if (std.mem.eql(u8, w, who) or std.mem.eql(u8, w, dry_run_who)) break w;
        } else p.holds;
        return try std.fmt.allocPrint(arena, "{s} is held by {s}: a nightly or a dry run builds in its release root now; wait for it to end (or, if it died, `bash ~/crane-wq.sh unhold {s} <note>` there)", .{ p.host, holder, holder });
    }
    return null;
}

/// The bash script that probes a macOS host for a dry run, run there under
/// bash (tools/release/remote.zig): the release root `root_dir` writable,
/// the pinned Zig `zig` (as buildOnMac names it: "$HOME/..." is expanded
/// there), ~/crane-release-assets/sentry-dsn, both macOS V8 archives of
/// `engine_version`, a C compiler (the library consumer check), Rosetta 2
/// (GitHub #494: the macos-x86_64 target runs its x86_64 snapshot generator
/// and smoke under it; `arch -x86_64 /usr/bin/true` answers "Bad CPU type
/// in executable" without it), and its window queue's `waits`
/// (crane-wq.sh). It prints one "ready=..." line.
pub fn macProbeScript(arena: Allocator, root_dir: []const u8, zig: []const u8, engine_version: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena,
        \\r="{s}"; z="{s}"; v="$HOME/crane-release-assets/v8/{s}"; why=""
        \\{{ [ -d "$r" ] && [ -w "$r" ]; }} || why="$why no writable $r;"
        \\[ -x "$z" ] || why="$why no pinned Zig ($z);"
        \\[ -s "$HOME/crane-release-assets/sentry-dsn" ] || why="$why no ~/crane-release-assets/sentry-dsn;"
        \\for t in macos-arm64 macos-x86_64; do [ -d "$v/$t-static" ] || why="$why no V8 archive $t-static;"; done
        \\command -v cc > /dev/null 2>&1 || why="$why no cc;"
        \\arch -x86_64 /usr/bin/true > /dev/null 2>&1 || why="$why no Rosetta 2 (arch -x86_64 /usr/bin/true fails: the macos-x86_64 target runs its snapshot generator under it; softwareupdate --install-rosetta --agree-to-license);"
        \\w=""
        \\if [ -f "$HOME/crane-wq.sh" ]; then w=$(bash "$HOME/crane-wq.sh" waits 2> /dev/null | tail -n 1); else why="$why no ~/crane-wq.sh;"; fi
        \\case "$w" in run_left=*) ;; *) [ ! -f "$HOME/crane-wq.sh" ] || why="$why its window queue did not answer;"; w="run_left=0 holds=-" ;; esac
        \\if [ -z "$why" ]; then echo "ready=1 $w why=-"; else echo "ready=0 $w why=${{why# }}"; fi
        \\
    , .{ root_dir, zig, engine_version });
}
